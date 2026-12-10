---
name: estimate-intervention-impact
description: Assess whether a past outbreak intervention reduced transmission (and by
  how much) from a cleaned line list or calibrated EpiNow2/epinowcast fit. Compares
  pre- and post-intervention transmission by date of infection using paired posterior
  draws, with optional breakpoint models and counterfactual projections.
---

# Estimate intervention impact

## Inputs
- **Required**:
  - Cleaned line list (`.csv`, `.xlsx`, `.rds`, or `.parquet`) **or** calibrated fit directory (`outputs/epinowcast/` or `outputs/epinow2/`).
  - `intervention_dates` (start date(s), with optional labels such as `"contact tracing started"`).
- **Optional**:
  - Pre- and post-intervention infection-date windows (and optional ramp-up buffer), whether to fit an explicit breakpoint / step-change model, whether to run a counterfactual projection (`forecast_infections()` / `simulate_infections()`), preferred backend (`"auto"`, `"epinowcast"`, `"epinow2"`), calibration directory, stratification (`region`), output directory (default: `outputs/intervention/`).

## Tools and resources
- **Upstream calibration skills**: `calibrate-epinowcast` and `calibrate-epinow2` (same routing and fallback rules as `estimate-transmission`).
- **R packages**: Installed `EpiNow2` or `epinowcast` (inspect current summary, sample, breakpoint, and `forecast_infections()` / `simulate_infections()` docs at runtime; use package defaults unless overridden), `data.table` or `dplyr`, `readr`, `jsonlite`.

## Instructions

1. **Check timing coverage and obtain a calibrated fit.**
   - Verify the series covers enough **infection-date** time before `intervention_date` (at least ~3–4 generation times) and after it once incubation/reporting delays are accounted for. **Stop and warn** if the intervention is too recent to observe post-intervention infections through reporting delays.
   - Reuse a matching calibrated fit whose fitting window covers the required pre- and post-intervention periods; otherwise invoke `calibrate-epinowcast` (only if right-truncated and CmdStan works) or `calibrate-epinow2` (default / fallback on technical failure), including breakpoints if requested. Stop if calibration fails to produce a usable fit.

2. **Confirm analysis choices (default-or-ask).** Use package defaults for model options and CrIs; **ask** if ambiguous on:
   - Exact pre- and post-intervention infection-date windows (and whether to exclude an initial ramp-up buffer or uncertain `estimate based on partial data` tail days).
   - Smooth posterior pre/post comparison alone vs adding an explicit breakpoint model and/or counterfactual projection.

3. **Compute paired posterior comparisons by date of infection.**
   - Align all comparisons to **date of infection** (never raw report date).
   - From paired posterior draws (preserving cross-date correlation), compute $R_{\text{pre}}$, $R_{\text{post}}$, $r_{\text{pre}}$, $r_{\text{post}}$, absolute change $\Delta R_t = R_{\text{post}} - R_{\text{pre}}$, relative % change $(R_{\text{post}} - R_{\text{pre}})/R_{\text{pre}}$, $P(R_{\text{post}} < R_{\text{pre}})$, and $P(R_{\text{post}} < 1)$.
   - Extract the breakpoint/step-change posterior if fitted, and if requested project a counterfactual holding $R_{\text{pre}}$ constant from `intervention_date` (`forecast_infections()` / `simulate_infections()`) to estimate infections averted with CrIs.

4. **Check for surveillance shifts and write outputs.** Inspect whether alert investigation, testing volume, pending suspected cases, or reporting delays shifted around `intervention_date` (contact tracing often *raises* ascertainment initially, inflating naive $R_t$). Save `intervention_summary.csv`, `intervention_timeseries.csv`, `metadata.json`, and `assess_intervention.R` to `outputs/intervention/`, reporting estimates alongside explicit non-causal and surveillance caveats.

## Outputs
Saved to `outputs/intervention/`:
- **`intervention_summary.csv`**: `region`, `intervention_date`, `intervention_label`, `pre_window`, `post_window`, `measure` (`R_pre`, `R_post`, `delta_R`, `rel_change_pct`, `prob_reduced`, `prob_post_below_1`, `growth_rate_pre`, `growth_rate_post`, plus optional `breakpoint_effect`, `infections_averted`), `median`, `mean`, `sd`, `lower_90`, `lower_50`, `lower_20`, `upper_20`, `upper_50`, `upper_90`, `unit`, `notes`.
- **`intervention_timeseries.csv`**: Daily infection-date $R_t$, $r_t$, and infections (plus optional counterfactual) annotated with `period` (`pre`, `buffer`, `post`, `partial_data`) and `intervention_date`.
- **`metadata.json`**: Links to `calibration_dir` and `calibration_engine`, plus `intervention_dates`, windows, breakpoint/counterfactual flags, `reused_cached_fit`, and surveillance-shift notes.
- **`assess_intervention.R`**: Reproducible script generating the outputs from the calibrated fit.

## Success criteria
- All four output files exist and are non-empty.
- Comparisons use paired posterior draws aligned to **date of infection** and separate well-informed `estimate` days from `estimate based on partial data` days.
- `intervention_summary.csv` has finite, ordered CrIs and probabilities in $[0, 1]$; `metadata.json` links to `calibration_dir` and records windows and caveats.
- Stops and warns when `intervention_date` is too recent to observe post-intervention transmission through delays.

## Limitations and human review
- **Limits**: Association is not causation (behaviour change, susceptible depletion, or concurrent measures can shift $R_t$); active case finding / contact tracing can boost ascertainment and mask true reductions; ramp-up lags and partial data add uncertainty; constant-$R_{\text{pre}}$ counterfactuals ignore saturation and grow speculative quickly.
- **Human review**: Check for testing/ascertainment changes around `intervention_date`, confirm operational window choices, and review upstream calibration caveats before communicating impact.
