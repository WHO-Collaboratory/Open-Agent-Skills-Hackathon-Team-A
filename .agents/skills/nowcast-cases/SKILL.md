---
name: nowcast-cases
description: Adjust recent right-truncated outbreak case counts for reporting or
  confirmation delays (nowcasting) from a cleaned line list or historical data
  snapshots, using baselinenowcast or EpiNow2::estimate_truncation(). Produces both
  nowcasted daily case counts (for descriptive epidemiology and visualisation) and a
  reusable truncation distribution (for calibrate-epinow2 via trunc_opts()).
---

# Nowcast right-truncated cases

## Inputs
- **Required**:
  - **Either** a cleaned line list file (e.g., `.csv`, `.xlsx`, `.rds`, or `.parquet`) containing both a **reference event date** (the event being counted, e.g., `date_onset`) and a **report/observation date** causing right-truncation (e.g., `date_reporting` for onset counts, or `date_test` for confirmed-only counts),
  - **Or** a set of historical data snapshots (multiple dated extracts of daily counts for the same event date).
- **Optional**:
  - Case inclusion filter (e.g., confirmed only vs confirmed + suspected/probable; always exclude ruled-out records).
  - Extract / nowcast target date (default: latest report/observation date in the data).
  - Maximum reporting delay to model (if not inferred from the data / package defaults).
  - Nowcasting engine preference:
    - `EpiNow2::estimate_truncation()` (pre-compiled `rstan` in CRAN `EpiNow2`; produces a parametric `<dist_spec>` with uncertainty for direct joint propagation into `epinow(..., truncation = trunc_opts(...))`), **or**
    - `baselinenowcast` (pure-R empirical chain-ladder nowcasting, no Stan/toolchain needed; produces nowcasted predictive draws/summaries and an empirical reporting-delay PMF usable via `NonParametric()` in `trunc_opts()`).
  - Geography column (e.g., `sub_county`, `region`) if sub-region nowcasts are requested.
  - Target output directory (default: `outputs/nowcast/`).

## Tools and resources
- **R packages**:
  - `EpiNow2` (CRAN binary; uses `cmdstanr` when working CmdStan is configured, falling back to pre-compiled `rstan` for `estimate_truncation()`) and/or `baselinenowcast` (pure R, installable as a binary from `https://epinowcast.r-universe.dev` with no C++ toolchain required).
  - Data I/O and provenance: `data.table` or `dplyr`, `readxl` / `readr`, `jsonlite`, `digest`.
- **Package documentation (must be ingested first)**:
  - Check which nowcasting package(s) are installed (`EpiNow2`, `baselinenowcast`) and inspect their exact documentation and signatures before writing code (`?EpiNow2::estimate_truncation`, `?EpiNow2::trunc_opts`, `vignette(package = "baselinenowcast")`, `args()`, and online docs if vignettes are not bundled locally).

## Instructions

1. **Ingest the installed nowcasting documentation and select the engine.**
   - Check whether `baselinenowcast` and/or `EpiNow2` are installed and inspect the exact API of the chosen package.
   - If the user did not specify an engine:
     - When the nowcast will feed into `calibrate-epinow2` and `EpiNow2` is installed, prefer `EpiNow2::estimate_truncation()` (so a full `<dist_spec>` with parameter uncertainty propagates cleanly into `trunc_opts()`), **or** use `baselinenowcast` if installed and requested (exporting both nowcast counts and its empirical delay PMF).
     - If neither choice is obvious (e.g., both are installed and delays may be non-parametric or time-varying), **ask the user** which engine to use rather than silently deviating.

2. **Inspect the line list / snapshots and construct the reporting triangle or snapshot series.**
   - Read the input data, compute its SHA-256 fingerprint (`digest::digest(file = ..., algo = "sha256")`), and apply the agreed case filter (asking if confirmed vs suspected inclusion is unspecified).
   - Verify whether right-truncation is actually present (i.e., there is a non-zero delay between reference event date and report/confirmation date, or snapshots revise upward over time). If no right-truncation exists (e.g., modelling complete report dates with no reporting backlog), **stop and inform the user** that nowcasting is unnecessary.
   - Construct the required input format:
     - For **`EpiNow2::estimate_truncation()`**: a list of dated historical snapshots (`date`, `confirm`), either provided directly or reconstructed retrospectively from the line list by filtering `report_date <= snapshot_date` over a sequence of recent snapshot dates (dropping rows with negative delays and logging how many were dropped or missing).
     - For **`baselinenowcast`**: the reporting triangle of counts by `(reference_date, delay)` built from `report_date - reference_date`.
   - Check whether reporting/testing delays appear **strongly time-varying** over the window used for estimation (e.g., compare median/IQR delay across early vs recent reference periods). If delays shifted substantially, **warn the user** and ask before fitting a stationary model (or, with `baselinenowcast`, confirm the rolling training window).
   - **Stop and tell the user** if there are too few cases, too few snapshots/reference dates, or too few non-zero delays to estimate truncation reliably.

3. **Check for an existing matching nowcast / truncation fit before running.**
   - Inspect `outputs/nowcast/` (or the target directory) for `metadata.json`, `nowcast.csv`, and `truncation_dist.rds`.
   - Reuse cached outputs **only if** the input SHA-256 hash, reference/report date columns, case filter, nowcast target date, engine, stratification, and options match AND diagnostics passed (`converged == true`).
   - If matching and valid, reuse and report clearly that cached outputs were used.

