---
name: calibrate-epinow2
description: Calibrate, validate, and cache an EpiNow2 Bayesian transmission model
  from a cleaned outbreak line list or aggregated case counts, or reuse an existing
  calibrated fit when data and settings match. Shared calibration step for
  downstream epidemiology skills. Use when asked to fit, calibrate or refit an
  EpiNow2 model, or when estimate-transmission, forecast-cases or
  estimate-intervention-impact needs a fit and none in the cache matches.
---

# Calibrate an EpiNow2 model

The `EpiNow2` documentation is the reference for how to call the package. This skill covers what the documentation leaves to the analyst: which choices to make, what to save so that other skills can reuse the fit, and what to report.

## Inputs
- **Required**: a cleaned line list with at least one case event date column, **or** aggregated case counts (`date` + count, optionally `region`; daily or less frequent).
- **Optional**: case filter, companion sheets (contacts/exposures), pathogen name, user-supplied distributions, geography column, intervention date(s) for breakpoints, fitting window, fit id, and `EpiNow2` option overrides. For aggregated counts: which event the dates represent and the reporting cadence.

## Tools and resources
- **`EpiNow2`**, as installed. Read `packageVersion("EpiNow2")`, the help pages of the functions you call, and the workflow articles at `https://epiforecasts.io/EpiNow2/` before writing code, once per session. Do not update a working install or install CmdStan without asking; use `cmdstanr` when CmdStan is already configured, else `rstan`.
- **`estimate-delays`** (`.agents/skills/estimate-delays/SKILL.md`) is the supported route for a delay estimated from the data. A delay obtained another way is acceptable only if it meets that skill's success criteria and its checks on `metadata.json` and `dist_spec.rds`, and is saved in the same layout so the evidence can be read. `delay-distributions` results carry point estimates and do not qualify as they are.
- **`literature-priors`** (`.agents/skills/literature-priors/SKILL.md`) and `epiparameter` for delays that cannot be estimated from the data.
- **`scripts/run_epinow_example.R`**: a short runnable example of the diagnostics and `metadata.json`, written against `EpiNow2` 1.9.0. Adapt it; it is not a complete pipeline.

## Instructions

1. **Check suitability.** Read the input, compute its SHA-256 hash, and check it against the assumptions in the `EpiNow2` documentation, above all that cases reflect sustained local transmission in a closed population and are not dominated by imports. For aggregated counts, confirm what event the date column represents and the cadence, and log that import status and per-case missingness could not be checked. **Stop and ask** if suitability looks violated or the event date is ambiguous.

2. **Resolve the inputs.** Keep package defaults for model, prior and Stan options unless overridden. Where the user has not specified a choice below, take the stated default, record it under `assumptions` in `metadata.json`, and do not stop to ask:
   - **Cases**: exclude ruled-out records. Default to confirmed cases only when the data have a test or confirmation date (suspected records then count as not yet reported, handled by truncation on that date); otherwise all records not ruled out.
   - **Event date**: the sufficiently complete date closest to infection (onset before report). If more than about 20% of included records lack it, use the next date and log the switch. Drop and count records missing the chosen date.
   - **Truncation**: when the chosen date precedes the date a record becomes countable, pass raw counts with `trunc_opts()` on that delay, from `estimate-delays`. Never fit to nowcasted point estimates. For aggregated counts indexed by onset with no truncation distribution available, **stop and ask**.
   - **Generation time**: never `Fixed(1)`. In order: a user-supplied distribution; a serial interval from `estimate-delays` when linked infector–infectee pairs exist (record it as a stand-in for the generation time); `epiparameter`; the `recommended_priors.csv` row from `literature-priors`. Keep the stated uncertainty, log the source with its citation, and flag a literature value for human review. **Stop** if none yields a generation time.
   - **Delays** (`delay_opts()`): infection to the chosen event date only, never a delay already in `trunc_opts()`. Record `rt_reference`: `"infection"` when the incubation period is included, `"onset"` when it is not.
   - **Fitting window**: the most recent 8–12 generation times if the series is longer; the full series if shorter, flagging fewer than about 3.
   - **Scope**: always an overall fit (`fit_id = "main"`). Add a regional fit (`fit_id = "regional"`) when a geography column is present and at least two regions plausibly have sustained local transmission, unless trajectories are uniform, one region has nearly all cases, or the areas are tightly coupled. Exclude only regions that clearly lack sustained transmission (active span under about 3 generation times, long zero-case gaps, isolated cases), with no case-count cutoff, and list each with its counts and reason. Never pool sparse regions into an "Other" group. Confirm with the user before fitting many regions.
   - **Breakpoints**: only when requested.

