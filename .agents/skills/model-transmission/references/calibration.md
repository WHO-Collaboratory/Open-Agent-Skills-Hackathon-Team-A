# Module A — EpiNow2 calibration: procedure, thresholds, cache contract

The calibration module of `model-transmission`. Every rule here is
load-bearing: downstream skills (`project-incidence`,
`intervention-impact`) read the cache this module writes and fail loudly
when its contract is not met.

## Procedure

1. **Ingest EpiNow2 docs first.** Check `packageVersion("EpiNow2")`, current
   function signatures, defaults, and the online
   `estimate_infections_workflow` / model articles at
   `https://epiforecasts.io/EpiNow2/` (they cover assumptions and
   suitability and may not be bundled locally). Match the installed
   version's exact API without upgrading; do not silently update an
   already-working install or install GitHub `main` unless requested. Do
   this once per session: skip it when another skill has already checked
   the same installed version.

2. **Read the incidence series and check suitability.** Read the C5 daily
   series from `outputs/descriptive/` for the chosen event date and case
   filter (route to `descriptive-aggregates` if it does not exist), compute
   its SHA-256 fingerprint, and compare with the run config (C1)
   fingerprints. Check suitability against `EpiNow2`'s documented
   assumptions — especially that cases reflect **sustained local
   transmission in a closed population** rather than import dominance, with
   usable dates and sufficient counts. **Stop and ask** if suitability
   appears violated.

3. **Resolve epidemiological inputs (default and log).** Use `EpiNow2`
   defaults for all model, prior, GP, observation, forecast, and Stan
   options unless overridden or diagnostics require revisiting them. Where
   the user has not specified a choice below, take the stated default,
   record it under `assumptions` in `metadata.json`, and list it first in
   the report; do not stop to ask:
   - **Case inclusion**: exclude ruled-out records (upstream, in the C5
     series). If unspecified, default to the confirmed-only series when one
     exists (suspected records then count as not yet reported, handled by
     right-truncation on the confirmation date); otherwise use the
     all-cases-not-ruled-out series.
   - **Event date & right-truncation**: prefer the valid, sufficiently
     complete date **closest to infection** (e.g. onset over report); if
     more than ~20% of records lack it, fall back to the next date and log
     the switch. When recent counts are right-truncated (the chosen date
     precedes the date a record becomes countable), reuse or call
     **`estimate-delays`** for that delay and pass raw observed counts +
     `trunc_opts(dist =
     readRDS("outputs/modelling/cache/delays/<delay_id>/dist_spec.rds"))`.
     Never fit to nowcasted point estimates, which drops nowcasting
     uncertainty. If that delay looks strongly time-varying, proceed and
     flag it in `assumptions`.
   - **Generation time (`gt_opts`)**: **Never silently use `Fixed(1)`.**
     Resolution order, each source logged:
     1. a user-supplied distribution;
     2. if linked infector–infectee pairs exist, call `estimate-delays`
        for `serial_interval` and use it as the generation time, recording
        `generation_time_source: "serial interval"` in `metadata.json` and
        stating the caveat in the report;
     3. the C4 priors table
        `outputs/modelling/priors/recommended_priors.csv` from
        `outbreak-priors` (generation time, or serial interval as a
        stand-in), recording the row's source and confidence;
     4. if that file does not exist, run **`outbreak-priors`** — never an
        improvised web search.
     Flag a literature-sourced value for human review. **Stop** only if
     none of these yields a generation time.
   - **Delays (`delay_opts`)**: cover only **infection to chosen event
     date** (never double-count a delay in `trunc_opts()`). Reuse delay
     fits from the C6 cache or call **`estimate-delays`** (incubation only
     for onset dates; incubation + onset-to-event for later dates). If
     incubation is unavailable, proceed without it and state in the report
     that Rt is indexed by onset date, not infection date; set
     `rt_reference` accordingly (see the metadata contract — the field is
     **always** written).
   - **Fitting window**: default to the most recent **8–12 generation
     times** if longer (use the full series if shorter, flagging <~3
     generation times; extend earlier for full-outbreak trajectories or
     earlier interventions; log the choice).
   - **Scope**: overall (`epinow()`) by default; `regional_epinow()` or
     `add_breakpoints()` + `rt_opts(use_breakpoints = TRUE)` only when
     requested.
   - **Forecast settings**: record the horizon, `rt_opts(future = ...)`
     and `pop` actually used — defaults included — so consumers can match
     on them.
   - **Delays in one call**: work out every delay this fit needs
     (generation time, incubation, truncation delay) before calling
     `estimate-delays`, and request them together.

