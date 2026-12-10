<#
.SYNOPSIS
    Audits, validates, and cleans geolocation fields in an outbreak Excel workbook
    against a GeoJSON boundary file, and writes a cleaned copy plus timestamped
    audit log and Markdown change-explanation report for archiving.

.DESCRIPTION
    - Leaves raw input files untouched.
    - Validates GeoJSON polygons (ring closure, bounds, MultiPolygon parts,
      approximate area vs area_km2, and population vs Population sheet).
    - Audits point coordinates (Hospitals sheet by default) for text storage,
      valid WGS84 bounds, point-in-polygon membership, and swap/sign-flip clues.
    - Casts text-stored numeric coordinates to native Excel numeric cells.
    - Appends a 'geocode_cleaning_notes' column, exports a timestamped CSV log,
      and writes a timestamped Markdown change summary with SHA-256 hashes.
#>

param(
    [string]$InputPath   = "data-scenario-A\raw\outbreak_data_2027-01-09.xlsx",
    [string]$GeoJsonPath = "data-scenario-A\raw\areas.geojson",
    [string]$SheetName   = "Hospitals",
    [string]$OutputPath  = "data-scenario-A\cleaned\outbreak_data_2027-01-09_cleaned_geocodes.xlsx",
    [string]$LogPath     = "",
    [string]$SummaryPath = ""
)

Set-StrictMode -Version Latest
$ErrorActionPreference = "Stop"

Add-Type -AssemblyName System.IO.Compression
Add-Type -AssemblyName System.IO.Compression.FileSystem

$runStarted = Get-Date
$runIso     = $runStarted.ToString("yyyy-MM-ddTHH:mm:ssK")
$runStamp   = $runStarted.ToString("yyyyMMdd_HHmmss")
$outDir     = Split-Path -Parent $OutputPath
if (-not $outDir) { $outDir = "." }
if (-not $LogPath)     { $LogPath     = Join-Path $outDir "geocode_cleaning_log_$runStamp.csv" }
if (-not $SummaryPath) { $SummaryPath = Join-Path $outDir "geocode_cleaning_summary_$runStamp.md" }

foreach ($d in @($outDir, (Split-Path -Parent $LogPath), (Split-Path -Parent $SummaryPath))) {
    if ($d -and -not (Test-Path $d)) { New-Item -ItemType Directory -Path $d -Force | Out-Null }
}

$inputHash   = (Get-FileHash -Path $InputPath   -Algorithm SHA256).Hash
$geojsonHash = (Get-FileHash -Path $GeoJsonPath -Algorithm SHA256).Hash

Copy-Item -Path $InputPath -Destination $OutputPath -Force

$nsMain = "http://schemas.openxmlformats.org/spreadsheetml/2006/main"
$logEntries = New-Object System.Collections.Generic.List[psobject]
function Add-Log($sheet, $row, $id, $col, $action, $oldVal, $newVal, $reason) {
    $logEntries.Add([pscustomobject]@{
        Sheet    = $sheet
        Row      = $row
        RecordID = $id
        Column   = $col
        Action   = $action
        OldValue = $oldVal
        NewValue = $newVal
        Reason   = $reason
    })
}

# --- Geometry helpers ---
function Point-In-Ring([double]$px, [double]$py, $ring) {
    $inside = $false
    $n = $ring.Count
    $j = $n - 1
    for ($i = 0; $i -lt $n; $i++) {
        $xi = [double]$ring[$i][0]; $yi = [double]$ring[$i][1]
        $xj = [double]$ring[$j][0]; $yj = [double]$ring[$j][1]
        if ((($yi -gt $py) -ne ($yj -gt $py)) -and ($px -lt ($xj - $xi) * ($py - $yi) / ($yj - $yi) + $xi)) {
            $inside = -not $inside
        }
        $j = $i
    }
    return $inside
}

function Point-In-Geometry([double]$lon, [double]$lat, $geom) {
    if ($geom.type -eq "Polygon") {
        if (-not (Point-In-Ring $lon $lat $geom.coordinates[0])) { return $false }
        for ($h = 1; $h -lt $geom.coordinates.Count; $h++) {
            if (Point-In-Ring $lon $lat $geom.coordinates[$h]) { return $false }
        }
        return $true
    } elseif ($geom.type -eq "MultiPolygon") {
        foreach ($poly in $geom.coordinates) {
            if (Point-In-Ring $lon $lat $poly[0]) {
                $inHole = $false
                for ($h = 1; $h -lt $poly.Count; $h++) {
                    if (Point-In-Ring $lon $lat $poly[$h]) { $inHole = $true; break }
                }
                if (-not $inHole) { return $true }
            }
        }
        return $false
    }
    return $false
}