4. **Fit the nowcast / truncation model using package defaults.**
   - Stick to the chosen package's default model/prior settings unless explicitly overridden by the user or diagnostics require revisiting them.
   - Write a reproducible script `run_nowcast.R` in the target directory with an explicit integer `seed` (and multi-core `stan_opts()` using `backend = "cmdstanr"` if working CmdStan is configured, else `backend = "rstan"`, when using `EpiNow2::estimate_truncation()`), execute it, and save:
     - `truncation_fit.rds` (full fitted object)
     - `truncation_dist.rds`: an `EpiNow2`-compatible `<dist_spec>` — either the fitted parametric truncation distribution from `estimate_truncation()` (extracted via `get_parameters(est)[["truncation"]]` or the installed version's accessor), or a `NonParametric(pmf)` object constructed from `baselinenowcast`'s empirical delay PMF (explicitly noting in `metadata.json` that a fixed PMF does not carry delay-estimation uncertainty).
     - `nowcast.csv`: tidy daily observed vs nowcasted case counts with credible/prediction intervals (`date`, `region`, `observed_confirm`, `median`, `mean`, `lower_90`, `lower_50`, `upper_50`, `upper_90`, `is_nowcast_window`).
     - Optionally `nowcast_draws.rds` if predictive draws are available (e.g., from `baselinenowcast`) and needed downstream.

5. **Validate diagnostics and sanity-check the nowcast.**
   - For `EpiNow2::estimate_truncation()`, check Stan MCMC diagnostics: log and warn on a few isolated divergences ($\le 1\%$ of post-warmup draws) when $\max(\hat{R}) \le 1.05$ and ESS is adequate, and **stop and inform the user** only if $\max(\hat{R}) > 1.05$, ESS is low, or divergences are substantial ($> 1\%$ of draws).
   - Check that nowcasted counts are never systematically below observed counts (within rounding/observation noise) and that the estimated delay distribution is consistent with the empirical reporting triangle.
   - Write `metadata.json` and report the nowcast summary, estimated truncation delay, diagnostics, and file paths concisely.

## Outputs
Saved to `outputs/nowcast/` (or a user-specified directory) for consumption by descriptive epidemiology, visualisation, and `calibrate-epinow2` skills:

- **`nowcast.csv`**: Daily observed and nowcasted counts with intervals (`region`, `date`, `observed_confirm`, `median`, `mean`, `lower_90`, `lower_50`, `upper_50`, `upper_90`, `is_nowcast_window`).
- **`truncation_dist.rds`**: Serialised `EpiNow2` `<dist_spec>` (parametric from `estimate_truncation()` or `NonParametric(pmf)` from `baselinenowcast`) for direct handoff to `calibrate-epinow2` via `trunc_opts()`.
- **`truncation_fit.rds`**: Full fitted nowcast/truncation object (plus `nowcast_draws.rds` when draws are exported).
- **`metadata.json`**: Provenance and cache manifest recording input file path + SHA-256 hash, reference and report date columns, case filter, target date, engine (`EpiNow2::estimate_truncation` or `baselinenowcast`), package versions, `seed`, `reused_cached_fit`, whether delays showed time variation, `dist_has_uncertainty` (`true`/`false`), diagnostics, and `converged`.
- **`run_nowcast.R`**: Reproducible R script generating all outputs from the cleaned line list or snapshots.

**Must be reported alongside the files**:
- Engine used, reference vs report date columns, case filter, snapshot/triangle window, and dropped/missing rows.
- Estimated reporting/truncation delay summary and whether any time-varying delay shift was detected.
- Recent observed vs nowcasted daily counts with uncertainty intervals, plus whether cached outputs were reused.

## Success criteria
- `outputs/nowcast/` contains non-empty `nowcast.csv`, `truncation_dist.rds`, `truncation_fit.rds`, `metadata.json`, and `run_nowcast.R`.
- `metadata.json` records a valid SHA-256 input fingerprint, engine/settings, time-varying delay check, and passing diagnostics (`converged: true`) — or explicitly flags failure and stops.
- `nowcast.csv` has finite, ordered intervals (`lower_90 <= lower_50 <= median <= upper_50 <= upper_90`) and `truncation_dist.rds` loads cleanly as an `EpiNow2` `<dist_spec>` usable inside `trunc_opts()`.
- Re-running on unchanged data and settings reuses cached outputs without refitting.

## Limitations and human review
- **Known limits and assumptions**:
  - `EpiNow2::estimate_truncation()` assumes a **stationary** parametric truncation distribution; `baselinenowcast` assumes recent reporting delays mirror the chosen reference window. Sudden reporting disruptions, weekend backlogs, or changing lab capacity can bias recent nowcasts.
  - A `NonParametric(pmf)` extracted from an empirical chain-ladder delay does not propagate delay-distribution estimation uncertainty into `epinow()`, whereas `estimate_truncation()` returns an uncertain parametric `<dist_spec>` that does.
  - Nowcasting reconstructs cases that have already occurred and *will eventually be reported*; it does not correct for cases that are never detected or reported (ascertainment/under-reporting).
- **What a person must check before using the output**:
  - Confirm that the reference date, report/test date, and data-extract cutoff date are correctly aligned (and that any pending suspected cases are handled consistently with the case definition).
  - Check the reporting triangle / delay trend over time for sudden backlogs, holiday effects, or changes in surveillance operations that violate stationarity.
  - Inspect the most recent 1–2 weeks of nowcasted counts and interval widths before sharing with decision-makers or passing downstream.
