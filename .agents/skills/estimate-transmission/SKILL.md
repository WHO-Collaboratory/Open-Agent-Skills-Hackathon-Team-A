---
name: estimate-transmission
description: Estimate outbreak transmission dynamics (Rt, growth rate, doubling/halving
  time, probability of growth, and estimated infections) from a cleaned line list or
  calibrated renewal-equation fit. Reuses an existing fit or routes to
  calibrate-epinowcast / calibrate-epinow2, writing tidy outputs for downstream
  summary and visualisation skills.
---

# Estimate outbreak transmission

## Inputs
- **Required**:
  - Cleaned line list (`.csv`, `.xlsx`, `.rds`, or `.parquet`) **or** calibrated fit directory (`outputs/epinowcast/` or `outputs/epinow2/`).
- **Optional**:
  - Preferred calibration backend (`"auto"`, `"epinowcast"`, `"epinow2"`), target snapshot date (default: latest observation date), calibration directory, output directory (default: `outputs/transmission/`).
  - `intervention_dates` (with optional labels) — context only: forwarded to calibration if a breakpoint is requested and saved in `metadata.json` for plot annotation (use `estimate-intervention-impact` to evaluate impact).
  - Any calibration preferences to forward (case filter, date columns, distributions, fitting window, stratification, CrIs).

## Tools and resources
- **Upstream calibration skills**:
  - `calibrate-epinowcast` (`.agents/skills/calibrate-epinowcast/SKILL.md`) — preferred **only** when there is clear right-truncation and `epinowcast` + `cmdstanr` + CmdStan are installed.
  - `calibrate-epinow2` (`.agents/skills/calibrate-epinow2/SKILL.md`) — default when right-truncation is absent (propagates delay uncertainty), when CmdStan/`epinowcast` is unavailable, or as fallback on `epinowcast` failure.
- **R packages**: Installed `EpiNow2` or `epinowcast` (inspect summary/sample APIs at runtime), `data.table` or `dplyr`, `readr`, `jsonlite`.

## Instructions

1. **Obtain a calibrated fit.**
   - Check `outputs/epinowcast/` and `outputs/epinow2/` (or a specified calibration directory) for a matching fit and `metadata.json`; reuse if valid.
   - Otherwise route (forwarding any `intervention_dates` and preferences): under `"auto"`, call **`calibrate-epinowcast`** only if there is clear right-truncation and `epinowcast` + `cmdstanr` + `cmdstanr::cmdstan_version()` all work; else call **`calibrate-epinow2`**. If `calibrate-epinowcast` fails for any technical/compilation/runtime/sampling reason, log the error and fall back to `calibrate-epinow2` (do not fall back past epidemiological suitability stops such as import dominance). Stop if no usable fit is produced.

2. **Inspect the package's extraction API.** Check `packageVersion()` and exact summary/sample/prediction methods for the calibrated engine so extraction uses zero deprecated calls.

3. **Extract transmission summaries and daily trajectories.** Load the fit and extract (overall, or per `region` if stratified) using the model's CrI levels:
   - **Effective reproduction number ($R_t$)** and **exponential growth rate ($r_t$, per day)**: snapshot and daily time series.
   - **Doubling / halving time (days)**: $\ln(2) / r_t$ (positive = doubling, negative = halving). Inverting $r_t$ reverses CrI bounds when $r_t$ does not cross zero; whenever a CrI of $r_t$ crosses zero, set the corresponding `doubling_time` CrI bounds to `NA` and flag it in `notes`.
   - **Probability of growth / control**: $P(R_t > 1)$ and $P(R_t \le 1)$ from target-date posterior $R_t$ samples, plus the expected-change category (e.g. `EpiNow2::map_prob_change()`).
   - **Estimated daily infections & reported cases**: `estimate`, `estimate based on partial data`, and `forecast` trajectories paired with `observed_confirm`.

4. **Write outputs.** Save `summary.csv`, `timeseries.csv`, lightweight `metadata.json`, and reproducible `extract_transmission.R` to `outputs/transmission/`. Report the backend used, cache reuse, pointer to calibration metadata, and latest metrics with CrIs (highlighting partial-data uncertainty).

## Outputs
Saved to `outputs/transmission/`:
- **`summary.csv`**: `region`, `target_date`, `measure` (`R`, `growth_rate`, `doubling_time`, `prob_growing`, `prob_control`, `expected_change`, `infections`, `reported_cases`), `estimate_formatted`, `median`, `mean`, `sd`, `lower_90`, `lower_50`, `lower_20`, `upper_20`, `upper_50`, `upper_90`, `unit`, `notes`.
- **`timeseries.csv`**: `region`, `date`, `variable` (`R`, `growth_rate`, `doubling_time`, `infections`, `reported_cases`), `type` (`estimate`, `estimate based on partial data`, `forecast`), `mean`, `sd`, `median`, `lower_90`, `lower_50`, `lower_20`, `upper_20`, `upper_50`, `upper_90`, `observed_confirm`.
- **`metadata.json`**: Links to `calibration_dir` and `calibration_engine` (`epinowcast` or `epinow2`), plus `target_date`, `CrIs`, `reused_cached_fit`, and any `intervention_dates` (date, label, `modelled_as_breakpoint`) for plot annotation.
- **`extract_transmission.R`**: Reproducible script generating the CSVs from the calibrated fit.

## Success criteria
- All four output files exist and are non-empty.
- `metadata.json` links to `calibration_dir` and `calibration_engine` and records `target_date` and cache reuse.
- `summary.csv` and `timeseries.csv` have finite, ordered CrIs, with `doubling_time` CrIs set to `NA` and flagged whenever `growth_rate` spans zero.
- Re-running when a matching calibrated fit exists extracts outputs without re-running calibration.

## Limitations and human review
- **Limits**: Inherits upstream calibration assumptions; $R_t$ is sensitive to generation time (report alongside $r_t$); doubling/halving time is unstable near $r_t \approx 0$.
- **Human review**: Check upstream calibration provenance/caveats and distinguish historical `estimate` dates from uncertain `estimate based on partial data` and `forecast` dates before sharing.
