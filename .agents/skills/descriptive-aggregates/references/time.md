# Time module — complete zero-filled temporal series

Produces epicurve-ready, zero-filled daily (or weekly) count tables, overall
and stratified, in `outputs/descriptive/time/`. `model-transmission` reads
its incidence from these files.

## Checks before aggregating

These feed the consolidated ask-gate in SKILL.md step 2 — collect what they
raise and ask once.

1. **Date variable and unit of observation.** If several date columns exist
   (onset vs report vs death) and none was specified, this is an ask-gate
   item: each date reflects a different epidemiological process. If a person
   ID column exists, check for duplicate rows; remaining duplicates are an
   ask-gate item so each row represents one person.
2. **Date format, calendar system and plausibility.** Inspect the chosen
   date column before aggregating. Stop and hand back to `clean-linelist` if
   you detect: mixed or non-standard formats (e.g. `YYYYMMDD`, `DD/MM/YY`,
   `MM/DD/YYYY`, `DD-MMM-YYYY`, Excel numeric serials); mixed calendar
   systems (Gregorian mixed with a non-Gregorian calendar); unparseable text
   values; or implausible dates (future dates after the extract date,
   placeholder dates such as `1900-01-01`). This prevents silent misparsing
   (such as swapped day and month). This module never cleans, converts or
   imputes dates.
3. **Missing dates.** Count missing values (`NA`, blanks, placeholders like
   `"Unknown"`). If any are missing, report the exact count and percentage
   and make the handling (exclude those rows, or switch date column) an
   ask-gate item. Never silently drop missing dates.
4. **Case classification.** If a status column is present (suspected,
   probable, confirmed, ruled out / not a case), which categories to include
   is an ask-gate item, so ruled-out records are never silently counted.
5. **Stratifiers and age groups.** Identify available person and place
   variables (`age_group`, `sex`, the geographic unit). If only continuous
   age is present, the cut-offs are an ask-gate item. Missing values in any
   stratifier among included records are retained as an explicit
   `"Missing"` category, never dropped, so stratified totals match the
   overall count on every date.

## Aggregation rules

- Aggregate included records by the chosen date with
  `incidence2::incidence(..., complete_dates = TRUE)` from the minimum to
  the maximum observed date, or the confirmed explicit bounds. Every date in
  the span appears, with `count = 0` when no events occurred — missing dates
  distort epidemic curves and downstream time-series models. Do not
  hand-code date-filling loops.
- Daily is the default (ISO 8601 `YYYY-MM-DD`); weekly (epidemiological /
  ISO week, via `aweek` or `incidence2`'s grouping) on request.
- Produce one complete, zero-filled series per available stratifier
  (`age_group`, `sex`, geographic unit, and any the user requests), spanning
  the same date range across every stratum level.

## Output schemas

In `outputs/descriptive/time/`:

- **`temporal_series_overall.csv`** — columns `date` (ISO 8601
  `YYYY-MM-DD`, or `epiweek` if weekly) and `count` (integer, zero-filled).
- **`temporal_series_by_<stratum>.csv`** — one per stratifier (e.g.
  `temporal_series_by_age_group.csv`, `temporal_series_by_sex.csv`,
  `temporal_series_by_admin1.csv`), tidy long format with columns `date`,
  `<stratum>`, `count` (integer, zero-filled, `"Missing"` preserved).

## Verification

For every date, the sum of counts across each stratified CSV (including
`"Missing"`) must equal the overall count in `temporal_series_overall.csv`.
Re-read the written files to verify; fix and re-run on any failure.

## Caveats to state

- **Right-censoring and reporting lag:** counts on the most recent dates in
  an active outbreak are often incomplete due to diagnostic and reporting
  delays. An epidemiologist must review recent dates before interpreting
  declines.
- **Min–max span:** defaulting to observed min–max dates omits zero-count
  days after the last observed case up to the extract date unless explicit
  end bounds were confirmed.
- **Counts only, not rates:** outputs are raw event counts, not
  population-adjusted incidence rates (rates by area live in the place
  module).