function Ring-AreaKm2($ring) {
    $areaDeg2 = 0.0
    $n = $ring.Count
    $latSum = 0.0
    for ($i = 0; $i -lt $n - 1; $i++) {
        $x1 = [double]$ring[$i][0];   $y1 = [double]$ring[$i][1]
        $x2 = [double]$ring[$i+1][0]; $y2 = [double]$ring[$i+1][1]
        $areaDeg2 += ($x1 * $y2 - $x2 * $y1)
        $latSum += $y1
    }
    $meanLatRad  = ($latSum / [Math]::Max(1, $n - 1)) * [Math]::PI / 180.0
    $kmPerDegLat = 110.574
    $kmPerDegLon = 111.320 * [Math]::Cos($meanLatRad)
    return [Math]::Abs($areaDeg2) * 0.5 * $kmPerDegLat * $kmPerDegLon
}

function Geometry-AreaKm2($geom) {
    $total = 0.0
    if ($geom.type -eq "Polygon") {
        $total += Ring-AreaKm2 $geom.coordinates[0]
        for ($h = 1; $h -lt $geom.coordinates.Count; $h++) { $total -= Ring-AreaKm2 $geom.coordinates[$h] }
    } elseif ($geom.type -eq "MultiPolygon") {
        foreach ($poly in $geom.coordinates) {
            $total += Ring-AreaKm2 $poly[0]
            for ($h = 1; $h -lt $poly.Count; $h++) { $total -= Ring-AreaKm2 $poly[$h] }
        }
    }
    return $total
}

# --- XML helpers ---
function Load-XmlFromZip($zip, $entryPath) {
    $entry = $zip.GetEntry($entryPath)
    $sr = New-Object System.IO.StreamReader($entry.Open(), [System.Text.Encoding]::UTF8)
    $content = $sr.ReadToEnd()
    $sr.Close()
    $doc = New-Object System.Xml.XmlDocument
    $doc.PreserveWhitespace = $false
    $doc.LoadXml($content)
    return $doc
}

function Save-XmlToZip($zip, $entryPath, [xml]$doc) {
    $oldEntry = $zip.GetEntry($entryPath)
    if ($oldEntry) { $oldEntry.Delete() }
    $newEntry = $zip.CreateEntry($entryPath, [System.IO.Compression.CompressionLevel]::Optimal)
    $utf8NoBom = New-Object System.Text.UTF8Encoding($false)
    $sw = New-Object System.IO.StreamWriter($newEntry.Open(), $utf8NoBom)
    $doc.Save($sw)
    $sw.Close()
}

function Get-CellText($c, $nsMgr) {
    if ($null -eq $c) { return $null }
    if ($c.GetAttribute("t") -eq "inlineStr") {
        $isNode = $c.SelectSingleNode("ns:is", $nsMgr)
        if ($null -ne $isNode) { return $isNode.InnerText }
        return ""
    }
    $vNode = $c.SelectSingleNode("ns:v", $nsMgr)
    if ($null -ne $vNode) { return $vNode.InnerText }
    return $null
}

function Set-NumericCell($xmlDoc, $rowNode, $nsMgr, $colLetter, $rowNum, [double]$val) {
    $cellRef = "$colLetter$rowNum"
    $c = $rowNode.SelectSingleNode("ns:c[@r='$cellRef']", $nsMgr)
    if ($null -eq $c) {
        $c = $xmlDoc.CreateElement("c", $nsMain)
        [void]$rowNode.AppendChild($c)
    }
    $c.RemoveAll()
    $c.SetAttribute("r", $cellRef)
    $v = $xmlDoc.CreateElement("v", $nsMain)
    $v.InnerText = $val.ToString("G17", [Globalization.CultureInfo]::InvariantCulture)
    [void]$c.AppendChild($v)
}

function Set-InlineStringCell($xmlDoc, $rowNode, $nsMgr, $colLetter, $rowNum, [string]$text, [string]$styleIdx = "0") {
    $cellRef = "$colLetter$rowNum"
    $c = $rowNode.SelectSingleNode("ns:c[@r='$cellRef']", $nsMgr)
    if ($null -eq $c) {
        $c = $xmlDoc.CreateElement("c", $nsMain)
        [void]$rowNode.AppendChild($c)
    }
    $c.RemoveAll()
    $c.SetAttribute("r", $cellRef)
    $c.SetAttribute("t", "inlineStr")
    if ($styleIdx -ne "0") { $c.SetAttribute("s", $styleIdx) }
    $isEl = $xmlDoc.CreateElement("is", $nsMain)
    $tEl  = $xmlDoc.CreateElement("t", $nsMain)
    $tEl.InnerText = $text
    [void]$isEl.AppendChild($tEl)
    [void]$c.AppendChild($isEl)
}

