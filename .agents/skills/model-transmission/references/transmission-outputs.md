# Module B — transmission report: extraction rules and output schemas

The reporting module of `model-transmission`. It runs only on a fit that
Module A validated (`converged: true` in the cache metadata).

## Extraction rules

1. **Inspect the package's extraction API.** Check
   `packageVersion("EpiNow2")` and its exact summary/sample/prediction
   methods so extraction uses zero deprecated calls.
2. **Extract transmission summaries and daily trajectories.** Load the fit
   and extract (overall, or per `region` if stratified) using the model's
   CrI levels:
   - **Effective reproduction number (Rt)** and **exponential growth rate
     (r, per day)**: snapshot at the target date and daily time series.
   - **Doubling / halving time (days)**: ln(2) / r (positive = doubling,
     negative = halving). Inverting r reverses CrI bounds when r does not
     cross zero; whenever a CrI of r crosses zero, set the corresponding
     `doubling_time` CrI bounds to `NA` and flag it in `notes`.
   - **Probability of growth / control**: P(Rt > 1) and P(Rt ≤ 1) from
     target-date posterior Rt samples, plus the expected-change category
     (e.g. `EpiNow2::map_prob_change()`).
   - **Estimated daily infections & reported cases**: `estimate`,
     `estimate based on partial data`, and `forecast` trajectories paired
     with `observed_confirm`.
3. **Write outputs** to `outputs/modelling/transmission/<fit_id>/` — one
   directory per fit, so re-runs against a different fit never overwrite an
   earlier report. Report cache reuse, a pointer to the calibration
   metadata, and the latest metrics with CrIs (highlighting partial-data
   uncertainty).

## Output schemas (C7)

Saved to `outputs/modelling/transmission/<fit_id>/`:

- **`summary.csv`** — one row per region × measure at the target date:
  `region`, `target_date`, `measure` (`R`, `growth_rate`, `doubling_time`,
  `prob_growing`, `prob_control`, `expected_change`, `infections`,
  `reported_cases`), `estimate_formatted`, `median`, `mean`, `sd`,
  `lower_90`, `lower_50`, `lower_20`, `upper_20`, `upper_50`, `upper_90`,
  `unit`, `notes`.
- **`timeseries.csv`** — daily values:
  `region`, `date`, `variable` (`R`, `growth_rate`, `doubling_time`,
  `infections`, `reported_cases`), `type` (`estimate`, `estimate based on
  partial data`, `forecast`), `mean`, `sd`, `median`, `lower_90`,
  `lower_50`, `lower_20`, `upper_20`, `upper_50`, `upper_90`,
  `observed_confirm`.
- **`metadata.json`** — links to `calibration_dir`
  (`outputs/modelling/cache/epinow2/<fit_id>/`), plus `target_date`,
  `CrIs`, `reused_cached_fit`, and any `intervention_dates` (date, label,
  `modelled_as_breakpoint`) for plot annotation (impact evaluation belongs
  to `intervention-impact`).
- **`extract_transmission.R`** — reproducible script generating the CSVs
  from the calibrated fit.

The fixed `lower_20` … `upper_90` columns assume the default CrI levels;
when the user requests other levels, name the columns accordingly and
record the levels in `metadata.json`.

## Consumers

`epi-figures` draws the Rt ribbon and infection trajectories from
`timeseries.csv`; `daily-sitrep`, `outbreak-dashboard` and
`outbreak-presentation` quote `summary.csv`. None of them re-derives an
estimate from the fit object.
