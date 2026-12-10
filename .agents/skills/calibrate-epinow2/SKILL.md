---
name: calibrate-epinow2
description: Calibrate, validate, and cache an EpiNow2 Bayesian transmission model
  from a cleaned outbreak line list, or reuse an existing calibrated fit when the
  data and settings match. Use as the shared calibration step called by downstream
  epidemiology skills (such as transmission estimation, forecasting, or intervention
  impact) or when asked directly to fit an EpiNow2 model.
---

# Calibrate an EpiNow2 model

## Inputs
- **Required**:
  - A cleaned line list file (e.g., `.csv`, `.xlsx`, `.rds`, or `.parquet`) containing at least one valid case event date column (typically `date_reporting` and/or `date_onset`) and one row per case or validated alert.
- **Optional**:
  - Case classification column (e.g., `case_type`) and inclusion rule (e.g., confirmed only vs confirmed + suspected/probable).
  - Pathogen name or user-supplied epidemiological distributions: generation time (`gt_opts`), incubation period, onset-to-report delay (`delay_opts`), and right-truncation (`trunc_opts`) — or historical data snapshots (if available) for `estimate_truncation()`.
  - Additional sheets/tables in the same dataset that support delay estimation (e.g., exposure/contact dates or transmission pairs).
  - Geography column (e.g., `sub_county`, `region`) if sub-region stratification (`regional_epinow`) is requested.
  - Known intervention date(s) if breakpoint modelling (`use_breakpoints`) is requested.
  - Fitting window start date or length (default: most recent **8–12 generation times** when the series is longer, unless a full-outbreak trajectory or earlier intervention assessment is requested).
  - Target calibration directory (default: `outputs/epinow2/`).
  - Explicit overrides for `EpiNow2` options (`rt_opts`, `gp_opts`, `obs_opts`, `forecast_opts`, `stan_opts`, `CrIs`).

## Tools and resources
- **Upstream skills (called or reused when estimating delays or right-truncation)**:
  - `estimate-delays` (`.agents/skills/estimate-delays/SKILL.md`) — estimates delay distributions (incubation, onset-to-report, serial interval, etc.) from the cleaned line list using `EpiNow2::estimate_dist()` (vendored `primarycensored` engine, pre-compiled `rstan`), saving reusable `<dist_spec>` objects in `outputs/delays/<delay_name>/`.
  - `nowcast-cases` (`.agents/skills/nowcast-cases/SKILL.md`) — estimates right-truncation / nowcasts via `EpiNow2::estimate_truncation()` or `baselinenowcast`, saving a reusable truncation `<dist_spec>` (`truncation_dist.rds`) and nowcasted counts (`nowcast.csv`) in `outputs/nowcast/`.
- **R packages**:
  - `EpiNow2` (**CRAN binary release** — do not install from GitHub `main` unless explicitly requested, as `main` requires C++ compilation). If not installed, ask before installing the CRAN binary via `install.packages("EpiNow2")`.
  - **Stan backend**: Prefer `cmdstanr` (`stan_opts(backend = "cmdstanr", ...)`) when both `cmdstanr` and a working CmdStan installation are already configured (`!is.null(tryCatch(cmdstanr::cmdstan_version(), error = function(e) NULL))`); otherwise — or if `cmdstanr` compilation/execution fails — fall back automatically to `EpiNow2`'s default pre-compiled `rstan` backend (ships with CRAN binaries, requires no C++ toolchain). Never silently install CmdStan.
  - Data I/O and provenance: `data.table` or `dplyr`, `readxl` / `readr`, `jsonlite`, `digest`.
  - Optional literature parameter lookup (only when a known pathogen is named and explicitly cited): `epiparameter`, falling back to web search for peer-reviewed or authoritative public-health sources if `epiparameter` is unavailable or has no match.
- **EpiNow2 documentation (must be ingested before modelling)**:
  - Installed package version, exports, and help pages (`packageVersion("EpiNow2")`, `getNamespaceExports("EpiNow2")`, `args()`, and `?` for `epinow`, `regional_epinow`, `*_opts()`, `add_breakpoints`, and `fill_missing`).
  - Online documentation and workflow/model vignettes at `https://epiforecasts.io/EpiNow2/` (in particular the `estimate_infections_workflow` and model definition articles, which cover model assumptions and suitability and may not be bundled in local package installs).

