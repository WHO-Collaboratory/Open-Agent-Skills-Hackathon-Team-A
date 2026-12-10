---
name: calibrate-epinowcast
description: Calibrate, validate, and cache a joint epinowcast Bayesian nowcasting
  and renewal-equation model from a right-truncated line list when epinowcast,
  cmdstanr, and CmdStan are available. Alternative to calibrate-epinow2 when
  right-truncation or time-varying reporting delays warrant joint estimation.
---

# Calibrate an epinowcast model

## Inputs
- **Required**:
  - Cleaned line list (`.csv`, `.xlsx`, `.rds`, or `.parquet`) with a reference event date closest to infection (e.g. `date_onset`) and a truncating report date (e.g. `date_reporting`, `date_test`), **or** a reporting triangle (`reference_date`, `report_date`, `confirm`).
- **Optional**:
  - Case filter, pathogen name or user-supplied distributions (generation time, incubation/latent delay), geography column, intervention date(s) for step-change covariates in `enw_expectation(r = ...)`, fitting window (default: most recent **8–12 generation times** if longer), calibration directory (default: `outputs/epinowcast/`), and `epinowcast` module overrides.

## Tools and resources
- **Required toolchain**: `epinowcast` (binary from `https://epinowcast.r-universe.dev`), `cmdstanr`, and working CmdStan + C++ compiler (`!is.null(tryCatch(cmdstanr::cmdstan_version(), error = function(e) NULL))`). Even as an r-universe binary, `epinowcast` compiles Stan at runtime — if missing, **do not install CmdStan silently**; stop and hand off to `calibrate-epinow2`.
- **Upstream skill**: `estimate-delays` (`.agents/skills/estimate-delays/SKILL.md`) for estimating generation time / latent delays from data.
- **R packages**: `epinowcast`, `cmdstanr`, `data.table` or `dplyr`, `readxl` / `readr`, `jsonlite`, `digest`, optional `epiparameter` (with web-search fallback for known pathogens).
- **Docs to inspect first**: `packageVersion("epinowcast")`, help pages (`enw_preprocess_data`, `enw_expectation`, `enw_reference`, `enw_report`, `enw_obs`, `enw_fit_opts`, `enw_model`, `epinowcast`, `summary.epinowcast`), and `https://package.epinowcast.org/`.

## Instructions

1. **Verify toolchain and ingest docs first.** Confirm `epinowcast`, `cmdstanr`, and `cmdstanr::cmdstan_version()` succeed; if not, **stop immediately** to allow fallback to `calibrate-epinow2`. Inspect installed help pages and `https://package.epinowcast.org/` for current syntax, defaults, and model assumptions.

2. **Inspect data and check suitability.** Compute the input SHA-256 hash and check suitability against `epinowcast` assumptions: **sustained local transmission in a closed population** (not import-dominated), usable counts/time span, and **clear evidence of right-truncation**. If there is no right-truncation, hand off to `calibrate-epinow2` (which propagates delay uncertainty, whereas `epinowcast` uses fixed PMFs). **Stop and ask** if local-transmission or data-sufficiency assumptions fail.

3. **Resolve epidemiological inputs (default-or-ask).** Use `epinowcast` module defaults unless overridden or diagnostics require revisiting them:
   - **Case inclusion**: Exclude ruled-out records; **ask** if confirmed vs suspected/probable is unspecified.
   - **Reference & report dates**: Prefer the earliest valid, complete date closest to infection (`reference_date`) paired with its truncating `report_date`; drop and log missing/negative delays.
   - **Generation time**: Required for the renewal model in `enw_expectation()`. Use user-supplied, `estimate-delays` on contact pairs, or (for known pathogens) `epiparameter` → web search (cited). **Stop and ask** if missing, novel, or literature-sourced. Note: fixed PMF only (no parameter uncertainty propagated).
   - **Latent delay**: If `reference_date` is post-infection (e.g. `date_onset`), pass the incubation PMF to `enw_expectation()` (via `estimate-delays`, user, or cited literature; **ask** if unavailable). Fixed PMF only.
   - **Fitting window & scope**: Default to the most recent **8–12 generation times** if longer (extend for full-outbreak or earlier intervention requests; set `max_delay` from observed delays). Overall outbreak by default; stratify or add intervention covariates only when requested.

4. **Reuse cached fit if valid.** Check `outputs/epinowcast/` for `epinowcast_fit.rds` and `metadata.json`; reuse **only if** input hash, case filter, columns, fitting window, `max_delay`, distributions, module options, and stratification match and `converged == true`.

5. **Calibrate.** Build the reporting triangle, preprocess with `enw_preprocess_data()`, and save/run `run_epinowcast.R` (explicit integer `seed`, `enw_model()`, up to 4 cores via `enw_fit_opts()`, `enw_expectation()` renewal model, package defaults elsewhere). Save `epinowcast_fit.rds`.

6. **Validate diagnostics and write metadata.** Extract CmdStan diagnostics (`max_rhat`, `min_ess_bulk`, `min_ess_tail`, `divergences`, `max_treedepth_hits`, runtime):
   - *Warn and proceed*: isolated divergences ($\le 1\%$ of post-warmup draws) with $\max(\hat{R}) \le 1.05$ and adequate ESS.
   - *Fail and stop (or signal fallback to `calibrate-epinow2`)*: compilation/runtime error, $\max(\hat{R}) > 1.05$, low ESS (<400 total or <100/chain), or divergences $> 1\%$.
   - Write `metadata.json`.

## Outputs
Saved to `outputs/epinowcast/`:
- **`epinowcast_fit.rds`**: Serialised `epinowcast` fit object.
- **`metadata.json`**: `engine: "epinowcast"`, input path + SHA-256 hash, case filter, columns, fitting window, `max_delay`, import/suitability check, package/CmdStan versions, `seed`, `reused_cached_fit`, `stratified`, distribution & module specs/sources, MCMC diagnostics, `converged`.
- **`run_epinowcast.R`**: Reproducible script.

**Report alongside the files**: toolchain versions, suitability/import check, case filter, dates/window, dropped rows, distribution sources, cache reuse, and diagnostics.

## Success criteria
- `epinowcast_fit.rds`, `metadata.json`, and `run_epinowcast.R` exist and are non-empty.
- `metadata.json` logs `engine: "epinowcast"`, SHA-256 hash, suitability check, verified generation time, and passing diagnostics (`converged: true`, isolated divergences warned) — or flags failure and stops.
- Re-running on unchanged inputs reuses `epinowcast_fit.rds` without recompiling or re-running CmdStan.
- Missing toolchain stops cleanly so callers can fall back to `calibrate-epinow2`.

## Limitations and human review
- **Limits**: Uses **fixed** generation-time and latent-delay PMFs (no delay-parameter uncertainty propagated, so $R_t$ CrIs may be narrower than `EpiNow2`); requires CmdStan + C++ compiler and can be slow on large triangles; inherits `epinowcast` closed-population and reporting-model assumptions.
- **Human review**: Confirm sustained local transmission, triangle dates/`max_delay`, plausible generation time, MCMC diagnostics, and posterior predictive checks of the reporting triangle.
