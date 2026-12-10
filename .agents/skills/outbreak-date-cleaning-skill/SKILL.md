---
name: outbreak-date-cleaning-skill
description: Audits and cleans date fields in an outbreak surveillance workbook (line
  list, contacts, serosurvey, alerts) and writes a NEW time-stamped set of files that
  identify every change - a cleaned workbook with changed cells highlighted, a change
  file (CSV) and a written report, each stating the exact cleaning time. Use when raw
  outbreak data have mixed date formats, impossible years, onset/notification dates in
  the wrong order, or when the user asks to check, clean, fix or audit dates and keep a
  record of what was changed and when. Can run audit-only (no values changed).
---

# Outbreak date cleaning (audit, clean and time-stamped change record)

## Inputs
- **Required:** raw outbreak workbook, `.xlsx`, with a `Linelist` sheet and a `Contacts` sheet.
  - Linelist date columns: `onset_date`, `Date notified`, `date_test`, `admission_date`, `outcome_date`,
    `first_contact`, `last_contact`.
  - Contacts date columns: `first_contact`, `last_contact`, `Date traced`.
  - Dates may be text in mixed formats or real Excel dates. `.csv` input is **not** supported.
- **Used to set the valid date window (inferred when possible):**
  - extract date - read from the file name (`..._2027-01-09.xlsx`); the last valid day is the day before.
  - first day of surveillance - the first date in the `Alerts` sheet.
- **Optional parameters:**
  - `-AuditOnly` - detect and propose, change no date value (only the lossless format conversion is applied).
  - `-DateOrder Auto|DMY|MDY` - order of numeric dates such as 05/08/2026; `Auto` (default) uses dates with a day above 12 as proof.
  - `-ExtractDate`, `-WindowStart` (`yyyy-MM-dd`), `-TracingStart` (default `2026-12-02`, from the scenario brief),
    `-OnsetLeadDays` (default 14), `-MaxUnparseablePct` (default 5).
  - `-InputPath`, `-OutputRoot` (default `data-scenario-A\processed`), `-IncludeFormatChanges` (list every
    format-only conversion in the change file).

## Tools and resources
- Bundled script: `scripts/clean_outbreak_dates.ps1` (Windows PowerShell 5.1, no extra packages). It reads and writes
  the `.xlsx` package directly, so it works where Python or R are not installed. If Python or R are available you may
  re-implement the same rules, but keep the same outputs and the time stamp.
- Run from the repository root:
  `powershell -ExecutionPolicy Bypass -File .agents\skills\outbreak-date-cleaning-skill\scripts\clean_outbreak_dates.ps1`
  (add `-AuditOnly`, `-InputPath <file>` etc. as needed).
- Reference: the workbook `Dictionary` sheet and the scenario brief in `README.md` (extract date, first known onset,
  day contact tracing began).

## Instructions
1. **Look before cleaning.** Read the `Dictionary` sheet and the first rows of each date column. Note how dates are
   stored (text or real dates), which formats appear, and the definitions that give the expected order of events.
   Do not assume a format.
2. **Run an audit first** with `-AuditOnly` when the data owner has not agreed to changes, or when the data are new to
   you. Nothing is changed except the lossless format conversion; fixes appear as `PROPOSED` rows.