3. **Reuse a cached fit that covers the request.** Read every `outputs/epinow2/*/metadata.json`. Reuse a fit only if the input hash, case filter, date column, regions requested (equal to `included_regions`), breakpoints, distributions, future Rt setting and `pop` match, `converged` is true, the fitting window has the same end date and an equal or earlier start, and the horizon is at least as long as requested. A reused regional fit holds only its `fitted_regions`: report a requested region listed in `failed_regions` or `excluded_regions` as unavailable, with its reason, and do not refit it with the same settings. Otherwise fit into a new `outputs/epinow2/<fit_id>/` and leave existing ones untouched.

4. **Fit.** Write `run_epinow.R` with an explicit integer seed and up to 4 cores.
   - Daily counts: fill missing dates with zeros up to the last day the data cover (the extract date), even when the last case is earlier.
   - Weekly or other accumulated counts: keep the cadence with `fill_missing(..., missing_dates = "accumulate")`, and give every reporting period a row, with a zero for a period without cases. A skipped period makes the next count the total for the whole gap.
   - Save `epinow_fit.rds` as soon as sampling ends, before any summary or plot.

5. **Check the fit.** For the overall fit and for each region, extract max R-hat, minimum bulk and tail ESS, divergences and treedepth hits:
   - *Pass with a warning*: divergences in at most 1% of post-warmup draws, with max R-hat ≤ 1.05 and ESS ≥ 400 in total and ≥ 100 per chain.
   - *Otherwise retry once*: a higher `adapt_delta` for divergences, more samples for R-hat or ESS, chosen for each region by its own failure. Record the retry.
   - *Still failing*: stop on an overall fit and never pass it downstream. For a regional fit, remove the region from the saved fit and list it in `failed_regions`; stop only if no region converged.
   - *How far the data informed Rt*: record the 90% CrI of Rt on the first day against that of the `rt_opts()` prior (which describes initial Rt only), and the 90% CrI of Rt on the latest `estimate` day. Report both for every region. Apply no cutoff: where an interval is close to the prior's width, or too wide to place Rt against 1, say so and describe the fit as data-sparse.

6. **Write `metadata.json` and report.**

