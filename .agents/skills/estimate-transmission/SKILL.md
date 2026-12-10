---
name: estimate-transmission
description: Estimate outbreak transmission dynamics (Rt, growth rate, doubling/halving
  time, probability of growth, and estimated infections) from a cleaned line list using
  a calibrated EpiNow2 model. Reuses an existing calibrated EpiNow2 fit when valid or
  calls the calibrate-epinow2 skill first, then writes tidy summaries and time series
  for a downstream epidemiology summary or visualisation skill.
---

# Estimate outbreak transmission

## Inputs
- **Required**:
  - A cleaned line list file (e.g., `.csv`, `.xlsx`, `.rds`, or `.parquet`) **or** the path to an existing calibrated `EpiNow2` run directory (`outputs/epinow2/` containing `epinow_fit.rds` and `metadata.json`).
- **Optional**:
  - Target date for the snapshot summary (default: latest observation date in the fitted model).
  - Calibration directory to check for an existing fit (default: `outputs/epinow2/`).
  - Target output directory for transmission summaries (default: `outputs/transmission/`).
  - Any epidemiological or scoping preferences to forward to `calibrate-epinow2` if calibration is needed (case inclusion, date column, distributions, regional stratification, intervention breakpoints, credible interval levels).

## Tools and resources
- **Upstream skill**:
  - `calibrate-epinow2` (`.agents/skills/calibrate-epinow2/SKILL.md`) — handles `EpiNow2` documentation ingestion, suitability checks, delay/parameter setup, model calibration, caching, and MCMC diagnostics.
- **R packages**:
  - `EpiNow2` (installed CRAN release; inspect its summary and extraction methods at runtime via `?summary.epinow`, `args()`, and `getNamespaceExports("EpiNow2")`).
  - `data.table` or `dplyr`, `readr`, `jsonlite`, `digest`.

## Instructions

1. **Obtain a calibrated EpiNow2 fit.**
   - Check the calibration directory (default `outputs/epinow2/`, or a user-specified path) for an existing `epinow_fit.rds` and `metadata.json` matching the requested line list and settings.
   - If none exists or settings differ, invoke the **`calibrate-epinow2`** skill to calibrate (or validate and reuse) the fit.
   - Stop if `calibrate-epinow2` stops without producing a usable fit.

2. **Inspect the installed EpiNow2 summary and extraction API.**
   - Check `packageVersion("EpiNow2")` and the exact signatures of `summary.epinow`, `report_summary`, and sample/prediction extractors (e.g., `get_samples()`, `get_predictions()`, or `fit$estimates` depending on the installed CRAN release) so extraction code uses zero deprecated calls.

3. **Extract transmission summaries and daily time series.**
   - Load `epinow_fit.rds` and `metadata.json` from the calibration directory and extract (overall, or per `region` if stratified):
     - **Effective reproduction number ($R_t$)**: median, mean, SD, and credible intervals (default `EpiNow2` CrIs: 20%, 50%, 90%) for both the target-date snapshot and the daily time series.
     - **Exponential growth rate ($r_t$, per day)**: median, mean, SD, and CrIs (snapshot and daily time series).
     - **Doubling / halving time (days)**: $\ln(2) / r_t$ (positive = doubling time, negative = halving time). When $r_t$ does not cross zero, remember that inverting $r_t$ reverses credible interval bounds (`lower` of $r_t$ maps to `upper` of doubling time). Whenever a credible interval of $r_t$ crosses zero (spanning an asymptote), set the corresponding `doubling_time` CrI bounds to `NA` and explicitly flag it in `notes` rather than reporting misleading inverted bounds.
     - **Probability of growth / control**: $P(R_t > 1)$ and $P(R_t \le 1)$ computed from posterior $R_t$ samples at the target date, together with `EpiNow2`'s expected-change label (`map_prob_change`).
     - **Estimated daily infections and expected reported cases**: nowcast (`estimate`, `estimate based on partial data`) and short-term `forecast` trajectories paired with observed daily case counts (`observed_confirm`).

