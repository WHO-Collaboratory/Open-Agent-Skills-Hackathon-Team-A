---
name: calibrate-epinow2
description: Calibrate, validate, and cache an EpiNow2 Bayesian transmission model
  from a cleaned outbreak line list, or reuse an existing calibrated fit when data
  and settings match. Shared calibration step for downstream epidemiology skills.
  Use when asked to fit, calibrate or refit an EpiNow2 model, or when
  estimate-transmission, forecast-cases or estimate-intervention-impact needs a
  fit and none in the cache matches.
---

# Calibrate an EpiNow2 model

## Inputs
- **Required**:
  - Cleaned line list (`.csv`, `.xlsx`, `.rds`, or `.parquet`) with at least one valid case event date column (e.g. `date_onset`, `date_reporting`).
- **Optional**:
  - Case filter, pathogen name or user-supplied distributions (`gt_opts`, `delay_opts`, `trunc_opts`), companion sheets (contacts/exposures).
  - Geography column for `regional_epinow()`, intervention date(s) for breakpoints, fitting window (default: most recent **8–12 generation times** if longer), fit id (default: `main` for the first fit, else a descriptive id; fits are saved to `outputs/epinow2/<fit_id>/`), and explicit `EpiNow2` option overrides.

## Tools and resources
- **Upstream skills**:
  - `estimate-delays` (`.agents/skills/estimate-delays/SKILL.md`) — estimates uncertain `<dist_spec>` delays via `EpiNow2::estimate_dist()`, including the right-truncation delay for `trunc_opts()`.
- **R packages**:
  - `EpiNow2` (**CRAN binary** — install with `type = "binary"` on macOS/Windows if missing; do not silently update an already-working install or install GitHub `main` unless requested). Use `cmdstanr` if working CmdStan is already configured (`!is.null(tryCatch(cmdstanr::cmdstan_version(), error = function(e) NULL))`), else fall back to pre-compiled `rstan` (no C++ toolchain; never install CmdStan silently).
  - I/O & provenance: `data.table` or `dplyr`, `readxl` / `readr`, `jsonlite`, `digest`.
  - Optional known-pathogen lookup: `epiparameter`, falling back to the `literature-priors` skill (`.agents/skills/literature-priors/SKILL.md`), which searches and cites the literature and writes `recommended_priors.csv`.
- **Bundled script**: `scripts/run_epinow_template.R` — calibration skeleton (daily aggregation, `epinow()` call, diagnostics with the single retry, `metadata.json`), written against `EpiNow2` 1.9.0.
- **Docs to inspect first**: Installed `EpiNow2` version, exports, and `?` help pages (`epinow`, `regional_epinow`, `*_opts()`, `add_breakpoints`, `fill_missing`), plus online workflow/model articles at `https://epiforecasts.io/EpiNow2/` (which cover assumptions and suitability and may not be bundled locally).

## Instructions

1. **Ingest EpiNow2 docs first.** Check `packageVersion("EpiNow2")`, current function signatures, defaults, and online `estimate_infections_workflow` / model docs. If `estimate_dist()` is missing in an older install and delays need estimating from data, **stop and ask** before updating to the latest CRAN binary; otherwise match the installed version's exact API without upgrading. Do this once per session: skip it when another skill has already checked the same installed version.

2. **Inspect data and check suitability.** Read the line list (and any companion sheets), compute its SHA-256 hash, and check suitability against `EpiNow2`'s documented assumptions — especially that cases reflect **sustained local transmission in a closed population** rather than import dominance, with usable dates and sufficient counts. **Stop and ask** if suitability appears violated.

