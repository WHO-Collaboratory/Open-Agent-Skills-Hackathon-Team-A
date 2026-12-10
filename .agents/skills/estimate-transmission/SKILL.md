---
name: estimate-transmission
description: Estimate outbreak transmission dynamics (Rt, growth rate, doubling/halving
  time, probability of growth, and estimated infections) from a cleaned line list using
  a calibrated renewal-equation model. Reuses an existing calibrated fit when valid, or
  routes to calibrate-epinowcast (when epinowcast + cmdstanr + CmdStan are installed and
  joint nowcasting/Rt is warranted) or calibrate-epinow2 (CRAN rstan fallback with
  nowcast-cases), then writes tidy summaries and time series for a downstream
  epidemiology summary or visualisation skill.
---

# Estimate outbreak transmission

## Inputs
- **Required**:
  - A cleaned line list file (e.g., `.csv`, `.xlsx`, `.rds`, or `.parquet`) **or** the path to an existing calibrated model directory (`outputs/epinowcast/` or `outputs/epinow2/` containing the saved fit `.rds` and `metadata.json`).
- **Optional**:
  - Preferred calibration backend (`"auto"` default, `"epinowcast"`, or `"epinow2"`).
  - Target date for the snapshot summary (default: latest observation date in the fitted model).
  - Calibration directory to check for an existing fit (default: check `outputs/epinowcast/` and `outputs/epinow2/`).
  - Target output directory for transmission summaries (default: `outputs/transmission/`).
  - Any epidemiological or scoping preferences to forward to the calibration skill if calibration is needed (case inclusion, date columns, distributions, fitting window, regional stratification, intervention breakpoints, credible interval levels).

## Tools and resources
- **Upstream calibration skills (routed automatically based on existing fits, evidence of right-truncation, and installed toolchain)**:
  - `calibrate-epinowcast` (`.agents/skills/calibrate-epinowcast/SKILL.md`) — joint nowcasting + $R_t$ estimation via `epinowcast`; preferred **only when there is clear evidence of right-truncation** (especially with time-varying or day-of-week reporting delays) and `epinowcast` + `cmdstanr` + CmdStan are installed, trading off fixed generation-time/latent-delay PMFs for joint nowcasting.
  - `calibrate-epinow2` (`.agents/skills/calibrate-epinow2/SKILL.md`) — CRAN `EpiNow2` (`cmdstanr` or pre-compiled `rstan`), default when there is no meaningful right-truncation (so generation-time and incubation uncertainty are fully propagated), when CmdStan/`epinowcast` is unavailable, or as fallback on `epinowcast` failure.
- **R packages**:
  - Matching package for the calibrated fit (`EpiNow2` or `epinowcast`; inspect its summary and extraction methods at runtime before writing extraction code).
  - `data.table` or `dplyr`, `readr`, `jsonlite`, `digest`.

## Instructions

1. **Obtain a calibrated model fit (reuse existing fit or route to the appropriate calibration skill).**
   - First check existing calibration directories (`outputs/epinowcast/` and `outputs/epinow2/`, or a user-specified calibration directory) for a saved fit (`epinowcast_fit.rds` or `epinow_fit.rds`) and `metadata.json` matching the requested line list and settings. If a valid matching fit exists, reuse it without refitting.
   - Otherwise, select and invoke the upstream calibration skill:
     - If the user explicitly requested `"epinowcast"` or `"epinow2"`, use that skill.
     - Under `"auto"` (default): prefer **`calibrate-epinowcast`** **only if** (a) there is clear evidence of right-truncation in the modelled series (non-trivial reporting/confirmation delays affecting recent dates — especially if delays appear time-varying or day-of-week structured) **and** (b) `epinowcast`, `cmdstanr`, and a working CmdStan toolchain are installed (`requireNamespace("epinowcast", quietly = TRUE) && requireNamespace("cmdstanr", quietly = TRUE) && !is.null(tryCatch(cmdstanr::cmdstan_version(), error = function(e) NULL))`). Otherwise prefer **`calibrate-epinow2`** (which propagates uncertainty in generation time and incubation/delay distributions, and uses `nowcast-cases` if right-truncation is present without an `epinowcast` toolchain).
     - **Fallback on `epinowcast` failure**: if `calibrate-epinowcast` fails for any technical, compilation, runtime, or sampling reason after passing the toolchain check, log the exact error and fall back to **`calibrate-epinow2`** (do **not** fall back if `calibrate-epinowcast` stopped for an epidemiological suitability reason such as import dominance or unusable data).
   - Stop if the selected (and any fallback) calibration skill stops without producing a usable fit.

2. **Inspect the installed package's summary and extraction API.**
   - For an `EpiNow2` fit: check `packageVersion("EpiNow2")` and the exact signatures of `summary.epinow`, `report_summary`, and sample/prediction extractors (`get_samples()`, `get_predictions()`, or `fit$estimates` depending on the installed CRAN release).
   - For an `epinowcast` fit: check `packageVersion("epinowcast")` and the exact signatures of `summary.epinowcast()` / posterior draw extractors for $R_t$, growth rate, latent infections, and nowcasted reported cases.

