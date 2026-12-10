<#
.SYNOPSIS
    Cleans date fields in an outbreak surveillance workbook and writes a NEW,
    time-stamped set of files that identify every change.

.DESCRIPTION
    Never edits the raw workbook. Each run creates a folder
        <OutputRoot>\date_cleaning_<yyyyMMdd_HHmmss>\
    containing
        <input>_dates_cleaned_<stamp>.xlsx   cleaned copy (changed cells highlighted,
                                              date_cleaning_notes column, plus two new
                                              sheets: Date_Cleaning_Log and Cleaning_Info)
        date_changes_<stamp>.csv             one row per change / review flag, each row
                                              carrying the cleaned_at timestamp
        date_cleaning_report_<stamp>.md      human-readable explanation of what was done,
                                              with the cleaning time at the top

    Rules (Linelist):
      R1  every text date -> native Excel date (yyyy-mm-dd). Numeric day/month dates are
          read day-first, only after proving there is no month-first evidence.
      R2  date outside the valid window -> same day/month in the adjacent year when that
          lands inside the window AND keeps the row in chronological order; otherwise the
          cell is blanked (original kept in the change file).
      R3  Date notified earlier than onset_date -> the two values are swapped when the swap
          keeps the row in order and (if a test date exists) gives a test lag within the
          lag observed in clean rows.
      R4  everything else is flagged (REVIEW / INFO), never silently changed.
    Contacts, Serosurvey and Alerts are checked (flags only, no value changes).

.PARAMETER InputPath   Raw .xlsx workbook.
.PARAMETER OutputRoot  Parent folder for the time-stamped run folder.
.PARAMETER ExtractDate yyyy-MM-dd; default = date found in the input file name.
                       The last valid day is ExtractDate - 1 (extract taken that morning).
.PARAMETER WindowStart yyyy-MM-dd; default = first date in the Alerts sheet.
.PARAMETER TracingStart yyyy-MM-dd; day contact tracing began (scenario brief).
.PARAMETER OnsetLeadDays Days before WindowStart still accepted for onset/exposure dates.
.PARAMETER DateOrder   Auto (default) | DMY | MDY. Auto reads numeric dates in the order proven by dates with a day above 12;
                       stops if both orders are proven; assumes DMY (and says so) if neither is.
.PARAMETER MaxUnparseablePct  Stop if more than this percentage of non-empty Linelist date cells cannot be read (default 5).
.PARAMETER AuditOnly   Detect and propose, but change no date value. Format standardisation (lossless) is still applied;
                       R2/R3 fixes are listed as PROPOSED rows (severity REVIEW) instead of being applied.
.PARAMETER IncludeFormatChanges  Also list every format-only conversion in the change file.
#>
[CmdletBinding()]
param(
    [string]$InputPath    = 'data-scenario-A\raw\outbreak_data_2027-01-09.xlsx',
    [string]$OutputRoot   = 'data-scenario-A\processed',
    [string]$ExtractDate  = '',
    [string]$WindowStart  = '',
    [string]$TracingStart = '2026-12-02',
    [int]$OnsetLeadDays   = 14,
    [ValidateSet('Auto', 'DMY', 'MDY')][string]$DateOrder = 'Auto',
    [double]$MaxUnparseablePct = 5,
    [switch]$AuditOnly,
    [switch]$IncludeFormatChanges
)

$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName System.IO.Compression
Add-Type -AssemblyName System.IO.Compression.FileSystem

$SkillName    = 'outbreak-date-cleaning-skill'
$SkillVersion = '2.0.0'
$script:NumOrder = 'DMY'   # replaced after the order is detected from the data
$modeText  = if ($AuditOnly) { 'AUDIT ONLY - no date values were changed; fixes are listed as proposals' } else { 'CLEAN - fixes applied' }
$verbPast  = if ($AuditOnly) { 'proposed' } else { 'applied' }
$ci    = [Globalization.CultureInfo]::InvariantCulture
$epoch = [datetime]::new(1899, 12, 30)
$ns    = 'http://schemas.openxmlformats.org/spreadsheetml/2006/main'
$utf8  = New-Object System.Text.UTF8Encoding($false)

# ---------------------------------------------------------------- cleaning time
$now           = Get-Date
$stamp         = $now.ToString('yyyyMMdd_HHmmss')
$cleanedAtIso  = $now.ToString('yyyy-MM-ddTHH:mm:sszzz')
$cleanedAtUtc  = $now.ToUniversalTime().ToString('yyyy-MM-ddTHH:mm:ssZ')
$tzName        = [System.TimeZoneInfo]::Local.DisplayName

# ---------------------------------------------------------------- paths
$InputPath = (Resolve-Path $InputPath).Path
$baseName  = [System.IO.Path]::GetFileNameWithoutExtension($InputPath)
if (-not (Test-Path $OutputRoot)) { New-Item -ItemType Directory -Path $OutputRoot -Force | Out-Null }
$runDir    = Join-Path (Resolve-Path $OutputRoot).Path "date_cleaning_$stamp"
New-Item -ItemType Directory -Path $runDir -Force | Out-Null
$outName   = "${baseName}_dates_cleaned_$stamp.xlsx"
$OutputPath = Join-Path $runDir $outName
$CsvPath    = Join-Path $runDir "date_changes_$stamp.csv"
$ReportPath = Join-Path $runDir "date_cleaning_report_$stamp.md"

# A run that fails before the cleaned workbook is saved leaves no half-finished folder behind.
$script:workbookSaved = $false
trap {
    if ($zip) { try { $zip.Dispose() } catch {} }
    if (-not $script:workbookSaved -and $runDir -and (Test-Path $runDir)) { Remove-Item -Recurse -Force $runDir -ErrorAction SilentlyContinue }
    break
}

if ($ExtractDate -eq '') {
    if ($baseName -match '(\d{4}-\d{2}-\d{2})') { $ExtractDate = $matches[1] }
    else { throw 'Cannot infer the extract date from the file name; pass -ExtractDate yyyy-MM-dd.' }
}
$extract   = [datetime]::ParseExact($ExtractDate, 'yyyy-MM-dd', $ci)
$winEnd    = $extract.AddDays(-1)
$tracingStartDate = [datetime]::ParseExact($TracingStart, 'yyyy-MM-dd', $ci)

$inHashBefore = (Get-FileHash -Path $InputPath -Algorithm SHA256).Hash
Copy-Item -Path $InputPath -Destination $OutputPath -Force

# ================================================================= helpers
function Col-Letter([int]$n) { $s = ''; while ($n -gt 0) { $m = ($n - 1) % 26; $s = ([string][char](65 + $m)) + $s; $n = [int][Math]::Floor(($n - 1) / 26) }; return $s }
function Col-Index([string]$l) { $n = 0; foreach ($ch in $l.ToCharArray()) { $n = $n * 26 + ([int]$ch - 64) }; return $n }
function Fd($d) { if ($null -ne $d) { return $d.ToString('yyyy-MM-dd') } return '' }
function Pct($a, [double]$p) { $s = @($a | Sort-Object); if ($s.Count -eq 0) { return $null }; return $s[[int][Math]::Floor(($s.Count - 1) * $p)] }
function Median-Date($arr) { $s = @($arr | Sort-Object); if ($s.Count -eq 0) { return $null }; return $s[[int][Math]::Floor(($s.Count - 1) / 2)] }

function Read-Text($zip, $name) {
    $sr = New-Object System.IO.StreamReader($zip.GetEntry($name).Open(), [System.Text.Encoding]::UTF8)
    $t = $sr.ReadToEnd(); $sr.Close(); return $t
}
function Write-Text($zip, $name, [string]$text) {
    $old = $zip.GetEntry($name); if ($old) { $old.Delete() }
    $e = $zip.CreateEntry($name, [System.IO.Compression.CompressionLevel]::Optimal)
    $sw = New-Object System.IO.StreamWriter($e.Open(), $utf8); $sw.Write($text); $sw.Close()
}
function Load-Xml($zip, $name) {
    $d = New-Object System.Xml.XmlDocument; $d.PreserveWhitespace = $false; $d.LoadXml((Read-Text $zip $name)); return $d
}
function Save-Xml($zip, $name, $doc) {
    $old = $zip.GetEntry($name); if ($old) { $old.Delete() }
    $e = $zip.CreateEntry($name, [System.IO.Compression.CompressionLevel]::Optimal)
    $sw = New-Object System.IO.StreamWriter($e.Open(), $utf8); $doc.Save($sw); $sw.Close()
}
function Open-ReadZip([string]$path) {
    $fs = [System.IO.File]::Open($path, 'Open', 'Read', 'ReadWrite')
    return New-Object System.IO.Compression.ZipArchive($fs, [System.IO.Compression.ZipArchiveMode]::Read)
}
function Entry-Hash($zip, $name) {
    $s = $zip.GetEntry($name).Open(); $sha = [System.Security.Cryptography.SHA256]::Create()
    $h = [BitConverter]::ToString($sha.ComputeHash($s)); $s.Close(); return $h
}
function El($doc, $name, $attrs) {
    $e = $doc.CreateElement($name, $ns)
    if ($attrs) { foreach ($k in $attrs.Keys) { $e.SetAttribute($k, [string]$attrs[$k]) } }
    return $e
}

