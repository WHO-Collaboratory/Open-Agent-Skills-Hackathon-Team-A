---
name: temporal-date-series
description: Use when asked to prepare linelist data for an epidemic curve
  (epi-curve), temporal trend analysis, or case aggregation by date. Produces
  complete, zero-filled overall and stratified daily (or weekly) time-series
  count tables in CSV format from individual-level surveillance records.
compatibility: Needs R.
---

# Temporal date series aggregation

## Inputs
- Required: An individual-level dataset (linelist, one row per person/event
  such as cases, deaths, or contacts) in tabular format (`.csv`, `.xlsx`,
  `.rds`, etc.) containing at least one cleaned date column (e.g.,
  `date_onset`, `date_report`, `date_death`).
- Optional:
  - Name of the chosen date column (if multiple date columns are present).
  - Case classification / type column (e.g., `case_status`, `classification`
    with levels such as confirmed, probable, suspected, ruled out / not a case).
  - Epidemiological stratification variables by person and place, if available
    (e.g., `age_group` or continuous `age`, `sex`, `admin1`/province/district).
  - Desired time interval: daily (default, ISO 8601 `YYYY-MM-DD`) or weekly
    (epidemiological / ISO week).
  - Age-group cut-offs if only continuous `age` is available.
  - Explicit start and end dates (e.g., surveillance start and data extract
    date) if the series should extend beyond the observed min–max dates.

## Tools and resources
- R packages: `incidence2` (primary package for aggregating dated events with
  `complete_dates = TRUE`—do not hand-code date-filling loops), `lubridate`
  (date validation), `aweek` (if weekly aggregation is requested), `dplyr` /
  `tidyr`, and `readr` / `readxl` for file I/O.
- Upstream dependency: Requires a cleaned date column; if dates are uncleaned,
  hand off to a data-cleaning step/skill first.
- Downstream hand-off: Outputs standardized, zero-filled CSV tables ready for
  epi-curve visualization, descriptive reporting, or transmission modelling.

## Instructions
1. **Confirm the date variable and unit of observation.** If the dataset
   contains multiple date columns (e.g., onset vs. report vs. death) and the
   user did not specify one, stop and ask which date to use, because each date
   reflects a different epidemiological process. If a person ID column exists,
   check for duplicate rows and stop to ask how to handle them so each row
   represents one person.
2. **Validate date format, calendar system, and plausibility.** Inspect the
   chosen date column before aggregating. Stop and ask the user to clean the
   date column first if you detect:
   - mixed or non-standard formats (e.g., `YYYYMMDD`, `DD/MM/YY`,
     `MM/DD/YYYY`, `DD-MMM-YYYY`, or Excel numeric serial dates),
   - mixed calendar systems (e.g., Gregorian mixed with Hijri or another
     non-Gregorian calendar),
   - unparseable text values, or
   - implausible dates (e.g., future dates after the reporting/extract date or
     erroneous historical placeholders like `1900-01-01`).
   This prevents silent misparsing (such as swapped day and month).
3. **Check for missing dates.** Check whether the chosen date column has
   missing values (`NA`, blanks, or placeholders like `"Unknown"`). If any are
   missing, stop, report the exact count and percentage of the total dataset,
   and ask whether to exclude those rows or use a different date column. Do not
   silently drop missing dates.
4. **Check for a case classification variable.** If a case type or status
   column is present (e.g., suspected, probable, confirmed, ruled out / not a
   case), stop and ask which categories should be included before aggregating,
   so ruled-out records are never silently counted as cases.
5. **Check stratification variables and age groups.** Identify available person
   and place variables (`age_group`, `sex`, `admin1` or equivalent geographic
   unit).
   - If `age_group` is missing but continuous `age` is present, stop and ask
     which age-group cut-offs to apply (e.g., WHO standard bands such as
     `0-4, 5-14, 15-24, 25-44, 45-64, 65+` or 10-year groups).
   - If any stratification variable has missing values among included records,
     retain them as an explicit `"Missing"` category rather than dropping those
     rows, so stratified totals match the overall count on every date.
