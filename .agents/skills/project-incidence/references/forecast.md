# Module B — forecast: projecting infections and reported cases

Projects daily and weekly infections and reported cases forward from the
calibrated fit's posterior-predictive draws.

## Procedure

1. **Inspect forecasting docs and set choices.** Check the installed
   package's forecasting API (`?forecast_opts`, `?rt_opts`,
   `?get_predictions`, `?forecast_infections`, `?simulate_infections`) and
   keep package defaults unless overridden. Express the **horizon** in mean
   generation times, using the generation time recorded in the fit's
   metadata. Where the user gave no number, **default to two mean
   generation times, rounded up to whole weeks**. Treat forecasts beyond
   about two generation times as low reliability: beyond that point
   compounding of the future-Rt assumption across generations dominates the
   projection; warn when a requested horizon goes beyond it. Susceptible
   depletion follows the fit's `pop` metadata (off when `pop` is null).
   Log all of these in `metadata.json`.
2. **Obtain a fit covering the horizon.**
   - Reuse the matching cached fit if it already covers the requested
     horizon and its `future_rt_setting`/`pop` match the request (if the
     reused fit has a longer horizon, slice extracted outputs and totals
     to the requested horizon).
   - If the matching fit has a **shorter horizon**, or a **scenario** is
     requested, extend it with `forecast_infections()` — see "When
     `forecast_infections()` applies" below — without refitting Stan.
   - Otherwise route to `model-transmission` for a calibration with the
     requested `forecast_opts(horizon = ...)`. Stop if it fails. Never
     refit here.
3. **Extract daily trajectories and draw-aggregated totals** (overall, or
   per `region` × `scenario`) via the package's prediction/sample API:
   - **Daily** (`forecast_timeseries.csv`): `reported_cases` and
     `infections` across `estimate`, `estimate based on partial data`, and
     `forecast`, paired with `observed_confirm`.
   - **Summary** (`forecast_summary.csv`): compute **from posterior
     predictive draws (never by summing daily quantiles)** the weekly
     totals, cumulative horizon totals, and the probability that projected
     weekly cases increase vs the latest observed/nowcasted week. Flag
     each period that ends beyond two mean generation times as low
     reliability in `notes`.

## When `forecast_infections()` applies

Use `forecast_infections()` (or `simulate_infections()`, per the installed
API) **only** to extend an existing converged fit — same data, same
settings — to a longer horizon or an alternative future-Rt scenario, by
simulating forward from its posterior draws without re-running Stan. It
does **not** apply when the data fingerprint, case filter, distributions or
stratification differ from the cached fit (that is a new calibration →
`model-transmission`), or when the installed version does not export a
working equivalent (then route to `model-transmission` for a longer-horizon
refit and say so).

## The `scenario` column — defined

`scenario` labels the future-Rt assumption behind each row:

- `central` — the fit's own `future_rt_setting` from the calibration
  metadata. This is the only scenario unless the user asks for more.
- One extra value per **user-requested** scenario (an explicit future Rt
  value or named assumption, e.g. `rt_1.0`, `rt_minus_20pct`), simulated
  with `forecast_infections()` / `simulate_infections()` from the same
  fit. Each scenario's definition is recorded in `metadata.json` under
  `scenarios` (label → assumption).

No scenario requested → the column still appears, constant `central`, so
the schema is stable for `epi-figures`.

## Output schemas

Saved to `outputs/modelling/incidence/<fit_id>/`:

- **`forecast_summary.csv`**: `region`, `scenario`,
  `forecast_origin_date`, `period` (`week_1`, `week_2`, ...,
  `total_horizon`), `period_start`, `period_end`, `variable`
  (`reported_cases`, `infections`, `prob_increasing`), `median`, `mean`,
  `sd`, `lower_90`, `lower_50`, `lower_20`, `upper_20`, `upper_50`,
  `upper_90`, `notes`.
- **`forecast_timeseries.csv`**: `region`, `scenario`, `date`, `variable`
  (`reported_cases`, `infections`), `type` (`estimate`, `estimate based on
  partial data`, `forecast`), `mean`, `sd`, `median`, `lower_90`,
  `lower_50`, `lower_20`, `upper_20`, `upper_50`, `upper_90`,
  `observed_confirm`.
- **`extract_forecast.R`**: reproducible script generating the forecast
  tables from the calibrated fit.
- `metadata.json` records `calibration_dir`, `forecast_origin_date`,
  `horizon_days`, `horizon_generation_times`,
  `mean_generation_time_days`, `future_rt_setting`, `pop_adjustment`,
  `scenarios`, `reused_cached_fit`.

Report forecast origin, horizon, cache reuse, future-Rt / `pop`
assumptions, and weekly and cumulative totals with CrIs.
