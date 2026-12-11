---
name: estimate-severity
description: "Answers how deadly an outbreak is: estimates the case fatality ratio (CFR) from a line list or aggregated counts — competing-outcomes headline plus naive, resolved and delay-adjusted (Nishiura) estimates with confidence intervals, required checks and subgroup/time breakdowns — and, when serosurvey (antibody) data exist, the infection fatality ratio (IFR = CFR x ascertainment) with test-performance correction and cluster bootstrap. Use when asked how deadly or severe an outbreak is, for a CFR or case fatality rate, mortality among cases, an IFR or infection fatality ratio, ascertainment or undetected infections, or to analyse serology, antibody or seroprevalence data. Works with any column names and codes through a short config."
compatibility: Python
---

# Estimate severity — "How deadly is it?"

**Module A (CFR)** always runs. **Module B (IFR)** runs only when serosurvey
data exist; it consumes Module A's `cfr_summary.csv` directly. The scripts do
the calculations — **they are not the whole analysis**: the checks and
sensitivity analyses below are required, and each must appear in the report
with its numbers. Then look for anything else unusual.

During an outbreak, deaths ÷ cases gives the wrong answer: **too low** if
cases still ill are counted as survivors; **too high** if only cases with an
outcome are counted, because deaths are recorded sooner than recoveries. The
CFR headline is a **competing-outcomes CFR** (it models death and recovery
delays together, so it uses every record, including those with an outcome
date but no outcome type); Nishiura is the cross-check and the two simple
estimates are bounds. With aggregate counts (or fewer than 10 dated
recoveries), the headline is the Nishiura CFR.

## Inputs
- **Module A, required:** the analysis-ready line list (C3, from
  `clean-linelist`; one row per case or alert), CSV, Excel or Parquet, with
  an outcome column and an onset, report or test date — **or** counts of new
  cases and deaths by date (`format: aggregate`) plus a delay distribution
  with its source. Also required: the extract date and any official totals
  to compare with.
- **Module A, optional:** case classification, outcome date, age, sex, area.
- **Module B, required (when present, Module B runs):** a serosurvey table
  with one row per participant and a positive/negative result; assay
  sensitivity and specificity with their source (and validation sample
  sizes, if known).
- **Module B, strongly recommended:** sample date; a cluster column (e.g.
  the case who named the contact, or the household); a way to link
  participants to the line list.

## Tools and resources
- Python 3 with pandas, numpy, scipy, matplotlib and openpyxl.
- `scripts/cfr.py` — Module A: estimates, sensitivity rows, tables, figure.
- `scripts/sero_ifr.py` — Module B: seroprevalence, ascertainment, IFR.
- `scripts/epi_common.py` — data mapping, duplicate handling, delay
  utilities (**canonical copy** — `hospital-burden` and `estimate-delays`
  carry synced copies).
- `references/config.md` — map any dataset onto the standard roles; both
  module configs documented. Read it before writing a config.
- `references/methods.md` — estimators, corrections and biases for both
  modules. Read it before writing the report.
- **Upstream** (by name): delay fits come from the C6 cache written by
  `estimate-delays` (`outputs/modelling/cache/delays/<delay_id>/
  delay_params.json`); external severity comparisons from
  `outbreak-priors` (C4).

## Instructions — Module A (CFR, always)

1. **Inspect the data.** Sheets, column names, types, missing values;
   distinct values of the classification and outcome columns; the data
   dictionary and situation brief (extract date, case definitions, official
   totals). **Never print names or identifiers** — counts only.
2. **Write `severity_config.json`** in `outputs/modelling/severity/` (see
   `references/config.md`). List every code explicitly; do not rely on
   guessed synonyms. If a code's meaning is unclear, ask the user; if you
   cannot ask, choose, state the choice and add a sensitivity analysis.
   Data from the cleaning pipeline is already deduplicated: set
   `dedupe.enabled: false` and say so.
