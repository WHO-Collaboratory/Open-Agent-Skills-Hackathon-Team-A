---
name: estimate-delays
description: Estimate epidemiological delay distributions (incubation period,
  onset-to-report, onset-to-admission, onset-to-death, report-to-test, or serial
  interval) from a cleaned outbreak line list with double-interval censoring and
  right-truncation via EpiNow2::estimate_dist() (or epidist if explicitly requested).
  Use when a delay will feed an EpiNow2 model (Rt, forecasting or intervention
  impact), or when asked for an incubation period or serial interval. For standalone
  or severity delays, such as time to death, admission, recovery or length of stay,
  use delay-distributions.
---

# Estimate epidemiological delay distributions

## Inputs
- **Required**:
  - Cleaned line list (`.csv`, `.xlsx`, `.rds`, or `.parquet`) with primary and secondary event dates for the target delay (e.g. exposure window to `date_onset`, `date_onset` to `date_reporting`/`date_admission`/`date_outcome`, `date_reporting` to `date_test`, or linked infector–infectee onsets).
  - Delay name(s) (e.g. `incubation`, `onset_to_report`, `serial_interval`).
- **Optional**:
  - Extract cutoff date (`obs_date`), case inclusion filter, output directory (default: `outputs/delays/<delay_name>/`), and overrides for `estimate_dist()` arguments (distribution family, primary distribution, priors).
  - Explicit request to use `epidist` for standalone time-varying, partially pooled, or covariate delay models.

## Tools and resources
- **R packages**:
  - `EpiNow2` (`estimate_dist()` vendors `primarycensored`, runs pre-compiled under `rstan` with no C++ toolchain, uses `cmdstanr` if CmdStan is configured, and returns an uncertain `<dist_spec>` directly via `get_parameters(fit)[["delay"]]`).
  - Optional: `epidist` (standalone flexible models only — compiles `brms`/Stan at runtime, requires a C++ toolchain even under `rstan`, and returns a `brmsfit`, not a `<dist_spec>`; always use `EpiNow2::estimate_dist()` for `calibrate-epinow2`).
  - I/O & provenance: `data.table` or `dplyr`, `readxl` / `readr`, `jsonlite`, `digest`.
- **Docs to inspect first**: `packageVersion("EpiNow2")`, `?EpiNow2::estimate_dist`, `?EpiNow2::get_parameters`, and `vignette("estimate_dist_workflow")` / `https://epiforecasts.io/EpiNow2/`.

## Instructions

1. **Ingest docs first.** Check `packageVersion("EpiNow2")` and `?EpiNow2::estimate_dist` for exact column names, options, and defaults. Do not use deprecated `estimate_delay()`. If `EpiNow2` is missing, install the CRAN binary (`type = "binary"` on macOS/Windows); if `estimate_dist()` is missing in an older install, **stop and ask** before updating to the latest CRAN binary or using `epidist` — never fall back to a method that drops parameter uncertainty. Do this once per session: skip it when another skill has already checked the same installed version.

2. **Prepare paired dates.** Read the line list, compute its SHA-256 hash (`digest::digest(file = ..., algo = "sha256")`), exclude ruled-out records (same default case filter as `calibrate-epinow2` if unspecified), and build the interval table (`pdate_lwr`, `pdate_upr`, `sdate_lwr`, `sdate_upr`, `obs_date`). With daily censoring (`sdate_upr = sdate_lwr + 1`), set `obs_date` to the day after the last date the data cover (`estimate_dist()` requires `obs_date >= sdate_upr`); a file dated the morning after its last day of data already carries that date. Log missing, negative, or extreme delays and check whether delays shift over time. For `serial_interval`, link infector–infectee pairs by identifier, use the infector's onset as the primary event and the infectee's as the secondary, and keep the same `obs_date` so recent pairs are treated as right-truncated. `estimate_dist()` rejects negative delays: if at most ~5% of pairs are negative, drop and count them (this biases the mean upward); if more, **stop**, because onset-based serial intervals are then not a usable stand-in for the generation time. **Stop** if usable pairs are very few (<~15–20). If missingness is severe or delays look strongly time-varying, proceed, log it in `metadata.json`, and flag it in the report.