3. **Extract transmission summaries and daily time series.**
   - Load the calibrated fit (`epinow_fit.rds` or `epinowcast_fit.rds`) and its `metadata.json`, and extract (overall, or per `region` if stratified) into the same backend-agnostic schema:
     - **Effective reproduction number ($R_t$)**: median, mean, SD, and credible intervals (default 20%, 50%, 90% CrIs) for both the target-date snapshot and the daily time series.
     - **Exponential growth rate ($r_t$, per day)**: median, mean, SD, and CrIs (snapshot and daily time series).
     - **Doubling / halving time (days)**: $\ln(2) / r_t$ (positive = doubling time, negative = halving time). When $r_t$ does not cross zero, remember that inverting $r_t$ reverses credible interval bounds (`lower` of $r_t$ maps to `upper` of doubling time). Whenever a credible interval of $r_t$ crosses zero (spanning an asymptote), set the corresponding `doubling_time` CrI bounds to `NA` and explicitly flag it in `notes` rather than reporting misleading inverted bounds.
     - **Probability of growth / control**: $P(R_t > 1)$ and $P(R_t \le 1)$ computed from posterior $R_t$ samples at the target date, together with the expected-change category (`Increasing`, `Likely increasing`, `Stable`, `Likely decreasing`, `Decreasing`, matching `EpiNow2::map_prob_change()` thresholds).
     - **Estimated daily infections and expected reported cases**: nowcast (`estimate`, `estimate based on partial data`) and short-term `forecast` trajectories (where available from the calibrated model) paired with observed daily case counts (`observed_confirm`).

4. **Write standardised outputs for downstream summary and visualisation skills.**
   - Write `summary.csv`, `timeseries.csv`, and a lightweight `metadata.json` (linking to `calibration_dir`, `calibration_engine` [`epinowcast` or `epinow2`], `target_date`, `CrIs`, and `reused_cached_fit`) into `outputs/transmission/` (or the user-specified output folder).
   - Save the extraction script `extract_transmission.R` in the same folder so outputs are reproducible from the calibrated fit.
   - Report which calibration backend was used (and whether a cached fit was reused), the key latest transmission metrics with credible intervals, a pointer to the calibration metadata, and the output file paths.

## Outputs
Saved to `outputs/transmission/` (or a user-specified output folder) in a consistent, backend-agnostic schema for a downstream epidemiology summary or visualisation skill:

- **`summary.csv`**: Tidy snapshot table (one row per metric, or per `region` × metric if stratified) with columns:
  - `region`, `target_date`, `measure`, `estimate_formatted`, `median`, `mean`, `sd`, `lower_90`, `lower_50`, `lower_20`, `upper_20`, `upper_50`, `upper_90`, `unit`, `notes`
  - Includes at minimum: `R`, `growth_rate`, `doubling_time`, `prob_growing` ($P(R_t > 1)$), `prob_control` ($P(R_t \le 1)$), `expected_change`, `infections`, and `reported_cases`.
- **`timeseries.csv`**: Tidy daily time series with columns:
  - `region`, `date`, `variable` (`R`, `growth_rate`, `doubling_time`, `infections`, `reported_cases`), `type` (`estimate`, `estimate based on partial data`, `forecast`), `mean`, `sd`, `median`, `lower_90`, `lower_50`, `lower_20`, `upper_20`, `upper_50`, `upper_90`, `observed_confirm`.
- **`metadata.json`**: Lightweight handoff manifest linking to `calibration_dir` and `calibration_engine` (`epinowcast` or `epinow2`) and recording transmission-extraction settings (`target_date`, `CrIs`, `reused_cached_fit`).
- **`extract_transmission.R`**: Reproducible R script that generates `summary.csv` and `timeseries.csv` from the calibrated fit.

**Must be reported alongside the files**:
- Which calibration backend (`calibrate-epinowcast` or `calibrate-epinow2`) was used and whether an existing calibrated fit was reused (with a link to the calibration metadata for full provenance and diagnostics).
- Latest snapshot estimates ($R_t$, $r_t$, doubling/halving time, $P(R_t > 1)$, estimated daily infections) with credible intervals, highlighting partial-data uncertainty in the most recent days.

## Success criteria
- `outputs/transmission/` (or the target directory) contains non-empty `summary.csv`, `timeseries.csv`, `metadata.json`, and `extract_transmission.R`.
- `metadata.json` references the upstream calibrated fit (`calibration_dir` and `calibration_engine`) and records `target_date` and whether the fit was reused.
- `summary.csv` and `timeseries.csv` contain finite, internally consistent estimates for `R`, `growth_rate`, `infections`, and `reported_cases` with ordered credible intervals (`lower_90 <= lower_50 <= lower_20 <= median <= upper_20 <= upper_50 <= upper_90`), and `doubling_time` CrIs properly set to `NA` and flagged whenever `growth_rate` spans zero.
- Re-running `estimate-transmission` when a matching calibrated fit already exists extracts outputs directly without re-running calibration.

## Limitations and human review
- **Known limits and assumptions**:
  - Inherits all model assumptions and caveats documented in the chosen calibration engine (`epinowcast` or `EpiNow2`) and recorded by its calibration skill.
  - $R_t$ is sensitive to the assumed generation time (whereas $r_t$ is less sensitive), and doubling/halving time is unstable near $r_t \approx 0$ so should always be interpreted alongside $r_t$ and $P(R_t > 1)$.
- **What a person must check before using the output**:
  - Review the upstream calibration provenance and caveats before sharing transmission estimates.
  - Distinguish well-informed historical `estimate` dates from more uncertain recent `estimate based on partial data` and `forecast` dates before communicating trends to decision-makers.
