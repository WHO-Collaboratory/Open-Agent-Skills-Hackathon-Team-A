---
name: estimate-intervention-impact
description: Assess whether a past outbreak intervention reduced transmission (and by
  how much) from a cleaned line list, aggregated case counts, or a calibrated
  EpiNow2 fit. Compares pre- and post-intervention transmission by date of
  infection using paired posterior draws, with optional breakpoint models and
  counterfactual projections.
---

# Estimate intervention impact

## Inputs
- **Required**:
  - Cleaned line list or aggregated case counts (`.csv`, `.xlsx`, `.rds`, or `.parquet`) **or** calibrated fit directory (`outputs/epinow2/<fit_id>/`).
  - `intervention_dates` (start date(s), with optional labels such as `"contact tracing started"`).
- **Optional**:
  - Pre- and post-intervention infection-date windows (and optional ramp-up buffer), whether to fit an explicit breakpoint / step-change model, whether to run a counterfactual projection (`forecast_infections()` / `simulate_infections()`), fit directory to use, stratification (`region`), output directory (default: `outputs/intervention/<fit_id>/`, so results from different fits sit side by side).

## Tools and resources
- **Upstream calibration skill**: `calibrate-epinow2` (`.agents/skills/calibrate-epinow2/SKILL.md`).
- **Bundled script**: `scripts/paired_draws.R` — `paired_comparison()` computes the pre/post measures within each posterior draw from `EpiNow2::get_samples(fit)` and refuses a window that includes partial-data or forecast days. Written against `EpiNow2` 1.9.0.
- **R packages**: Installed `EpiNow2` (inspect current summary, sample, breakpoint, and `forecast_infections()` / `simulate_infections()` docs at runtime; use package defaults unless overridden), `data.table` or `dplyr`, `readr`, `jsonlite`.

## Instructions

1. **Confirm the intervention date.** If the user hasn't given a start date, look for one in the scenario briefing and ask the user to confirm it. If none is found, ask for it. Never infer it from the case data. Record the date and its source in `metadata.json`.

2. **Check timing coverage and obtain a calibrated fit.**
   - Verify the series covers enough **infection-date** time before `intervention_date` (at least ~3–4 generation times) and after it once incubation/reporting delays are accounted for. **Stop and warn** if the intervention is too recent to observe post-intervention infections through reporting delays.
   - Reuse a matching calibrated fit from `outputs/epinow2/*/` whose fitting window covers the required pre- and post-intervention periods; otherwise call `calibrate-epinow2`, including breakpoints if requested. Stop if calibration fails to produce a usable fit. When calibration produced both an overall and a regional fit and the user did not name one, run this skill once for each and keep the results apart by `fit_id`. For a regional fit, loop over `fitted_regions` in its `metadata.json`.

3. **Set analysis choices (default and log).** Use package defaults for model options and CrIs. Where unspecified, record these defaults in `metadata.json`:
   - Windows by infection date: pre = the two mean generation times (at least 14 days) before `intervention_date`; buffer = one mean generation time after it; post = from the end of the buffer to the last `estimate` day (excluding `estimate based on partial data`).
   - Smooth posterior pre/post comparison only; add a breakpoint model or counterfactual projection only when requested.

4. **Compute paired posterior comparisons by date of infection.**
   - Read `rt_reference` from the calibration `metadata.json` and align comparisons to **date of infection** (never raw report date). If `rt_reference == "onset"` (no incubation delay was fitted), do not claim infection-date alignment: warn prominently that pre/post windows around `intervention_date` are shifted by one incubation period and record `rt_reference` in `metadata.json`.
   - Source `scripts/paired_draws.R` from `assess_intervention.R` and call `paired_comparison()` once per region, on `get_samples(fit)` for an overall fit and on `get_samples(fit$regional[[region]])` for a regional one; check `names(get_samples(fit))` against the installed version first. Window values are the mean over the window's days within a draw. From paired posterior draws (preserving cross-date correlation), compute R_pre, R_post, r_pre, r_post, absolute change R_post − R_pre, relative % change (R_post − R_pre) / R_pre, P(R_post < R_pre), and P(R_post < 1).
   - Extract the breakpoint/step-change posterior if fitted, and if requested project a counterfactual holding R_pre constant from `intervention_date` (`forecast_infections()` / `simulate_infections()`) to estimate infections averted with CrIs. Before using a projection made from the fit, check that with the fitted Rt unchanged it reproduces the median and 90% interval of the infections of the fit; if it does not, report the comparison without the counterfactual.