3. **Resolve epidemiological inputs (default and log).** Use `EpiNow2` defaults for all model, prior, GP, observation, forecast, and Stan options unless overridden or diagnostics require revisiting them. Where the user has not specified a choice below, take the stated default, record it under `assumptions` in `metadata.json`, and list it first in the report; do not stop to ask:
   - **Case inclusion**: Exclude ruled-out records. If unspecified, default to confirmed cases only when the data has a test/confirmation date (suspected records then count as not yet reported, handled by right-truncation on that date); otherwise use all records not ruled out.
   - **Event date & right-truncation**: Prefer the valid, sufficiently complete date **closest to infection** (e.g. `date_onset` over `date_reporting`); if more than ~20% of included records lack it, fall back to the next date and log the switch; drop and count records missing the chosen date. When recent counts are right-truncated (the chosen date precedes the date a record becomes countable: report date, or test date for confirmed-only), reuse or call **`estimate-delays`** for that delay (e.g. `onset_to_report`, `onset_to_test`) and pass raw observed counts + `trunc_opts(dist = readRDS("outputs/delays/<delay_name>/dist_spec.rds"))`. Never fit to nowcasted point estimates, which drops nowcasting uncertainty. If that delay looks strongly time-varying, proceed and flag it in `assumptions`.
   - **Generation time (`gt_opts`)**: **Never silently use `Fixed(1)`.** Use a user-supplied distribution; else, if linked infector–infectee pairs exist, call `estimate-delays` for `serial_interval` and use it as the generation time, recording `generation_time_source: "serial interval"` in `metadata.json` and stating the caveat in the report; else, for a known pathogen, check `epiparameter`; if it has no entry, take the generation time (or serial interval) row of `recommended_priors.csv` from `literature-priors` (default `outputs/literature-priors/`), running that skill first if the file does not exist, and convert it to a `<dist_spec>` that keeps the stated uncertainty. Log the source with its exact citation/DOI/URL (for a `literature-priors` value, from the matching row of its `priors.csv`) and flag a literature-sourced value for human review. **Stop** only if none of these yields a generation time.
   - **Delays (`delay_opts`)**: Cover only **infection to chosen event date** (never double-count a delay in `trunc_opts()`). Reuse or call **`estimate-delays`** when estimating from data (incubation only for `date_onset`; incubation + onset-to-event for later dates). Always record `rt_reference` in `metadata.json`: `"infection"` when the delays include the incubation period, `"onset"` when they do not. If incubation is unavailable, proceed without it and state that Rt is indexed by onset date, not infection date.
   - **Fitting window**: Default to the most recent **8–12 generation times** if longer (use full series if shorter, flagging <~3 generation times; extend earlier for full-outbreak trajectories or earlier interventions; log the choice).
   - **Scope**: Overall (`epinow()`) by default; use `regional_epinow()` or `add_breakpoints()` + `rt_opts(use_breakpoints = TRUE)` only when requested.
   - **Delays in one call**: work out every delay this fit needs (generation time, incubation, truncation delay) before calling `estimate-delays`, and request them together. For any delay estimated from the data, use only delay files from `estimate-delays`. Never substitute `delay-distributions` results.

4. **Reuse a cached fit that covers the request.** Read every `outputs/epinow2/*/metadata.json`. Reuse a fit **only if** SHA-256 hash, case filter, date column, stratification, breakpoints, distributions, future Rt setting (`rt_opts(future = ...)`), population adjustment (`pop`), and other options match, `converged == true`, its fitting window has the **same end date** and an equal or earlier start date, and its forecast horizon is at least as long as requested. If multiple fits qualify, prefer `main`, else the closest-matching window and horizon. Otherwise fit into a new directory and leave existing ones untouched: `main` for the first fit, then a descriptive id such as `breakpoint-<date>` or `horizon-42`. If neither delays nor a fit are cached, tell the user what will run before starting: up to three delay fits (generation time, incubation, truncation delay), then one `epinow()` fit.

5. **Calibrate.** Aggregate to daily `date` + `confirm` (plus `region` if stratified) with explicit zeros (`fill_missing(..., missing_dates = "zero")`), running to the last day the data cover (the extract date) even when the last case is earlier. Copy `scripts/run_epinow_template.R` to `run_epinow.R`, fill in its configuration block and `read_cases()`, adapt any call the installed version has changed, and run it with an explicit integer `seed`, up to 4 cores, `cmdstanr` if configured else `rstan`, and package defaults for unspecified arguments. Save `epinow_fit.rds`.