# Sheet name -> part path
function Get-SheetPaths($zip) {
    $wb  = Load-Xml $zip 'xl/workbook.xml'
    $rel = Load-Xml $zip 'xl/_rels/workbook.xml.rels'
    $map = @{}
    foreach ($r in $rel.GetElementsByTagName('Relationship')) { $map[$r.GetAttribute('Id')] = $r.GetAttribute('Target') }
    $out = @{}
    foreach ($s in $wb.GetElementsByTagName('sheet')) {
        $rid = $s.GetAttribute('id', 'http://schemas.openxmlformats.org/officeDocument/2006/relationships')
        $t = $map[$rid]; if (-not $t.StartsWith('xl/')) { $t = 'xl/' + $t.TrimStart('/') }
        $out[$s.GetAttribute('name')] = $t
    }
    return $out
}

function Load-Model($zip, $path) {
    $doc = Load-Xml $zip $path
    $nsm = New-Object System.Xml.XmlNamespaceManager($doc.NameTable); $nsm.AddNamespace('x', $ns)
    $rows = $doc.SelectNodes('//x:sheetData/x:row', $nsm)
    $hdr = @{}; $rev = @{}; $maxCol = 0
    foreach ($c in $rows[0].ChildNodes) {
        $col = ($c.GetAttribute('r') -replace '\d+', ''); $name = $c.InnerText.Trim()
        $hdr[$name] = $col; $rev[$col] = $name
        if ((Col-Index $col) -gt $maxCol) { $maxCol = Col-Index $col }
    }
    return @{ doc = $doc; nsm = $nsm; rows = $rows; hdr = $hdr; rev = $rev; maxCol = $maxCol; path = $path }
}

# Parse one date cell. Numeric d/m/y read day-first. Returns d, fmt, amb, alt
function Parse-D($raw, $cellType) {
    if ($null -eq $raw -or "$raw".Trim() -eq '') { return @{ d = $null; fmt = 'blank'; amb = $false; alt = $null } }
    $s = "$raw".Trim()
    if ($cellType -ne 'inlineStr' -and $cellType -ne 's' -and $cellType -ne 'str' -and $s -match '^\d+(\.\d+)?$') {
        return @{ d = $epoch.AddDays([double]$s); fmt = 'Excel date'; amb = $false; alt = $null }
    }
    $tests = @(
        @('^\d{4}-\d{2}-\d{2}$', 'yyyy-MM-dd', 'YYYY-MM-DD'),
        @('^\d{4}/\d{2}/\d{2}$', 'yyyy/MM/dd', 'YYYY/MM/DD'),
        @('^\d{1,2} [A-Za-z]{3} \d{4}$', 'd MMM yyyy', 'DD Mon YYYY'),
        @('^\d{1,2} [A-Za-z]{4,} \d{4}$', 'd MMMM yyyy', 'DD Month YYYY')
    )
    foreach ($t in $tests) {
        if ($s -match $t[0]) {
            $dt = [datetime]::MinValue
            if ([datetime]::TryParseExact($s, $t[1], $ci, 'None', [ref]$dt)) { return @{ d = $dt; fmt = $t[2]; amb = $false; alt = $null } }
            return @{ d = $null; fmt = 'UNPARSEABLE'; amb = $false; alt = $null }
        }
    }
    if ($s -match '^(\d{1,2})([/-])(\d{1,2})\2(\d{4})$') {
        $n1 = [int]$matches[1]; $n2 = [int]$matches[3]; $y = [int]$matches[4]; $sepc = $matches[2]
        if ($script:NumOrder -eq 'MDY') { $mo = $n1; $dy = $n2; $fa = 'MM'; $fb = 'DD' } else { $dy = $n1; $mo = $n2; $fa = 'DD'; $fb = 'MM' }
        $name = "$fa$sepc$fb${sepc}YYYY"
        $prim = $null; $alt = $null
        try { if ($mo -le 12) { $prim = [datetime]::new($y, $mo, $dy) } } catch {}
        try { if ($dy -le 12) { $alt = [datetime]::new($y, $dy, $mo) } } catch {}
        if ($prim -and $alt -and $dy -ne $mo) { return @{ d = $prim; fmt = $name; amb = $true; alt = $alt } }
        if ($prim) { return @{ d = $prim; fmt = $name; amb = $false; alt = $null } }
        return @{ d = $null; fmt = 'UNPARSEABLE'; amb = $false; alt = $null }
    }
    return @{ d = $null; fmt = 'UNPARSEABLE'; amb = $false; alt = $null }
}

function Build-Rows($model, $dateNames, $textNames) {
    $list = New-Object System.Collections.Generic.List[object]
    $rows = $model.rows
    for ($i = 1; $i -lt $rows.Count; $i++) {
        $node = $rows[$i]; $cells = @{}
        foreach ($c in $node.ChildNodes) { $cells[($c.GetAttribute('r') -replace '\d+', '')] = $c }
        $R = [pscustomobject]@{
            Node = $node; Num = [int]$node.GetAttribute('r'); Cells = $cells
            Raw = @{}; Type = @{}; P = @{}; Val = @{}; Orig = @{}; State = @{}; Txt = @{}
            Notes = (New-Object System.Collections.Generic.List[string])
        }
        foreach ($n in $textNames) {
            $L = $model.hdr[$n]; $t = ''
            if ($L -and $cells.ContainsKey($L)) { $t = $cells[$L].InnerText.Trim() }
            $R.Txt[$n] = $t
        }
        foreach ($n in $dateNames) {
            $L = $model.hdr[$n]; $raw = ''; $ty = ''
            if ($L -and $cells.ContainsKey($L)) { $raw = $cells[$L].InnerText.Trim(); $ty = $cells[$L].GetAttribute('t') }
            $p = Parse-D $raw $ty
            $R.Raw[$n] = $raw; $R.Type[$n] = $ty; $R.P[$n] = $p; $R.Val[$n] = $p.d; $R.Orig[$n] = $p.d
        }
        $list.Add($R)
    }
    return , $list
}

# ----- cell writers
function Write-DateCell($doc, $cell, $d, [string]$style) {
    while ($cell.HasChildNodes) { [void]$cell.RemoveChild($cell.FirstChild) }
    if ($cell.HasAttribute('t')) { $cell.RemoveAttribute('t') }
    $cell.SetAttribute('s', $style)
    $v = $doc.CreateElement('v', $ns); $v.InnerText = [string][int](($d - $epoch).TotalDays); [void]$cell.AppendChild($v)
}
function Blank-Cell($cell, [string]$style) {
    while ($cell.HasChildNodes) { [void]$cell.RemoveChild($cell.FirstChild) }
    if ($cell.HasAttribute('t')) { $cell.RemoveAttribute('t') }
    $cell.SetAttribute('s', $style)
}
function Clean-Str([string]$s) { return [regex]::Replace($s, '[\x00-\x08\x0B\x0C\x0E-\x1F]', '') }
function Set-TextCell($doc, $rowNode, $ref, [string]$text, [string]$style) {
    $c = $null
    foreach ($x in $rowNode.ChildNodes) { if ($x.GetAttribute('r') -eq $ref) { $c = $x; break } }
    if ($null -eq $c) { $c = El $doc 'c' $null; $c.SetAttribute('r', $ref); [void]$rowNode.AppendChild($c) }
    while ($c.HasChildNodes) { [void]$c.RemoveChild($c.FirstChild) }
    $c.SetAttribute('t', 'inlineStr'); if ($style -ne '0') { $c.SetAttribute('s', $style) }
    $is = El $doc 'is' $null; $t = El $doc 't' $null; $t.InnerText = Clean-Str $text; [void]$is.AppendChild($t); [void]$c.AppendChild($is)
}

# ================================================================= change log
$Log = New-Object System.Collections.Generic.List[object]
$script:Seq = 0
function Add-Chg($sheet, $rowNum, $caseId, $col, $sev, $action, $conf, $orig, $new, $rule, $expl) {
    $script:Seq++
    $Log.Add([pscustomobject]@{
        change_id = ('C{0:D4}' -f $script:Seq); cleaned_at = $cleanedAtIso; sheet = $sheet; row = $rowNum
        case_id = $caseId; column = $col; severity = $sev; action = $action; confidence = $conf
        original_value = $orig; cleaned_value = $new; rule = $rule; explanation = $expl
    })
}

# ================================================================= open workbook
$zip = [System.IO.Compression.ZipFile]::Open($OutputPath, [System.IO.Compression.ZipArchiveMode]::Update)
$paths = Get-SheetPaths $zip
foreach ($need in 'Linelist', 'Contacts') { if (-not $paths.ContainsKey($need)) { throw "Sheet '$need' not found." } }