## Instructions

1. **Ingest the EpiNow2 documentation first.**
   - Inspect the installed CRAN version (`packageVersion("EpiNow2")`), its exported functions, and the exact signatures/help pages for `epinow`, `regional_epinow`, `gt_opts`, `delay_opts`, `trunc_opts`, `rt_opts`, `gp_opts`, `obs_opts`, `forecast_opts`, `stan_opts`, `add_breakpoints`, and `fill_missing`.
   - Also consult the online `EpiNow2` workflow and model documentation (`https://epiforecasts.io/EpiNow2/articles/`) for documented model assumptions, defaults, and suitability guidance.
   - Match the installed version's exact API; do not upgrade to GitHub `main` or rely on memory of another version.

2. **Inspect the line list and check model suitability against EpiNow2's assumptions.**
   - Read the line list (and any data dictionary or companion sheets such as contacts/exposures) and compute the input file's SHA-256 fingerprint (`digest::digest(file = ..., algo = "sha256")`).
   - Summarise row counts, case classifications, date columns (missingness and range), geography counts (if present), and any import/origin information.
   - Check suitability following the `EpiNow2` documentation — in particular, **verify that the data reflects sustained local transmission in a largely closed population rather than being dominated by imported cases**, and that there are enough non-zero case counts and time span to inform the model.
   - **Stop and ask the user** (do not silently fit `EpiNow2`) if the data appears unsuitable — for example, if imported cases dominate, if counts are too sparse/short to support estimation, or if key date columns are missing or unusable.

3. **Resolve modelling inputs (estimate from data, use EpiNow2 defaults, or ask).**
   - Follow a **default-or-ask** rule: use `EpiNow2`'s defaults for model structure, priors, GP, observation model, forecast horizon, and Stan sampling unless the user overrides them or diagnostics require revisiting them.
   - Resolve the inputs where `EpiNow2` has no disease-specific default:
     - **Case inclusion**: Always exclude explicitly ruled-out / test-negative records. If both confirmed and suspected/probable cases exist and the user has not specified an inclusion rule, **ask the user** before fitting.
     - **Date column and right-truncation (`trunc_opts` via `nowcast-cases`)**:
       - Prefer the valid, sufficiently complete event date **closest to infection** (typically `date_onset` over `date_reporting`, and `date_reporting` over later dates such as `date_test`, `date_admission`, or `date_outcome`), so changes in transmission are smeared as little as possible by downstream delays. If the earliest date column has substantial missingness, **ask the user** before falling back to a later date column.
       - Whenever the chosen event series is right-truncated by a later reporting/confirmation step (e.g., `date_onset` truncated by `date_reporting`, confirmed cases truncated by `date_test`, or historical snapshots showing incomplete recent counts), check `outputs/nowcast/` for a matching valid result or invoke the **`nowcast-cases`** skill first:
         - **Preferred (preserves joint structure)**: pass the **raw observed counts** + `trunc_opts(dist = readRDS("outputs/nowcast/truncation_dist.rds"))` into `epinow()` (works for both parametric `<dist_spec>` from `EpiNow2::estimate_truncation()` and `NonParametric(pmf)` from `baselinenowcast`; record `dist_has_uncertainty` from nowcast metadata).
         - **If delays are strongly time-varying or only nowcasted counts are available**: warn the user that fitting `epinow()` to point-estimate nowcasted counts discards nowcasting uncertainty, and **ask** whether to proceed with nowcasted medians (`trunc_opts()` = `Fixed(0)`, caveat recorded), pool fits across nowcast draws, or use a stationary truncation distribution.
       - If right-truncation is present but neither snapshots nor a later report/test date exist to estimate it, warn the user and ask how to proceed.
     - **Generation time (`gt_opts`)**: **Never silently use EpiNow2's placeholder default `Fixed(1)`.** Use a user-supplied distribution, or call **`estimate-delays`** on contact/transmission-pair data if available (noting the distinction between serial interval and generation time). If a known pathogen is named, check `epiparameter` first and fall back to web search for peer-reviewed/authoritative public-health sources (recording exact citation/DOI/URL). If generation time is still missing, novel, or only available from literature/web candidates, **stop and ask the user** to confirm before fitting.
     - **Delays (`delay_opts` via `estimate-delays`)**: Specify only the delay(s) from **infection to the chosen event date** (never double-count a reporting delay already handled via `trunc_opts()`). When estimating a delay from the line list, check `outputs/delays/<delay_name>/` or invoke **`estimate-delays`** and load its `dist_spec.rds`:
       - If modelling by `date_onset`: `delay_opts()` covers the **incubation period** only (call `estimate-delays` if exposure-to-onset dates exist, or use a user-supplied / confirmed literature distribution; if unavailable, **ask the user** whether to supply one or run without an incubation delay, noting that estimated timing will reflect onset rather than infection).
       - If modelling by `date_reporting` (or a later event): `delay_opts()` combines incubation period + onset-to-event delay (call `estimate-delays` for onset-to-report/event delay).
     - **Fitting window length**: Default to the most recent **8–12 generation times** when the line list spans longer than that — long enough to inform current transmission and account for delays without unnecessary Stan/GP runtime or mixing old surveillance/delay regimes. Use the full available series if the outbreak is shorter (noting when it is under ~3 generation times), or extend the window earlier when the user wants a full-outbreak trajectory or is assessing an earlier intervention breakpoint; confirm with the user if the choice is ambiguous.
     - **Scope**: Run an overall outbreak model (`epinow()`) by default. Use `regional_epinow()` only when sub-region estimates are requested, and `add_breakpoints()` + `rt_opts(use_breakpoints = TRUE)` only when intervention breakpoint date(s) are requested.

