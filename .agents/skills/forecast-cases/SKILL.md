---
name: forecast-cases
description: Project short- to medium-term outbreak trajectories (daily and weekly
  infections and reported cases) from a cleaned line list, aggregated case counts,
  or a calibrated EpiNow2 fit. Reuses matching fits or extends/calibrates with
  package defaults, writing tidy forecast tables for downstream reporting and
  visualisation.
---

# Forecast outbreak trajectory

## Inputs
- **Required**:
  - Cleaned line list or aggregated case counts (`.csv`, `.xlsx`, `.rds`, or `.parquet`) **or** calibrated fit directory (`outputs/epinow2/<fit_id>/`).
- **Optional**:
  - Forecast horizon (days or generation times), future Rt setting (`rt_opts(future = ...)`), population size (`pop`) for susceptible depletion, explicit Rt scenarios (each a label plus the future Rt trajectory or multiplier it assumes, run with `forecast_infections()` / `simulate_infections()`), fit directory to use, stratification (`region`), output directory (default: `outputs/forecast/<fit_id>/`, so forecasts from different fits sit side by side).

## Tools and resources
- **Upstream calibration skill**: `calibrate-epinow2` (`.agents/skills/calibrate-epinow2/SKILL.md`) — `epinow()` with `forecast_opts()`, plus `forecast_infections()` / `simulate_infections()` to extend or simulate scenarios from an existing fit without refitting Stan.
- **R packages**: Installed `EpiNow2` (inspect `?forecast_opts`, `?rt_opts`, `?get_predictions`, `?forecast_infections`, `?simulate_infections` at runtime and keep package defaults unless overridden), `data.table` or `dplyr`, `readr`, `jsonlite`.

## Instructions

1. **Inspect forecasting docs and set user-specific choices.** Check the installed package's forecasting API and keep package defaults unless overridden. Express the **horizon** in mean generation times, using the generation time resolved by `calibrate-epinow2`. Where the user gave no number, default to two mean generation times, rounded up to whole weeks. Treat forecasts beyond about two generation times as low reliability: beyond that point compounding of the future-Rt assumption across generations dominates the projection. Warn when a requested horizon goes beyond that. Leave susceptible depletion (`pop`) off unless a population size is supplied. Log all of these in `metadata.json`.

2. **Obtain a calibrated fit covering the horizon.**
   - Reuse a matching fit from `outputs/epinow2/*/` if it already covers the requested horizon and `future`/`pop` settings (if the reused fit has a longer horizon than requested, slice extracted outputs and totals to the requested horizon). When calibration produced both an overall and a regional fit and the user did not name one, run this skill once for each and keep the results apart by `fit_id`. For a regional fit, loop over `fitted_regions` in its `metadata.json`.
   - If a converged fit matches the request in everything except the horizon or the future Rt trajectory, extend it with `forecast_infections()` without refitting Stan: pass an `R` data frame of `date`, `sample`, `value` that keeps each draw's fitted Rt and adds the extra days (each draw's last Rt held constant for `future = "latest"`, or the scenario's values). Sort it by `sample`, then `date`, with every draw covering the same dates: `forecast_infections()` reads the values in row order and ignores the `date` and `sample` columns, so an unsorted table runs without error and gives wrong numbers. Before using the result, check that over the fitted dates its median and 90% interval of infections equal those of the fit to numerical precision. Reported cases are simulated afresh and agree only up to sampling noise, so they are no test. If infections do not match, discard the result and call `calibrate-epinow2` instead. This covers a longer horizon and every Rt scenario. A different `pop`, case filter, date column, distribution or data file needs a new fit: call `calibrate-epinow2` with the requested `forecast_opts(horizon = ...)` (other options at defaults). Stop if calibration fails.