# reference sheets (read only)
$alertsRows = $null; $seroRows = $null
if ($paths.ContainsKey('Alerts'))     { $mA = Load-Model $zip $paths['Alerts'];     $alertsRows = Build-Rows $mA @('Date') @('Sub-county') }
if ($paths.ContainsKey('Serosurvey')) { $mS = Load-Model $zip $paths['Serosurvey']; $seroRows   = Build-Rows $mS @('date_sampled') @('contact_name', 'named_by') }

if ($WindowStart -ne '') { $winStart = [datetime]::ParseExact($WindowStart, 'yyyy-MM-dd', $ci) }
elseif ($alertsRows) {
    $ad = @(); foreach ($r in $alertsRows) { if ($r.Val['Date']) { $ad += $r.Val['Date'] } }
    $winStart = ($ad | Sort-Object)[0]
} else { throw 'No Alerts sheet; pass -WindowStart yyyy-MM-dd.' }

$leadCols = @('onset_date', 'first_contact', 'last_contact')
function Win-OK([string]$col, $d) {
    $lo = $winStart; if ($leadCols -contains $col) { $lo = $winStart.AddDays(-$OnsetLeadDays) }
    return ($d -ge $lo -and $d -le $winEnd)
}

# ================================================================= LINELIST
$LL = Load-Model $zip $paths['Linelist']
$dateColsAll = @('onset_date', 'Date notified', 'date_test', 'admission_date', 'outcome_date', 'first_contact', 'last_contact')
$dateCols = @($dateColsAll | Where-Object { $LL.hdr.ContainsKey($_) })
# --- decide the day/month order from the data before reading any numeric date
$proofDM = 0; $proofMD = 0
for ($i = 1; $i -lt $LL.rows.Count; $i++) {
    foreach ($c in $LL.rows[$i].ChildNodes) {
        $nm = $LL.rev[($c.GetAttribute('r') -replace '\d+', '')]
        if ($dateCols -contains $nm -and $c.GetAttribute('t') -eq 'inlineStr' -and $c.InnerText.Trim() -match '^(\d{1,2})[/-](\d{1,2})[/-]\d{4}$') {
            $a = [int]$matches[1]; $b = [int]$matches[2]
            if ($a -gt 12 -and $b -le 12) { $proofDM++ } elseif ($b -gt 12 -and $a -le 12) { $proofMD++ }
        }
    }
}
if ($proofDM -gt 0 -and $proofMD -gt 0) { throw "Both day-first ($proofDM) and month-first ($proofMD) numeric dates are proven in the date columns; resolve the convention with the data owner before cleaning." }
if ($DateOrder -eq 'Auto') {
    if ($proofMD -gt 0) { $script:NumOrder = 'MDY'; $orderNote = "proven by $proofMD dates with a day above 12" }
    elseif ($proofDM -gt 0) { $script:NumOrder = 'DMY'; $orderNote = "proven by $proofDM dates with a day above 12" }
    else { $script:NumOrder = 'DMY'; $orderNote = 'ASSUMED - no numeric date with a day above 12 to prove the order; confirm with the data owner' }
} else {
    $script:NumOrder = $DateOrder; $orderNote = 'set by -DateOrder'
    if (($DateOrder -eq 'DMY' -and $proofMD -gt 0) -or ($DateOrder -eq 'MDY' -and $proofDM -gt 0)) { throw "-DateOrder $DateOrder contradicts the data (day-first proven: $proofDM, month-first proven: $proofMD)." }
}
$rowsL = Build-Rows $LL $dateCols @('Case ID', 'Name', 'Classification', 'Hospital', 'Outcome')
$cOn = 'onset_date'; $cNo = 'Date notified'; $cTe = 'date_test'; $cAd = 'admission_date'; $cOu = 'outcome_date'; $cF = 'first_contact'; $cL = 'last_contact'

# --- audit before cleaning: format tally, day/month evidence, metrics
$fmtTally = @{}; $dayFirst = @{}; $monthFirst = @{}; $textCellsBefore = 0; $mixedRowsBefore = 0
foreach ($c in $dateCols) { $fmtTally[$c] = @{}; $dayFirst[$c] = 0; $monthFirst[$c] = 0 }
foreach ($R in $rowsL) {
    $fs = @{}
    foreach ($c in $dateCols) {
        $p = $R.P[$c]; if ($p.fmt -eq 'blank') { continue }
        if (-not $fmtTally[$c].ContainsKey($p.fmt)) { $fmtTally[$c][$p.fmt] = 0 }; $fmtTally[$c][$p.fmt]++
        if ($R.Type[$c] -eq 'inlineStr') { $textCellsBefore++ }
        if ($p.fmt -ne 'UNPARSEABLE') { $fs[$p.fmt] = 1 }
        if ($R.Raw[$c] -match '^(\d{1,2})[/-](\d{1,2})[/-]\d{4}$') {
            $a = [int]$matches[1]; $b = [int]$matches[2]
            if ($a -gt 12 -and $b -le 12) { $dayFirst[$c]++ } elseif ($b -gt 12 -and $a -le 12) { $monthFirst[$c]++ }
        }
    }
    if ($fs.Count -gt 1) { $mixedRowsBefore++ }
}
$nonEmptyCells = 0; $unparseCells = 0
foreach ($R in $rowsL) { foreach ($c in $dateCols) { $f = $R.P[$c].fmt; if ($f -ne 'blank') { $nonEmptyCells++; if ($f -eq 'UNPARSEABLE') { $unparseCells++ } } } }
$unparsePct = if ($nonEmptyCells -gt 0) { 100.0 * $unparseCells / $nonEmptyCells } else { 0 }
if ($unparsePct -gt $MaxUnparseablePct) { throw ('{0:N1}% of Linelist date cells ({1} of {2}) cannot be read as dates, above the {3}% limit. Inspect the formats before cleaning.' -f $unparsePct, $unparseCells, $nonEmptyCells, $MaxUnparseablePct) }

function Get-Metrics($rows, $useOrig) {
    $m = [ordered]@{ outside_window = 0; onset_after_notified = 0; test_before_onset = 0; admission_before_onset = 0; outcome_before_onset = 0; test_before_notified = 0; rows_with_unparseable = 0 }
    foreach ($R in $rows) {
        $V = if ($useOrig) { $R.Orig } else { $R.Val }
        foreach ($c in $dateCols) { $d = $V[$c]; if ($null -ne $d -and -not (Win-OK $c $d)) { $m.outside_window++ } }
        $on = $V[$cOn]; $nf = $V[$cNo]; $te = $V[$cTe]; $ad = $V[$cAd]; $ou = $V[$cOu]
        if ($on -and $nf -and $nf -lt $on) { $m.onset_after_notified++ }
        if ($on -and $te -and $te -lt $on) { $m.test_before_onset++ }
        if ($on -and $ad -and $ad -lt $on) { $m.admission_before_onset++ }
        if ($on -and $ou -and $ou -lt $on) { $m.outcome_before_onset++ }
        if ($nf -and $te -and $te -lt $nf) { $m.test_before_notified++ }
        foreach ($c in $dateCols) { if ($R.P[$c].fmt -eq 'UNPARSEABLE') { $m.rows_with_unparseable++; break } }
    }
    return $m
}
$metricsBefore = Get-Metrics $rowsL $true

# --- lag baseline from rows already in order (data-derived, not assumed)
$lags = @(); $olags = @()
foreach ($R in $rowsL) {
    $on = $R.Val[$cOn]; $nf = $R.Val[$cNo]; $te = $R.Val[$cTe]
    if ($on -and $nf -and $te -and (Win-OK $cOn $on) -and (Win-OK $cNo $nf) -and (Win-OK $cTe $te) -and $on -le $nf -and $nf -le $te) { $lags += ($te - $nf).Days; $olags += ($nf - $on).Days }
}
$lagMax = [Math]::Max(0, [int](Pct $lags 0.95)); $lagMed = Pct $lags 0.5; $lagN = $lags.Count
$onsetLagMax = [Math]::Max(0, [int](Pct $olags 0.95))

function Cand-OK($R, [string]$col, $cand) {
    if ($col -eq $cOn) {
        foreach ($o in @($cNo, $cTe, $cAd, $cOu)) { $x = $R.Val[$o]; if ($null -ne $x -and (Win-OK $o $x) -and $x -lt $cand) { return $false } }
        $fc = $R.Val[$cF]; if ($null -ne $fc -and (Win-OK $cF $fc) -and $fc -gt $cand) { return $false }
        return $true
    }
    $on = $R.Val[$cOn]; if ($null -ne $on -and (Win-OK $cOn $on) -and $on -gt $cand) { return $false }
    return $true
}