4. **Write standardised outputs for downstream summary and visualisation skills.**
   - Write `summary.csv`, `timeseries.csv`, and a lightweight `metadata.json` (linking to `calibration_dir` and recording `target_date`, `CrIs`, and `reused_cached_fit`) into `outputs/transmission/` (or the user-specified output folder).
   - Save the extraction script `extract_transmission.R` in the same folder so outputs are reproducible from `epinow_fit.rds`.
   - Report the key latest transmission metrics with credible intervals, whether a cached fit was reused, a pointer to the calibration metadata, and the output file paths.

## Outputs
Saved to `outputs/transmission/` (or a user-specified output folder) in a consistent schema for a downstream epidemiology summary or visualisation skill:

- **`summary.csv`**: Tidy snapshot table (one row per metric, or per `region` × metric if stratified) with columns:
  - `region`, `target_date`, `measure`, `estimate_formatted`, `median`, `mean`, `sd`, `lower_90`, `lower_50`, `lower_20`, `upper_20`, `upper_50`, `upper_90`, `unit`, `notes`
  - Includes at minimum: `R`, `growth_rate`, `doubling_time`, `prob_growing` ($P(R_t > 1)$), `prob_control` ($P(R_t \le 1)$), `expected_change`, `infections`, and `reported_cases`.
- **`timeseries.csv`**: Tidy daily time series with columns:
  - `region`, `date`, `variable` (`R`, `growth_rate`, `doubling_time`, `infections`, `reported_cases`), `type` (`estimate`, `estimate based on partial data`, `forecast`), `mean`, `sd`, `median`, `lower_90`, `lower_50`, `lower_20`, `upper_20`, `upper_50`, `upper_90`, `observed_confirm`.
- **`metadata.json`**: Lightweight handoff manifest linking to `calibration_dir` (`epinow_fit.rds` and its calibration `metadata.json`) and recording transmission-extraction settings (`target_date`, `CrIs`, `reused_cached_fit`).
- **`extract_transmission.R`**: Reproducible R script that generates `summary.csv` and `timeseries.csv` from `epinow_fit.rds`.

**Must be reported alongside the files**:
- Whether an existing calibrated `EpiNow2` fit was reused or `calibrate-epinow2` ran a new calibration (with a link to the calibration metadata for full provenance and diagnostics).
- Latest snapshot estimates ($R_t$, $r_t$, doubling/halving time, $P(R_t > 1)$, estimated daily infections) with credible intervals, highlighting partial-data uncertainty in the most recent days.

## Success criteria
- `outputs/transmission/` (or the target directory) contains non-empty `summary.csv`, `timeseries.csv`, `metadata.json`, and `extract_transmission.R`.
- `metadata.json` references the upstream calibrated fit (`calibration_dir`) and records `target_date` and whether the fit was reused.
- `summary.csv` and `timeseries.csv` contain finite, internally consistent estimates for `R`, `growth_rate`, `infections`, and `reported_cases` with ordered credible intervals (`lower_90 <= lower_50 <= lower_20 <= median <= upper_20 <= upper_50 <= upper_90`), and `doubling_time` CrIs properly set to `NA` and flagged whenever `growth_rate` spans zero.
- Re-running `estimate-transmission` when a matching calibrated fit already exists in `outputs/epinow2/` extracts outputs directly without re-running calibration.

## Limitations and human review
- **Known limits and assumptions**:
  - Inherits all model assumptions and caveats documented in `EpiNow2` and recorded by `calibrate-epinow2`.
  - $R_t$ is sensitive to the assumed generation time (whereas $r_t$ is less sensitive), and doubling/halving time is unstable near $r_t \approx 0$ so should always be interpreted alongside $r_t$ and $P(R_t > 1)$.
- **What a person must check before using the output**:
  - Review the upstream `calibrate-epinow2` provenance and caveats before sharing transmission estimates.
  - Distinguish well-informed historical `estimate` dates from more uncertain recent `estimate based on partial data` and `forecast` dates before communicating trends to decision-makers.