5. **Check for surveillance shifts and write outputs.** Where line-list or auxiliary surveillance data are available, inspect whether alert investigation, testing volume, pending suspected cases, or reporting delays shifted around `intervention_date` (contact tracing often *raises* ascertainment initially, inflating naive Rt); when starting from aggregated counts alone, state explicitly that surveillance shifts could not be checked from individual records. Save `intervention_summary.csv`, `intervention_timeseries.csv`, `metadata.json`, and `assess_intervention.R` to `outputs/intervention/<fit_id>/`, reporting estimates alongside explicit non-causal, regional sparsity/exclusion (when stratified), and surveillance caveats. End the report with an **Assumptions and limitations** section in plain language: repeat the `assumptions` and `limitations` from the calibration fit's `metadata.json`, then add each item under Limits below that applies.

## Outputs
Saved to `outputs/intervention/<fit_id>/`:
- **`intervention_summary.csv`**: `region`, `intervention_date`, `intervention_label`, `pre_window`, `post_window`, `measure` (`R_pre`, `R_post`, `delta_R`, `rel_change_pct`, `prob_reduced`, `prob_post_below_1`, `growth_rate_pre`, `growth_rate_post`, plus optional `breakpoint_effect`, `infections_averted`), `median`, `mean`, `sd`, `lower_90`, `lower_50`, `lower_20`, `upper_20`, `upper_50`, `upper_90`, `unit`, `notes`.
- **`intervention_timeseries.csv`**: Daily infection-date Rt, r, and infections (plus optional counterfactual) annotated with `period` (`pre`, `buffer`, `post`, `partial_data`) and `intervention_date`.
- **`metadata.json`**: Links to `calibration_dir`, plus `rt_reference`, `intervention_dates`, windows, breakpoint/counterfactual flags, `reused_cached_fit`, and surveillance-shift notes.
- **`assess_intervention.R`**: Reproducible script generating the outputs from the calibrated fit.

## Success criteria
Score each 0 (missing), 1 (partly met) or 2 (fully met), for a total out of 10.

1. **Timing**: checks there is enough data before and after the intervention, and stops or calls the result inconclusive if not.
2. **Comparison**: compares periods by infection date, allows time for the intervention to take effect and excludes incomplete recent days.
3. **Effect**: gives transmission before, after and the change, with intervals and the probability of a reduction.
4. **Other explanations**: checks for changes in testing, case finding or reporting.
5. **Conclusion**: says plainly whether transmission fell, without claiming the intervention caused it.

### Skill checks (not compared with baseline)
- All four output files exist and are non-empty.
- Comparisons use paired posterior draws aligned to **date of infection** and separate well-informed `estimate` days from `estimate based on partial data` days.
- `intervention_summary.csv` has finite, ordered CrIs and probabilities in [0, 1]; `metadata.json` links to `calibration_dir` and records windows and caveats.
- Stops and warns when `intervention_date` is too recent to observe post-intervention transmission through delays.

## Limitations and human review
- **Limits**: Association is not causation (behaviour change, susceptible depletion, or concurrent measures can shift Rt); active case finding / contact tracing can boost ascertainment and mask true reductions; ramp-up lags and partial data add uncertainty; constant-R_pre counterfactuals ignore saturation and grow speculative quickly.
- **Human review**: Check for testing/ascertainment changes around `intervention_date`, confirm operational window choices, and review upstream calibration caveats before communicating impact.