# --- R2 year typo / out-of-window
$cntYear = 0; $cntBlank = 0; $cntYearHigh = 0; $cntYearMed = 0
foreach ($R in $rowsL) {
    $id = $R.Txt['Case ID']
    foreach ($col in $dateCols) {
        $v = $R.Val[$col]; if ($null -eq $v -or (Win-OK $col $v)) { continue }
        $others = @(); foreach ($o in $dateCols) { if ($o -ne $col -and $null -ne $R.Val[$o] -and (Win-OK $o $R.Val[$o])) { $others += $R.Val[$o] } }
        $anchor = Median-Date $others
        $best = $null
        foreach ($y in @(($v.Year - 1), ($v.Year + 1))) {
            $c = $null; try { $c = [datetime]::new($y, $v.Month, $v.Day) } catch { continue }
            if (-not (Win-OK $col $c)) { continue }
            if (-not (Cand-OK $R $col $c)) { continue }
            if ($null -eq $best) { $best = $c }
            elseif ($anchor -and ([Math]::Abs(($c - $anchor).TotalDays) -lt [Math]::Abs(($best - $anchor).TotalDays))) { $best = $c }
        }
        $rawTxt = $R.Raw[$col]
        if ($null -ne $best) {
            $conf = 'MEDIUM'
            if ($col -eq $cOn) { $nfv = $R.Val[$cNo]; if ($null -ne $nfv -and (Win-OK $cNo $nfv)) { $dl = ($nfv - $best).Days; if ($dl -ge 0 -and $dl -le $onsetLagMax) { $conf = 'HIGH' } } }
            if ($conf -eq 'HIGH') { $cntYearHigh++ } else { $cntYearMed++ }
            $cntYear++
            if (-not $AuditOnly) { $R.Val[$col] = $best; $R.State[$col] = 'fixed' } else { $R.State[$col] = 'review' }
            $R.Notes.Add($(if ($AuditOnly) { 'PROPOSED' } else { 'FIXED' }) + "_YEAR($col $($v.Year)->$($best.Year);$conf)")
            Add-Chg 'Linelist' $R.Num $id $col $(if ($AuditOnly) { 'REVIEW' } else { 'CHANGED' }) $(if ($AuditOnly) { 'PROPOSED_FIX_YEAR' } else { 'FIXED_YEAR' }) $conf $rawTxt $(if ($AuditOnly) { '(proposed) ' + (Fd $best) } else { Fd $best }) 'R2_YEAR_TYPO' "Date $(Fd $v) is outside the valid window $(Fd $winStart)..$(Fd $winEnd). Same day/month in $($best.Year) is inside the window and keeps the row in chronological order."
        } else {
            $cntBlank++
            if (-not $AuditOnly) { $R.Val[$col] = $null; $R.State[$col] = 'blank' } else { $R.State[$col] = 'review' }
            $R.Notes.Add($(if ($AuditOnly) { 'PROPOSED_BLANK' } else { 'BLANKED_OUT_OF_WINDOW' }) + "($col)")
            Add-Chg 'Linelist' $R.Num $id $col $(if ($AuditOnly) { 'REVIEW' } else { 'CHANGED' }) $(if ($AuditOnly) { 'PROPOSED_BLANK' } else { 'BLANKED' }) '' $rawTxt $(if ($AuditOnly) { '(proposed) blank' } else { '' }) 'R2_UNRESOLVABLE' "Date $(Fd $v) is outside the valid window $(Fd $winStart)..$(Fd $winEnd) and no adjacent-year correction keeps the row in chronological order. $(if ($AuditOnly) { 'Proposed: blank the cell (audit-only run, nothing was changed).' } else { 'Cell blanked so it cannot distort analyses; original value kept here.' })"
        }
    }
}

# --- R3 onset / notified swap
$cntSwapHigh = 0; $cntSwapMed = 0
foreach ($R in $rowsL) {
    $on = $R.Val[$cOn]; $nf = $R.Val[$cNo]
    if ($null -eq $on -or $null -eq $nf -or $nf -ge $on) { continue }
    $id = $R.Txt['Case ID']; $te = $R.Val[$cTe]; $conf = $null
    if (Cand-OK $R $cOn $nf) {
        if ($null -ne $te) { $lag = ($te - $on).Days; if ($lag -ge 0 -and $lag -le $lagMax) { $conf = 'HIGH' } }
        else { $conf = 'MEDIUM' }
    }
    if ($conf) {
        if (-not $AuditOnly) { $R.Val[$cOn] = $nf; $R.Val[$cNo] = $on; $R.State[$cOn] = 'fixed'; $R.State[$cNo] = 'fixed' } else { $R.State[$cOn] = 'review'; $R.State[$cNo] = 'review' }
        $sev = if ($AuditOnly) { 'REVIEW' } else { 'CHANGED' }; $act = if ($AuditOnly) { 'PROPOSED_FIX_SWAP' } else { 'FIXED_SWAP' }; $pre = if ($AuditOnly) { '(proposed) ' } else { '' }
        if ($conf -eq 'HIGH') { $cntSwapHigh++ } else { $cntSwapMed++ }
        $R.Notes.Add($(if ($AuditOnly) { 'PROPOSED_SWAP_ONSET_NOTIFIED' } else { 'FIXED_SWAP_ONSET_NOTIFIED' }) + "($conf)")
        $why = if ($conf -eq 'HIGH') { "After the swap the test is $lag day(s) after notification (clean rows: median $lagMed, 95th percentile $lagMax)." } else { 'No test date to corroborate; swap applied because it is the only change that restores chronological order.' }
        Add-Chg 'Linelist' $R.Num $id $cOn $sev $act $conf (Fd $on) ($pre + (Fd $nf)) 'R3_SWAP_ONSET_NOTIFIED' "Date notified ($(Fd $nf)) was earlier than onset_date ($(Fd $on)); values swapped. $why"
        Add-Chg 'Linelist' $R.Num $id $cNo $sev $act $conf (Fd $nf) ($pre + (Fd $on)) 'R3_SWAP_ONSET_NOTIFIED' "Other half of the onset_date / Date notified swap on this row."
    }
}

# --- spike dates in Date notified (backlog / default dates)
$daily = @{}
foreach ($R in $rowsL) { $d = $R.Val[$cNo]; if ($d) { $k = Fd $d; if (-not $daily.ContainsKey($k)) { $daily[$k] = 0 }; $daily[$k]++ } }
$spikeDates = @{}
foreach ($k in @($daily.Keys)) {
    $d = [datetime]::ParseExact($k, 'yyyy-MM-dd', $ci); $nb = @()
    for ($o = -7; $o -le 7; $o++) { if ($o -ne 0) { $kk = Fd $d.AddDays($o); if ($daily.ContainsKey($kk)) { $nb += $daily[$kk] } else { $nb += 0 } } }
    $med = Pct $nb 0.5
    if ($daily[$k] -ge 20 -and $med -gt 0 -and $daily[$k] -ge 3 * $med) { $spikeDates[$k] = @{ n = $daily[$k]; med = $med } }
}