4. **Check for an existing matching calibrated fit before running Stan.**
   - Inspect the target calibration folder (default `outputs/epinow2/`) for `epinow_fit.rds` and `metadata.json`.
   - Reuse the existing fit **only if all of the following match**:
     1. Input file SHA-256 hash matches.
     2. Case filter, date column, fitting window (`fit_start_date`–`fit_end_date`), included case count, stratification, and breakpoints match.
     3. Generation time, delay, truncation, and model options match.
     4. Recorded diagnostics show acceptable convergence (`converged == true`).
   - If a valid matching fit exists, skip recalibration, report that the cached fit was reused, and return its path. If an existing fit differs or failed convergence, explain what changed and refit (or ask before overwriting an intentionally preserved run).

5. **Prepare incidence data and calibrate the model.**
   - Aggregate the filtered line list to daily counts with columns `date` (`Date`) and `confirm` (integer), plus `region` for `regional_epinow()`, filling missing dates within the observation window with explicit zeros (`fill_missing(data, missing_dates = "zero")`).
   - Write a standalone, reproducible script `run_epinow.R` in the calibration directory that loads the data (and any upstream `dist_spec.rds` / `truncation_dist.rds` artefacts from `outputs/delays/` and `outputs/nowcast/`), constructs the exact distributions and options, sets an explicit integer `seed`, selects `backend = "cmdstanr"` if `cmdstanr` + working CmdStan are available (falling back to default `backend = "rstan"` if missing or if `cmdstanr` fails) with multi-core sampling (up to 4 cores, e.g. `cores = min(4L, max(1L, parallel::detectCores(), na.rm = TRUE))`), and runs `epinow()` (or `regional_epinow()`) keeping `EpiNow2` defaults for all unspecified arguments.
   - Execute `run_epinow.R` and save the fitted object to `epinow_fit.rds`.

