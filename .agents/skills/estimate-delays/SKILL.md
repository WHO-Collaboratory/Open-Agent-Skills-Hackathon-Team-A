---
name: estimate-delays
description: Estimate epidemiological delay distributions (such as incubation period,
  onset-to-report, onset-to-admission, onset-to-death, report-to-test, or serial
  interval) from a cleaned outbreak line list while accounting for double-interval
  censoring and right-truncation. Uses EpiNow2::estimate_dist() (vendored
  primarycensored engine, pre-compiled with rstan) or epidist if explicitly requested.
  Use as a standalone delay estimation skill or as a shared upstream step called by
  calibrate-epinow2, severity, or descriptive epidemiology skills.
---

# Estimate epidemiological delay distributions

## Inputs
- **Required**:
  - A cleaned line list file (e.g., `.csv`, `.xlsx`, `.rds`, or `.parquet`) containing primary and secondary event date columns for the target delay — e.g.:
    - Exposure window to onset (`date_first_contact`, `date_last_contact`, `date_onset`) for incubation period
    - `date_onset` and `date_reporting` for onset-to-report delay
    - `date_onset` and `date_admission` / `date_outcome` for onset-to-admission / onset-to-death
    - `date_reporting` and `date_test` for report-to-test delay
    - Infector–infectee onset dates (from a linked contacts/transmission-pairs table) for serial interval
  - Name of the delay(s) to estimate (e.g., `incubation`, `onset_to_report`, `serial_interval`).
- **Optional**:
  - Data extract / observation cutoff date (`obs_date`; defaults to the latest secondary event date if not supplied).
  - Case inclusion filter (e.g., excluding ruled-out records; confirm with the user if ambiguous).
  - Parametric distribution family (`"lognormal"` default, or `"gamma"`, `"weibull"`, `"normal"`, `"exp"`).
  - Primary event distribution (`"uniform"` default, or `"expgrowth"` with a fixed growth rate if epidemic-phase bias is a concern).
  - Target output directory (default: `outputs/delays/<delay_name>/`).
  - Explicit request to use `epidist` (e.g., for time-varying delays, partial pooling, or covariate regression) when a C++ / Stan toolchain is available.

## Tools and resources
- **R packages**:
  - `EpiNow2` (using `cmdstanr` if already configured with working CmdStan, otherwise falling back to the pre-compiled `rstan` backend — no C++ toolchain required). Uses `EpiNow2::estimate_dist()`, which vendors the `primarycensored` double-interval-censoring and right-truncation likelihoods (the same underlying engine as `epidist`) without requiring compilation at runtime under `rstan`.
  - Optional: `epidist` (only when explicitly requested for time-varying/covariate delay models and a Stan compilation toolchain is installed).
  - Data I/O and provenance: `data.table` or `dplyr`, `readxl` / `readr`, `jsonlite`, `digest`.
- **Package documentation (must be ingested first)**:
  - Installed `EpiNow2` version, exports, and help pages (`packageVersion("EpiNow2")`, `args(EpiNow2::estimate_dist)`, `?EpiNow2::estimate_dist`, `?EpiNow2::get_parameters`, and `vignette("estimate_dist_workflow", package = "EpiNow2")` / online docs at `https://epiforecasts.io/EpiNow2/`).
  - If `estimate_dist` is not exported in an older installed CRAN release, **stop and inform the user** (asking to update `EpiNow2` or use `epidist`); never fall back to a point-estimate or fixed-parameter method that fails to propagate parameter uncertainty.

## Instructions

1. **Ingest the delay-estimation documentation first.**
   - Check `packageVersion("EpiNow2")` and inspect `?EpiNow2::estimate_dist` (and `vignette("estimate_dist_workflow")` / online docs) to confirm exact input column names (`pdate_lwr`, `pdate_upr`, `sdate_lwr`, `sdate_upr`, `obs_date`), supported distribution families, priors, and how to extract the fitted `<dist_spec>` (e.g., `get_parameters()`).
   - Do not use deprecated `estimate_delay()` when `estimate_dist()` is available, as `estimate_delay()` does not account for double-interval censoring or right-truncation.

