---
name: descriptive-aggregates
description: "Builds the project's descriptive count tables — time, place and person — from the analysis-ready outbreak dataset: complete zero-filled daily or weekly case series (overall and stratified), counts and attack rates by geographic unit with a map-ready GeoJSON, and age-sex (pyramid-ready), status, outcome and crosstab tables. Use when the user asks for epicurve or epi-curve data, counts by time, place or person, case aggregation by date, attack rates or counts by area or admin unit, choropleth- or map-ready tables, age-sex pyramid data, or to aggregate, tabulate, summarise, roll up or count the records in an outbreak dataset."
compatibility: R
---

# Descriptive aggregates (time, place, person)

One skill produces the project's complete count layer (contract C5): three
modules — **time** (`references/time.md`), **place** (`references/place.md`)
and **person** (`references/person.md`) — reading the analysis-ready dataset
(C3) and writing fixed-schema, zero-filled CSVs under `outputs/descriptive/`.

**These are the only count tables in the project.** `model-transmission`
reads its incidence from the time tables; `surveillance-indicators` builds
performance measures from these tables; `epi-figures`, `daily-sitrep`,
`outbreak-dashboard` and `outbreak-presentation` draw every count from these
files. Downstream skills never re-aggregate.

## Inputs

- **Required — the analysis-ready dataset (C3)** from `clean-linelist`: the
  timestamped cleaned workbook (or the anonymised one, per the run config's
  security settings) in the project's `processed/` data folder. Never modify
  the input files, and never re-clean — no re-deduplication, date repair or
  place matching on C3 data. If dates or places are not clean, stop and hand
  back to `clean-linelist`.
- **Optional — data dictionary**: if the dataset carries one, read it first
  and take variable meanings and definitions from it rather than guessing
  from column names; cite it for any definition that matters.
- **Optional — reference geography**: boundary file (GeoJSON/shapefile),
  ideally with population (and area) attributes, for the place module.
- **Optional — run config (C1)** from `data-intake`: study period, extract
  date and context, read instead of re-asking.
- **Optional — user choices**: date column, time interval (daily default,
  weekly on request), case classifications to include, stratifiers, age-group
  cut-offs, explicit series start/end dates.

## Tools and resources

- **R**: `incidence2` (time series with `complete_dates = TRUE` — do not
  hand-code date-filling loops), `dplyr`, `tidyr`, `readr`, `readxl`,
  `janitor::clean_names()`, `lubridate`; `aweek` if weekly aggregation is
  requested; `sf` for the GeoJSON output (optional — fallback in
  `references/place.md`).
- One self-contained script at **`scripts/descriptive/descriptive_aggregates.R`**
  with **relative paths only** (no `setwd()`, no absolute paths), run from
  the project root and fixed until it runs cleanly. Re-running it regenerates
  every output.
- Module rules, schemas and checks: `references/time.md`,
  `references/place.md`, `references/person.md`.

## Instructions

1. **Inventory and decide what to tabulate.** Read every table (and the data
   dictionary first, if present). Identify: the date columns and what each
   represents; the case classification column and its values; person
   variables (age or age group, sex, status, outcome, other categoricals);
   spatial variables and the levels they support. Plan the tables each
   module will produce — every level and stratifier the data support, and
   nothing the data cannot support.
2. **One consolidated ask-gate.** Gather every open choice into a single
   message and ask once, before any aggregation:
   - which date column to use, if several exist and none was specified
     (onset vs report vs death reflect different processes);
   - which case classifications count as cases, so ruled-out records are
     never silently counted;
   - how to handle duplicate person IDs, if any remain;
   - age-group cut-offs, if only continuous age is present (e.g. WHO bands
     `0-4, 5-14, 15-24, 25-44, 45-64, 65+` or 10-year groups);
   - residence vs place of reporting, if both exist and the choice matters;
   - explicit series start/end dates, if the series should extend beyond the
     observed min–max (e.g. to the extract date).
   Where the run config (C1) or the user's request already answers an item,
   do not re-ask it. Proceed only after the answer.
3. **Validate before counting.** Run each module's checks (see its reference
   file): date format/plausibility and missing dates (time); unmatched and
   missing spatial values (place); category completeness (person). Stop
   conditions: uncleaned or unparseable dates → hand back to
   `clean-linelist`; missing values are reported with counts and
   percentages, never silently dropped.
