---
name: estimate-delays
description: "Fits epidemiological delay distributions from the analysis-ready outbreak line list — incubation period, onset to report, admission, death or recovery, serial interval, reporting delay, length of stay — handling double interval censoring and right truncation during ongoing outbreaks, comparing gamma, lognormal and Weibull fits, and publishing every accepted fit to the shared modelling cache in both EpiNow2 and frequentist formats. Use when asked for a delay distribution, incubation period, serial interval, onset-to-X delay, length of stay, reporting delay, or when another analysis (transmission model, severity, nowcast) needs a fitted delay."
compatibility: R
---

# Estimate epidemiological delay distributions

The library's **single delay-fitting skill**. Two engines, one cache:

- **Bayesian engine** (R, `EpiNow2::estimate_dist()`): produces the
  uncertain `<dist_spec>` that `model-transmission` and `project-incidence`
  consume, with double interval censoring and right truncation. The default
  engine, and the only one that handles incubation periods from exposure
  windows wider than one day.
- **Frequentist engine** (bundled `scripts/fit_delays.py`): gamma /
  lognormal / Weibull comparison by AIC, double interval censoring, right
  truncation, bootstrap CIs, and the required sensitivity analyses. Produces
  the parameter JSON the severity family consumes, and cross-checks the
  Bayesian fit.

The Bayesian/frequentist split is **not** a user-facing routing question:
every accepted fit is written in **both formats** (contract C6 below), so
one fit serves EpiNow2 and the severity family alike.

## The cache contract (C6)

Every **accepted** fit is written to
`outputs/modelling/cache/delays/<delay_id>/` — the single shared store (per
`project-organisation`) — containing:

- **`dist_spec.rds`** — uncertain EpiNow2 `<dist_spec>` ready for
  `delay_opts()` / `gt_opts()` / `trunc_opts()`.
- **`delay_params.json`** — frequentist parameters for the severity family
  (`dist`, `param1`, `param2`, `param_names`, natural-scale `mean`, `sd`,
  `median`, `p95` with CIs, `n`, `truncation_adjusted`, `censoring`,
  `reference_date`, `input_sha256`).
- **`metadata.json`** — input path and **SHA-256 fingerprint**, delay name,
  columns, `obs_date`, case filter, counts, options, prior source, package
  versions, `seed`, `reused_cached_fit`, MCMC diagnostics, `converged`,
  engines run, citations.
- Diagnostics and checks: `summary.csv`, `dist_fit.rds`,
  `<delay_id>_fits.csv`, `<delay_id>_sensitivity.csv`,
  `<delay_id>_exclusions.csv`, `<delay_id>.png`, `<delay_id>_log.txt`, and
  the scripts that produced them.

Consumers (`model-transmission`, `estimate-severity`, `hospital-burden`)
read this cache. **A fingerprint mismatch means refit, never silent reuse.**

Delay ids: `incubation`, `onset_to_report`, `onset_to_admission`,
`onset_to_death`, `onset_to_recovery`, `report_to_test`, `serial_interval`,
`admission_to_discharge` (length of stay), or another `<start>_to_<end>`.

## Inputs

- **Required**: the analysis-ready line list (C3) from `clean-linelist`
  (`.csv`, `.xlsx`, `.rds` or `.parquet`) with primary and secondary event
  dates for each target delay (e.g. exposure window to onset date, onset to
  report/admission/outcome date, or linked infector–infectee onsets), and
  the delay name(s).
- **Required**: the extract cutoff date (`obs_date` / reference date) —
  from the run config (C1) when it exists.
- **Optional**: case inclusion filter; a grouping column (fit by area,
  age group...); the date of an intervention or other change (split-date
  sensitivity); overrides for `estimate_dist()` arguments; priors from
  `outbreak-priors` (`outputs/modelling/priors/recommended_priors.csv`, C4);
  an explicit request for `epidist` (standalone time-varying, partially
  pooled or covariate models only).

## Tools and resources

- **R packages**: `EpiNow2` (`estimate_dist()` vendors `primarycensored`,
  runs pre-compiled under `rstan` with no C++ toolchain, uses `cmdstanr` if
  CmdStan is configured, and returns an uncertain `<dist_spec>` via
  `get_parameters(fit)[["delay"]]`); `data.table` or `dplyr`, `readxl` /
  `readr`, `jsonlite`, `digest`. Optional `epidist` (compiles `brms`/Stan at
  runtime, needs a C++ toolchain, returns a `brmsfit`, not a `<dist_spec>` —
  never for a delay feeding `model-transmission`).
- **Python 3** with pandas, numpy, scipy and matplotlib for the frequentist
  engine: `scripts/fit_delays.py` and `scripts/epi_common.py` (the canonical
  `epi_common.py` lives in `estimate-severity/scripts/`; copies stay in
  sync).
- **`references/config.md`**: the JSON config mapping any line list's
  columns and codes onto standard roles — shared format with
  `estimate-severity` and `hospital-burden`.
- **Docs to inspect first**: `packageVersion("EpiNow2")`,
  `?EpiNow2::estimate_dist`, `?EpiNow2::get_parameters`, and
  `vignette("estimate_dist_workflow")` / `https://epiforecasts.io/EpiNow2/`.