# --- 1. Load GeoJSON ---
$gj = Get-Content $GeoJsonPath -Raw | ConvertFrom-Json
$hasLegacyCrs = ($null -ne $gj.PSObject.Properties["crs"])
if ($hasLegacyCrs) {
    Add-Log "GeoJSON" 0 "areas.geojson" "crs" "INFO" "present" "" "Top-level legacy 'crs' key present (deprecated in RFC 7946)"
}

# --- 2. Open workbook and resolve sheet paths ---
$zip = [System.IO.Compression.ZipFile]::Open($OutputPath, [System.IO.Compression.ZipArchiveMode]::Update)

$wbDoc = Load-XmlFromZip $zip "xl/workbook.xml"
$wbNs  = New-Object System.Xml.XmlNamespaceManager($wbDoc.NameTable)
$wbNs.AddNamespace("ns", $nsMain)
$wbNs.AddNamespace("r", "http://schemas.openxmlformats.org/officeDocument/2006/relationships")

$relsDoc = Load-XmlFromZip $zip "xl/_rels/workbook.xml.rels"
$relMap  = @{}
foreach ($rel in $relsDoc.Relationships.Relationship) { $relMap[$rel.Id] = $rel.Target }

$targetSheetPath = $null
$popSheetPath    = $null
foreach ($sh in $wbDoc.SelectNodes("//ns:sheets/ns:sheet", $wbNs)) {
    $nm  = $sh.GetAttribute("name")
    $rid = $sh.GetAttribute("id", "http://schemas.openxmlformats.org/officeDocument/2006/relationships")
    $tgt = $relMap[$rid]
    if (-not $tgt.StartsWith("xl/")) { $tgt = "xl/" + $tgt.TrimStart("/") }
    if ($nm -eq $SheetName)   { $targetSheetPath = $tgt }
    if ($nm -eq "Population") { $popSheetPath    = $tgt }
}
if (-not $targetSheetPath) { throw "Sheet '$SheetName' not found in $InputPath" }

# Read Population sheet sums if available
$popByArea = @{}
if ($popSheetPath) {
    $pDoc = Load-XmlFromZip $zip $popSheetPath
    $pNs  = New-Object System.Xml.XmlNamespaceManager($pDoc.NameTable)
    $pNs.AddNamespace("ns", $nsMain)
    $pRows = $pDoc.SelectNodes("//ns:sheetData/ns:row", $pNs)
    for ($i = 1; $i -lt $pRows.Count; $i++) {
        $cells = @{}
        foreach ($c in $pRows[$i].SelectNodes("ns:c", $pNs)) {
            $cells[($c.GetAttribute("r") -replace '\d+', '')] = Get-CellText $c $pNs
        }
        $sc = $cells['A']
        if ($sc) {
            if (-not $popByArea.ContainsKey($sc)) { $popByArea[$sc] = 0 }
            $popByArea[$sc] += [int]$cells['C']
        }
    }
}