3. **Run the cleaning.** The raw file is never edited. Each run creates a new folder
   `<OutputRoot>\date_cleaning_<yyyyMMdd_HHmmss>\`, so repeat runs never overwrite earlier ones.
4. **What the script does** (Linelist values; Contacts, Serosurvey and Alerts are checked but not changed):
   1. *Order of numeric dates:* counts dates that prove day-first (day > 12) and month-first (month > 12). With `Auto` it uses
      the proven order, and assumes day-first (saying so in the report) if none is proven.
   2. *R1 format:* every text date becomes a real Excel date shown as `yyyy-mm-dd`. The calendar day never changes.
   3. *R2 out-of-window dates:* a date outside the valid window (surveillance start to the day before the extract) is
      moved to the same day and month in the adjacent year **only if** that lands in the window **and** keeps the row in
      order (onset not after notification, test, admission or outcome). Confidence is HIGH when the corrected onset is
      0 to the 95th percentile of days (measured in the data) before notification, otherwise MEDIUM. If no safe correction
      exists the cell is **blanked** and the original text kept in the change file. Never invent a date.
   4. *R3 swapped onset and notification:* when `Date notified` is earlier than `onset_date`, the two values are swapped if
      the swap keeps the row in order. Confidence is HIGH when the test then falls within the 95th percentile test delay
      measured in rows already in order, MEDIUM when there is no test date to corroborate it. A swap that is not safe is
      flagged `NOTIFIED_BEFORE_ONSET`.
   5. *R4 everything else is flagged, not changed:* test, admission or outcome before onset; test before notification (a
      spike date with many more notifications than its neighbours is named as a probable backlog date); contacts traced
      before first contact or before their case was notified; ambiguous day/month cells that fit the row better the other
      way; missing dates; outcome without outcome date. Flags are REVIEW (needs a person) or INFO (context).
5. **Read the report** (`date_cleaning_report_<stamp>.md`) and check the *Verification* table. It is computed by re-reading
   the saved workbook, not from memory.
6. **Report to the user** the cleaning time, mode, counts per rule, the REVIEW flags that matter for the analysis, and
   where the files are. Say plainly which values were changed and which were only flagged.
7. **Stop and tell the user** if: both day-first and month-first dates are proven (the script stops); more than
   `-MaxUnparseablePct` of date cells cannot be read (the script stops); the order was `ASSUMED` rather than proven;
   the verification table shows text dates or out-of-window dates remaining in a clean run; or the raw file hash changed.

## Outputs
All in `<OutputRoot>\date_cleaning_<yyyyMMdd_HHmmss>\` (default `data-scenario-A\processed\`):
- `<input>_dates_cleaned_<stamp>.xlsx` - cleaned copy of the whole workbook. In `Linelist` and `Contacts`: yellow cell =
  value changed, orange = flagged for review, red = invalid value blanked; new column `date_cleaning_notes` lists what
  happened on each row. Two new sheets: `Date_Cleaning_Log` (every change and flag) and `Cleaning_Info` (**cleaning time**,
  mode, date order, input file hash, valid window, counts, colour legend).
- `date_changes_<stamp>.csv` - one row per change or flag with `change_id`, **`cleaned_at`** (ISO 8601 with time zone),
  sheet, row, case_id, column, severity (CHANGED / REVIEW / INFO / FORMAT), action, confidence, `original_value`,
  `cleaned_value`, rule and a plain-language explanation. Names are not copied into it.
- `date_cleaning_report_<stamp>.md` - the cleaning time at the top (local and UTC), mode, input and output file
  hashes, the window and evidence used, a table of every changed cell, flag counts, checks of the other sheets and a
  before/after verification table.
- The time stamp appears in the folder name, all three file names, the CSV, the log sheet, the info sheet and the
  workbook's last-modified property.

## Success criteria
- The raw workbook hash is identical before and after the run, and the cleaned workbook is a new file.
- Clean run: 0 text-stored dates, 0 dates outside the valid window and 0 rows with `onset_date` after `Date notified`
  remain in the cleaned Linelist (see the report's verification table). Audit-only run: the same table shows the issues
  that remain, and the change file lists each proposed fix.
- All non-date cells, all other sheets and all row counts are identical to the raw file.
- Every changed cell appears in the change CSV with its original text and the `cleaned_at` time, and is highlighted in the
  workbook.
- The cleaned workbook opens in Excel without a repair prompt.

## Limitations and human review
- **Rules are conservative but they are inferences.** A year correction assumes a one-year slip; a swap assumes the two
  columns were exchanged. HIGH means the data corroborate it, MEDIUM means only chronological order does. Check every
  MEDIUM fix and every blanked cell against source records.
- **Not fixed on purpose:** the backlog notification date (many rows share one date, true dates unknown), contacts
  traced before their case was notified, tests dated before onset, and outcome dates before notification (too common to
  be typos). They are flagged so that delay and severity estimates can allow for them.
- **Order of numeric dates** is proven from other dates in the same columns. If it is reported as `ASSUMED`, confirm it
  with the data owner. Contacts, Serosurvey and Alerts are read as real Excel dates; text dates there are converted
  but not corrected.
- The valid window depends on the extract date and the first alert date. If those are wrong, valid dates may be blanked.
  Check the window printed in the report.
- Dates are not the only problem in these data (for example inconsistent `Outcome` wording, duplicate rows); this skill does
  not touch them.
- Treat names as personal data: the change file holds row numbers and case IDs only.