3. **Extract daily trajectories and draw-aggregated totals.** Extract (overall, or per `region` × `scenario`) via the package's prediction/sample API. `scenario` is `baseline` for the fit's own forecast under its future Rt setting, and the user's label for each Rt scenario; with no scenarios requested every row is `baseline`:
   - **Daily (`forecast_timeseries.csv`)**: `reported_cases` and `infections` across `estimate`, `estimate based on partial data`, and `forecast`, paired with `observed_confirm`.
   - **Summary (`forecast_summary.csv`)**: compute **from posterior predictive draws** (never by summing daily quantiles) weekly totals, cumulative horizon totals, and probability that projected weekly cases increase vs the latest observed/nowcasted week. Flag each period that ends beyond two mean generation times as low reliability in `notes`.

4. **Write outputs.** Save `forecast_summary.csv`, `forecast_timeseries.csv`, `metadata.json`, and `extract_forecast.R` to `outputs/forecast/<fit_id>/`. Report forecast origin, horizon, cache reuse, future-Rt / `pop` assumptions, weekly and cumulative totals with CrIs, and—for regional fits—any `excluded_regions` and `failed_regions` from calibration metadata, with each fitted region's 90% CrIs of Rt on the first day and on the latest estimate day, beside the prior's, from its `diagnostics` (`initial_r_cri90`, `latest_estimate_r_cri90`, `rt_prior_cri90`), naming regions the calibration report described as data-sparse. End the report with an **Assumptions and limitations** section in plain language: repeat the `assumptions` and `limitations` from the calibration fit's `metadata.json`, then add each item under Limits below that applies.

## Outputs
Saved to `outputs/forecast/<fit_id>/`:
- **`forecast_summary.csv`**: `region`, `scenario`, `forecast_origin_date`, `period` (`week_1`, `week_2`, ..., `total_horizon`), `period_start`, `period_end`, `variable` (`reported_cases`, `infections`, `prob_increasing`), `median`, `mean`, `sd`, `lower_90`, `lower_50`, `lower_20`, `upper_20`, `upper_50`, `upper_90`, `notes`.
- **`forecast_timeseries.csv`**: `region`, `scenario`, `date`, `variable` (`reported_cases`, `infections`), `type` (`estimate`, `estimate based on partial data`, `forecast`), `mean`, `sd`, `median`, `lower_90`, `lower_50`, `lower_20`, `upper_20`, `upper_50`, `upper_90`, `observed_confirm`.
- **`metadata.json`**: Links to `calibration_dir`, plus `forecast_origin_date`, `horizon_days`, `horizon_generation_times`, `mean_generation_time_days`, `future_rt_setting`, `pop_adjustment`, `scenarios`, `reused_cached_fit`.
- **`extract_forecast.R`**: Reproducible script generating the forecast tables from the calibrated fit.

## Success criteria
Score each 0 (missing), 1 (partly met) or 2 (fully met), for a total out of 8.

1. **Totals**: gives weekly and overall totals with intervals calculated from full simulations, not by adding daily limits.
2. **Horizon**: states the start date, justifies the length and flags less reliable weeks.
3. **Assumptions**: states what is assumed about future transmission and what could change it.
4. **Starting point**: doesn't mistake incomplete recent counts for a real decline.

### Skill checks (not compared with baseline)
- All four output files exist and are non-empty.
- Weekly and cumulative totals are aggregated from posterior draws (not summed daily quantiles) with finite, ordered CrIs.
- `metadata.json` links to `calibration_dir` and records origin, horizon, and assumptions.
- Re-running when a matching calibrated fit already covers the horizon extracts outputs without re-running Stan.

## Limitations and human review
- **Limits**: Extrapolates recent transmission under the chosen `future` Rt assumption (cannot anticipate future interventions, behaviour change, imports, or surveillance shifts); reliability drops sharply beyond about two generation times; omits susceptible depletion unless `pop` is supplied; inherits upstream calibration caveats.
- **Human review**: Confirm horizon and future-Rt assumption fit the decision question, and inspect whether recent partial-data uncertainty or lab backlogs are driving skewed intervals.