3. **Reuse cached fit if valid.** Check `outputs/delays/<delay_name>/` for `dist_spec.rds`, `dist_fit.rds`, and `metadata.json`. Reuse if the input hash, delay columns, case filter, `obs_date`, and options match and `converged == true`.

4. **Fit with package defaults.** Save and run `run_estimate_dist.R` with an explicit integer `seed`, multi-core `stan_opts()` (up to 4 cores; `cmdstanr` if working CmdStan is configured, else `rstan`), and `estimate_dist()` defaults unless overridden. Use only `lognormal` or `gamma` for a delay that feeds `calibrate-epinow2`: the model rejects `normal`, `exp`, and `weibull`. When several delays are requested, fit them in one session (in parallel where cores allow), each written to its own directory. Extract the uncertain `<dist_spec>` via `get_parameters(fit)[["delay"]]`. **Never** call `fix_parameters()` or collapse parameters to point estimates.

5. **Check diagnostics and write outputs.** Extract `max_rhat`, `min_ess_bulk`, `min_ess_tail`, `divergences`, `max_treedepth_hits`, and runtime, and sanity-check implied natural-scale mean/SD/quantiles against empirical delays. Apply the same thresholds as `calibrate-epinow2`: warn and proceed on isolated divergences (at most 1% of post-warmup draws) with max R-hat ≤ 1.05 and adequate ESS; fail on max R-hat > 1.05, low ESS (<400 total or <100 per chain), or divergences in more than 1% of post-warmup draws. On failure retry once, with a higher `adapt_delta` for divergences or more iterations if only ESS/R-hat failed, and log the change as a non-default option; **stop and inform the user** with the exact values if the fit still fails. Write all outputs and cite both `EpiNow2` and `primarycensored`.

## Outputs
Saved to `outputs/delays/<delay_name>/`:
- **`dist_spec.rds`**: Uncertain `EpiNow2` `<dist_spec>` ready for `delay_opts()` / `gt_opts()` / `trunc_opts()` (omitted for standalone non-stationary `epidist` fits).
- **`dist_fit.rds`**: Full `<estimate_dist>` (or `epidist`) fit object.
- **`summary.csv`**: Distribution family, parameter estimates with CrIs, natural-scale mean/SD/median/50%/90%/95% quantiles, valid n, dropped count.
- **`metadata.json`**: Input path + SHA-256 hash, delay name, columns, `obs_date`, case filter, counts, options, package versions, `seed`, `reused_cached_fit`, MCMC diagnostics, `converged`, citations.
- **`run_estimate_dist.R`**: Reproducible script.

**Report alongside the files**: valid vs dropped/missing pairs, fitted natural-scale summary with CrIs, cache reuse, diagnostics, and any time-varying delay evidence. End the report with an **Assumptions and limitations** section in plain language: each item under Limits below that applies to this run, noting where the data gave reason to doubt it.

## Success criteria
Score each 0 (missing), 1 (partly met) or 2 (fully met), for a total out of 10.

1. **Records**: uses the correct start and end dates, and counts valid, missing, negative and implausible delays.
2. **Bias**: accounts for dates recorded only to the day and for recent delays not yet observed.
3. **Estimates**: gives the mean, median, spread and 95th percentile, with intervals for the mean and median.
4. **Fit**: compares the fitted distribution with observed delays and reports model checks.
5. **Stability**: checks whether the delay changed during the outbreak and explains the effect.

### Skill checks (not compared with baseline)
- All five output files exist and are non-empty.
- `metadata.json` records SHA-256 hash, `obs_date`, sample counts, and passing diagnostics (`converged: true`) — or flags failure and stops.
- `dist_spec.rds` loads as an **uncertain** `<dist_spec>` (not fixed scalars) with finite, plausible parameters.
- Re-running on unchanged inputs reuses the cached fit without re-running Stan.

## Limitations and human review
- **Limits**: `estimate_dist()` assumes a stationary parametric delay and simple primary event distribution; the same delay for all cases, with no differences by age, area or severity; negative serial intervals cannot be fitted; a serial interval has the same mean as the generation time but is more variable, so using it as one tends to lower Rt for a given growth rate; exposure windows can carry recall bias.
- **Human review**: Confirm paired columns and `obs_date`, check whether delays shifted over the outbreak, and verify that fitted mean, spread, and tail are plausible.
