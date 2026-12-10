---
name: calibrate-epinowcast
description: Calibrate, validate, and cache a joint epinowcast Bayesian nowcasting
  and renewal-equation model from a right-truncated cleaned outbreak line list when
  epinowcast, cmdstanr, and a working CmdStan toolchain are available. Use as an
  alternative calibration step to calibrate-epinow2 when right-truncation or
  time-varying reporting delays benefit from joint nowcasting and Rt estimation.
---

# Calibrate an epinowcast model

## Inputs
- **Required**:
  - A cleaned line list file (e.g., `.csv`, `.xlsx`, `.rds`, or `.parquet`) containing both a **reference event date** closest to infection (e.g., `date_onset`) and a **report/observation date** (e.g., `date_reporting`, or `date_test` for confirmed-only counts) so a reporting triangle can be built — **or** a pre-built reporting triangle (`reference_date`, `report_date`, `confirm`).
- **Optional**:
  - Case classification column (e.g., `case_type`) and inclusion rule.
  - Pathogen name or user-supplied distributions: generation time (and incubation/latent delay if modelling infections prior to the reference event).
  - Geography/stratum column (e.g., `sub_county`, `region`) if stratified nowcasting/Rt is requested.
  - Known intervention date(s) if step-change covariates in `enw_expectation(r = ...)` are requested.
  - Fitting window start date or length (default: most recent **8–12 generation times** when the series is longer, unless a full-outbreak trajectory or earlier intervention assessment is requested).
  - Target calibration directory (default: `outputs/epinowcast/`).
  - Explicit overrides for `epinowcast` modules (`enw_expectation`, `enw_reference`, `enw_report`, `enw_obs`, `enw_fit_opts`).

## Tools and resources
- **Prerequisite toolchain check (required)**:
  - `epinowcast` (installable as an R binary from `https://epinowcast.r-universe.dev`), **`cmdstanr`**, and a **configured CmdStan + C++ toolchain** (`!is.null(tryCatch(cmdstanr::cmdstan_version(), error = function(e) NULL))`).
  - Note: even when `epinowcast` is installed as a binary from r-universe, it compiles its Stan model at runtime via `cmdstanr` — if CmdStan or a C++ toolchain is missing, **do not attempt to compile or install CmdStan silently**; stop and hand off to `calibrate-epinow2` (which uses pre-compiled CRAN `rstan` binaries).
- **Upstream skill**:
  - `estimate-delays` (`.agents/skills/estimate-delays/SKILL.md`) — when generation time / serial interval or latent delays need to be estimated from the line list / contacts data.
- **R packages**:
  - `epinowcast`, `cmdstanr`, `data.table` or `dplyr`, `readxl` / `readr`, `jsonlite`, `digest`.
  - Optional literature lookup (for known pathogens, explicitly cited): `epiparameter`, falling back to web search for peer-reviewed/authoritative public-health sources.
- **epinowcast documentation (must be ingested before modelling)**:
  - Installed package version, exports, and help pages (`packageVersion("epinowcast")`, `args()`, and `?` for `enw_preprocess_data`, `enw_expectation`, `enw_reference`, `enw_report`, `enw_obs`, `enw_fit_opts`, `enw_model`, `epinowcast`, `summary.epinowcast`).
  - Online documentation and model vignettes at `https://package.epinowcast.org/` (especially the model definition and Rt / renewal-equation workflow articles).

## Instructions

1. **Verify toolchain availability and ingest epinowcast documentation first.**
   - Run a quick R check confirming `epinowcast`, `cmdstanr`, and `cmdstanr::cmdstan_version()` all succeed. If any component is missing, **stop immediately** and signal the caller to fall back to `calibrate-epinow2` (or ask the user if they want to set up CmdStan).
   - Inspect `packageVersion("epinowcast")`, exported functions, help pages (`enw_preprocess_data`, `enw_expectation`, `enw_reference`, `enw_report`, `enw_obs`, `enw_fit_opts`, `epinowcast`, `summary.epinowcast`), and the online documentation at `https://package.epinowcast.org/` for current syntax, defaults, and model assumptions.