# --- R4 flags
function Flag($sheet, $R, [string[]]$cols, [string]$code, [string]$sev, [string]$expl, $valueSource) {
    $R.Notes.Add($code)
    $origTxt = ($cols | ForEach-Object { "$_=$(Fd $valueSource[$_])" }) -join '; '
    Add-Chg $sheet $R.Num $R.Txt['Case ID'] ($cols -join ' / ') $sev 'FLAG' '' $origTxt '(unchanged)' $code $expl
    if ($sev -eq 'REVIEW') { foreach ($c in $cols) { if (-not $R.State.ContainsKey($c)) { $R.State[$c] = 'review' } } }
}
$aggOutcomeBeforeNotified = 0; $aggOutcomeBeforeTest = 0; $aggLastAfterOnset = 0
foreach ($R in $rowsL) {
    $V = $R.Val; $on = $V[$cOn]; $nf = $V[$cNo]; $te = $V[$cTe]; $ad = $V[$cAd]; $ou = $V[$cOu]; $fc = $V[$cF]; $lc = $V[$cL]
    foreach ($c in $dateCols) { if ($R.P[$c].fmt -eq 'UNPARSEABLE') { Flag 'Linelist' $R @($c) 'UNPARSEABLE_DATE' 'REVIEW' "Text '$($R.Raw[$c])' could not be read as a date; left unchanged." @{ $c = $null } } }
    if ($on -and $nf -and $nf -lt $on -and @($R.Notes | Where-Object { $_ -like 'PROPOSED_SWAP*' }).Count -eq 0) { Flag 'Linelist' $R @($cOn, $cNo) 'NOTIFIED_BEFORE_ONSET' 'REVIEW' 'Date notified is earlier than onset date and no safe swap exists.' $V }
    if ($on -and $te -and $te -lt $on) { Flag 'Linelist' $R @($cOn, $cTe) 'TEST_BEFORE_ONSET' 'REVIEW' 'Test date is earlier than onset date.' $V }
    if ($on -and $ad -and $ad -lt $on) { Flag 'Linelist' $R @($cOn, $cAd) 'ADMISSION_BEFORE_ONSET' 'REVIEW' 'Admission date is earlier than onset date.' $V }
    if ($on -and $ou -and $ou -lt $on) { Flag 'Linelist' $R @($cOn, $cOu) 'OUTCOME_BEFORE_ONSET' 'REVIEW' 'Outcome date is earlier than onset date.' $V }
    if ($nf -and $te -and $te -lt $nf) {
        if ($spikeDates.ContainsKey((Fd $nf))) { Flag 'Linelist' $R @($cNo, $cTe) 'TEST_BEFORE_NOTIFIED_ON_SPIKE_DATE' 'REVIEW' "Date notified $(Fd $nf) is a spike date ($($spikeDates[(Fd $nf)].n) notifications vs ~$($spikeDates[(Fd $nf)].med)/day around it) and the test is earlier; likely a backlog/default entry date. True notification date unknown, so not changed." $V }
        else { Flag 'Linelist' $R @($cNo, $cTe) 'TEST_BEFORE_NOTIFIED' 'REVIEW' 'Test date is earlier than Date notified.' $V }
    }
    if ($on -and $fc -and $fc -gt $on) { Flag 'Linelist' $R @($cOn, $cF) 'FIRST_CONTACT_AFTER_ONSET' 'REVIEW' 'First contact with the source case is after onset.' $V }
    if ($fc -and $lc -and $lc -lt $fc) { Flag 'Linelist' $R @($cF, $cL) 'LAST_BEFORE_FIRST_CONTACT' 'REVIEW' 'Last contact is earlier than first contact.' $V }
    # ambiguous day/month cells whose month-first reading fits the row far better
    foreach ($c in $dateCols) {
        $p = $R.P[$c]; if (-not $p.amb -or $R.State[$c] -eq 'fixed') { continue }
        $oth = @(); foreach ($o in $dateCols) { if ($o -ne $c -and $null -ne $V[$o]) { $oth += $V[$o] } }
        if ($oth.Count -lt 2) { continue }
        $anc = Median-Date $oth
        if ([Math]::Abs(($p.d - $anc).TotalDays) -gt 25 -and [Math]::Abs(($p.alt - $anc).TotalDays) -lt 12) {
            Flag 'Linelist' $R @($c) 'AMBIGUOUS_DAY_MONTH' 'REVIEW' "Raw '$($R.Raw[$c])' read as $($script:NumOrder) it gives $(Fd $p.d); the other order would give $(Fd $p.alt), which fits the other dates on the row better. Kept as $($script:NumOrder) because that order is proven (or the only one found) in the date columns." $V
        }
    }
    if ($null -eq $on) { Flag 'Linelist' $R @($cOn) 'ONSET_MISSING' 'INFO' 'onset_date is blank.' @{ $cOn = $null } }
    if ($null -eq $nf) { Flag 'Linelist' $R @($cNo) 'NOTIFIED_MISSING' 'INFO' 'Date notified is blank.' @{ $cNo = $null } }
    if ($R.Txt['Hospital'] -ne '' -and $null -eq $ad) { Flag 'Linelist' $R @($cAd) 'HOSPITAL_WITHOUT_ADMISSION_DATE' 'INFO' 'Hospital is recorded but admission_date is blank.' @{ $cAd = $null } }
    if ($R.Txt['Outcome'] -ne '' -and $null -eq $ou) { Flag 'Linelist' $R @($cOu) 'OUTCOME_WITHOUT_DATE' 'INFO' 'Outcome is recorded but outcome_date is blank.' @{ $cOu = $null } }
    if ($R.Txt['Outcome'] -eq '' -and $null -ne $ou) { Flag 'Linelist' $R @($cOu) 'OUTCOME_DATE_WITHOUT_OUTCOME' 'INFO' 'outcome_date is present but Outcome is blank.' $V }
    if ($ou -and $nf -and $ou -lt $nf) { $aggOutcomeBeforeNotified++ }
    if ($ou -and $te -and $ou -lt $te) { $aggOutcomeBeforeTest++ }
    if ($on -and $lc -and $lc -gt $on) { $aggLastAfterOnset++ }
}
$metricsAfterModel = Get-Metrics $rowsL $false

# --- write Linelist cells
$styleFor = @{ 'fixed' = '3'; 'review' = '4'; 'blank' = '5' }
$llDoc = $LL.doc
$notesLetterL = Col-Letter ($LL.maxCol + 1)
foreach ($R in $rowsL) {
    foreach ($c in $dateCols) {
        $cell = $R.Cells[$LL.hdr[$c]]; if ($null -eq $cell) { continue }
        $st = $R.State[$c]
        if ($st -eq 'blank') { Blank-Cell $cell '5'; continue }
        if ($null -ne $R.Val[$c]) {
            $style = '2'; if ($st) { $style = $styleFor[$st] }
            Write-DateCell $llDoc $cell $R.Val[$c] $style
        }
        if ($IncludeFormatChanges -and $R.P[$c].fmt -ne 'blank' -and $R.P[$c].fmt -ne 'UNPARSEABLE' -and $st -ne 'fixed' -and $st -ne 'blank' -and $R.P[$c].fmt -ne 'Excel date') {
            Add-Chg 'Linelist' $R.Num $R.Txt['Case ID'] $c 'FORMAT' 'FORMAT_STANDARDISED' '' $R.Raw[$c] (Fd $R.Val[$c]) 'R1_FORMAT' "Text date ($($R.P[$c].fmt)) converted to an Excel date shown as yyyy-mm-dd; same calendar day."
        }
    }
    if ($R.Node.HasAttribute('spans')) { $R.Node.RemoveAttribute('spans') }
    if ($R.Notes.Count -gt 0) { Set-TextCell $llDoc $R.Node "$notesLetterL$($R.Num)" ($R.Notes -join '; ') '0' }
}
Set-TextCell $llDoc $LL.rows[0] "${notesLetterL}1" 'date_cleaning_notes' '1'
$dim = $llDoc.SelectSingleNode('//x:dimension', $LL.nsm)
if ($dim) { $dim.SetAttribute('ref', ($dim.GetAttribute('ref') -replace ':[A-Z]+(\d+)$', ":$notesLetterL`$1")) }
$sd = $llDoc.SelectSingleNode('//x:sheetData', $LL.nsm)
$colsEl = El $llDoc 'cols' $null
$widths = @{}
foreach ($c in $dateCols) { $widths[(Col-Index $LL.hdr[$c])] = 14 }
if ($LL.hdr.ContainsKey('Case ID')) { $widths[(Col-Index $LL.hdr['Case ID'])] = 11 }
if ($LL.hdr.ContainsKey('Name')) { $widths[(Col-Index $LL.hdr['Name'])] = 26 }
$widths[($LL.maxCol + 1)] = 70
foreach ($k in ($widths.Keys | Sort-Object)) { [void]$colsEl.AppendChild((El $llDoc 'col' @{ min = $k; max = $k; width = $widths[$k]; customWidth = 1 })) }
[void]$sd.ParentNode.InsertBefore($colsEl, $sd)
Save-Xml $zip $LL.path $llDoc