## Known traps (EpiNow2 1.9.0)
The documentation does not warn about these. Check whether each still applies to the installed version.
- `fit$estimates` is defunct. Use `summary(fit, type = "parameters")` and `get_samples(fit)`.
- `regional_summary()` and the summary step of `regional_epinow()` fail when the data carry the `accumulate` column from `fill_missing()` ([EpiNow2#1715](https://github.com/epiforecasts/EpiNow2/issues/1715)). Call `regional_epinow(output = c("regions", "samples"))`, save the fit, then call `regional_summary()` on data with only `region`, `date` and `confirm`.
- `fill_missing(by = "region")` pads every region back to the earliest date of any region. With accumulated counts, a region that starts later then has its first count spread over all the time before it. Fill each region separately and set `region` on the rows `fill_missing()` adds, which it otherwise leaves missing.
- `regional_epinow()` leaves out regions with fewer than `non_zero_points` days with cases without an error. Compare the regions returned with those passed in, and add the missing ones to `excluded_regions`.
- ESS is missing for a parameter whose draws barely vary. Take minima with `na.rm = TRUE`, or the fit counts as failed.

## Outputs
Saved to `outputs/epinow2/<fit_id>/`:
- **`epinow_fit.rds`**: the `epinow` or `regional_epinow` object (regional: converged regions only).
- **`metadata.json`**, read by downstream skills:
  - *Input*: `fit_id`, `input_path`, `input_sha256`, `input_type` (`"line_list"` or `"aggregated_counts"`), `case_filter`, `date_column`, `suitability_check`, `n_cases_fitted`, `n_dropped_missing_date`.
  - *Window*: `full_date_range`, `fitting_date_range`, `data_end`, `window_rationale`, `missing_dates` (`"zero"` or `"accumulate"`).
  - *Regions*: `stratified`, `included_regions` (passed to the model), `fitted_regions` (converged and in the saved fit), `failed_regions`, `excluded_regions` (each with counts and reason).
  - *Model*: `generation_time`, `generation_time_source`, `delays`, `truncation`, `rt_reference`, `breakpoint_dates`, `forecast_horizon`, `future_rt_setting`, `pop` (0 when off), `non_default_options`.
  - *Run*: `seed`, `backend`, `versions`, `runtime_mins`, `diagnostics` (per region, with any retry and the Rt intervals of step 5 as `rt_prior_cri90`, `initial_r_cri90`, `latest_estimate_r_date` and `latest_estimate_r_cri90`), `converged` (overall fit: it passed step 5; regional fit: at least one region is in `fitted_regions`, even when others are in `failed_regions`).
  - *Report*: `assumptions`, `limitations`.
- **`run_epinow.R`**: the script that produced the fit.

**Report alongside the files**: suitability check, case filter or series definition, date column, window and counts, the regional table when stratified (included, excluded with reasons, failed, and the two Rt intervals for each fitted region), distribution sources, cache reuse and diagnostics. End with an **Assumptions and limitations** section in plain language: first the defaults taken, then every item under Limits below that applies, noting where the data gave reason to doubt it. Write the same list to `limitations` in `metadata.json`.

## Success criteria
Score each 0 (missing), 1 (partly met) or 2 (fully met), for a total out of 10.

1. **Cases**: for line lists, excludes ruled-out records, explains how suspected cases are handled, and counts records used and dropped; for aggregated counts, states the series definition, cadence, and event date.
2. **Dates and delays**: justifies the date used, adjusts for reporting delays and counts no delay twice.
3. **Generation time**: uses a plausible, sourced distribution that includes uncertainty.
4. **Model checks**: reports convergence or equivalent fit checks (per region when stratified), flags data-sparse/prior-dominated fits, and doesn't present results from a failed model.
5. **Reproducibility**: re-running from the original data gives the same estimates, within simulation error.

### Skill checks (not compared with baseline)
- `epinow_fit.rds`, `metadata.json`, and `run_epinow.R` exist and are non-empty.
- `metadata.json` logs the SHA-256 hash, the suitability check, a non-placeholder generation time with its source, and passing diagnostics, or flags failure and stops.
- Every delay estimated from the data has an `outputs/delays/<delay_name>/` directory that passes the `estimate-delays` success criteria and skill checks, whichever method produced it.
- Re-running on unchanged inputs reuses the existing fit without re-running Stan, and a request with different settings adds a new `<fit_id>/` without changing any existing one.

## Limitations and human review
- **Limits** (state each one that applies in the report):
  - One well-mixed, closed population: no interaction between age groups, areas or other groups is modelled, and no importations. A regional fit treats each region as independent, with no transmission between regions.
  - Delays (incubation, reporting, truncation) are constant over time and the same for every case.
  - The generation time is constant over time; when it comes from a serial interval it is a stand-in.
  - Ascertainment is constant: a change in testing, alert investigation or case definition appears as a change in Rt.
  - Rt changes smoothly (Gaussian process), so an abrupt change is smoothed out unless a breakpoint is modelled.
  - The most recent estimates rest on partial data and on the truncation adjustment.
  - Records outside the case filter, or missing the chosen date, are left out.
  - When fitting from aggregated counts alone, individual-level import status, case-level missingness, and data-driven delay estimation from the same file are not available.
  - Sparse regions with few or intermittent cases yield wide, prior-dominated Rt estimates and may be excluded or dropped if they fail to converge.
- **Human review**: confirm sustained local transmission, case definition, date choice, plausible generation time and delays, and MCMC diagnostics before downstream use.
