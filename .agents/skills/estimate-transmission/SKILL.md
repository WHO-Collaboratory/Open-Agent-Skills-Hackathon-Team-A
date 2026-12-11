---
name: estimate-transmission
description: Estimate outbreak transmission dynamics (Rt, growth rate, doubling/halving
  time, probability of growth, and estimated infections) from a cleaned line list,
  aggregated case counts, or a calibrated EpiNow2 fit. Reuses an existing fit or
  calls calibrate-epinow2, writing tidy outputs for downstream summary and
  visualisation skills.
---

# Estimate outbreak transmission

## Inputs
- **Required**:
  - Cleaned line list or aggregated case counts (`.csv`, `.xlsx`, `.rds`, or `.parquet`) **or** calibrated fit directory (`outputs/epinow2/<fit_id>/`).
- **Optional**:
  - Target snapshot date (default: latest observation date), fit directory to use, output directory (default: `outputs/transmission/<fit_id>/`, so results from different fits sit side by side).
  - `intervention_dates` (with optional labels) — context only: forwarded to calibration if a breakpoint is requested and saved in `metadata.json` for plot annotation (use `estimate-intervention-impact` to evaluate impact).
  - Any calibration preferences to forward (case filter, date columns, distributions, fitting window, stratification, CrIs).

## Tools and resources
- **Upstream calibration skill**: `calibrate-epinow2` (`.agents/skills/calibrate-epinow2/SKILL.md`).
- **R packages**: Installed `EpiNow2` (inspect summary/sample APIs at runtime), `data.table` or `dplyr`, `readr`, `jsonlite`.

## Instructions

1. **Obtain a calibrated fit.**
   - Check `outputs/epinow2/*/` (or a specified fit directory) for a fit whose `metadata.json` covers the request; reuse if valid. When both an overall and a regional fit are cached and the user did not name one, use both.
   - Otherwise call **`calibrate-epinow2`**, forwarding any `intervention_dates` and preferences (which produces an overall `main` fit and, when a geography column has qualifying regions, a `regional` fit too). Extract outputs for each fit, reused or new, into its own `outputs/transmission/<fit_id>/` directory, looping over `fitted_regions` in its `metadata.json` for a regional fit. Stop if no usable fit is produced.

2. **Inspect the package's extraction API.** Check `packageVersion("EpiNow2")` and its exact summary/sample/prediction methods so extraction uses zero deprecated calls.

3. **Extract transmission summaries and daily trajectories.** Load the fit and extract (overall, or per `region` if stratified) using the model's CrI levels:
   - **Effective reproduction number (Rt)** and **exponential growth rate (r, per day)**: snapshot and daily time series.
   - **Doubling / halving time (days)**: ln(2) / r (positive = doubling, negative = halving). Inverting r reverses CrI bounds when r does not cross zero; whenever a CrI of r crosses zero, set the corresponding `doubling_time` CrI bounds to `NA` and flag it in `notes`.
   - **Probability of growth / control**: P(Rt > 1) and P(Rt ≤ 1) from target-date posterior Rt samples, plus the expected-change category (e.g. `EpiNow2::map_prob_change()`).
   - **Estimated daily infections & reported cases**: `estimate`, `estimate based on partial data`, and `forecast` trajectories paired with `observed_confirm`.

4. **Write outputs.** Save `summary.csv`, `timeseries.csv`, lightweight `metadata.json`, and reproducible `extract_transmission.R` to `outputs/transmission/<fit_id>/`. Report cache reuse, pointer to calibration metadata, latest metrics with CrIs (highlighting partial-data uncertainty), and—for regional fits—any `excluded_regions` and `failed_regions` from calibration metadata, with each fitted region's 90% CrIs of Rt on the first day and on the latest estimate day, beside the prior's, from its `diagnostics` (`initial_r_cri90`, `latest_estimate_r_cri90`, `rt_prior_cri90`), naming regions the calibration report described as data-sparse. End the report with an **Assumptions and limitations** section in plain language: repeat the `assumptions` and `limitations` from the calibration fit's `metadata.json`, then add each item under Limits below that applies.

## Outputs
Saved to `outputs/transmission/<fit_id>/`. The `lower_*` / `upper_*` columns below are those of the default CrIs (20%, 50%, 90%); a fit run with other levels gets one pair of columns per level it used, listed under `CrIs` in `metadata.json`:
- **`summary.csv`**: `region`, `target_date`, `measure` (`R`, `growth_rate`, `doubling_time`, `prob_growing`, `prob_control`, `expected_change`, `infections`, `reported_cases`), `estimate_formatted`, `median`, `mean`, `sd`, `lower_90`, `lower_50`, `lower_20`, `upper_20`, `upper_50`, `upper_90`, `unit`, `notes`.
- **`timeseries.csv`**: `region`, `date`, `variable` (`R`, `growth_rate`, `doubling_time`, `infections`, `reported_cases`), `type` (`estimate`, `estimate based on partial data`, `forecast`), `mean`, `sd`, `median`, `lower_90`, `lower_50`, `lower_20`, `upper_20`, `upper_50`, `upper_90`, `observed_confirm`.
- **`metadata.json`**: Links to `calibration_dir`, plus `target_date`, `CrIs`, `reused_cached_fit`, and any `intervention_dates` (date, label, `modelled_as_breakpoint`) for plot annotation.
- **`extract_transmission.R`**: Reproducible script generating the CSVs from the calibrated fit.

## Success criteria
Score each 0 (missing), 1 (partly met) or 2 (fully met), for a total out of 10.

1. **Clear answer**: says whether transmission is growing, shrinking or uncertain, with the date and the probability that Rt is above 1.
2. **Estimates**: gives Rt and growth rate with uncertainty intervals, both over time and for the latest date.
3. **Consistency**: Rt and growth rate point the same way, or the difference is explained. If growth could be zero, doubling time is marked as undefined.
4. **Recent data**: separates well-supported estimates from those based on incomplete data.
5. **Caveats**: explains how the generation time and changes in case detection could affect Rt.

### Skill checks (not compared with baseline)
- All four output files exist and are non-empty.
- `metadata.json` links to `calibration_dir` and records `target_date` and cache reuse.
- `summary.csv` and `timeseries.csv` have finite, ordered CrIs, with `doubling_time` CrIs set to `NA` and flagged whenever `growth_rate` spans zero.
- Re-running when a matching calibrated fit exists extracts outputs without re-running calibration.

## Limitations and human review
- **Limits**: Inherits upstream calibration assumptions; Rt is sensitive to generation time (report alongside r); doubling/halving time is unstable near r ≈ 0.
- **Human review**: Check upstream calibration provenance/caveats and distinguish historical `estimate` dates from uncertain `estimate based on partial data` and `forecast` dates before sharing.
