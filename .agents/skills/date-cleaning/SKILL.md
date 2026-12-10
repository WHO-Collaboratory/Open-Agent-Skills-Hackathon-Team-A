---
name: date-cleaning
description: Audits and cleans the date columns of an outbreak dataset (line list, contacts, surveys, alerts or any table with dates). Converts mixed text formats to real dates, corrects year typos that fall outside the valid window, swaps a pair of dates entered in the wrong order when the swap is certain, and flags everything else. Writes a new time-stamped cleaned workbook with changed cells highlighted, a change log in the pipeline's shared format and a report. Use when dates have mixed formats, impossible years or wrong order, when the user asks to check, clean, fix or audit dates, or as stage 5 of linelist-cleaning-pipeline. Can run audit-only.
---

# Date cleaning

Answers: **which dates can be trusted, which were corrected, and which need
a person?** Every readable date becomes a real date. A value is changed
only when one correction is clearly right; everything else is flagged.

The skill is generic. Columns, the expected order of dates and the valid
window come from a config confirmed by the user, the data dictionary and
the `input-validation` outputs, never from a scenario README.

Adapted from `outbreak-date-cleaning-skill` (original rules by fitznerj),
rewritten in Python so it runs anywhere and follows the pipeline contract.

## Inputs

- **Data file** (`.xlsx`): the raw workbook, or the previous stage's output
  when run inside `linelist-cleaning-pipeline` (stage 4 output).
- **Config** (`date_cleaning_config.yaml`), from
  `references/date_cleaning_config_template.yaml`. Required. The script
  stops unless `confirmed_by_user: true`.
- **Optional, read automatically from `<out root>/`:**
  - `input-validation/run_config.yaml`: extract date (window end = extract
    date − 1) and study period.
  - `input-validation/manifest.json`: data tables, and an aggregated-counts
    table whose first date can start the window.
  - `pipeline_checks.yaml`: `date_order`, used when the config has no `order`.

## Setup: draft the config, then ask once

1. List the date columns per table from the data dictionary (or columns
   whose values look like dates in `data-profiling/column_profile.csv`).
2. Draft `order` from the dictionary descriptions (for example onset before
   report, admission before outcome). Reuse `pipeline_checks.yaml` if it exists.
3. Mark as `lead_columns` the columns that may legitimately fall before the
   window (exposure or contact dates, onset).
4. Propose `swap_pair` only for a pair the data show is often reversed, and
   `corroborate` with a later date that follows it closely.
5. Show the whole draft in one message and ask the user to confirm or
   correct it. Then set `confirmed_by_user: true`. Never confirm it yourself.

## Run

```bash
python .agents/skills/date-cleaning/scripts/clean_dates.py \
  --input <data file> --config <date_cleaning_config.yaml> \
  --out-root <scenario folder>/cleaned
```

`--out-root` defaults to the nearest `cleaned/` folder, else
`<data-scenario folder>/cleaned/`, else `<data root>/cleaned/`. Set
`audit_only: true` in the config to report proposed fixes without changing
anything. Needs `openpyxl` and `pyyaml`.

## Rules

| Rule | What happens | Action |
|---|---|---|
| R1 format | Text dates (`yyyy-mm-dd`, `yyyy/mm/dd`, `dd/mm/yyyy`, `dd-mm-yyyy`, `dd Mon yyyy`, `dd Month yyyy`, Excel serials) become real dates. The calendar day never changes. Day/month order is **proven** from values above 12; the run stops if both orders are proven, and says when it was assumed. | fixed (logged only with `include_format_changes`) |
| R2 window | A date outside the window moves to the same day and month in the adjacent year only if that is inside the window and keeps the row in order (HIGH when the gap to the related date is within the 95th percentile of clean rows, else MEDIUM). Otherwise the cell is blanked; the original stays in `changes.csv`. | fixed `R2_YEAR_TYPO` / `R2_BLANKED` |
| R3 swap | For `swap_pair`, when the later date is before the earlier one and swapping restores the whole row's order, the two are swapped. HIGH if the `corroborate` date follows within the usual gap, MEDIUM if there is none. | fixed `R3_SWAP` |
| R4 flags | Unreadable values, dates before `column_min`, any remaining order violation (noting **spike dates**: ≥ 20 records and ≥ 3× the median of the ±7 days, a likely backlog or default date), and day/month values that fit the row much better read the other way. | flagged |

The window is `window.start` or the study period or the first date of an
aggregated-counts table, to `window.end` or extract date − 1, with
`lead_days` (default 14) before the start for `lead_columns`. The run stops
if more than `max_unparseable_pct` (default 5%) of date cells cannot be read.

## Outputs

A new folder per run, `<out root>/date-cleaning/<yyyyMMdd_HHmmss>/`:

- `<input name>.xlsx`: cleaned copy. Dates shown `yyyy-mm-dd`; fixed cells
  yellow, flagged orange, blanked red. A `row_id` column
  (`{table}:{spreadsheet row}`) is added first to data sheets that lack it.
- `changes.csv`: `row_id, table, column, old_value, new_value, action,
  rule, skill` plus `confidence, explanation, cleaned_at`.
- `date_cleaning_report.md`: input and output SHA-256, date order and how
  it was decided, window and its sources, formats found, counts per rule,
  and a verification re-read from the saved file.
- `date_cleaning_config.yaml` (copy used) and `run_command.txt`.

The input is never edited; the run exits with code 2 if its hash changed.

## In the pipeline

Stage 5 of `linelist-cleaning-pipeline`: input = stage 4 output, output =
the cleaned workbook above. Record it in `pipeline_state.json` as
`{"skill": "date-cleaning", "status": "done", "output": "<run folder>/<input name>.xlsx"}`.
Flagged rows go to the pipeline's `unresolved_issues.csv`.

## Rules for the agent

- Never invent a date. When no single correction is clearly right, flag it.
- Do not put date values of identifiable people in chat; point to `changes.csv`.
- Ask the user to review every MEDIUM change and every blanked cell.
- If the day/month order is ASSUMED, say so and ask the data owner.