# ================================================================= CONTACTS
$CT = Load-Model $zip $paths['Contacts']
$ctDateCols = @('first_contact', 'last_contact', 'Date traced') | Where-Object { $CT.hdr.ContainsKey($_) }
$rowsC = Build-Rows $CT $ctDateCols @('Case', 'Contact', 'Status')
$caseNotified = @{}
foreach ($R in $rowsL) { $n = $R.Txt['Name']; if ($n -ne '' -and -not $caseNotified.ContainsKey($n)) { $caseNotified[$n] = $R.Val[$cNo] } }
$ctDoc = $CT.doc
$notesLetterC = Col-Letter ($CT.maxCol + 1)
$ctCount = @{ traced_before_case_notified = 0; of_which_spike_case = 0; traced_total_linked = 0 }
foreach ($R in $rowsC) {
    $fc = $R.Val['first_contact']; $lc = $R.Val['last_contact']; $tr = $R.Val['Date traced']; $st = $R.Txt['Status']
    foreach ($c in $ctDateCols) {
        $d = $R.Val[$c]
        if ($R.P[$c].fmt -eq 'UNPARSEABLE') { Flag 'Contacts' $R @($c) 'UNPARSEABLE_DATE' 'REVIEW' "Text '$($R.Raw[$c])' could not be read as a date." @{ $c = $null } }
        elseif ($d -and -not (Win-OK $(if ($c -eq 'Date traced') { 'Date traced' } else { $c }) $d)) { Flag 'Contacts' $R @($c) 'OUT_OF_WINDOW' 'REVIEW' "Date $(Fd $d) is outside $(Fd $winStart)..$(Fd $winEnd)." $R.Val }
    }
    if ($tr -and $tr -lt $tracingStartDate) { Flag 'Contacts' $R @('Date traced') 'TRACED_BEFORE_TRACING_START' 'REVIEW' "Traced $(Fd $tr) but contact tracing began $(Fd $tracingStartDate)." $R.Val }
    if ($fc -and $lc -and $lc -lt $fc) { Flag 'Contacts' $R @('first_contact', 'last_contact') 'LAST_BEFORE_FIRST_CONTACT' 'REVIEW' 'last_contact is earlier than first_contact.' $R.Val }
    if ($tr -and $fc -and $tr -lt $fc) { Flag 'Contacts' $R @('first_contact', 'Date traced') 'TRACED_BEFORE_FIRST_CONTACT' 'REVIEW' 'Contact was traced before their first exposure to the case.' $R.Val }
    elseif ($tr -and $lc -and $tr -lt $lc) { Flag 'Contacts' $R @('last_contact', 'Date traced') 'TRACED_BEFORE_LAST_CONTACT' 'REVIEW' 'Contact was traced before their last recorded contact with the case.' $R.Val }
    if ($tr -and $caseNotified.ContainsKey($R.Txt['Case']) -and $caseNotified[$R.Txt['Case']]) {
        $cn = $caseNotified[$R.Txt['Case']]; $ctCount.traced_total_linked++
        if ($tr -lt $cn) {
            $ctCount.traced_before_case_notified++
            $sp = $spikeDates.ContainsKey((Fd $cn)); if ($sp) { $ctCount.of_which_spike_case++ }
            $extra = if ($sp) { ' The case Date notified is a spike date, which suggests the case date (not the trace date) is the wrong one.' } else { '' }
            Flag 'Contacts' $R @('Date traced') 'TRACED_BEFORE_CASE_NOTIFIED' 'REVIEW' "Contact traced $(Fd $tr), before the naming case was notified ($(Fd $cn)).$extra" @{ 'Date traced' = $tr }
        }
    }
    if ($null -eq $lc) { Flag 'Contacts' $R @('last_contact') 'LAST_CONTACT_MISSING' 'INFO' 'last_contact is blank.' @{ 'last_contact' = $null } }
    if ($st -eq 'under_followup' -and $null -eq $tr) { Flag 'Contacts' $R @('Date traced') 'UNDER_FOLLOWUP_WITHOUT_DATE_TRACED' 'INFO' 'Status under_followup means traced and quarantined, but Date traced is blank.' @{ 'Date traced' = $null } }
}
foreach ($R in $rowsC) {
    foreach ($c in $ctDateCols) {
        $cell = $R.Cells[$CT.hdr[$c]]; if ($null -eq $cell) { continue }
        $st = $R.State[$c]; $d = $R.Val[$c]
        if ($null -ne $d -and ($st -or $R.P[$c].fmt -ne 'Excel date')) {
            $style = '2'; if ($st) { $style = $styleFor[$st] }
            Write-DateCell $ctDoc $cell $d $style
        }
    }
    if ($R.Node.HasAttribute('spans')) { $R.Node.RemoveAttribute('spans') }
    if ($R.Notes.Count -gt 0) { Set-TextCell $ctDoc $R.Node "$notesLetterC$($R.Num)" ($R.Notes -join '; ') '0' }
}
Set-TextCell $ctDoc $CT.rows[0] "${notesLetterC}1" 'date_cleaning_notes' '1'
$dim = $ctDoc.SelectSingleNode('//x:dimension', $CT.nsm)
if ($dim) { $dim.SetAttribute('ref', ($dim.GetAttribute('ref') -replace ':[A-Z]+(\d+)$', ":$notesLetterC`$1")) }
$colsC = $ctDoc.SelectSingleNode('//x:cols', $CT.nsm)
if ($null -eq $colsC) { $colsC = El $ctDoc 'cols' $null; $sd2 = $ctDoc.SelectSingleNode('//x:sheetData', $CT.nsm); [void]$sd2.ParentNode.InsertBefore($colsC, $sd2) }
[void]$colsC.AppendChild((El $ctDoc 'col' @{ min = ($CT.maxCol + 1); max = ($CT.maxCol + 1); width = 70; customWidth = 1 }))
Save-Xml $zip $CT.path $ctDoc

# ================================================================= read-only checks
$alertsInfo = $null
if ($alertsRows) {
    $set = @{}; $dups = 0; $out = 0; $dmin = $null; $dmax = $null; $seen = @{}
    foreach ($r in $alertsRows) {
        $d = $r.Val['Date']; if ($null -eq $d) { continue }
        $set[(Fd $d)] = 1; if ($null -eq $dmin -or $d -lt $dmin) { $dmin = $d }; if ($null -eq $dmax -or $d -gt $dmax) { $dmax = $d }
        if ($d -gt $winEnd) { $out++ }
        $k = (Fd $d) + '|' + $r.Txt['Sub-county']; if ($seen.ContainsKey($k)) { $dups++ } else { $seen[$k] = 1 }
    }
    $missing = 0; if ($dmin) { for ($d = $dmin; $d -le $dmax; $d = $d.AddDays(1)) { if (-not $set.ContainsKey((Fd $d))) { $missing++ } } }
    $alertsInfo = @{ rows = $alertsRows.Count; min = $dmin; max = $dmax; missing_days = $missing; duplicates = $dups; after_window = $out }
}
$seroInfo = $null
if ($seroRows) {
    $lcByPair = @{}
    foreach ($R in $rowsC) { $k = $R.Txt['Case'] + '|' + $R.Txt['Contact']; if (-not $lcByPair.ContainsKey($k)) { $lcByPair[$k] = $R.Val['last_contact'] } }
    $matched = 0; $gaps = 0; $outside = 0; $outWin = 0
    foreach ($r in $seroRows) {
        $d = $r.Val['date_sampled']; if ($d -and ($d -lt $winStart -or $d -gt $winEnd)) { $outWin++ }
        $k = $r.Txt['named_by'] + '|' + $r.Txt['contact_name']
        if ($d -and $lcByPair.ContainsKey($k) -and $lcByPair[$k]) { $matched++; $g = ($d - $lcByPair[$k]).Days; $gaps++; if ($g -lt 14 -or $g -gt 28) { $outside++ } }
    }
    $seroInfo = @{ rows = $seroRows.Count; matched = $matched; outside_2_4_weeks = $outside; outside_window = $outWin }
}

# ================================================================= styles, new sheets, properties
$stDoc = Load-Xml $zip 'xl/styles.xml'
$stNsm = New-Object System.Xml.XmlNamespaceManager($stDoc.NameTable); $stNsm.AddNamespace('x', $ns)
$fills = $stDoc.SelectSingleNode('//x:fills', $stNsm)
$fillStart = $fills.ChildNodes.Count
foreach ($rgb in @('FFFFEB9C', 'FFF8CBAD', 'FFFFC7CE')) {
    $f = El $stDoc 'fill' $null; $pf = El $stDoc 'patternFill' @{ patternType = 'solid' }
    [void]$pf.AppendChild((El $stDoc 'fgColor' @{ rgb = $rgb })); [void]$pf.AppendChild((El $stDoc 'bgColor' @{ indexed = 64 }))
    [void]$f.AppendChild($pf); [void]$fills.AppendChild($f)
}
$fills.SetAttribute('count', [string]$fills.ChildNodes.Count)
$xfs = $stDoc.SelectSingleNode('//x:cellXfs', $stNsm)
if ($xfs.ChildNodes.Count -ne 3) { throw 'Unexpected styles layout; style indices 3-5 must be free.' }
[void]$xfs.AppendChild((El $stDoc 'xf' @{ numFmtId = 164; fontId = 0; fillId = $fillStart; borderId = 0; xfId = 0; applyNumberFormat = 1; applyFill = 1 }))
[void]$xfs.AppendChild((El $stDoc 'xf' @{ numFmtId = 164; fontId = 0; fillId = ($fillStart + 1); borderId = 0; xfId = 0; applyNumberFormat = 1; applyFill = 1 }))
[void]$xfs.AppendChild((El $stDoc 'xf' @{ numFmtId = 0; fontId = 0; fillId = ($fillStart + 2); borderId = 0; xfId = 0; applyFill = 1 }))
$xfs.SetAttribute('count', [string]$xfs.ChildNodes.Count)
Save-Xml $zip 'xl/styles.xml' $stDoc

