# Run review — scenario B end-to-end analysis (2026-12-11)

Full workflow run on branch `scenario-swap`: pandemic influenza A(H5N12),
Kirmi City, Ostloora; raw export of 2026-04-29, data complete through
2026-04-28. One commit per stage from `d6f7477` (cleaning) to the reporting
stage; this review and the workflow flowmap close the run.

## What ran, in order

| # | Stage (skills) | Headline result |
|---|---|---|
| 1 | linelist-cleaning-pipeline (8 stages + anonymisation) | 52,957 → 52,559 rows; 48,365 schema fixes, 761 place names, 468 date swaps, 398 exact duplicates removed; anonymised workbook = downstream input; leak scan 0 |
| 2 | literature-priors | 4 analogues (H1N1pdm09 primary), 32 sourced parameters, 23 opened references |
| 3 | temporal-date-series, spatial-counts, aggregate, indicators | 59-day zero-filled series; 30/30 ward match; surveillance: report delay 4 d, testing 96%, contact tracing 0.59 contacts/case |
| 4 | estimate-delays; delay-distributions | onset→report gamma 6.0 d, incubation 2.9 d, serial interval 2.8 d (425 pairs); onset→death 13.0 d, onset→admission 2.2 d, LOS 7.6–10.8 d |
| 5 | severity-cfr; hospital-severity-burden; infection-severity-serosurvey | CFR (competing outcomes) 3.3% [2.7–3.8] provisional; HFR adj ~17%; occupancy 727/840 (87%), 7 hospitals over; ascertainment 33.7%; IFR 1.11% [0.8–1.5] |
| 6 | calibrate-epinow2; estimate-transmission | fit `main` converged; Rt 1.13 [1.00–1.24] on 28 Apr, P(growth) 95%; ~1,430 infections/day |
| 7 | nowcast-cases; forecast-cases; estimate-intervention-impact | nowcast plateau ~810–890 onsets/day; +24,976 [15,239–38,146] reported cases in 14 d; ΔRt −0.12 [−0.16, −0.08] in time with first vaccine protection |
| 8 | build-epi-dashboard; daily-sitrep | 9-tab epishiny app (verified headless, zero errors); 8-page neutral-branded PDF |
| 9 | e2e-workflow-review + this run review | see `outputs/review/` |

## Decisions I made (and where they are recorded)

- **Cleaning config approved by the user before application** (the one requested
  checkpoint); **imputation declined** → missing values reported, not filled
  (`outputs/data-management/cleaning/20261211_scenarioB/`).
- Stage-skill configs (schema, geolocation, dates, dedup, anonymisation
  classification) were drafted under that approval's principles — map only
  unambiguous variants, flag everything else — rather than re-asking per stage;
  each config file records this.
- Rejected profiling's suggestion to merge "Dateri Hospital" into "Dabel
  Hospital" (Dateri Hospital is a real facility); left `outcome="alive"`
  (183 rows) unmapped as ambiguous; ward names fixed only against the boundary
  file (two transpositions, case/space variants).
- Confirmed-only case series by onset for all EpiNow2 work; suspected handled
  as not-yet-reported via right truncation (skill default, logged).
- Full fitting window from 2026-03-06 (not the 8–12-GT default) because the
  intervention falls early and a full trajectory was wanted.
- Intervention effect date = campaign start + 14 d protection lag (literature);
  paired-draw window comparison, no breakpoint refit (optional per skill).
- Neutral branding for the sitrep per the brief (no WHO marks).
- Project layout: project-organisation supersedes every skill's default path;
  all mappings recorded per run (cache at `outputs/modelling/cache/`).

## Priors and their sources

- Generation time = **serial interval fitted from our own contact pairs**
  (lognormal mean 2.8 d, n=425) — matches Vink 2014 (literature) almost exactly.
- Incubation fitted from exposure windows (lognormal 2.9 d) — between
  H1N1pdm09 (1.4 d) and avian (3.1–3.3 d) literature values.
