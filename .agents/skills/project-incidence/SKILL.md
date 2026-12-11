---
name: project-incidence
description: "Answers how many cases there are now and in the coming weeks: nowcasts recent right-truncated case counts (adjusting for reporting or confirmation delay) and projects daily and weekly infections and reported cases forward from the shared calibrated EpiNow2 fit. Use when asked for a nowcast, reporting-delay-adjusted recent case counts, a forecast or projection, the expected cases in the next weeks, or the outbreak trajectory."
compatibility: R
---

# Project incidence — "How many cases now, and next?"

Two modules that correct and extend the same incidence series from the same
calibrated fit. **Module A (nowcast)** adjusts the most recent counts for
reporting right-truncation. **Module B (forecast)** projects infections and
reported cases over the coming weeks from posterior-predictive draws.

**Cache rule, non-negotiable:** both modules read the C6 fit cache
(`outputs/modelling/cache/epinow2/<fit_id>/`), matching on the metadata —
fingerprint, case filter, date column, stratification, distributions,
`future_rt_setting`, `pop`. If no fit matches, or the data fingerprint is
stale, **say so and route to `model-transmission`** — never refit a
transmission model here, and never fit divergently from the cached one.

## Inputs
- **Required**:
  - A calibrated fit in `outputs/modelling/cache/epinow2/<fit_id>/` with
    `converged: true` (for the forecast; the nowcast can also run from the
    truncation delay alone), **or** the cleaned line list for building
    nowcast snapshots/reporting triangles.
- **Optional**:
  - Target/extract date, nowcast engine (`EpiNow2::estimate_truncation` or
    `baselinenowcast`), forecast horizon (days or generation times), named
    future-Rt scenarios, stratification (`region`), fit directory to use,
    and package option overrides.

## Tools and resources
- **Upstream skills** (by name): `model-transmission` (owns the fit cache);
  `estimate-delays` (owns the delay cache
  `outputs/modelling/cache/delays/<delay_id>/` — truncation artefacts are
  fitted **once** and live there, see `references/nowcast.md`).
- **R packages**: `EpiNow2` (CRAN binary; `cmdstanr` if configured, else
  pre-compiled `rstan`), `baselinenowcast` (pure R, CRAN, no toolchain),
  `data.table` or `dplyr`, `readxl` / `readr`, `jsonlite`, `digest`.
- **Bundled references**:
  - `references/nowcast.md` — Module A procedure, engines, truncation-
    artefact reuse with `estimate-delays`, output schema. Read before
    nowcasting.
  - `references/forecast.md` — Module B procedure, horizon rule, scenario
    definition, draw-aggregation rule, output schemas. Read before
    forecasting.

## Instructions

1. **Locate the fit.** Read `outputs/modelling/cache/epinow2/*/metadata.json`
   and match per the cache rule above. Missing or stale → stop, state
   exactly what is missing or mismatched, and route to `model-transmission`.
2. **Module A — nowcast** (when asked for delay-adjusted recent counts):
   follow `references/nowcast.md`. Hard rail kept from the source skill:
   confirm right-truncation actually exists in the data — **if not, stop
   and inform the user that nowcasting is unnecessary**. Not needed for Rt
   estimation: `model-transmission` handles truncation inside the fit.
3. **Module B — forecast** (when asked for projections): follow
   `references/forecast.md`. Hard rail kept from the source skill: weekly
   and cumulative totals are computed **from posterior-predictive draws,
   never by summing daily quantiles**.
4. **Write outputs** to `outputs/modelling/incidence/<fit_id>/` (versioned
   per fit — a re-run against a different fit never overwrites an earlier
   one). Report engine/horizon choices, cache reuse, dropped rows, delay
   stationarity, recent observed vs nowcasted counts, weekly and cumulative
   projected totals with CrIs. End with an **Assumptions and limitations**
   section in plain language: repeat the `assumptions` and `limitations`
   from the calibration fit's `metadata.json`, then add each applicable
   limit below.

## Outputs
Saved to `outputs/modelling/incidence/<fit_id>/` (C7):
- **Nowcast**: `nowcast.csv`, `run_nowcast.R`, optionally
  `nowcast_draws.rds` (schema in `references/nowcast.md`).
- **Forecast**: `forecast_summary.csv`, `forecast_timeseries.csv`,
  `extract_forecast.R` (schemas in `references/forecast.md`).
- **`metadata.json`**: links to `calibration_dir` and the truncation
  `delay_id`, plus engine, target date, horizon fields, scenarios,
  `dist_has_uncertainty`, diagnostics, `reused_cached_fit`.

## Success criteria
- Output files exist, are non-empty, and have finite, ordered intervals.
- `metadata.json` links to `calibration_dir` (and the truncation
  `delay_id`), and records engine, horizon, assumptions and `converged:
  true` for any fit run here — or flags failure and stops.
- Weekly and cumulative totals are aggregated from posterior draws, never
  summed daily quantiles.
- Re-running on unchanged inputs reuses cached artefacts without refitting;
  a missing or stale fit produces a routing message, never a divergent refit.

## Limitations and human review
- **Limits**: `estimate_truncation()` assumes stationary truncation;
  `baselinenowcast` assumes recent delays match the reference window, and
  its `NonParametric(pmf)` does not carry delay-estimation uncertainty into
  `epinow()` (recorded as `dist_has_uncertainty: false`). Nowcasting
  adjusts for reporting delay only, not unrecognised or unreported
  infections. Forecasts extrapolate recent transmission under the fit's
  `future_rt_setting` (they cannot anticipate interventions, behaviour
  change, imports or surveillance shifts); reliability drops sharply beyond
  about two generation times; susceptible depletion is off unless the fit
  was calibrated with `pop`. Inherits every upstream calibration caveat.
- **Human review**: verify date alignment, extract cutoff and pending
  suspected cases; check the reporting triangle for sudden backlogs or
  holiday/lab shifts; confirm the horizon and future-Rt assumption fit the
  decision question; review recent interval widths before sharing.