2. **Inspect and prepare the paired event dates.**
   - Read the line list (and companion contacts/pairs sheet if estimating serial intervals) and compute the input file SHA-256 fingerprint (`digest::digest(file = ..., algo = "sha256")`).
   - Apply the case filter (always excluding explicitly ruled-out / test-negative records unless the user specifies otherwise).
   - Construct the date-interval table:
     - Single-day primary event: `pdate_lwr = primary_date`, `pdate_upr = primary_date + 1`.
     - Interval-censored primary window (e.g., exposure window): `pdate_lwr = date_first_contact`, `pdate_upr = date_last_contact + 1`.
     - Single-day secondary event: `sdate_lwr = secondary_date`, `sdate_upr = secondary_date + 1`.
     - `obs_date`: the data extract cutoff date (explicitly set if known; otherwise note `max(sdate_upr)`).
   - Check data quality and log counts: total rows, missing primary/secondary dates, negative or impossible delays (`sdate_upr <= pdate_lwr`, except where negative serial intervals are biologically plausible and handled explicitly), extreme outliers, and whether empirical delays appear to shift substantially over time.
   - **Stop and ask the user** if usable sample size is very small (e.g., fewer than ~15–20 valid pairs), if missingness is severe, or if delays look strongly time-varying (since `estimate_dist()` assumes a stationary delay distribution; `epidist` may be needed instead).

3. **Check for an existing matching delay fit before running Stan.**
   - Inspect `outputs/delays/<delay_name>/` for `dist_fit.rds`, `dist_spec.rds`, and `metadata.json`.
   - Reuse the existing fit **only if** the input SHA-256 hash, delay definition/columns, case filter, `obs_date`, distribution family, primary distribution, and options match AND `converged == true`.
   - If valid and matching, load and return the cached `dist_spec.rds` without refitting and report that the cached fit was reused.

4. **Fit the delay distribution using defaults (or user-confirmed choices).**
   - Stick to `EpiNow2::estimate_dist()` defaults (`dist = "lognormal"`, `primary = "uniform"`, default priors, default `obs_time_threshold = 2`) unless the user specifies another family/prior or asks to compare candidate families (e.g., lognormal vs gamma vs weibull).
   - Write a reproducible script `run_estimate_dist.R` in `outputs/delays/<delay_name>/` with an explicit integer `seed` and multi-core `stan_opts()` (up to 4 cores; `backend = "cmdstanr"` if working CmdStan is configured, falling back to `backend = "rstan"`), run `estimate_dist()`, and extract the **uncertain** `<dist_spec>` via `get_parameters(fit)[["delay"]]` (which preserves posterior parameter uncertainty as `Normal(mean, sd)` parameters).
   - **Never collapse or discard parameter uncertainty**: do not call `fix_parameters()`, do not replace uncertain parameters with point estimates/medians, and do not substitute an estimator that fails to propagate uncertainty downstream.
   - Save `dist_fit.rds` (full fit object) and `dist_spec.rds` (uncertain `<dist_spec>`, ready for `EpiNow2::delay_opts()` / `gt_opts()` / `trunc_opts()`).

5. **Check MCMC diagnostics and posterior fit.**
   - Extract Stan diagnostics (`max_rhat`, `min_ess_bulk`, `min_ess_tail`, `divergences`, `max_treedepth_hits`, `runtime_sec`).
   - Compare implied natural-scale summary statistics (mean, SD, median, 90th/95th percentiles) against the empirical distribution as a basic sanity check (accounting for right-truncation widening the fitted distribution relative to raw recent delays).
   - **Warn vs stop on diagnostics**: a few isolated divergent transitions (e.g., $\le 1\%$ of post-warmup draws) with $\max(\hat{R}) \le 1.05$ and adequate ESS should be logged and reported as a warning rather than aborting. **Stop and inform the user** if $\max(\hat{R}) > 1.05$, ESS is low, or divergences are substantial ($> 1\%$ of draws) before altering defaults or passing `dist_spec.rds` downstream.