6. **Generate the overall temporal series via an R script.** Write and run an R
   script (using relative paths only) that aggregates the included records by
   the chosen date using `incidence2::incidence(..., complete_dates = TRUE)`
   from the minimum to the maximum observed date (or user-specified bounds).
   Every date in the span must appear with `count = 0` when no events occurred,
   because missing dates distort epidemic curves and downstream time-series
   models. Export to `temporal_series_overall.csv`.
7. **Generate stratified temporal series via the R script.** In the same R
   script, produce one complete, zero-filled time-series table per available
   stratification variable (`age_group`, `sex`, `admin1` / geographic unit)
   spanning the same min-to-max date range across every stratum level. Export
   each in tidy long format (`date`, `<stratum>`, `count`) to a separate CSV
   file (`temporal_series_by_<stratum>.csv`). Ensure no personal identifiers
   (names, IDs, contact details) are written to any output.
8. **Verify totals and write a brief data-quality summary.** Confirm that for
   every date, the sum of counts across each stratified CSV equals the overall
   count. Report in a few clear sentences: the chosen date column, time
   interval, date range, case classifications included, total records included,
   and the exact count and percentage of records removed (missing dates or
   excluded classifications) or carrying missing stratum values.

## Outputs
- `temporal_series_overall.csv`: Overall complete time series with columns
  `date` (ISO 8601 `YYYY-MM-DD`, or `epiweek` if weekly) and `count` (integer,
  zero-filled).
- `temporal_series_by_<stratum>.csv`: One CSV per available stratifier (e.g.,
  `temporal_series_by_age_group.csv`, `temporal_series_by_sex.csv`,
  `temporal_series_by_admin1.csv`) in tidy long format with columns `date`,
  `<stratum>`, and `count` (integer, zero-filled, with `"Missing"` preserved).
- `generate_temporal_series.R`: Reproducible R script using relative paths.
- A concise written summary (3–5 sentences) stating the date column, date
  range, case definitions included, and the count and percentage of any
  excluded records or missing stratum values.
- No personal data (names, patient IDs, addresses, phone numbers) in any
  output file.

## Success criteria
- Every date from the minimum to the maximum date appears continuously with
  zero-filled counts (`0`) when no cases occurred.
- Missing dates, excluded case classifications, and missing stratum values are
  explicitly reported (count and percentage of the total dataset) and never
  silently removed.
- For every date, the sum of counts across all strata (including `"Missing"`)
  in each stratified CSV equals the overall count in
  `temporal_series_overall.csv`.
- No personal identifiers appear in any output file.
- The R script runs without error and reproduces all output CSVs using
  `incidence2`.

## Limitations and human review
- **Uncleaned or missing dates:** This skill does not clean mixed date formats,
  convert non-Gregorian calendars (e.g., Hijri), or impute missing dates; it
  stops for upstream cleaning or user instruction.
- **Right-censoring and reporting lag:** Counts on the most recent dates in an
  active outbreak are often incomplete due to diagnostic and reporting delays.
  An epidemiologist must review recent dates before interpreting declines.
- **Min–max date span:** Defaulting to observed min–max dates omits zero-count
  days after the last observed case up to the data extract date unless explicit
  end bounds are supplied.
- **Counts only, not rates:** Outputs are raw event counts, not population-
  adjusted incidence rates.
- **Disclosure risk:** Before sharing stratified tables externally, a person
  must check for small cell counts (e.g., counts < 5) that could enable
  re-identification.

## Sources
- Taylor T, Jombart T, Kamvar ZN. *incidence2: Compute, Handle and Plot
  Incidence of Dated Events* (RECON / Epiverse-TRACE).
- ISO 8601 Date and Time Format (`YYYY-MM-DD`).