# Validate GeoJSON features
$geoSummary = @()
foreach ($f in $gj.features) {
    $sc    = $f.properties.sub_county
    $geom  = $f.geometry
    $parts = if ($geom.type -eq "MultiPolygon") { $geom.coordinates.Count } else { 1 }
    $allClosed = $true
    if ($geom.type -eq "MultiPolygon") {
        for ($p = 0; $p -lt $geom.coordinates.Count; $p++) {
            $ring = $geom.coordinates[$p][0]
            if ($ring[0][0] -ne $ring[-1][0] -or $ring[0][1] -ne $ring[-1][1]) { $allClosed = $false }
        }
    } else {
        $ring = $geom.coordinates[0]
        if ($ring[0][0] -ne $ring[-1][0] -or $ring[0][1] -ne $ring[-1][1]) { $allClosed = $false }
    }
    $calcArea = [Math]::Round((Geometry-AreaKm2 $geom), 2)
    $repArea  = if ($null -ne $f.properties.area_km2) { [double]$f.properties.area_km2 } else { $null }
    $areaDiff = if ($null -ne $repArea) { [Math]::Round($calcArea - $repArea, 2) } else { 0 }
    $popGj    = if ($null -ne $f.properties.population) { [int]$f.properties.population } else { $null }
    $popSh    = if ($popByArea.ContainsKey($sc)) { $popByArea[$sc] } else { $null }
    $popMatch = ($null -eq $popGj -or $null -eq $popSh -or $popGj -eq $popSh)

    if (-not $allClosed) { Add-Log "GeoJSON" 0 $sc "geometry" "FLAG" "open_ring" "" "Polygon ring is not closed" }
    if ($null -ne $repArea -and [Math]::Abs($areaDiff) -gt 5.0) {
        Add-Log "GeoJSON" 0 $sc "area_km2" "FLAG" "$repArea" "$calcArea" "Reported area differs from calculated area by $areaDiff km2"
    }
    if (-not $popMatch) {
        Add-Log "GeoJSON" 0 $sc "population" "FLAG" "$popGj" "$popSh" "GeoJSON population does not match Population sheet"
    }
    $geoSummary += [pscustomobject]@{
        SubCounty = $sc; Type = $geom.type; Parts = $parts; Closed = $allClosed;
        ReportedArea = $repArea; CalcArea = $calcArea; PopGeoJSON = $popGj; PopSheet = $popSh; PopMatch = $popMatch
    }
}

# --- 3. Audit & clean coordinate sheet ---
$hDoc = Load-XmlFromZip $zip $targetSheetPath
$hNs  = New-Object System.Xml.XmlNamespaceManager($hDoc.NameTable)
$hNs.AddNamespace("ns", $nsMain)
$hRows = $hDoc.SelectNodes("//ns:sheetData/ns:row", $hNs)
$hHeaderRow = $hRows[0]

$hColMap = @{}
$maxColIdx = 0
foreach ($c in $hHeaderRow.SelectNodes("ns:c", $hNs)) {
    $col = $c.GetAttribute("r") -replace '\d+', ''
    $hdr = (Get-CellText $c $hNs).Trim()
    $hColMap[$hdr] = $col
    $maxColIdx++
}

# Add geocode_cleaning_notes column after last header (G for 6-col Hospitals)
$notesCol = [char]([int][char]'A' + $maxColIdx)
Set-InlineStringCell $hDoc $hHeaderRow $hNs $notesCol 1 "geocode_cleaning_notes" "1"

$dimNode = $hDoc.SelectSingleNode("//ns:dimension", $hNs)
if ($null -ne $dimNode) {
    $ref = $dimNode.GetAttribute("ref")
    $dimNode.SetAttribute("ref", ($ref -replace ':[A-Z]+(\d+)$', ":$notesCol`$1"))
}

$lonCol  = $hColMap["longitude"]
$latCol  = $hColMap["latitude"]
$areaCol = if ($hColMap.ContainsKey("Sub-county")) { $hColMap["Sub-county"] } else { $hColMap["sub_county"] }
$idCol   = if ($hColMap.ContainsKey("Hospital"))   { $hColMap["Hospital"] }   else { "A" }

$stats = @{
    rows_checked = 0
    cast_to_num  = 0
    swaps_fixed  = 0
    pip_matched  = 0
    pip_mismatch = 0
    unparsable   = 0
}

