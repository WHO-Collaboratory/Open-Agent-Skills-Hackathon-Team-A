---
name: nowcast-cases
description: Adjust recent right-truncated outbreak case counts for reporting or
  confirmation delays (nowcasting) from a cleaned line list or historical snapshots
  using EpiNow2::estimate_truncation() or baselinenowcast. Produces nowcasted counts
  for descriptive epidemiology and visualisation. Use when asked to nowcast, to
  correct recent counts for reporting delay, or to show how many recent cases
  are still to be reported. Not needed for Rt estimation, because
  calibrate-epinow2 handles truncation itself.
---

# Nowcast right-truncated cases

## Inputs
- **Required**:
  - Cleaned line list (`.csv`, `.xlsx`, `.rds`, or `.parquet`) with a reference event date (e.g. `date_onset`) and a truncating report/confirmation date (e.g. `date_reporting` or `date_test`), **or** dated historical snapshots of daily counts.
- **Optional**:
  - Case filter, extract/target date, engine (`EpiNow2::estimate_truncation` or `baselinenowcast`), geography column for stratified nowcasts, output directory (default: `outputs/nowcast/`), and package option overrides.

## Tools and resources
- **R packages**:
  - `EpiNow2` (CRAN binary; `cmdstanr` if CmdStan is configured, else pre-compiled `rstan`; returns an uncertain parametric `<dist_spec>`).
  - `baselinenowcast` (pure R, on CRAN, no toolchain; returns predictive nowcasts and an empirical delay PMF as `NonParametric(pmf)`).
  - I/O & provenance: `data.table` or `dplyr`, `readxl` / `readr`, `jsonlite`, `digest`.
- **Docs to inspect first**: Installed package exports, help pages (`?EpiNow2::estimate_truncation`, `?EpiNow2::trunc_opts`, `baselinenowcast` docs), and online vignettes if not bundled locally.

## Instructions

1. **Ingest docs and choose engine.** Check which package(s) are installed and inspect their exact API and defaults. If unspecified, default to `EpiNow2::estimate_truncation()`; use `baselinenowcast` only when the user names it, and log the engine.

2. **Build snapshots or reporting triangle.** Read the data, compute its SHA-256 hash, and apply the case filter (exclude ruled-out records; same default case filter as `calibrate-epinow2` if unspecified). Confirm right-truncation actually exists — if not, **stop and inform the user** that nowcasting is unnecessary.
   - For `estimate_truncation()`: use supplied snapshots or reconstruct retrospective snapshots (`report_date <= snapshot_date`).
   - For `baselinenowcast`: build the `(reference_date, delay)` reporting triangle.
   - Log missing/negative delays and check whether delays shifted over time; if delays look strongly time-varying, proceed and flag it; **stop** if counts/snapshots are too sparse to fit.

3. **Reuse cached fit if valid.** Check `outputs/nowcast/` for `metadata.json`, `nowcast.csv`, and `truncation_dist.rds`; reuse if input hash, columns, case filter, target date, engine, stratification, and options match and `converged == true`.

4. **Fit with package defaults.** Save and run `run_nowcast.R` with an explicit integer `seed` (and multi-core `stan_opts()` using `cmdstanr` if configured else `rstan`, for `estimate_truncation()`), keeping package defaults unless overridden. Export `truncation_fit.rds`, `truncation_dist.rds` (uncertain `<dist_spec>` from `estimate_truncation()`, or `NonParametric(pmf)` from `baselinenowcast` with `dist_has_uncertainty: false`), `nowcast.csv`, and optionally `nowcast_draws.rds`.

5. **Validate and write metadata.** For `estimate_truncation()`, apply the diagnostic thresholds and single retry defined in step 6 of `calibrate-epinow2` (`.agents/skills/calibrate-epinow2/SKILL.md`); **stop and inform the user** if the fit still fails. Sanity-check that nowcasts are consistent with observed counts and the reporting triangle, then write `metadata.json`.

## Outputs
Saved to `outputs/nowcast/`:
- **`nowcast.csv`**: `region`, `date`, `observed_confirm`, `median`, `mean`, `lower_90`, `lower_50`, `upper_50`, `upper_90`, `is_nowcast_window`.
- **`truncation_dist.rds`**: Fitted `EpiNow2`-compatible `<dist_spec>` of the reporting-truncation delay.
- **`truncation_fit.rds`**: Full fitted object (plus `nowcast_draws.rds` when exported).
- **`metadata.json`**: Input path + SHA-256 hash, columns, case filter, target date, engine, package versions, `seed`, `reused_cached_fit`, time-varying delay check, `dist_has_uncertainty`, diagnostics, `converged`.
- **`run_nowcast.R`**: Reproducible script.

**Report alongside the files**: engine, date columns, case filter, dropped/missing rows, delay summary & stationarity check, recent observed vs nowcasted counts with intervals, and cache reuse. End the report with an **Assumptions and limitations** section in plain language: each item under Limits below that applies to this run, noting where the data gave reason to doubt it.

## Success criteria
Score each 0 (missing), 1 (partly met) or 2 (fully met), for a total out of 8.

1. **Need**: shows that recent counts are incomplete, or says a nowcast isn't needed.
2. **Adjusted counts**: shows observed and adjusted counts by day, with intervals. Adjusted counts are never below observed ones.
3. **Uncertainty**: identifies the affected days and shows greater uncertainty for the most recent ones.
4. **Caveats**: checks whether delays changed and says undetected cases aren't included.

### Skill checks (not compared with baseline)
- All five output files exist and are non-empty.
- `metadata.json` records SHA-256 hash, engine, delay-stationarity check, and `converged: true` (or flags failure and stops).
- `nowcast.csv` has finite, ordered intervals and `truncation_dist.rds` loads cleanly as a `<dist_spec>`.
- Re-running on unchanged inputs reuses cached outputs without refitting.

## Limitations and human review
- **Limits**: `estimate_truncation()` assumes stationary truncation; `baselinenowcast` assumes recent delays match the reference window, and its `NonParametric(pmf)` does not carry delay-estimation uncertainty into `epinow()`. Nowcasting adjusts for reporting delay only, not unrecognised/unreported infections.
- **Human review**: Verify date alignment, extract cutoff, and pending suspected cases; check the reporting triangle for sudden backlogs or holiday/lab shifts; review recent interval widths before sharing.