- Reporting/truncation delay fitted from the data (gamma 6.0 d, lognormal
  rejected on an empirical tail check — the only non-default in that fit).
- VE 0.56–0.72 and the 14–21 d protection lag (I-MOVE, Griffin 2011,
  Greenberg 2009) used only for interpretation/effect timing, never as model
  inputs. Everything else: EpiNow2/skill defaults, logged in each metadata.json.

## How the chain held together

- **One analysis input**: every post-cleaning skill read the anonymised
  workbook in `processed/` (same SHA-256 recorded by estimate-delays,
  calibrate-epinow2 and nowcast metadata). No skill touched `raw/` (pipeline
  fingerprints confirm byte-identical raw files).
- **The shared cache worked**: calibrate-epinow2 consumed the three
  estimate-delays `dist_spec.rds` without refitting; estimate-transmission,
  forecast-cases and estimate-intervention-impact all reused fit `main`
  (reused_cached_fit=true; forecast needed no Stan at all).
- **Cross-checks between independent branches agree**: nowcast plateau
  (~810–890 onsets/day) vs calibrated infections (~1,430/day by infection date,
  a different timescale and ascertainment) tell one coherent story; the
  nowcast's own truncation fit (mean 7.5 d) vs the cached gamma (6.0 d) was
  flagged, explained (different estimand) and kept out of the calibration;
  hospital LOS refit in-script (gamma 8.2/12.5 d) agrees with the cached
  weibull fits (7.6/10.8 d); deaths reconcile with the taskforce figure
  (121 vs 122, −1 explained by duplicate removal).
- **Reconciliation never forced**: the +886 gap vs the alert register
  (residual blank-ID/D3/D4 duplicates) is carried in every severity output as
  a stated discrepancy, and the alerts sheet's 64,182 validated alerts vs the
  linelist's 52,559 is flagged as a denominator inconsistency to resolve.

## Weak links a person must review before decisions

1. **CFR is provisional by the skill's own stop-rule** (expected resolved
   share 0.445 < 0.5): re-run on the next extract. The 322 confirmed
   untyped outcomes bound it 3.1–11.0%.
2. **Serial interval as generation time** (biases Rt slightly toward 1 for a
   given growth rate) and **no susceptible depletion** (pop=0) — late-series
   Rt and especially the week-2 forecast may overstate growth; with ~30%
   seroprevalence among contacts, depletion is no longer negligible.
3. **Vaccination effect is leading-edge and in-time only** (~14% of doses
   protective within the measurable window); not causal.
4. **Serosurvey artefact**: 0/63 seropositives among lost-to-follow-up/unknown
   contacts (p≈1e-7) — likely a recording/production artefact; 9 was_case
   contacts with no linelist match; resolve before relying on the IFR.
5. **104 flagged ID groups** and 183 "alive" outcomes await data-management
   review (`cleaned/linelist-deduplication/needs_review.csv`, local).
6. **Contact tracing is the weak surveillance link** (0.59 contacts/case;
   5.9% of confirmed previously listed) — also the source of sero selection bias.
7. **Last 1–2 nowcast days are unstable** (12–13 same-day reports); the sitrep
   and dashboard de-emphasise them.

## Run metadata

- Environment: R 4.6.2, EpiNow2 1.9.0.9000 + CmdStan 2.40.0 (cmdstanr),
  Quarto/Typst, Python 3.15 venv `.venv-pipeline` (pandas/openpyxl/scipy/
  matplotlib/rapidfuzz/pyyaml/tabulate). Seeds: 20260429 across Stan fits.
- Workaround: broken system cairo/X11 → `ragg_png` knitr device for the
  sitrep (documented in its README). No package-install fallbacks needed.
- Personal data: identifiable files only in git-ignored
  `data-scenario-B/cleaned/` and `secure/` (key + secret, chmod 700/600);
  anonymisation leak scan 0 hits; committed artefacts carry pseudonyms only.
