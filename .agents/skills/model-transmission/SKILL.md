---
name: model-transmission
description: "Answers how fast an outbreak is spreading: calibrates, validates and caches an EpiNow2 Bayesian transmission model from the descriptive incidence series, cached delay fits and generation-interval priors, then reports Rt (the effective reproduction number), growth rate, doubling or halving time, probability of growth and estimated infections. Use when asked for Rt, the reproduction number, the growth rate, the doubling time, the level or speed of transmission, or to calibrate or fit a transmission model."
compatibility: R
---

# Model transmission — "How fast is it spreading?"

Two modules behind one skill. **Module A (calibration)** fits, validates and
caches the EpiNow2 model that the whole modelling stage shares. **Module B
(transmission report)** extracts Rt, growth rate, doubling/halving time,
P(growth) and estimated infections from that fit into tidy tables. Module B
never runs on a fit that Module A (or the cache) has not validated.

## Inputs
- **Required**:
  - Daily incidence series from `descriptive-aggregates` (contract C5,
    `outputs/descriptive/`): zero-filled daily counts for the chosen event
    date and case filter. If the needed series does not exist, route to
    `descriptive-aggregates` — never re-aggregate a line list here.
- **Optional**:
  - Case filter, user-supplied distributions (`gt_opts`, `delay_opts`,
    `trunc_opts`), geography column for `regional_epinow()`, intervention
    date(s) for breakpoints, fitting window, fit id (default `main`; see
    `references/calibration.md` for naming), forecast horizon, future Rt
    setting (`rt_opts(future = ...)`), population size (`pop`), target
    snapshot date for the report (default: latest observation date), and
    explicit `EpiNow2` option overrides.

## Tools and resources
- **Upstream skills** (by name, never re-implemented here):
  - `estimate-delays` — all delay fits (incubation, onset-to-report,
    truncation, serial interval), read from the C6 delay cache
    `outputs/modelling/cache/delays/<delay_id>/` (`dist_spec.rds`).
  - `outbreak-priors` — the **named literature fallback** for the generation
    interval: `outputs/modelling/priors/recommended_priors.csv` (C4). Never
    improvise a web search for parameters; if the priors file is missing,
    run `outbreak-priors`.
  - `descriptive-aggregates` — the only producer of incidence counts (C5).
- **R packages**: `EpiNow2` (CRAN binary; `cmdstanr` if CmdStan is already
  configured, else pre-compiled `rstan`; **never install CmdStan silently**),
  `data.table` or `dplyr`, `readr`, `jsonlite`, `digest`.
- **Bundled files**:
  - `references/calibration.md` — Module A procedure, convergence thresholds,
    cache layout and metadata contract. **Read before any calibration.**
  - `references/transmission-outputs.md` — Module B extraction rules and
    column-by-column output schemas. Read before extracting.
  - `templates/calibrate_epinow2.R` — skeleton calibration script with the
    validation checks already coded. **Start from it; do not write a
    calibration script from scratch.**

## Instructions

1. **Check the cache first.** Read every
   `outputs/modelling/cache/epinow2/*/metadata.json`. Reuse a fit only under
   the exact-match rules in `references/calibration.md` (data fingerprint,
   settings, `future_rt_setting`, `pop`, window, horizon, `converged ==
   true`). Fingerprint mismatch means recompute, never silent reuse.
2. **Module A — calibrate** (only when no cached fit covers the request).
   Follow `references/calibration.md` end to end, starting from
   `templates/calibrate_epinow2.R`. Non-negotiable rails:
   - **Never silently use `Fixed(1)`** as a generation time.
   - **Never pass an unconverged fit downstream** — apply the fail
     thresholds with the single-retry rule, then stop and report.
   - **Never install CmdStan silently.**
   - Idempotence: re-running on unchanged inputs reuses the fit without
     re-running Stan; different settings go to a **new** `<fit_id>/`.
   - `metadata.json` **always** records `rt_reference`,
     `future_rt_setting` and `pop` (see the metadata contract).
3. **Module B — report transmission.** From the validated fit, extract the
   summaries and daily trajectories defined in
   `references/transmission-outputs.md` and write them to
   `outputs/modelling/transmission/<fit_id>/`. Versioning by `<fit_id>`
   is deliberate: a re-run against a different fit never overwrites an
   earlier report.
4. **Report** cache reuse, suitability check, case filter, date column,
   window and counts, distribution sources, diagnostics, and the latest Rt /
   growth / doubling-time / P(growth) with CrIs (highlighting partial-data
   uncertainty). End with an **Assumptions and limitations** section in plain
   language: the defaults taken, then every applicable limit from
   `references/calibration.md`, noting where the data gave reason to doubt it.

## Outputs
- **C6 fit cache** — `outputs/modelling/cache/epinow2/<fit_id>/`:
  `epinow_fit.rds`, `metadata.json` (full contract in
  `references/calibration.md`), `run_epinow.R`.
- **C7 transmission tables** — `outputs/modelling/transmission/<fit_id>/`:
  `summary.csv`, `timeseries.csv`, `metadata.json`,
  `extract_transmission.R` (schemas in
  `references/transmission-outputs.md`).

## Success criteria
- Cache files exist and are non-empty; `metadata.json` records the SHA-256
  fingerprint, a non-placeholder generation time with its source,
  `rt_reference`, `future_rt_setting`, `pop`, and passing diagnostics
  (`converged: true`) — or flags failure and stops.
- Re-running on unchanged inputs reuses the existing fit without re-running
  Stan; a request with different settings adds a new `<fit_id>/` without
  changing any existing one.
- `summary.csv` and `timeseries.csv` have finite, ordered CrIs, with
  `doubling_time` CrIs set to `NA` and flagged whenever `growth_rate`
  spans zero.
- No scenario-specific names, places or dates anywhere in scripts or ids.

## Limitations and human review
- **Limits** (state each one that applies in the report): one well-mixed,
  closed population (no importations; regional fits treat regions as
  independent); delays and the generation time constant over time and the
  same for every case (a serial-interval stand-in is flagged); constant
  ascertainment (a change in testing or case definition appears as a change
  in Rt); Rt changes smoothly unless a breakpoint is modelled; the most
  recent estimates rest on partial data and the truncation adjustment; Rt is
  sensitive to the generation time (report it alongside r); doubling/halving
  time is unstable near r ≈ 0.
- **Run time**: `rstan` avoids toolchain needs but can be slower than
  `cmdstanr` on large runs.
- **Human review**: confirm sustained local transmission, case definition,
  date choice, plausible generation time and delays, and MCMC diagnostics
  before any downstream use (`project-incidence`, `intervention-impact`,
  `epi-figures` all read this cache).