## Instructions

1. **Ingest docs first.** Check `packageVersion("EpiNow2")` and
   `?EpiNow2::estimate_dist` for exact column names, options and defaults.
   Do not use deprecated `estimate_delay()`. If `EpiNow2` is missing,
   install the CRAN binary (`type = "binary"` on macOS/Windows); if
   `estimate_dist()` is missing in an older install, **stop and ask** before
   updating or falling back to `epidist` — never fall back to a method that
   drops parameter uncertainty. Once per session: skip when another skill
   already checked the same installed version.
2. **Prepare paired dates.** Read the line list, compute its SHA-256
   fingerprint (`digest::digest(file = ..., algo = "sha256")`), exclude
   ruled-out records (same default case filter as `model-transmission` if
   unspecified), and build the interval table (`pdate_lwr`, `pdate_upr`,
   `sdate_lwr`, `sdate_upr`, `obs_date`). With daily censoring
   (`sdate_upr = sdate_lwr + 1`), set `obs_date` to the day after the last
   date the data cover (`estimate_dist()` requires `obs_date >= sdate_upr`).
   For **incubation**, the primary interval is the whole exposure window
   (`pdate_lwr` = window start, `pdate_upr` = window end + 1) — only this
   engine accounts for it. For **serial_interval**, link infector–infectee
   pairs by identifier, use the infector's onset as the primary event and
   the infectee's as the secondary, and keep the same `obs_date` so recent
   pairs are treated as right-truncated. Log missing, negative or extreme
   delays and check whether delays shift over time. `estimate_dist()`
   rejects negative delays: if at most ~5% of pairs are negative, drop and
   count them (this biases the mean upward); if more, **stop** — onset-based
   serial intervals are then not a usable stand-in for the generation time.
   **Stop** if usable pairs are very few (<~15–20). If missingness is severe
   or delays look strongly time-varying, proceed, log it in `metadata.json`
   and flag it in the report.
3. **Reuse a cached fit if valid.** Check
   `outputs/modelling/cache/delays/<delay_id>/`. Reuse only if the input
   fingerprint, delay columns, case filter, `obs_date` and options match
   `metadata.json` and `converged == true`; record `reused_cached_fit`.
   Anything else — especially a fingerprint mismatch — means refit; never
   silently reuse, and never overwrite a cached fit with an unconverged one.
4. **Fit — Bayesian engine.** Save and run `run_estimate_dist.R` with an
   explicit integer `seed`, multi-core `stan_opts()` (up to 4 cores;
   `cmdstanr` if working CmdStan is configured, else `rstan`), and
   `estimate_dist()` defaults unless overridden. Use only `lognormal` or
   `gamma` for a delay that feeds `model-transmission`: that model rejects
   `normal`, `exp` and `weibull`. When several delays are requested, fit
   them in one session (in parallel where cores allow), each into its own
   cache directory. Extract the uncertain `<dist_spec>` via
   `get_parameters(fit)[["delay"]]`. **Never call `fix_parameters()`** or
   collapse parameters to point estimates. **When data are thin** (<~30
   usable pairs, or an unstable tail), take informative priors from
   `outbreak-priors`' `recommended_priors.csv` (C4), cite the prior's source
   row, record it under `prior_source` in `metadata.json`, **and say so in
   the report**; if no prior exists there either, ask for `outbreak-priors`
   to be run rather than inventing one.
5. **Fit — frequentist engine.** Write `severity_config.json` per
   `references/config.md` (codes listed explicitly; `dedupe.enabled: false`
   for pipeline-cleaned C3 data) and run once per delay from the project
   root, e.g.:
   ```bash
   python3 .agents/skills/estimate-delays/scripts/fit_delays.py \
     --config <cfg>/severity_config.json --start onset --end outcome_date \
     --outcome death --name onset_to_death --by <group> \
     --split-date <change date, if any> \
     --out outputs/modelling/cache/delays
   ```
   It compares gamma, lognormal and Weibull by AIC with double interval
   censoring and right truncation, bootstraps CIs, and writes the
   exclusions, sensitivity and by-group tables and the figure into the
   delay's cache directory. Fit time-to-an-outcome only among people with
   that outcome (`--outcome death` / `--outcome recovered`). Use
   `--no-truncation` only for an outbreak that is over. Run it for **every**
   delay as a cross-check — except incubation fitted from exposure windows
   wider than one day, which this engine does not support (say so, and rely
   on the Bayesian engine).