6. **Validate MCMC diagnostics and write provenance metadata.**
   - Extract sampler diagnostics from the fitted Stan object (`fit$fit`, or per region for `regional_epinow`): maximum $\hat{R}$, minimum bulk and tail ESS, divergent transitions, max treedepth exceedances, and runtime.
   - Evaluate convergence:
     - **Pass with warning**: a small number of isolated divergent transitions (e.g., $\le 1\%$ of post-warmup draws) when $\max(\hat{R}) \le 1.05$ and ESS is adequate should **not** abort the run — log the count/share in `metadata.json`, warn the user, and proceed.
     - **Fail and stop**: flag failed convergence if $\max(\hat{R}) > 1.05$, minimum ESS $< 400$ (or $< 100$ per chain), or divergent transitions are persistent/substantial (e.g., $> 1\%$ of post-warmup draws, or accompanied by poor $\hat{R}$ / ESS).
   - Write `metadata.json` recording all inputs, data fingerprint, suitability/import check, distribution specifications and sources, non-default options, package versions, `seed`, and diagnostics (`converged: true/false`).
   - **Stop and inform the user** if calibration errors or diagnostics fail: report exact diagnostic values and ask before altering `EpiNow2` defaults (such as `warmup`, `samples`, `adapt_delta`, or model priors). Never silently pass an unconverged fit to downstream skills.

## Outputs
Saved to `outputs/epinow2/` (or a user-specified calibration directory) for reuse by downstream epidemiology skills:

- **`epinow_fit.rds`**: Serialised `epinow` or `regional_epinow` fit object.
- **`metadata.json`**: Machine-readable provenance and cache-validation manifest containing:
  - Input file path and SHA-256 hash; case filter; date column; full data date range and fitting window (`fit_start_date`, `fit_end_date`, window rationale); included/excluded counts; data extract date.
  - Local-transmission / import-status check (column summary if present, or explicit note that import status was not recorded).
  - Package versions (`R`, `EpiNow2`, Stan backend), `seed`, `reused_cached_fit`, and `stratified`.
  - Exact specifications and sources (upstream `outputs/delays/` or `outputs/nowcast/` paths, user-supplied, or literature citation/DOI/URL) for generation time, incubation period, reporting delay, truncation, and breakpoints.
  - Any non-default `EpiNow2` arguments (empty if defaults were used).
  - MCMC diagnostics (`max_rhat`, `min_ess_bulk`, `min_ess_tail`, `divergences`, `max_treedepth_hits`, `runtime_sec`, `converged`).
- **`run_epinow.R`**: Standalone R script reproducing the calibration from the cleaned line list.

**Must be reported alongside the files**:
- Suitability check outcome (including local-transmission / import check), case filter, date column, and date range/counts.
- Generation time and delay distributions used and their exact sources.
- Whether an existing calibrated fit was reused or a new model was fitted, plus MCMC diagnostic status.

## Success criteria
- `outputs/epinow2/` (or the target directory) contains non-empty `epinow_fit.rds`, `metadata.json`, and `run_epinow.R`.
- `metadata.json` records a valid SHA-256 input fingerprint, a documented local-transmission/suitability check, a non-placeholder generation time (not `Fixed(1)`) with its source, and passing convergence diagnostics (`max_rhat <= 1.05`, adequate ESS, no excessive divergences, `converged: true`, with any isolated divergences explicitly warned) — or explicitly flags failed convergence and stops.
- Re-running on the same line list and settings detects the matching `metadata.json` + `epinow_fit.rds` and reuses the calibrated fit without re-running Stan.
- `run_epinow.R` runs cleanly on the installed CRAN `EpiNow2` version (using `cmdstanr` when configured or falling back to pre-compiled `rstan`) without deprecated calls.

## Limitations and human review
- **Known limits and assumptions**:
  - Inherits all modelling assumptions documented in `EpiNow2` (renewal-equation dynamics in a closed, homogeneously mixing population; stationary delay distributions; smooth Gaussian Process prior for $\log R_t$; sensitivity to surveillance or testing changes).
  - Using CRAN binaries with `rstan` avoids toolchain requirements but can be slower than `cmdstanr` on very large multi-region runs.
- **What a person must check before downstream skills use the fit**:
  - Confirm that the outbreak reflects sustained local transmission (not import-driven) and that the case definition and date column match the surveillance context.
  - Verify that generation time and delay specifications are epidemiologically plausible for the pathogen and unaffected by distortion in the line list.
  - Review MCMC diagnostics before trusting any downstream transmission estimates, forecasts, or intervention assessments built on `epinow_fit.rds`.