for ($i = 1; $i -lt $hRows.Count; $i++) {
    $rowNode = $hRows[$i]
    $rowNum  = [int]$rowNode.GetAttribute("r")
    $stats.rows_checked++
    $notes = New-Object System.Collections.Generic.List[string]

    $cells = @{}; $types = @{}
    foreach ($c in $rowNode.SelectNodes("ns:c", $hNs)) {
        $col = $c.GetAttribute("r") -replace '\d+', ''
        $cells[$col] = Get-CellText $c $hNs
        $types[$col] = $c.GetAttribute("t")
    }

    $recId   = if ($cells.ContainsKey($idCol))   { $cells[$idCol] }   else { "Row$rowNum" }
    $claimed = if ($cells.ContainsKey($areaCol)) { $cells[$areaCol] } else { "" }
    $lonRaw  = if ($cells.ContainsKey($lonCol))  { $cells[$lonCol] }  else { $null }
    $latRaw  = if ($cells.ContainsKey($latCol))  { $cells[$latCol] }  else { $null }

    $lon = 0.0; $lat = 0.0
    $lonOk = ($null -ne $lonRaw) -and [double]::TryParse("$lonRaw".Trim(), [Globalization.NumberStyles]::Float, [Globalization.CultureInfo]::InvariantCulture, [ref]$lon)
    $latOk = ($null -ne $latRaw) -and [double]::TryParse("$latRaw".Trim(), [Globalization.NumberStyles]::Float, [Globalization.CultureInfo]::InvariantCulture, [ref]$lat)

    if (-not $lonOk -or -not $latOk) {
        $stats.unparsable++
        $notes.Add("MISSING_OR_UNPARSABLE_COORDS")
        Add-Log $SheetName $rowNum $recId "longitude / latitude" "FLAG" "lon='$lonRaw', lat='$latRaw'" "" "Missing or unparsable coordinate value"
        Set-InlineStringCell $hDoc $rowNode $hNs $notesCol $rowNum ($notes -join "; ")
        continue
    }

    # Auto-fix 1: Unambiguous out-of-range lat/lon swap (|lat| > 90 and |lon| <= 90)
    if ([Math]::Abs($lat) -gt 90 -and [Math]::Abs($lon) -le 90 -and [Math]::Abs($lat) -le 180) {
        $tmp = $lon; $lon = $lat; $lat = $tmp
        $stats.swaps_fixed++
        $notes.Add("FIXED_SWAPPED_LAT_LON")
        Add-Log $SheetName $rowNum $recId "longitude / latitude" "FIX_SWAP" "lon=$lonRaw, lat=$latRaw" "lon=$lon, lat=$lat" "Latitude exceeded +/-90 while longitude was within +/-90; swapped"
    }

    # Auto-fix 2: Cast text-stored coordinates to native numeric Excel cells
    if ($types[$lonCol] -eq "inlineStr" -or $types[$lonCol] -eq "s" -or $types[$lonCol] -eq "str") {
        Set-NumericCell $hDoc $rowNode $hNs $lonCol $rowNum $lon
        $stats.cast_to_num++
        $notes.Add("CAST_LON_TO_NUMERIC")
        Add-Log $SheetName $rowNum $recId "longitude" "FIX_TYPE_CAST" "'$lonRaw' ($($types[$lonCol]))" "$lon (numeric)" "Converted text-stored longitude to native numeric cell"
    }
    if ($types[$latCol] -eq "inlineStr" -or $types[$latCol] -eq "s" -or $types[$latCol] -eq "str") {
        Set-NumericCell $hDoc $rowNode $hNs $latCol $rowNum $lat
        $stats.cast_to_num++
        $notes.Add("CAST_LAT_TO_NUMERIC")
        Add-Log $SheetName $rowNum $recId "latitude" "FIX_TYPE_CAST" "'$latRaw' ($($types[$latCol]))" "$lat (numeric)" "Converted text-stored latitude to native numeric cell"
    }

    # Bounds check
    if ([Math]::Abs($lon) -gt 180 -or [Math]::Abs($lat) -gt 90) {
        $notes.Add("OUT_OF_WGS84_BOUNDS")
        Add-Log $SheetName $rowNum $recId "longitude / latitude" "FLAG" "lon=$lon, lat=$lat" "" "Coordinates exceed valid WGS84 bounds"
    }

    # Point-in-polygon check
    $inAreas = @()
    foreach ($f in $gj.features) {
        if (Point-In-Geometry $lon $lat $f.geometry) { $inAreas += $f.properties.sub_county }
    }
    if ($inAreas -contains $claimed) {
        $stats.pip_matched++
    } else {
        $stats.pip_mismatch++
        $actualStr = if ($inAreas.Count -gt 0) { $inAreas -join "," } else { "OUTSIDE_ALL" }
        $notes.Add("POINT_OUTSIDE_CLAIMED_AREA(actual=$actualStr)")
        Add-Log $SheetName $rowNum $recId "longitude / latitude" "FLAG" "lon=$lon, lat=$lat" "" "Point falls in '$actualStr', expected '$claimed'"
    }

    if ($notes.Count -gt 0) {
        Set-InlineStringCell $hDoc $rowNode $hNs $notesCol $rowNum ($notes -join "; ")
    }
}

Save-XmlToZip $zip $targetSheetPath $hDoc
$zip.Dispose()

# Write timestamped CSV audit log
$logEntries | Export-Csv -Path $LogPath -NoTypeInformation -Encoding UTF8
$outputHash = (Get-FileHash -Path $OutputPath -Algorithm SHA256).Hash

# Write timestamped Markdown change-explanation report
$fixRows  = @($logEntries | Where-Object { $_.Action -like "FIX_*" })
$flagRows = @($logEntries | Where-Object { $_.Action -eq "FLAG" })