6. **Check diagnostics — thresholds inline.** From the Bayesian fit extract
   `max_rhat`, `min_ess_bulk`, `min_ess_tail`, `divergences`,
   `max_treedepth_hits` and runtime, and sanity-check implied natural-scale
   mean/SD/quantiles against the empirical delays:
   - *Warn and proceed*: isolated divergences (≤ 1% of post-warmup draws)
     with max R-hat ≤ 1.05 and adequate ESS.
   - *Fail*: max R-hat > 1.05, low ESS (< 400 total or < 100 per chain), or
     divergences > 1%. Retry **once** — higher `adapt_delta` for
     divergences, more iterations if only ESS/R-hat failed — logging the
     non-default option; if it still fails, report the exact values and
     **stop**. Never pass an unconverged fit downstream.
   From the frequentist fit: `converged` must be true; if two families are
   within 2 AIC, say the choice is uncertain and give both 95th percentiles.
   **Cross-engine check**: the two engines' means and 95th percentiles
   should agree; if their CIs do not overlap, stop and investigate (data
   error, prior conflict, truncation handling) before accepting either.
7. **Accept, write the cache, and report.** Write every C6 file listed
   above: `dist_spec.rds` from the Bayesian fit; `delay_params.json` from
   the frequentist fit where it ran, otherwise derived in R from the
   accepted Bayesian fit's posterior (same keys; `engine` says so). Cite
   `EpiNow2` and `primarycensored`. Then report, with numbers:
   - **Required checks**: duplicates removed and totals vs any official
     figures (report every discrepancy with both numbers); the exclusions
     table per delay as written (its categories are mutually exclusive and
     sum to the eligible records — do not invent overlapping counts);
     inconsistent outcome fields (outcome date but no outcome, outcome but
     no date); the truncation panel of the figure and how much the
     correction changed the mean; the AIC model comparison; MCMC
     diagnostics; cache reuse.
   - **Required sensitivity analyses** (from `<delay_id>_sensitivity.csv`):
     without the right-truncation correction; observed delays among records
     with long follow-up (start ≥ 45/60/75 days before the reference date —
     these should agree with the corrected fit; if not, say so); before vs
     from the split date, if any; confirmed vs confirmed + unconfirmed.
   - **Then look for anything else unusual** and report it: very long delays
     (possible date errors), delays at exactly 0 days, one group with a very
     different delay, end events that stop being recorded after some date.
   - **Interpretation rules**: give mean (95% CI), median and 95th
     percentile per delay; say which delays are uncertain (few records,
     large truncation correction, unstable tail) and why; state that each
     delay applies only to people who had that end event. For comparisons
     (before/after, by group), quote each mean with its 95% CI and claim a
     difference only if the CIs do not overlap; otherwise say "no clear
     difference" — **never "no effect" or "has not changed"**. Interpret
     only by-group rows with `reliable = True` (n ≥ 30). No causal claims
     from a before/after split.
   End with an **Assumptions and limitations** section in plain language:
   each applicable item under Limits below, noting where the data gave
   reason to doubt it. Write the capped report (≤ 1,000 words, tables
   excluded) to `outputs/modelling/delays/delays_report.md`; if writing the
   file fails, put the whole report in the reply.

## Outputs

- Per delay, the C6 cache directory
  `outputs/modelling/cache/delays/<delay_id>/` with **`dist_spec.rds`**,
  **`delay_params.json`**, **`dist_fit.rds`**, **`summary.csv`**
  (family, parameters with CrIs, natural-scale mean/SD/median/50/90/95%
  quantiles, valid n, dropped count), **`metadata.json`**,
  **`run_estimate_dist.R`**, and the frequentist check files
  (`<delay_id>_fits.csv`, `<delay_id>_sensitivity.csv`,
  `<delay_id>_exclusions.csv`, `<delay_id>_by_<group>.csv` when grouped,
  `<delay_id>.png`, `<delay_id>_log.txt`).
- **`outputs/modelling/delays/delays_report.md`** — the capped report:
  results table (all delays), checks done, sensitivity analyses, other
  unusual findings, assumptions and limitations, what a person must check.

## Success criteria

- For every accepted delay, `dist_spec.rds` **and** `delay_params.json`
  exist, plus `metadata.json` recording the SHA-256 fingerprint, `obs_date`,
  sample counts and passing diagnostics (`converged: true`) — or the run
  flags failure and stops.
- `dist_spec.rds` loads as an **uncertain** `<dist_spec>` (not fixed
  scalars) with finite, plausible parameters.
- Double interval censoring and right truncation are both handled and this
  is stated; every required check and sensitivity analysis is reported with
  numbers; excluded records are counted.
- Re-running on unchanged inputs reuses the cached fit without re-running
  Stan; a changed fingerprint triggers a refit.
- Any prior taken from `outbreak-priors` is named in the report and
  `metadata.json`.
- No personal identifiers appear in any output.

## Limitations and human review

- **Limits** (state each that applies): a stationary parametric delay and a
  simple primary event distribution are assumed — the same delay for all
  cases, with no differences by age, area or severity (the by-group table
  tests this crudely); negative serial intervals cannot be fitted; a serial
  interval has the same mean as the generation time but is more variable,
  so using it as one tends to lower Rt for a given growth rate; exposure
  windows can carry recall bias; only records with both dates contribute —
  if dates are missing more often for severe or recent cases, the delay is
  biased; delays can change during an outbreak and the split-date analysis
  tests one change only.
- **Human review**: confirm the paired columns and `obs_date` match the
  question asked, check whether delays shifted over the outbreak, and verify
  the fitted mean, spread and tail are plausible before downstream use.