2. **Inspect the line list, build the reporting triangle, and check suitability.**
   - Read the line list and compute the input file SHA-256 fingerprint (`digest::digest(file = ..., algo = "sha256")`).
   - Check suitability against `epinowcast`'s documented assumptions — in particular, **verify that the data reflects sustained local transmission in a largely closed population rather than being dominated by imported cases**, and that both reference and report dates are usable with non-trivial reporting delays and enough counts/time span.
   - **Stop and ask the user (or hand off to `calibrate-epinow2`)** if imported cases dominate, if counts are too sparse/short, or if there is **no clear evidence of right-truncation / reporting delay** in the modelled series (when there is no right-truncation, `calibrate-epinow2` is preferred because it propagates uncertainty in generation time and latent delays, whereas `epinowcast` uses fixed PMFs).

3. **Resolve modelling inputs (default-or-ask).**
   - Stick to `epinowcast`'s documented defaults for `enw_reference()`, `enw_report()`, `enw_obs()`, `enw_expectation()`, and `enw_fit_opts()` unless the user specifies overrides (e.g., time-varying reporting hazards or day-of-week report effects when clearly present in the reporting triangle) or diagnostics require revisiting them.
   - Resolve key epidemiological inputs before fitting:
     - **Case inclusion**: Always exclude explicitly ruled-out / test-negative records; **ask the user** if both confirmed and suspected/probable cases exist and inclusion is unspecified.
     - **Reference and report dates**: Prefer the valid, sufficiently complete event date **closest to infection** as `reference_date` (typically `date_onset`) paired with the truncating `report_date` (typically `date_reporting`, or `date_test` for confirmed-only counts). Drop and log rows with missing dates or negative delays (`report_date < reference_date`).
     - **Generation time**: Required for the renewal-equation expectation model in `enw_expectation()`. Use a user-supplied distribution, call `estimate-delays` on contact/transmission-pair data if available, or for a known pathogen check `epiparameter` with a web-search fallback to peer-reviewed/authoritative sources. If missing, novel, or only literature candidates exist, **stop and ask the user** to confirm before fitting. Note that `epinowcast` takes a **fixed** generation-time PMF (it does not propagate generation-time parameter uncertainty).
     - **Latent delay (infection to reference event)**: When `reference_date` is post-infection (e.g., `date_onset`), pass the incubation/latent delay PMF to `enw_expectation()` (calling `estimate-delays` if exposure-to-onset dates exist, or using a user-supplied / confirmed literature distribution; if unavailable, **ask the user** whether to supply one or model timing at the reference event rather than infection). As with generation time, `epinowcast` takes a fixed PMF and does not propagate latent-delay uncertainty.
     - **Fitting window length**: Default to the most recent **8–12 generation times** when the line list spans longer than that (unless a full-outbreak trajectory or earlier intervention assessment is requested; confirm if ambiguous), choosing `max_delay` to cover the bulk of observed reporting delays.
     - **Scope (stratification and interventions)**: Overall outbreak by default; stratify by region/group or include intervention step-change covariates in `enw_expectation(r = ...)` only when requested.

4. **Check for an existing matching calibrated fit before running Stan.**
   - Inspect `outputs/epinowcast/` (or the target calibration directory) for `epinowcast_fit.rds` and `metadata.json`.
   - Reuse the existing fit **only if** the input SHA-256 hash, case filter, reference/report date columns, fitting window, `max_delay`, generation time, module formulas/options, and stratification match AND `converged == true`.
   - If valid and matching, skip recalibration, report that the cached fit was reused, and return its path.

5. **Preprocess the reporting triangle and calibrate the model.**
   - Construct the reporting triangle (`reference_date`, `report_date`, `confirm`, plus group column if stratified) and preprocess with `enw_preprocess_data()`.
   - Write a reproducible script `run_epinowcast.R` in `outputs/epinowcast/` that sets an explicit integer `seed`, compiles/loads the model via `enw_model()`, configures parallel chains (up to 4 cores via `enw_fit_opts()`), and fits `epinowcast()` with `enw_expectation()` configured for the renewal equation using the generation time PMF, keeping package defaults for unspecified modules.
   - Execute `run_epinowcast.R` and save the fitted object to `epinowcast_fit.rds`.