3. **Resolve delays from the C6 cache first.** If `estimate-delays` has
   accepted fits for onset→death (and onset→recovery), pass them:
   ```bash
   python3 .agents/skills/estimate-severity/scripts/cfr.py \
     --config outputs/modelling/severity/severity_config.json \
     --delay-json outputs/modelling/cache/delays/<death_delay_id>/delay_params.json \
     --recovery-delay-json outputs/modelling/cache/delays/<recovery_delay_id>/delay_params.json \
     --out outputs/modelling/severity
   ```
   Only when no cached fit exists may the script fit the delay itself (it
   logs that the fit is local); do not fit delays any other way here.
4. **Required checks.** Read `cfr_log.txt` and report each with its numbers:
   1. **Duplicates:** how many removed, and how; repeated ids that remain.
   2. **Codes:** every classification and outcome value mapped; none unmapped.
   3. **Totals vs official figures:** report every discrepancy with both
      numbers; do not force them to match.
   4. **Inconsistent outcome fields:** outcome date but no outcome; outcome
      but no date.
   5. **Dates:** missing onset dates (imputed vs dropped); dates out of order.
   6. **Follow-up, two groups kept apart:** *untyped outcomes* (outcome
      date, no type) — how many, median delay vs deaths' and recoveries',
      what they probably are; *truly pending* (no outcome, no date) older
      than the 95th percentile of the delay to death — evidence of
      incomplete follow-up. Do not count untyped outcomes as "pending".
   7. **Non-cases:** deaths among records that tested negative (excluded;
      report the number).
5. **Required sensitivity analyses** (the script writes the rows in
   `cfr_summary.csv`; report them as a table and say which change the
   conclusion): unconfirmed cases included, all and weighted by test
   positivity; complete cases only; Nishiura with untyped outcomes
   excluded; untyped outcomes counted as deaths and as recoveries (report
   the competing-outcomes column); delay fitted without the
   right-truncation correction.