4. **Aggregate — run the three modules** per their reference files, in one
   script: time series to `outputs/descriptive/time/`, place tables and
   GeoJSON to `outputs/descriptive/place/`, person tables to
   `outputs/descriptive/person/`. Skip a module only when the data carry no
   variable for it, and say so.
5. **Verify.** For every date, stratified counts (including `"Missing"`) sum
   to the overall count; the GeoJSON join loses no geometries; per spatial
   unit, category counts sum to the dataset's record count; person-table
   totals equal the included records. Re-read the written files for these
   checks; fix and re-run on any failure.
6. **Report** in a few clear sentences: date column and interval, date
   range, classifications included, spatial levels produced, records
   included, and the exact count and percentage of records excluded
   (missing dates, excluded classifications) or carrying missing stratum or
   location values — plus the headline check results and every output path.

## Shared rules (all modules)

- **Small-cell disclosure:** before sharing stratified tables externally, a
  person must check for small cell counts (e.g., counts < 5) that could
  enable re-identification.
- Missing values in any stratifier are kept as an explicit `"Missing"`
  category, never dropped, so stratified totals match overall totals.
- Totals are computed from summed counts, never by averaging per-stratum
  percentages or rates.
- No personal identifiers (names, patient IDs, addresses, phone numbers) in
  any output file.
- Counts are raw event counts; rates appear only in the place module, where
  population denominators exist.

## Outputs

All under `outputs/descriptive/` (create the subfolders):

- **`time/`** — `temporal_series_overall.csv` (columns `date` — ISO 8601
  `YYYY-MM-DD`, or `epiweek` if weekly — and `count`, integer, zero-filled);
  `temporal_series_by_<stratum>.csv`, one per stratifier (e.g.
  `temporal_series_by_age_group.csv`, `temporal_series_by_sex.csv`,
  `temporal_series_by_admin1.csv`), tidy long `date`, `<stratum>`, `count`.
- **`place/`** — `{dataset}_counts_by_{level}.csv` (one wide CSV per dataset
  per spatial level); `spatial_counts_long.csv`;
  `spatial_counts_by_{level}.geojson`; `checks_spatial_variables.csv`;
  `indicator_definitions.csv`; `README.md`.
- **`person/`** — `person_age_sex.csv` (long `age_group`, `sex`, `count`,
  complete zero-filled grid — pyramid-ready);
  `person_counts_by_<variable>.csv`, one per categorical variable (e.g.
  `person_counts_by_classification.csv`, `person_counts_by_outcome.csv`);
  `person_crosstab_<rows>_by_<cols>.csv` for each requested or
  epidemiologically sensible pair (matrix-ready wide).
- **`scripts/descriptive/descriptive_aggregates.R`** — the reproducible
  script that regenerates everything.

Exact schemas and rules per file: the module reference files.

## Success criteria

- Every date from the series start to end appears with zero-filled counts;
  for every date, stratified sums (including `"Missing"`) equal the overall
  count.
- The GeoJSON keeps every reference geometry; wide place CSVs show explicit
  zeros for units with no records; every indicator has a row in
  `indicator_definitions.csv`.
- Person tables are complete over categories (missing/unknown kept) and
  reconcile to the included record count.
- Excluded records and missing stratum/location values are reported with
  counts and percentages, never silently removed.
- No personal identifiers in any output; the R script reruns cleanly from
  the project root and regenerates every file.

## Limitations and human review

- **Right-censoring and reporting lag:** counts on the most recent dates in
  an active outbreak are often incomplete due to diagnostic and reporting
  delays. An epidemiologist must review recent dates before interpreting
  declines; formal correction is `project-incidence`'s job.
- **Min–max date span:** defaulting to observed min–max dates omits
  zero-count days after the last observed case up to the extract date unless
  explicit end bounds are supplied (ask-gate item).
- **Counts, not inference:** these are counts and crude attack rates, not
  modelled estimates; rates depend on the population attributes of the
  reference geography, whose accuracy and reference year are not verified
  here.
- **Which spatial variable a map should use** (residence vs reporting) is an
  epidemiological choice the user confirms at the ask-gate.
- A person should review the unmatched spatial values and any applied name
  fixes, the hospitalisation definition chosen (place module), and the
  small-cell check before any table leaves the team.