$md = New-Object System.Text.StringBuilder
[void]$md.AppendLine("# Outbreak Geocode Cleaning - Change Summary")
[void]$md.AppendLine("")
[void]$md.AppendLine("- **Run timestamp (ISO 8601):** ``$runIso``")
[void]$md.AppendLine("- **Input workbook:** ``$InputPath`` (SHA-256: ``$inputHash``)")
[void]$md.AppendLine("- **Reference GeoJSON:** ``$GeoJsonPath`` (SHA-256: ``$geojsonHash``)")
[void]$md.AppendLine("- **Cleaned workbook:** ``$OutputPath`` (SHA-256: ``$outputHash``)")
[void]$md.AppendLine("- **Audit log CSV:** ``$LogPath`` ($($logEntries.Count) logged events)")
[void]$md.AppendLine("")
[void]$md.AppendLine("## Coordinate Audit Summary (``$SheetName``)")
[void]$md.AppendLine("")
[void]$md.AppendLine("| Metric | Count |")
[void]$md.AppendLine("|---|---:|")
[void]$md.AppendLine("| Records checked | $($stats.rows_checked) |")
[void]$md.AppendLine("| Text coordinate cells cast to native numeric | $($stats.cast_to_num) |")
[void]$md.AppendLine("| Unambiguous lat/lon swaps fixed | $($stats.swaps_fixed) |")
[void]$md.AppendLine("| Points inside claimed polygon | $($stats.pip_matched) |")
[void]$md.AppendLine("| Points outside claimed polygon (flagged) | $($stats.pip_mismatch) |")
[void]$md.AppendLine("| Missing/unparsable coordinate rows (flagged) | $($stats.unparsable) |")
[void]$md.AppendLine("")
[void]$md.AppendLine("## GeoJSON Polygon Validation")
[void]$md.AppendLine("")
[void]$md.AppendLine("| Sub-county | Type | Parts | Closed | Reported Area (km2) | Calc Area (km2) | Pop (GeoJSON) | Pop (Sheet) | Pop Match |")
[void]$md.AppendLine("|---|---|---:|---|---:|---:|---:|---:|---|")
foreach ($g in $geoSummary) {
    [void]$md.AppendLine("| $($g.SubCounty) | $($g.Type) | $($g.Parts) | $($g.Closed) | $($g.ReportedArea) | $($g.CalcArea) | $($g.PopGeoJSON) | $($g.PopSheet) | $($g.PopMatch) |")
}
[void]$md.AppendLine("")
[void]$md.AppendLine("## Automated Fixes Applied ($($fixRows.Count) events)")
[void]$md.AppendLine("")
[void]$md.AppendLine("| Sheet | Row | Record ID | Column | Action | Old Value | New Value | Reason |")
[void]$md.AppendLine("|---|---:|---|---|---|---|---|---|")
foreach ($e in $fixRows) {
    [void]$md.AppendLine("| $($e.Sheet) | $($e.Row) | $($e.RecordID) | $($e.Column) | $($e.Action) | $($e.OldValue) | $($e.NewValue) | $($e.Reason) |")
}
[void]$md.AppendLine("")
[void]$md.AppendLine("## Unresolved Flags ($($flagRows.Count) events)")
if ($flagRows.Count -eq 0) {
    [void]$md.AppendLine("")
    [void]$md.AppendLine("None.")
} else {
    [void]$md.AppendLine("")
    [void]$md.AppendLine("| Sheet | Row | Record ID | Column | Old Value | Reason |")
    [void]$md.AppendLine("|---|---:|---|---|---|---|")
    foreach ($e in $flagRows) {
        [void]$md.AppendLine("| $($e.Sheet) | $($e.Row) | $($e.RecordID) | $($e.Column) | $($e.OldValue) | $($e.Reason) |")
    }
}

[System.IO.File]::WriteAllText($SummaryPath, $md.ToString(), (New-Object System.Text.UTF8Encoding($false)))

Write-Output "=== GEOCODE CLEANING COMPLETE ==="
Write-Output "Run   : $runIso"
Write-Output "Output: $OutputPath"
Write-Output "Log   : $LogPath ($($logEntries.Count) logged events)"
Write-Output "Report: $SummaryPath"
Write-Output "Rows checked: $($stats.rows_checked) | Cast to numeric: $($stats.cast_to_num) | PIP matched: $($stats.pip_matched) | PIP mismatch: $($stats.pip_mismatch)"