6. **Then look for anything else unusual** (area/period with a very
   different CFR or testing rate; deaths with no onset date; outcome
   recording that stops; totals that don't add up) and report it.
7. **Interpret** using `references/methods.md`: headline = competing-
   outcomes CFR (`co_cfr`, profile CI, bootstrap CI in the log) with the
   untyped-outcomes range; cross-check = Nishiura; bounds = naive and
   resolved; breakdowns only where `reliable = True`; claim a difference
   only if CIs do not overlap **and** the heterogeneity test agrees —
   otherwise "a signal to check". Never say "no effect": say "no clear
   difference" and give the CIs.
8. **Stop and tell the user, rather than reporting a CFR, when:** fewer
   than 10 deaths and 10 recoveries; `expected_resolved_share` < 0.5
   overall; or no usable date and no delay can be supplied (then give naive
   and resolved as bounds only).

## Instructions — Module B (IFR, only when serosurvey data exist)

1. **Inspect the serosurvey.** Who was sampled (contacts, households,
   random population…), when, how long after exposure; how participants
   link to cases. **Never print names** — linkage keys stay inside the
   script.
2. **Write `sero_config.json`** (full key reference in
   `references/config.md`, including `columns.case_flag`,
   `serosurvey.dedupe_on` and `assay.grid`). `seroconversion_days` comes
   from the data dictionary or literature (cite it) and is checked against
   the timing table.
3. **Run, handing over Module A's CFR directly:**
   ```bash
   python3 .agents/skills/estimate-severity/scripts/sero_ifr.py \
     --config outputs/modelling/severity/sero_config.json \
     --cfr-summary outputs/modelling/severity/cfr_summary.csv \
     --out outputs/modelling/severity
   ```
   `--cfr-summary` is part of the standard command: Module B reads the
   headline (competing-outcomes if available, else Nishiura) with its
   bootstrap CI. Only when Module A could not run may a user-supplied CFR
   (`config.cfr`, with source) stand in; **never invent one** — without any
   CFR, report seroprevalence and ascertainment only.
4. **Required checks** (from `sero_log.txt`, each with numbers): linkage by
   class and ambiguous keys; seroconversion timing (positivity by days from
   onset to sampling; how many sampled too early); assay validation sample
   sizes given or not; number of bootstrap clusters; **sample date vs death
   date** — a death before sampling is impossible: report it as a
   data-integrity problem to resolve before the IFR is used, run the
   exclusion sensitivity row, and never claim survivor bias is limited
   without this table; any subgroup with implausible serology.
5. **Required sensitivity analyses** (report `ascertainment_ifr.csv` and say
   which rows change the conclusion): main (serology in confirmed ÷ serology
   in all); timing cross-check; upper bound (every confirmed participant
   counted as infected — overstates ascertainment when sampling was early);
   unconfirmed and unlinked notified counted as confirmed; exclusions;
   assay sensitivity and specificity varied — **specificity usually matters
   most**.
6. **Then look for anything else unusual** (sampling before exposure ended;
   date range not matching the description; an area with very different
   positivity; duplicate participants) and report it.
7. **Interpret.** Corrected seroprevalence in the sampled population;
   ascertainment and IFR (main row with the range across sensitivity rows);
   the direction of each bias (contacts vs population, timing, survivor
   bias — from the sample-vs-death check, never by assumption). Report
   subgroups only if `interpretable = True`.

## Outputs
All in `outputs/modelling/severity/` (C7):
- **Module A:** `severity_config.json`, `cfr_summary.csv`,
  `cfr_by_stratum.csv`, `cfr_by_period.csv` (each with a `reliable` flag),
  `cfr_figure.png`, `delay_used.json`, `recovery_delay_used.json`,
  `cfr_log.txt`, and **`cfr_report.md`** — **at most 1,000 words** (tables
  excluded), sections in order: Headline; Bounds; Who and when; Checks
  done; Sensitivity analyses; Other unusual findings; Assumptions and
  limitations (including that a CFR is not an IFR); What a person must
  check before use.
- **Module B:** `sero_config.json`, `seroprevalence.csv`,
  `ascertainment_ifr.csv`, `seropositivity_by_days_since_onset.csv`,
  `seroprevalence.png`, `sero_log.txt`, and **`sero_report.md`** — **at
  most 1,000 words**, sections in order: Headline (IFR, 95% CI, population,
  date); Seroprevalence; Ascertainment and IFR with the sensitivity table;
  Checks done; Other unusual findings; Assumptions and limitations; What a
  person must check.

If writing a report file fails, put the whole report in your reply.
**Final reply:** the headline(s), the three most important caveats, and the
list of files.

## Success criteria
- Every required check and sensitivity analysis is reported with numbers;
  discrepancies with official totals are reported, not hidden.
- The CFR headline is the competing-outcomes CFR with a 95% CI and the
  untyped-outcomes range; Nishiura, naive and resolved are given for
  comparison; untyped and truly pending cases are reported separately.
- The delay source is stated: C6 cache (`delay_id`), fitted locally (n,
  mean, p95, truncation-adjusted) or cited.
- Module B: seroconversion timing checked and the main estimate not biased
  by early sampling; assay correction applied with source; bootstrap
  clustered when a cluster column exists; sampling frame stated and results
  not generalised beyond it; IFR given with a 95% CI and ≤ the CFR.
- No claim of a difference or trend the CIs do not support; no personal
  identifiers in any output.

## Limitations and human review
- **Deaths fully recorded** is assumed — check that community deaths are
  notified. **Same delay everywhere**: delays to death and recovery assumed
  constant across groups and time. **Untyped outcomes and pending cases**
  assumed missing at random given their delay. **Detection:** changes in
  testing or case definition change the CFR without any change in the
  disease. **Positivity weighting** assumes untested suspected cases are
  like tested alerts.
- **Module B:** contacts are followed up, so they are detected more often
  than the general population — the population IFR is probably lower.
  Survivor bias is judged from the sample-vs-death check, never assumed.
  Linkage by name can mismatch — a person should check a sample of links
  privately. With validation sample sizes unknown, assay uncertainty
  appears only in the sensitivity rows.
- **Before use:** a person must check the code mapping, the extract and
  reference dates, and every reported discrepancy.
