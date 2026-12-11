# Module 3 — dates

Answers: **which dates can be trusted, which were corrected, and which need
a person?** Every readable date becomes a real date. A value is changed only
when one correction is clearly right; everything else is flagged. Columns,
the expected order of dates and the valid window come from the user-confirmed
`dates:` section of the single cleaning config, the data dictionary and the
run config (C1), never from a scenario README. (Rules adapted from
`outbreak-date-cleaning-skill`, original rules by fitznerj.)

## Drafting the config section

1. List the date columns per table from the data dictionary (or columns
   whose values look like dates in data-intake's `column_profile.csv`).
2. Draft `order` from the dictionary descriptions (for example onset before
   report, admission before outcome). Leave it empty to reuse
   `checks.date_order` from the same config.
3. Mark as `lead_columns` the columns that may legitimately fall before the
   window (exposure or contact dates, onset).
4. Propose `swap_pair` only for a pair the data show is often reversed, and
   `corroborate` with a later date that follows it closely.
5. `month_languages` defaults to the run config's `data_languages`; with no
   language information, all built-in languages (English, French, Spanish,
   Portuguese) are active — their month names never contradict each other,
   and an ambiguous prefix is flagged, not guessed.

## Run

```bash
python .agents/skills/clean-linelist/scripts/clean_dates.py \
  --input <module 2 output> --config <cleaning_config.yaml> \
  --run-dir outputs/data-management/cleaning/<timestamp>
```

Needs `openpyxl` and `pyyaml`.

## Rules

| Rule | What happens | Action |
|---|---|---|
| R1 format | Text dates (`yyyy-mm-dd`, `yyyy/mm/dd`, `dd/mm/yyyy`, `dd-mm-yyyy`, `dd Mon yyyy`, `dd Month yyyy` — month names in the active languages, accents ignored — Excel serials) become real dates. The calendar day never changes. Day/month order is **proven** from values above 12; the run stops if both orders are proven, and says when it was assumed. | fixed (logged only with `include_format_changes`) |
| R2 window | A date outside the window moves to the same day and month in the adjacent year only if that is inside the window and keeps the row in order (HIGH when the gap to the related date is within the 95th percentile of clean rows, else MEDIUM). Otherwise the cell is blanked; the original stays in `changes.csv`. | fixed `R2_YEAR_TYPO` / `R2_BLANKED` |
| R3 swap | For `swap_pair`, when the later date is before the earlier one and swapping restores the whole row's order, the two are swapped. HIGH if the `corroborate` date follows within the usual gap, MEDIUM if there is none. | fixed `R3_SWAP` |
| R4 flags | Unreadable values, dates before `column_min`, any remaining order violation (noting **spike dates**: ≥ 20 records and ≥ 3× the median of the ±7 days, a likely backlog or default date), and day/month values that fit the row much better read the other way. | flagged |

The window is `window.start` or the run config's study period or the first
date of an aggregated-counts table, to `window.end` or extract date − 1,
with `lead_days` (default 14) before the start for `lead_columns`. The run
stops if more than `max_unparseable_pct` (default 5%) of date cells cannot
be read.

## Outputs

- Cleaned workbook: `<data folder>/processed/<input stem>_dates_<timestamp>.xlsx`.
  Dates shown `yyyy-mm-dd`; fixed cells yellow, flagged orange, blanked red;
  `row_id` added to data sheets that lack it.
- In `<run dir>/03-dates/`: `changes.csv` (shared C2 format),
  `date_cleaning_report.md` (input and output SHA-256, date order and how it
  was decided, active month languages, window and its sources, formats
  found, counts per rule), the config copy and `run_command.txt`.

The report ends with a **verification re-read from the saved file** (text
dates left, dates outside the window, order violations left flagged). The
input is never edited; the run exits with code 2 if its hash changed.

## Stop conditions

- The config is not confirmed; no date columns configured; a configured
  sheet/column is missing.
- Both day-first and month-first numeric dates are proven, or the configured
  convention contradicts proven dates.
- More than `max_unparseable_pct` of date cells cannot be read.
- An input file no longer matches the run config's fingerprints (C1).

## Rules for the agent

- Never invent a date. When no single correction is clearly right, flag it.
- Do not put date values of identifiable people in chat; point to `changes.csv`.
- Ask the user to review every MEDIUM change and every blanked cell.
- If the day/month order is ASSUMED, say so and ask the data owner.
