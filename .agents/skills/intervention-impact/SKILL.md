---
name: intervention-impact
description: "Assesses whether a past outbreak intervention reduced transmission (and by how much) from the shared calibrated EpiNow2 fit: compares pre- and post-intervention transmission by date of infection using paired posterior draws, with optional breakpoint models and counterfactual projections. Use when asked whether an intervention, control measure or response action worked, reduced transmission or Rt, or what its impact was, or for a counterfactual or infections-averted estimate."
compatibility: R
---

# Intervention impact — "Is the intervention working?"

## Inputs
- **Required**:
  - A calibrated fit directory
    (`outputs/modelling/cache/epinow2/<fit_id>/`) whose fitting window
    covers the pre- and post-intervention periods — produced by
    `model-transmission`. If no matching, current fit exists, say so and
    route to `model-transmission` (forwarding breakpoints if requested);
    never refit divergently here.
  - `intervention_dates` (start date(s), with optional labels such as
    `"contact tracing started"`).
- **Optional**:
  - Pre- and post-intervention infection-date windows (and optional
    ramp-up buffer), whether to fit an explicit breakpoint / step-change
    model, whether to run a counterfactual projection
    (`forecast_infections()` / `simulate_infections()`), fit directory to
    use, stratification (`region`), output directory (default:
    `outputs/modelling/intervention/<fit_id>/`).

## Tools and resources
- **Upstream calibration skill**: `model-transmission`
  (`.agents/skills/model-transmission/SKILL.md`) — owns the C6 fit cache
  and guarantees `rt_reference`, `future_rt_setting` and `pop` in every
  fit's `metadata.json`.
- **R packages**: Installed `EpiNow2` (inspect current summary, sample,
  breakpoint, and `forecast_infections()` / `simulate_infections()` docs at
  runtime; use package defaults unless overridden), `data.table` or
  `dplyr`, `readr`, `jsonlite`.
- **Bundled template**: `templates/paired_draws.R` — a sketch of the
  paired-posterior-draw extraction. **Start from it**: this is the one step
  where improvisation can silently produce unpaired (wrong) intervals.

## Instructions

1. **Check timing coverage and obtain a calibrated fit.**
   - Verify the series covers enough **infection-date** time before
     `intervention_date` (at least ~3–4 generation times) and after it once
     incubation/reporting delays are accounted for. **Stop and warn** if the
     intervention is too recent to observe post-intervention infections
     through reporting delays.
   - Reuse a matching calibrated fit from
     `outputs/modelling/cache/epinow2/*/` whose fitting window covers the
     required pre- and post-intervention periods; otherwise route to
     `model-transmission`, including breakpoints if requested. Stop if no
     usable fit is produced.

2. **Set analysis choices (default and log).** Use package defaults for
   model options and CrIs. Where unspecified, record these defaults in
   `metadata.json`:
   - Windows by infection date: pre = the two mean generation times (at
     least 14 days) before `intervention_date`; buffer = one mean
     generation time after it; post = from the end of the buffer to the
     last `estimate` day (excluding `estimate based on partial data`).
   - Smooth posterior pre/post comparison only; add a breakpoint model or
     counterfactual projection only when requested.

3. **Compute paired posterior comparisons by date of infection.**
   - Read `rt_reference` from the calibration `metadata.json` (the field is
     always present in fits written by `model-transmission`) and align
     comparisons to **date of infection** (never raw report date). If
     `rt_reference == "onset"` (no incubation delay was fitted), do not
     claim infection-date alignment: warn prominently that pre/post windows
     around `intervention_date` are shifted by one incubation period and
     record `rt_reference` in this analysis's `metadata.json`.
   - From paired posterior draws (preserving cross-date correlation — use
     `templates/paired_draws.R`), compute R_pre, R_post, r_pre, r_post,
     absolute change R_post − R_pre, relative % change
     (R_post − R_pre) / R_pre, P(R_post < R_pre), and P(R_post < 1).
   - Extract the breakpoint/step-change posterior if fitted, and if
     requested project a counterfactual holding R_pre constant from
     `intervention_date` (`forecast_infections()` /
     `simulate_infections()`) to estimate infections averted with CrIs.

4. **Check for surveillance shifts and write outputs.** Inspect whether
   alert investigation, testing volume, pending suspected cases, or
   reporting delays shifted around `intervention_date` (contact tracing
   often *raises* ascertainment initially, inflating naive Rt). Save
   `intervention_summary.csv`, `intervention_timeseries.csv`,
   `metadata.json`, and `assess_intervention.R` to
   `outputs/modelling/intervention/<fit_id>/`, reporting estimates
   alongside explicit non-causal and surveillance caveats. End the report
   with an **Assumptions and limitations** section in plain language:
   repeat the `assumptions` and `limitations` from the calibration fit's
   `metadata.json`, then add each item under Limits below that applies.

## Outputs
Saved to `outputs/modelling/intervention/<fit_id>/` (C7; versioned per fit):
- **`intervention_summary.csv`**: `region`, `intervention_date`,
  `intervention_label`, `pre_window`, `post_window`, `measure` (`R_pre`,
  `R_post`, `delta_R`, `rel_change_pct`, `prob_reduced`,
  `prob_post_below_1`, `growth_rate_pre`, `growth_rate_post`, plus optional
  `breakpoint_effect`, `infections_averted`), `median`, `mean`, `sd`,
  `lower_90`, `lower_50`, `lower_20`, `upper_20`, `upper_50`, `upper_90`,
  `unit`, `notes`.
- **`intervention_timeseries.csv`**: Daily infection-date Rt, r, and
  infections (plus optional counterfactual) annotated with `period`
  (`pre`, `buffer`, `post`, `partial_data`) and `intervention_date`.
- **`metadata.json`**: Links to `calibration_dir`, plus `rt_reference`,
  `intervention_dates`, windows, breakpoint/counterfactual flags,
  `reused_cached_fit`, and surveillance-shift notes.
- **`assess_intervention.R`**: Reproducible script generating the outputs
  from the calibrated fit (built on `templates/paired_draws.R`).

## Success criteria
- All four output files exist and are non-empty.
- Comparisons use paired posterior draws aligned to **date of infection**
  and separate well-informed `estimate` days from `estimate based on
  partial data` days.
- `intervention_summary.csv` has finite, ordered CrIs and probabilities in
  [0, 1]; `metadata.json` links to `calibration_dir` and records windows
  and caveats.
- Stops and warns when `intervention_date` is too recent to observe
  post-intervention transmission through delays.
- A missing or stale fit produces a routing message to
  `model-transmission`, never a divergent refit here.

## Limitations and human review
- **Limits**: **Association is not causation** (behaviour change,
  susceptible depletion, or concurrent measures can shift Rt); active case
  finding / contact tracing can boost ascertainment and mask true
  reductions; ramp-up lags and partial data add uncertainty;
  constant-R_pre counterfactuals ignore saturation and grow speculative
  quickly.
- **Human review**: Check for testing/ascertainment changes around
  `intervention_date`, confirm operational window choices, and review
  upstream calibration caveats before communicating impact.