6. **Validate MCMC diagnostics and write provenance metadata.**
   - Extract CmdStan/epinowcast sampler diagnostics (`max_rhat`, `min_ess_bulk`, `min_ess_tail`, `divergences`, `max_treedepth_hits`, `runtime_sec`).
   - Evaluate convergence:
     - **Pass with warning**: a few isolated divergent transitions (e.g., $\le 1\%$ of post-warmup draws) when $\max(\hat{R}) \le 1.05$ and ESS is adequate should **not** abort the run — log the count/share in `metadata.json`, warn the user, and proceed.
     - **Fail and stop**: flag failed convergence if $\max(\hat{R}) > 1.05$, minimum ESS $< 400$ (or $< 100$ per chain), or divergent transitions are substantial ($> 1\%$ of draws, or accompanied by poor $\hat{R}$ / ESS).
   - Write `metadata.json` recording all inputs, SHA-256 fingerprint, suitability/import check, reporting-triangle bounds, generation time source, module specifications, package/CmdStan versions, `seed`, and diagnostics (`converged: true/false`).
   - **Stop and inform the user (or signal fallback to `calibrate-epinow2`)** if compilation, runtime execution, or convergence fails before altering defaults; never silently pass an unconverged fit downstream.

## Outputs
Saved to `outputs/epinowcast/` (or a user-specified calibration directory) for reuse by downstream epidemiology skills:

- **`epinowcast_fit.rds`**: Serialised `epinowcast` fit object (jointly containing nowcasted counts, reporting-delay parameters, latent infections, and $R_t$ / growth-rate posteriors).
- **`metadata.json`**: Machine-readable provenance and cache-validation manifest (`engine: "epinowcast"`, input path + SHA-256 hash, case filter, reference/report date columns, fitting window `fit_start_date`–`fit_end_date`, `max_delay`, local-transmission/import check, package + CmdStan versions, `seed`, `reused_cached_fit`, `stratified`, generation time & module specs/sources, MCMC diagnostics, `converged`).
- **`run_epinowcast.R`**: Standalone R script reproducing the calibration from the cleaned line list.

**Must be reported alongside the files**:
- Toolchain status (`epinowcast`, `cmdstanr`, CmdStan version), suitability/import check, case filter, reference/report dates, fitting window, and dropped rows.
- Generation time source and any non-default reporting/expectation module settings.
- Whether a cached fit was reused or a new model was calibrated, plus MCMC diagnostic status.

## Success criteria
- `outputs/epinowcast/` contains non-empty `epinowcast_fit.rds`, `metadata.json`, and `run_epinowcast.R`.
- `metadata.json` records `engine: "epinowcast"`, a valid input SHA-256 fingerprint, a documented local-transmission/suitability check, a verified generation time with its source, and passing convergence diagnostics (`max_rhat <= 1.05`, adequate ESS, no excessive divergences, `converged: true`, with any isolated divergences warned) — or explicitly flags failure and stops.
- Re-running on unchanged data and settings detects and reuses `epinowcast_fit.rds` without recompiling or re-running CmdStan.
- When `epinowcast` / `cmdstanr` / CmdStan is unavailable, the skill stops cleanly without attempting broken compilation so the caller can fall back to `calibrate-epinow2`.

## Limitations and human review
- **Known limits and assumptions**:
  - **Fixed generation-time and latent-delay PMFs**: `epinowcast` does not propagate parameter uncertainty in the generation time or incubation/latent delay distributions; credible intervals for $R_t$ may therefore be narrower than in `EpiNow2` when those distributions are uncertain (consider sensitivity runs if uncertainty is large, and prefer `calibrate-epinow2` when right-truncation is absent).
  - Requires a working C++ compiler and CmdStan installation (`epinowcast` compiles its Stan model at runtime even when installed as an r-universe binary), and initial model compilation plus sampling can be slow on large reporting triangles.
  - Inherits all modelling assumptions documented in `epinowcast` (renewal-equation dynamics in a closed population, chosen reporting-hazard structure, sensitivity of $R_t$ to generation time and surveillance/testing shifts).
- **What a person must check before downstream skills use the fit**:
  - Confirm that the outbreak reflects sustained local transmission (not import-driven), that the reporting triangle dates and `max_delay` match surveillance operations, and that generation time is plausible.
  - Review MCMC diagnostics and posterior predictive checks of the reporting triangle before trusting downstream transmission estimates or forecasts.