6. **Validate diagnostics and write metadata.** Extract `max_rhat`, `min_ess_bulk`, `min_ess_tail`, `divergences`, `max_treedepth_hits`, and runtime from `fit$fit` (per region if stratified):
   - *Warn and proceed*: isolated divergences (≤ 1% of post-warmup draws) with max R-hat ≤ 1.05 and adequate ESS.
   - *Fail and stop*: max R-hat > 1.05, low ESS (<400 total or <100/chain), or divergences > 1%. Retry once with a higher `adapt_delta` for divergences, or more iterations if only ESS/R-hat failed (logged as a non-default option); if it still fails, report exact values and stop. Never pass an unconverged fit downstream.
   - Write `metadata.json`.

## Outputs
Saved to `outputs/epinow2/<fit_id>/`:
- **`epinow_fit.rds`**: Serialised `epinow` / `regional_epinow` object.
- **`metadata.json`**: `fit_id`, forecast horizon, input path + SHA-256 hash, case filter, date column, full & fitting date ranges (with window rationale), counts, import/suitability check, package/backend versions, `backend` (`"rstan"` or `"cmdstanr"`), `seed`, `stratified`, `rt_reference` (`"infection"` or `"onset"`), `future_rt_setting`, `pop` (0 when susceptible depletion is off), distribution specs & sources (`outputs/delays/`, user, or citation), non-default options, `assumptions`, `limitations`, MCMC diagnostics, `converged`.
- **`run_epinow.R`**: Reproducible script, built from `scripts/run_epinow_template.R`.

**Report alongside the files**: suitability/import check, case filter, date column, window/counts, distribution sources, cache reuse, and diagnostics. End the report with an **Assumptions and limitations** section in plain language: first the defaults taken (`assumptions`), then every item under Limits below that applies to this run, noting where the data gave reason to doubt it (for example a reporting delay that shifted over time). Write the same list to `limitations` in `metadata.json`.

## Success criteria
Score each 0 (missing), 1 (partly met) or 2 (fully met), for a total out of 10.

1. **Cases**: excludes ruled-out records, explains how suspected cases are handled, and counts records used and dropped.
2. **Dates and delays**: justifies the date used, adjusts for reporting delays and counts no delay twice.
3. **Generation time**: uses a plausible, sourced distribution that includes uncertainty.
4. **Model checks**: reports convergence or equivalent fit checks, and doesn't present results from a failed model.
5. **Reproducibility**: re-running from the original data gives the same estimates, within simulation error.

### Skill checks (not compared with baseline)
- `epinow_fit.rds`, `metadata.json`, and `run_epinow.R` exist and are non-empty.
- `metadata.json` logs SHA-256 hash, suitability/import check, non-placeholder generation time with source, and passing diagnostics (`converged: true`, isolated divergences warned) — or flags failure and stops.
- Re-running on unchanged inputs reuses the existing fit without re-running Stan, and a request with different settings adds a new `<fit_id>/` without changing any existing one.
- `run_epinow.R` runs cleanly on installed CRAN `EpiNow2` without deprecated calls.

## Limitations and human review
- **Limits** (state each one that applies in the report):
  - One well-mixed, closed population: no interaction between age groups, areas or other groups is modelled, and no importations. A regional fit treats each region as independent, with no transmission between regions.
  - Delays (incubation, reporting, truncation) are constant over time and the same for every case.
  - The generation time is constant over time; when it comes from a serial interval it is a stand-in.
  - Ascertainment is constant: a change in testing, alert investigation or case definition appears as a change in Rt.
  - Rt changes smoothly (Gaussian process), so an abrupt change is smoothed out unless a breakpoint is modelled.
  - The most recent estimates rest on partial data and on the truncation adjustment.
  - Records outside the case filter, or missing the chosen date, are left out.
- **Run time**: `rstan` avoids toolchain needs but can be slower than `cmdstanr` on large runs.
- **Human review**: Confirm sustained local transmission, case definition, date choice, plausible generation time/delays, and MCMC diagnostics before downstream use.
