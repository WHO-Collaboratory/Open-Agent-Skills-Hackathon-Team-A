---
name: forecast-cases
description: Project short- to medium-term outbreak trajectories (daily and weekly
  infections and reported cases) from a cleaned line list or calibrated
  EpiNow2/epinowcast fit. Reuses matching fits or extends/calibrates with package
  defaults, writing tidy forecast tables for downstream reporting and visualisation.
---

# Forecast outbreak trajectory

## Inputs
- **Required**:
  - Cleaned line list (`.csv`, `.xlsx`, `.rds`, or `.parquet`) **or** calibrated fit directory (`outputs/epinow2/` or `outputs/epinowcast/`).
- **Optional**:
  - Forecast horizon in days, future $R_t$ setting (`rt_opts(future = ...)`), population size (`pop`) for susceptible depletion, explicit $R_t$ scenarios (`forecast_infections()` / `simulate_infections()`), optional secondary outcomes (`estimate_secondary()` / `forecast_secondary()`), preferred backend (`"auto"`, `"epinow2"`, `"epinowcast"`), calibration directory, stratification (`region`), output directory (default: `outputs/forecast/`).

## Tools and resources
- **Upstream calibration skills**:
  - `calibrate-epinow2` (`.agents/skills/calibrate-epinow2/SKILL.md`) — primary forecasting engine (`epinow()` with `forecast_opts()`, plus `forecast_infections()` / `simulate_infections()` to extend or simulate scenarios from an existing fit without refitting Stan).
  - `calibrate-epinowcast` (`.agents/skills/calibrate-epinowcast/SKILL.md`) — reusable if a matching fit already covers the requested horizon; otherwise route to `calibrate-epinow2`.
- **R packages**: Installed `EpiNow2` (and `epinowcast` if reusing its fit; inspect `?forecast_opts`, `?rt_opts`, `?get_predictions`, `?forecast_infections`, `?simulate_infections` at runtime and keep package defaults unless overridden), `data.table` or `dplyr`, `readr`, `jsonlite`.

## Instructions

1. **Inspect forecasting docs and confirm user-specific choices.** Check the installed package's forecasting API and keep package defaults unless overridden. Confirm only what the package cannot infer: exact **horizon** if the user asked for *"coming weeks"* without a number (warn that reliability degrades beyond ~2–4 weeks), and whether to include susceptible depletion (`pop`) if population size is known and cumulative attack rate is non-negligible.

2. **Obtain a calibrated fit covering the horizon.**
   - Reuse a matching fit from `outputs/epinow2/` or `outputs/epinowcast/` if it already covers the requested horizon and `future`/`pop` settings.
   - If an `EpiNow2` fit exists with a shorter horizon (or for scenarios), use `forecast_infections()` if applicable without refitting Stan; otherwise call `calibrate-epinow2` with the requested `forecast_opts(horizon = ...)` (other options at defaults). Stop if calibration fails.

3. **Extract daily trajectories and draw-aggregated totals.** Extract (overall, or per `region` × `scenario`) via the package's prediction/sample API:
   - **Daily (`forecast_timeseries.csv`)**: `reported_cases` and `infections` across `estimate`, `estimate based on partial data`, and `forecast`, paired with `observed_confirm`.
   - **Summary (`forecast_summary.csv`)**: compute **from posterior predictive draws** (never by summing daily quantiles) weekly totals, cumulative horizon totals, and probability that projected weekly cases increase vs the latest observed/nowcasted week.

4. **Write outputs.** Save `forecast_summary.csv`, `forecast_timeseries.csv`, `metadata.json`, and `extract_forecast.R` to `outputs/forecast/`. Report forecast origin, horizon, backend, cache reuse, future-$R_t$ / `pop` assumptions, weekly and cumulative totals with CrIs, and caveats.

## Outputs
Saved to `outputs/forecast/`:
- **`forecast_summary.csv`**: `region`, `scenario`, `forecast_origin_date`, `period` (`week_1`, `week_2`, ..., `total_horizon`), `period_start`, `period_end`, `variable` (`reported_cases`, `infections`, `prob_increasing`), `median`, `mean`, `sd`, `lower_90`, `lower_50`, `lower_20`, `upper_20`, `upper_50`, `upper_90`, `notes`.
- **`forecast_timeseries.csv`**: `region`, `scenario`, `date`, `variable` (`reported_cases`, `infections`), `type` (`estimate`, `estimate based on partial data`, `forecast`), `mean`, `sd`, `median`, `lower_90`, `lower_50`, `lower_20`, `upper_20`, `upper_50`, `upper_90`, `observed_confirm`.
- **`metadata.json`**: Links to `calibration_dir` and `calibration_engine`, plus `forecast_origin_date`, `horizon_days`, `future_rt_setting`, `pop_adjustment`, `scenarios`, `reused_cached_fit`.
- **`extract_forecast.R`**: Reproducible script generating the forecast tables from the calibrated fit.

## Success criteria
- All four output files exist and are non-empty.
- Weekly and cumulative totals are aggregated from posterior draws (not summed daily quantiles) with finite, ordered CrIs.
- `metadata.json` links to `calibration_dir` and `calibration_engine` and records origin, horizon, and assumptions.
- Re-running when a matching calibrated fit already covers the horizon extracts outputs without re-running Stan.

## Limitations and human review
- **Limits**: Extrapolates recent transmission under the chosen `future` $R_t$ assumption (cannot anticipate future interventions, behaviour change, imports, or surveillance shifts); reliability drops sharply beyond ~2–4 weeks; omits susceptible depletion unless `pop` is supplied; inherits upstream calibration caveats.
- **Human review**: Confirm horizon and future-$R_t$ assumption fit the decision question, and inspect whether recent partial-data uncertainty or lab backlogs are driving skewed intervals.
