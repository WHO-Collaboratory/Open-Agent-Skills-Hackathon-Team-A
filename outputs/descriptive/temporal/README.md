# Temporal date series — scenario B

Zero-filled daily and ISO-weekly time-series count tables produced by the
`temporal-date-series` skill from the cleaned, anonymised line list
`data-scenario-B/processed/outbreak_data_2026-04-29_clean_anon.xlsx`
(sheet `linelist`; one row per validated alert; names are pseudonyms).

Regenerate from the repository root with:

```
Rscript scripts/descriptive/generate_temporal_series.R
```

## Path mapping (project-layout override)

The skill's own outputs land, per the project layout, as follows (file NAMES
are the skill's own):

| Skill default location | Actual location |
|---|---|
| `generate_temporal_series.R` (working dir) | `scripts/descriptive/generate_temporal_series.R` |
| `temporal_series_*.csv` (working dir) | `outputs/descriptive/temporal/temporal_series_*.csv` |

## Series specification

- Span: **2026-03-01 to 2026-04-28** (59 days; 10 ISO weeks, 2026-W09 to
  2026-W18), every date/week present with `count = 0` when no events occurred.
  Extract taken 2026-04-29; data complete through 2026-04-28. First confirmed
  onset: 2026-03-06.
- Daily files: `date,count` (or `date,<stratum>,count`). Weekly files
  (`temporal_series_weekly_*`): `week_start` (ISO-week Monday), `iso_week`
  (`YYYY-Www`), `count`.
- Aggregation with `incidence2::incidence(..., complete_dates = TRUE)`, then
  completed to the full span and all stratum levels with `tidyr::complete`.

## Files

Overall series (daily, and `weekly_` counterpart for each):

| File stem | Events counted | Date used |
|---|---|---|
| `temporal_series_overall` | Confirmed cases (primary series) | `date_onset` |
| `temporal_series_onset_confirmed_suspected` | Confirmed + suspected cases | `date_onset` |
| `temporal_series_reporting_confirmed` | Confirmed cases | `date_reporting` |
| `temporal_series_reporting_confirmed_suspected` | Confirmed + suspected cases | `date_reporting` |
| `temporal_series_deaths_confirmed` | Deaths (`outcome == "died"`) among confirmed cases | `date_outcome` |
| `temporal_series_deaths_confirmed_suspected` | Deaths among confirmed + suspected cases | `date_outcome` |
| `temporal_series_admissions_confirmed` | Admissions among confirmed cases | `date_admission` |
| `temporal_series_admissions_confirmed_suspected` | Admissions among confirmed + suspected cases | `date_admission` |

Stratified series (confirmed cases by `date_onset`, except where noted; daily
and `weekly_` counterpart for each): `temporal_series_by_health_zone` (5
zones), `temporal_series_by_ward` (30 wards), `temporal_series_by_age_group`
(population-sheet bands `0-4, 5-14, 15-64, 65+`, plus `Missing`),
`temporal_series_by_sex` (`F`, `M`, `Missing`), and
`temporal_series_by_case_type` (**all** validated alerts — Confirmed case /
Suspected case / Not a case — by `date_onset`).

For every date, stratified counts sum to the overall series (verified by the
script; `Missing` strata are retained, never dropped).

## Inclusions, exclusions and caveats

- Records with a missing value in the series' date column are excluded and
  reported by the script: 468/8,790 confirmed (5.3%) missing `date_onset`;
  498/8,790 (5.7%) missing `date_reporting`; 573/10,745 (5.3%) and 603/10,745
  (5.6%) for the confirmed+suspected variants; 8/117 confirmed deaths (6.8%)
  missing `date_outcome`; 0 missing `date_admission`.
- Deaths count only `outcome == "died"`. The ambiguous `alive` value (183
  rows) and blank outcomes (pending) are not deaths and are excluded from the
  death series.
- `id` pseudonyms repeat across rows by design of the anonymisation step; the
  unit of observation is the validated alert (`row_id`, unique).
- **Right truncation:** counts near 2026-04-28 are incomplete because of
  reporting/confirmation delays — recent onsets have not all been reported or
  confirmed yet, so the apparent decline in the last ~4–5 days is an artefact.
  Do not interpret it as a real downturn; downstream nowcasting
  (`nowcast-cases`) corrects for this.
- Counts are raw event counts, not population-adjusted rates. Check small
  cells (counts < 5) in stratified tables before sharing externally.
