# Module A — nowcast: right-truncation adjustment of recent counts

Adjusts the most recent case counts for reporting or confirmation delay,
from a cleaned line list (or dated historical snapshots of daily counts)
with a reference event date (e.g. onset) and a truncating report/
confirmation date. **Not needed for Rt estimation**: `model-transmission`
handles truncation inside the calibrated fit.

## Procedure

1. **Ingest docs and choose engine.** Check which package(s) are installed
   and inspect their exact API and defaults
   (`?EpiNow2::estimate_truncation`, `?EpiNow2::trunc_opts`,
   `baselinenowcast` docs, online vignettes if not bundled). If
   unspecified, default to `EpiNow2::estimate_truncation()`; use
   `baselinenowcast` only when the user names it, and log the engine.
2. **Build snapshots or reporting triangle.** Read the data, compute its
   SHA-256 fingerprint, and apply the case filter (exclude ruled-out
   records; same default case filter as the calibrated fit if unspecified).
   **Confirm right-truncation actually exists — if not, stop and inform
   the user that nowcasting is unnecessary.**
   - For `estimate_truncation()`: use supplied snapshots or reconstruct
     retrospective snapshots (`report_date <= snapshot_date`).
   - For `baselinenowcast`: build the `(reference_date, delay)` reporting
     triangle.
   - Log missing/negative delays and check whether delays shifted over
     time; if delays look strongly time-varying, proceed and flag it;
     **stop** if counts/snapshots are too sparse to fit.
3. **Reuse the truncation artefact — fitted once, cached in C6.** The
   reporting-truncation delay is the same artefact `estimate-delays`
   produces and `model-transmission` consumes. Reuse rules, in order:
   1. An existing delay fit in
      `outputs/modelling/cache/delays/<delay_id>/` whose `metadata.json`
      matches the input fingerprint, columns, case filter, target date and
      options: load its `dist_spec.rds` and do **not** refit.
   2. A truncation distribution already recorded in a matching calibrated
      fit's metadata (`outputs/modelling/cache/epinow2/<fit_id>/`): reuse
      the `delay_id` it points to.
   3. Nothing cached: fit here with `estimate_truncation()`, then write
      the fitted artefact **into the delay cache**
      (`outputs/modelling/cache/delays/<delay_id>/`: `dist_spec.rds`, fit
      object, `metadata.json` with fingerprint, engine, diagnostics,
      `dist_has_uncertainty`) so `estimate-delays` conventions hold and no
      second copy ever exists. Never keep a private truncation fit in the
      analysis folder.
4. **Fit with package defaults.** Save and run `run_nowcast.R` with an
   explicit integer `seed` (and multi-core `stan_opts()` using `cmdstanr`
   if configured else `rstan`, for `estimate_truncation()`), keeping
   package defaults unless overridden. For the `baselinenowcast` path the
   artefact is an empirical delay PMF stored as `NonParametric(pmf)` —
   **record `dist_has_uncertainty: false`** in the cache and output
   metadata: it does not carry delay-estimation uncertainty into
   `epinow()`.
5. **Validate and write metadata.** For `estimate_truncation()`, apply the
   same diagnostic thresholds and single retry as `model-transmission`'s
   calibration (max R-hat ≤ 1.05; ESS ≥ 400 total and ≥ 100/chain;
   divergences ≤ 1% warn-only when isolated; one retry with a higher
   `adapt_delta` or more iterations); **stop and inform the user** if the
   fit still fails. Sanity-check that nowcasts are consistent with
   observed counts and the reporting triangle, then write metadata.

## Output schema

Saved to `outputs/modelling/incidence/<fit_id>/`:

- **`nowcast.csv`**: `region`, `date`, `observed_confirm`, `median`,
  `mean`, `lower_90`, `lower_50`, `upper_50`, `upper_90`,
  `is_nowcast_window`.
- **`run_nowcast.R`**: reproducible script. Optional:
  `nowcast_draws.rds`.
- The fitted truncation artefact lives in the **delay cache**, not here
  (step 3); `metadata.json` records its `delay_id`, input fingerprint,
  columns, case filter, target date, engine, package versions, `seed`,
  `reused_cached_fit`, the time-varying delay check,
  `dist_has_uncertainty`, diagnostics and `converged`.

Report alongside the files: engine, date columns, case filter,
dropped/missing rows, delay summary and stationarity check, recent
observed vs nowcasted counts with intervals, and cache reuse.