4. **Reuse a cached fit that covers the request.** Read every
   `outputs/modelling/cache/epinow2/*/metadata.json`. Reuse a fit **only
   if** the SHA-256 fingerprint, case filter, date column, stratification,
   breakpoints, distributions, options, `future_rt_setting` and `pop`
   match, `converged == true`, its fitting window has the **same end date**
   and an equal or earlier start date, and its forecast horizon is at least
   as long as requested. If multiple fits qualify, prefer `main`, else the
   closest-matching window and horizon. Otherwise fit into a **new**
   directory and leave existing ones untouched. If neither delays nor a fit
   are cached, tell the user what will run before starting: up to three
   delay fits (generation time, incubation, truncation delay), then one
   `epinow()` fit.

5. **Calibrate.** Start from `templates/calibrate_epinow2.R`. Ensure
   explicit zeros (`fill_missing(..., missing_dates = "zero")` — the C5
   series is already zero-filled; verify rather than assume). Run with an
   explicit integer `seed`, up to 4 cores, `cmdstanr` if configured else
   `rstan`, and package defaults for unspecified arguments. Save
   `epinow_fit.rds` and the filled-in script as `run_epinow.R`.

6. **Validate diagnostics and write metadata.** Extract `max_rhat`,
   `min_ess_bulk`, `min_ess_tail`, `divergences`, `max_treedepth_hits`, and
   runtime from `fit$fit` (per region if stratified):
   - *Warn and proceed*: isolated divergences (≤ 1% of post-warmup draws)
     with max R-hat ≤ 1.05 and adequate ESS.
   - *Fail and stop*: max R-hat > 1.05, low ESS (< 400 total or < 100 per
     chain), or divergences > 1%. **Retry once** with a higher
     `adapt_delta` for divergences, or more iterations if only ESS/R-hat
     failed (logged as a non-default option); if it still fails, report
     exact values and stop. **Never pass an unconverged fit downstream.**
   - Write `metadata.json` per the contract below.

## Fit ids

Neutral placeholders only — no scenario names, places or dates baked into
examples. `main` for the first fit; otherwise a descriptive id built from
the request, such as `breakpoint-<YYYY-MM-DD>` (the user's intervention
date) or `horizon-<days>`.

## Cache layout and metadata contract (C6)

```text
outputs/modelling/cache/epinow2/<fit_id>/
  epinow_fit.rds    serialised epinow / regional_epinow object
  metadata.json     the contract below
  run_epinow.R      reproducible script (filled-in template)
```

`metadata.json` fields — all **required** unless marked optional:

| Field | Content |
|---|---|
| `fit_id` | the directory name |
| `input_path`, `input_sha256` | the C5 series consumed and its fingerprint |
| `case_filter`, `date_column` | what the series counts |
| `date_range_full`, `date_range_fitted`, `window_rationale` | windows |
| `counts` | records used / dropped |
| `suitability_check` | import/suitability verdict |
| `packages`, `backend`, `seed` | versions, `cmdstanr`/`rstan`, seed |
| `stratified` | false, or the region column |
| `distributions` | each spec with its source (cache `<delay_id>`, user, or `recommended_priors.csv` row) |
| `generation_time_source` | `data`, `serial interval`, `priors`, or `user` |
| `rt_reference` | **always written**: `"infection"` when an incubation delay is fitted, `"onset"` otherwise. Consumers (`intervention-impact`) read it unconditionally. |
| `future_rt_setting` | the `rt_opts(future = ...)` value used (default included) |
| `pop` | population size for susceptible depletion, or `null` when off |
| `horizon_days` | forecast horizon fitted |
| `non_default_options` | every override, including retry adjustments |
| `assumptions`, `limitations` | plain-language lists mirrored in the report |
| `diagnostics`, `converged` | the step-6 values and verdict |

## Reuse by consumers

`project-incidence` and `intervention-impact` match on fingerprint +
settings (including `future_rt_setting` and `pop`). When no fit matches, or
the fingerprint is stale, they **route back here** — they never refit
divergently. That is why reuse rules and metadata completeness are strict.