function New-SheetXml($rows, $widths, [bool]$filter) {
    $sb = New-Object System.Text.StringBuilder
    [void]$sb.Append('<?xml version="1.0" encoding="UTF-8" standalone="yes"?>' + "`n")
    [void]$sb.Append("<worksheet xmlns=`"$ns`"><sheetViews><sheetView workbookViewId=`"0`"><pane ySplit=`"1`" topLeftCell=`"A2`" activePane=`"bottomLeft`" state=`"frozen`"/></sheetView></sheetViews><sheetFormatPr defaultRowHeight=`"15`"/>")
    if ($widths) { [void]$sb.Append('<cols>'); for ($i = 0; $i -lt $widths.Count; $i++) { [void]$sb.Append("<col min=`"$($i+1)`" max=`"$($i+1)`" width=`"$($widths[$i])`" customWidth=`"1`"/>") }; [void]$sb.Append('</cols>') }
    [void]$sb.Append('<sheetData>')
    $rn = 0
    foreach ($row in $rows) {
        $rn++; [void]$sb.Append("<row r=`"$rn`">")
        for ($ci2 = 0; $ci2 -lt $row.Count; $ci2++) {
            $ref = (Col-Letter ($ci2 + 1)) + $rn; $v = $row[$ci2]; $sty = if ($rn -eq 1) { ' s="1"' } else { '' }
            if ($v -is [int] -or $v -is [long]) { [void]$sb.Append("<c r=`"$ref`"$sty><v>$v</v></c>") }
            else { $e = [System.Security.SecurityElement]::Escape((Clean-Str ([string]$v))); [void]$sb.Append("<c r=`"$ref`"$sty t=`"inlineStr`"><is><t xml:space=`"preserve`">$e</t></is></c>") }
        }
        [void]$sb.Append('</row>')
    }
    [void]$sb.Append('</sheetData>')
    if ($filter -and $rn -gt 1) { $last = (Col-Letter $rows[0].Count) + $rn; [void]$sb.Append("<autoFilter ref=`"A1:$last`"/>") }
    [void]$sb.Append('</worksheet>')
    return $sb.ToString()
}

$changedCount = @($Log | Where-Object { $_.severity -eq 'CHANGED' }).Count
$reviewCount  = @($Log | Where-Object { $_.severity -eq 'REVIEW' }).Count
$infoCount    = @($Log | Where-Object { $_.severity -eq 'INFO' }).Count

$logRows = New-Object System.Collections.Generic.List[object]
$logRows.Add(@('change_id', 'cleaned_at', 'sheet', 'row', 'case_id', 'column', 'severity', 'action', 'confidence', 'original_value', 'cleaned_value', 'rule', 'explanation'))
foreach ($e in $Log) { $logRows.Add(@($e.change_id, $e.cleaned_at, $e.sheet, [int]$e.row, $e.case_id, $e.column, $e.severity, $e.action, $e.confidence, $e.original_value, $e.cleaned_value, $e.rule, $e.explanation)) }

$info = New-Object System.Collections.Generic.List[object]
$info.Add(@('item', 'value'))
$info.Add(@('Cleaning performed at (local, ISO 8601)', $cleanedAtIso))
$info.Add(@('Cleaning performed at (UTC)', $cleanedAtUtc))
$info.Add(@('Time zone', $tzName))
$info.Add(@('Tool', "$SkillName v$SkillVersion"))
$info.Add(@('Input file (never modified)', [System.IO.Path]::GetFileName($InputPath)))
$info.Add(@('Input SHA-256', $inHashBefore))
$info.Add(@('Valid date window', "$(Fd $winStart) .. $(Fd $winEnd) (onset/exposure dates accept $OnsetLeadDays days earlier)"))
$info.Add(@('Extract date', (Fd $extract)))
$info.Add(@('Mode', $modeText))
$info.Add(@('Order of numeric dates', "$($script:NumOrder) ($orderNote)"))
$info.Add(@('Cells changed (CHANGED)', [int]$changedCount))
$info.Add(@('Review flags (REVIEW)', [int]$reviewCount))
$info.Add(@('Informational flags (INFO)', [int]$infoCount))
$info.Add(@('Colour: yellow', 'value changed by a cleaning rule (see Date_Cleaning_Log; original value is recorded there)'))
$info.Add(@('Colour: orange', 'value unchanged but flagged for review'))
$info.Add(@('Colour: red', 'invalid value blanked (original recorded in Date_Cleaning_Log)'))
$info.Add(@('Full explanation', "date_cleaning_report_$stamp.md and date_changes_$stamp.csv in the same folder"))

Write-Text $zip 'xl/worksheets/sheet9.xml'  (New-SheetXml $logRows @(10, 26, 11, 7, 11, 24, 10, 20, 11, 22, 14, 28, 110) $true)
Write-Text $zip 'xl/worksheets/sheet10.xml' (New-SheetXml $info @(42, 110) $false)

$t = Read-Text $zip 'xl/workbook.xml'
$t = $t.Replace('</sheets>', '<sheet name="Date_Cleaning_Log" sheetId="9" r:id="rId101"/><sheet name="Cleaning_Info" sheetId="10" r:id="rId102"/></sheets>')
Write-Text $zip 'xl/workbook.xml' $t
$t = Read-Text $zip 'xl/_rels/workbook.xml.rels'
$t = $t.Replace('</Relationships>', '<Relationship Id="rId101" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/worksheet" Target="worksheets/sheet9.xml"/><Relationship Id="rId102" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/worksheet" Target="worksheets/sheet10.xml"/></Relationships>')
Write-Text $zip 'xl/_rels/workbook.xml.rels' $t
$t = Read-Text $zip '[Content_Types].xml'
$t = $t.Replace('</Types>', '<Override PartName="/xl/worksheets/sheet9.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.worksheet+xml"/><Override PartName="/xl/worksheets/sheet10.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.worksheet+xml"/></Types>')
Write-Text $zip '[Content_Types].xml' $t
if ($zip.GetEntry('docProps/app.xml')) {
    $t = Read-Text $zip 'docProps/app.xml'
    $t = $t.Replace('<vt:i4>8</vt:i4>', '<vt:i4>10</vt:i4>').Replace('<vt:vector size="8" baseType="lpstr">', '<vt:vector size="10" baseType="lpstr">').Replace('</vt:vector></TitlesOfParts>', '<vt:lpstr>Date_Cleaning_Log</vt:lpstr><vt:lpstr>Cleaning_Info</vt:lpstr></vt:vector></TitlesOfParts>')
    Write-Text $zip 'docProps/app.xml' $t
}
if ($zip.GetEntry('docProps/core.xml')) {
    $t = Read-Text $zip 'docProps/core.xml'
    $t = [regex]::Replace($t, '(<dcterms:modified[^>]*>)[^<]*(</dcterms:modified>)', "`${1}$cleanedAtUtc`${2}")
    $t = $t.Replace('<cp:lastModifiedBy></cp:lastModifiedBy>', "<cp:lastModifiedBy>$SkillName</cp:lastModifiedBy>")
    Write-Text $zip 'docProps/core.xml' $t
}
$zip.Dispose(); $script:workbookSaved = $true

# ================================================================= outputs: CSV + verification
$Log | Export-Csv -Path $CsvPath -NoTypeInformation -Encoding UTF8

$outHash  = (Get-FileHash -Path $OutputPath -Algorithm SHA256).Hash
$inHashAfter = (Get-FileHash -Path $InputPath -Algorithm SHA256).Hash

$zr = Open-ReadZip $OutputPath; $zi = Open-ReadZip $InputPath
$pOut = Get-SheetPaths $zr
$mOut = Load-Model $zr $pOut['Linelist']
$rowsAfter = Build-Rows $mOut $dateCols @('Case ID')
$textAfter = 0; foreach ($R in $rowsAfter) { foreach ($c in $dateCols) { if ($R.Type[$c] -eq 'inlineStr' -and $R.Raw[$c] -ne '') { $textAfter++ } } }
$metricsAfter = Get-Metrics $rowsAfter $true
function Fingerprint($model, $exclude) {
    $sb = New-Object System.Text.StringBuilder
    for ($i = 1; $i -lt $model.rows.Count; $i++) {
        foreach ($c in $model.rows[$i].ChildNodes) {
            $col = ($c.GetAttribute('r') -replace '\d+', ''); $name = $model.rev[$col]
            if ($null -eq $name -or ($exclude -contains $name)) { continue }
            [void]$sb.Append($c.GetAttribute('r') + '=' + $c.InnerText + '|')
        }
    }
    $sha = [System.Security.Cryptography.SHA256]::Create()
    return [BitConverter]::ToString($sha.ComputeHash($utf8.GetBytes($sb.ToString())))
}
$mIn = Load-Model $zi $paths['Linelist']
$llExclude = @($dateCols) + @('date_cleaning_notes')
$nonDateSame = ((Fingerprint $mIn $llExclude) -eq (Fingerprint $mOut $llExclude))
$otherSame = $true; $otherChecked = 0
foreach ($n in $paths.Keys) {
    if ($n -eq 'Linelist' -or $n -eq 'Contacts') { continue }
    $otherChecked++; if ((Entry-Hash $zi $paths[$n]) -ne (Entry-Hash $zr $pOut[$n])) { $otherSame = $false }
}
$mInC = Load-Model $zi $paths['Contacts']; $mOutC = Load-Model $zr $pOut['Contacts']
$ctExclude = @($ctDateCols) + @('date_cleaning_notes')
$contactsNonDateSame = ((Fingerprint $mInC $ctExclude) -eq (Fingerprint $mOutC $ctExclude))
$rowsCountSame = ($mIn.rows.Count -eq $mOut.rows.Count) -and ($mInC.rows.Count -eq $mOutC.rows.Count)
$zr.Dispose(); $zi.Dispose()

# ================================================================= Markdown report
$md = New-Object System.Text.StringBuilder
function L($s) { [void]$md.AppendLine($s) }
L '# Outbreak date cleaning - change report'
L ''
L "> **Cleaning performed at: ``$cleanedAtIso``** (UTC ``$cleanedAtUtc``, $tzName)"
L ''
L "| | |"
L "|---|---|"
L "| Tool | ``$SkillName`` v$SkillVersion |"
L "| Mode | $modeText |"
L "| Raw input (not modified) | ``$InputPath`` |"
L "| Raw input SHA-256 | ``$inHashBefore`` (unchanged after run: **$($inHashBefore -eq $inHashAfter)**) |"
L "| Cleaned workbook | ``$OutputPath`` |"
L "| Cleaned workbook SHA-256 | ``$outHash`` |"
L "| Change file (CSV) | ``$CsvPath`` |"
L "| Extract date | $(Fd $extract) (last valid day $(Fd $winEnd)) |"
L "| Valid date window | $(Fd $winStart) .. $(Fd $winEnd); onset/exposure dates accept $OnsetLeadDays days earlier |"
L ''
L '## 1. What changed'
L ''
L "| Severity | Meaning | Rows in change file |"
L "|---|---|---:|"
L "| CHANGED | a cell value was altered or blanked | $changedCount |"
L "| REVIEW | value left as is, needs a person to check | $reviewCount |"
L "| INFO | missing value / context only | $infoCount |"
if ($IncludeFormatChanges) { L "| FORMAT | text date converted to a real date (same day) | $(@($Log | Where-Object { $_.severity -eq 'FORMAT' }).Count) |" }
L ''
L "| Rule | Cells changed | Notes |"
L "|---|---:|---|"
L "| R1 format -> Excel date (yyyy-mm-dd) | $textCellsBefore text cells | calendar day unchanged; $mixedRowsBefore rows mixed several formats |"
L "| R2 year typo ($verbPast) | $cntYear | $cntYearHigh HIGH, $cntYearMed MEDIUM confidence; same day/month, adjacent year |"
L "| R2 invalid date blanked ($verbPast) | $cntBlank | no safe correction; original is in the change file |"
L "| R3 onset_date / Date notified swapped ($verbPast) | $(($cntSwapHigh + $cntSwapMed) * 2) cells ($($cntSwapHigh + $cntSwapMed) rows) | $cntSwapHigh HIGH confidence, $cntSwapMed MEDIUM |"
L ''
L '### Every cell whose value was changed'
L ''
L '| id | sheet | row | case_id | column | action | confidence | original | cleaned | why |'
L '|---|---|---:|---|---|---|---|---|---|---|'
foreach ($e in $Log) { if ($e.severity -eq 'CHANGED') { L "| $($e.change_id) | $($e.sheet) | $($e.row) | $($e.case_id) | $($e.column) | $($e.action) | $($e.confidence) | $($e.original_value) | $($e.cleaned_value) | $($e.explanation -replace '\|','/') |" } }
L ''
L '### Source formats found (Linelist text dates)'
L ''
$allFmts = @(); foreach ($c in $dateCols) { foreach ($k in $fmtTally[$c].Keys) { if ($allFmts -notcontains $k) { $allFmts += $k } } }
L ('| column | ' + (($allFmts | Sort-Object) -join ' | ') + ' |')
L ('|---|' + ((($allFmts | ForEach-Object { '---:' })) -join '|') + '|')
foreach ($c in $dateCols) { $cells = foreach ($f in ($allFmts | Sort-Object)) { if ($fmtTally[$c].ContainsKey($f)) { $fmtTally[$c][$f] } else { 0 } }; L ("| $c | " + ($cells -join ' | ') + ' |') }
L ''
L '## 2. Evidence behind the rules'
L ''
L "- **Order of numeric dates: $($script:NumOrder)** ($orderNote). Dates proven day-first (day > 12): $(($dayFirst.Values | Measure-Object -Sum).Sum); proven month-first: $(($monthFirst.Values | Measure-Object -Sum).Sum). Unparseable date cells: $unparseCells of $nonEmptyCells ($('{0:N2}' -f $unparsePct)%, limit $MaxUnparseablePct%)."
L "- **Normal delays (rows already in order, n = $lagN).** Date notified to test: median $lagMed day(s), 95th percentile $lagMax day(s). A swap is rated HIGH only when the test then falls 0-$lagMax day(s) after notification."
L ("- **Spike dates in Date notified:** " + $(if ($spikeDates.Count -eq 0) { 'none' } else { (($spikeDates.Keys | Sort-Object | ForEach-Object { "$_ ($($spikeDates[$_].n) notifications vs ~$($spikeDates[$_].med)/day nearby)" }) -join '; ') }))
L ''
L '## 3. Flagged for review (not changed)'
L ''
L '| sheet | code | severity | rows |'
L '|---|---|---|---:|'
foreach ($g in ($Log | Where-Object { $_.action -eq 'FLAG' } | Group-Object sheet, rule, severity | Sort-Object Name)) { $p = $g.Name -split ', '; L "| $($p[0]) | $($p[1]) | $($p[2]) | $($g.Count) |" }
L ''
L "Contacts traced before their case was notified: $($ctCount.traced_before_case_notified) of $($ctCount.traced_total_linked) linked traced contacts, of which $($ctCount.of_which_spike_case) belong to cases whose Date notified is a spike date."
L ''
L '### Seen but deliberately not flagged per row'
L ''
L "- outcome_date earlier than Date notified: $aggOutcomeBeforeNotified rows; earlier than date_test: $aggOutcomeBeforeTest rows. Too common to be isolated typos (looks like a reporting-process feature); left alone."
L "- last_contact after onset_date: $aggLastAfterOnset rows (contact with the source can continue after onset)."
L ''
L '## 4. Other sheets (checked, not changed)'
L ''
if ($alertsInfo) { L "- **Alerts:** $($alertsInfo.rows) rows, $(Fd $alertsInfo.min) .. $(Fd $alertsInfo.max); missing days $($alertsInfo.missing_days); duplicate date/sub-county rows $($alertsInfo.duplicates); dates after window $($alertsInfo.after_window)." }
if ($seroInfo) { L "- **Serosurvey:** $($seroInfo.rows) rows; $($seroInfo.matched) matched to a contact; sampled outside 2-4 weeks after last contact: $($seroInfo.outside_2_4_weeks); outside window: $($seroInfo.outside_window)." }
L ''
L '## 5. Verification (re-read from the saved cleaned workbook)'
L ''
L '| Check | Before | After |'
L '|---|---:|---:|'
L "| Linelist date cells stored as text | $textCellsBefore | $textAfter |"
L "| Dates outside the valid window | $($metricsBefore.outside_window) | $($metricsAfter.outside_window) |"
L "| onset_date later than Date notified | $($metricsBefore.onset_after_notified) | $($metricsAfter.onset_after_notified) |"
L "| date_test before onset_date | $($metricsBefore.test_before_onset) | $($metricsAfter.test_before_onset) |"
L "| admission_date before onset_date | $($metricsBefore.admission_before_onset) | $($metricsAfter.admission_before_onset) |"
L "| outcome_date before onset_date | $($metricsBefore.outcome_before_onset) | $($metricsAfter.outcome_before_onset) |"
L "| date_test before Date notified | $($metricsBefore.test_before_notified) | $($metricsAfter.test_before_notified) |"
L ''
L "- Raw workbook unchanged: **$($inHashBefore -eq $inHashAfter)**"
L "- Row counts unchanged (Linelist, Contacts): **$rowsCountSame**"
L "- All non-date Linelist cells identical to raw: **$nonDateSame**; all non-date Contacts cells identical: **$contactsNonDateSame**"
L "- $otherChecked other sheets byte-identical to raw: **$otherSame**"
L ''
L '## 6. How to review or undo'
L ''
L '1. Open the cleaned workbook: yellow = changed, orange = review, red = blanked; the `date_cleaning_notes` column explains each row; sheet `Date_Cleaning_Log` holds the same rows as the CSV.'
L '2. Filter `severity = CHANGED` in the CSV. `original_value` is the exact raw text, so any change can be reversed by hand.'
L '3. MEDIUM-confidence swaps and every REVIEW flag should be confirmed against source records before the data are used for delay or severity estimates.'
[System.IO.File]::WriteAllText($ReportPath, $md.ToString(), (New-Object System.Text.UTF8Encoding($true)))

# ================================================================= console summary
Write-Output "CLEANED AT : $cleanedAtIso (UTC $cleanedAtUtc)   MODE: $modeText   ORDER: $($script:NumOrder) ($orderNote)"
Write-Output "Run folder : $runDir"
Write-Output "Workbook   : $outName"
Write-Output "Change CSV : $(Split-Path $CsvPath -Leaf)  ($($Log.Count) rows: CHANGED=$changedCount REVIEW=$reviewCount INFO=$infoCount)"
Write-Output "Report     : $(Split-Path $ReportPath -Leaf)"
Write-Output "Year fixes=$cntYear  blanked=$cntBlank  swaps(HIGH/MEDIUM)=$cntSwapHigh/$cntSwapMed  text->date cells=$textCellsBefore"
Write-Output "Verify: text dates after=$textAfter outside-window after=$($metricsAfter.outside_window) onset>notified after=$($metricsAfter.onset_after_notified) rawUnchanged=$($inHashBefore -eq $inHashAfter) nonDateSame=$nonDateSame contactsNonDateSame=$contactsNonDateSame otherSheetsSame=$otherSame"