6. **Write standardised outputs and report provenance.**
   - Write `summary.csv`, `metadata.json`, `dist_fit.rds`, `dist_spec.rds`, and `run_estimate_dist.R` to `outputs/delays/<delay_name>/`.
   - Cite both `EpiNow2` and `primarycensored` in `metadata.json` and the response (as requested by `estimate_dist()` documentation).

## Outputs
Saved to `outputs/delays/<delay_name>/` (or a user-specified directory):

- **`dist_spec.rds`**: Serialised `EpiNow2` `<dist_spec>` object (with parameter uncertainty preserved) ready to pass into `delay_opts()`, `gt_opts()`, or `trunc_opts()`.
- **`dist_fit.rds`**: Full `<estimate_dist>` (or `epidist`) fitted object for diagnostics and re-extraction.
- **`summary.csv`**: Tidy parameter and natural-scale summary table (distribution family, parameter estimates with CrIs, natural-scale mean, SD, median, 50%/90%/95% quantiles, sample size $n$, dropped count).
- **`metadata.json`**: Provenance and cache manifest (input path + SHA-256 hash, delay name, date columns, `obs_date`, case filter, $n$ valid / dropped / missing, distribution family, primary distribution, `EpiNow2`/`R` versions, `seed`, `reused_cached_fit`, MCMC diagnostics, `converged`, citations).
- **`run_estimate_dist.R`**: Reproducible R script generating the outputs from the cleaned line list.

**Must be reported alongside the files**:
- Sample size used vs missing/excluded pairs (and why rows were dropped).
- Fitted distribution family, natural-scale mean/SD/median (with CrIs), and censoring/truncation settings (`obs_date`, `primary`).
- Whether a cached fit was reused, MCMC diagnostic status, and any evidence of time-varying delays.

## Success criteria
- `outputs/delays/<delay_name>/` contains non-empty `dist_spec.rds`, `dist_fit.rds`, `summary.csv`, `metadata.json`, and `run_estimate_dist.R`.
- `metadata.json` records a valid input SHA-256 hash, explicit `obs_date`, sample counts, and passing MCMC diagnostics (`max_rhat <= 1.05`, `converged: true`) — or explicitly flags failed convergence and stops.
- `dist_spec.rds` loads cleanly as an **uncertain** `EpiNow2` `<dist_spec>` object (parameters carry posterior uncertainty, not fixed scalars) with plausible, finite parameters and credible intervals.
- Re-running on unchanged data and settings reuses the cached fit without re-running Stan.

## Limitations and human review
- **Known limits and assumptions**:
  - `EpiNow2::estimate_dist()` assumes a **stationary** parametric delay distribution (`lognormal`, `gamma`, `normal`, `exp`, or `weibull`) and a uniform (or fixed-rate exponential) primary event distribution; it does not jointly estimate epidemic growth rate, left-truncation, covariates, or time-varying delays (use `epidist` when those are needed and a toolchain is available).
  - Serial intervals estimated from contact/tracing pairs can include negative values (pre-symptomatic transmission), which positive-only parametric families cannot capture directly, and serial intervals differ from generation times when incubation periods vary.
  - Exposure windows (`date_first_contact` to `date_last_contact`) may suffer from recall bias or incomplete contact history.
- **What a person must check before using the output**:
  - Confirm that the paired date columns accurately represent the intended epidemiological delay and that `obs_date` matches the true data-extract cutoff.
  - Check whether delays changed over the outbreak (e.g., faster reporting after response start, or growing lab backlogs) before applying a stationary distribution downstream.
  - Verify that the fitted natural-scale mean, spread, and upper tail are biologically and operationally plausible for the outbreak.
