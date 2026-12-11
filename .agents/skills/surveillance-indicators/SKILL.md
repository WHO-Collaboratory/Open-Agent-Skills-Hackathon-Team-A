---
name: surveillance-indicators
description: "Evaluates how well the surveillance and response system is performing during an outbreak: timeliness (reporting delays over time, crude delay summaries), completeness of detection and reporting, investigation and testing coverage by area, response performance (alert-to-isolation, contact-tracing coverage) and composite indicators, built from the project's descriptive count tables and the analysis-ready dataset. Use when the user asks for surveillance performance, system evaluation, timeliness, reporting or data completeness, investigation or testing coverage, contact-tracing performance, response indicators, alerts performance, or composite outbreak indicators. Every estimate carries a numerator, denominator (or n) and an uncertainty interval."
compatibility: R
---

# Surveillance and response performance indicators

Turns the outbreak data into a reproducible set of **surveillance-system
performance** indicators. An indicator is a ratio, rate or duration built
from two or more fields or tables. Every estimate has a numerator,
denominator (or n) and an uncertainty interval.

**Scope boundaries — defer by name, never answer these here:**

- **Headline severity** (CFR, IFR, "how deadly is it?") → `estimate-severity`.
  This skill never reports a CFR as a finding.
- **Formal delay-distribution fitting** (censoring- and truncation-adjusted
  incubation period, onset-to-X, serial interval) → `estimate-delays`. This
  skill reports only *crude, empirical* delay summaries (median, IQR,
  percentiles) as timeliness measures.
- **Hospital burden** (bed occupancy, capacity, admissions pressure) →
  `hospital-burden`.

## Inputs

- **Required — the C5 count tables** from `descriptive-aggregates`
  (`outputs/descriptive/time/`, `place/`, `person/`): never recompute a
  count that exists there — read it. If the tables are missing or stale, run
  `descriptive-aggregates` first.
- **Required — the analysis-ready dataset (C3)** from `clean-linelist`, for
  record-level measures the count tables cannot carry (paired dates for
  crude delays, field completeness, contact–case linkage).
- **Optional**: contact list, alert/surveillance log, lab results,
  population by area and age, a data dictionary or briefing note, and any
  particular indicators or stratifiers the user wants.

## Tools and resources

- **R**: `dplyr`, `tidyr`, `readr`, `readxl`, `lubridate`;
  `janitor::clean_names()` on import; `binom` (or a hand-coded Wilson
  interval) for proportion CIs and `stats::poisson.test()` for exact Poisson
  rate CIs — state in the summary which was used.
- One self-contained script at
  **`scripts/descriptive/surveillance_indicators.R`**, relative paths only,
  run from the project root, fixed until it reruns cleanly.

## Instructions

1. **Inventory and read the briefing.** List every table with its
   dimensions, column types and first rows; read the data dictionary and the
   C5 tables (especially `outputs/descriptive/place/spatial_counts_long.csv`
   and `indicator_definitions.csv`, whose definitions are reused, not
   redefined). Never print names or identifiers.
2. **Define numerators and denominators.** Identify the definition of each
   ratio's numerator and denominator (e.g. coverage among confirmed,
   suspected or all alerts). When several options are possible, put every
   open choice into **one consolidated question** to the user and wait for
   the answer.
3. **Compute the indicator groups below** wherever the data support them.
   Skip any indicator that lacks the data it needs, and say why. Stratify by
   epidemiologically meaningful variables (time period, area, age group,
   sex) and any the user requests.
   - **Timeliness** (days; median, IQR and 95% percentile range, by week or
     month of onset/report): crude delays from onset to report, test,
     admission and isolation; report to test; notification to investigation;
     case notification to contact traced; last exposure to contact traced.
     These are empirical summaries of surveillance speed — any delay needed
     as a *distribution* by another analysis comes from `estimate-delays`.
   - **Completeness of detection and reporting** (proportions, Wilson 95%
     CIs): proportion of key fields complete (onset date, outcome, location,
     age/sex) overall and over time; proportion of new cases already on a
     contact list (a detection-performance measure); proportion of reporting
     units/areas reporting in each period; proportion of cases
     epidemiologically investigated.
   - **Investigation and testing coverage by area** (proportions and rates,
     per area from the C5 place tables): proportion of alerts investigated,
     proportion of investigated alerts validated, alerts per 10,000
     population (exact Poisson CI), testing coverage (proportion of
     suspected cases tested), test positivity.
   - **Response performance**: alert-to-isolation delay (crude summary);
     proportion of contacts traced; proportion of contacts lost to
     follow-up; contact-tracing coverage (proportion of cases with at least
     one contact listed); secondary attack rate among identified contacts
     (Wilson CI) as a tracing-system yield measure.
   - **Composite indicators**: combinations built *from* the
     `descriptive-aggregates` tables and the groups above (e.g. proportion
     of recent cases from known contact lists by area; detection-to-response
     time combining notification, investigation and isolation delays).
     Define every composite's formula in the summary file — no silently
     invented numerator or denominator.
4. **Sanity-check the results before reporting**: values lie in valid ranges
   (proportions in [0, 1], durations non-negative unless flagged as
   impossible), CIs contain the estimate, and stratified counts reconcile
   with the C5 tables they came from.
5. **Write the outputs** listed below, then report the headline indicators,
   the open definition choices made, and the limitations that apply.

## Outputs

Everything goes to `outputs/descriptive/indicators/` (create it):

- **`timeliness.csv`**, **`completeness.csv`**, **`coverage_by_area.csv`**,
  **`response_performance.csv`**, **`composite_indicators.csv`** — one file
  per group, each with columns `indicator`, `strata`, `numerator`,
  `denominator` (or `n`), `estimate`, `ci_low`, `ci_high`, `ci_method`.
- **`indicators_summary.md`** — all tables in one file, with written
  definitions of every indicator (numerator, denominator, scale) and caveats
  such as sources of bias, plus pointers to `estimate-severity`,
  `estimate-delays` and `hospital-burden` for the deferred questions.
- **`scripts/descriptive/surveillance_indicators.R`** — regenerates every
  output.

## Success criteria

- Every reported indicator has numerator, denominator (or n) and an
  uncertainty interval, and a written definition in
  `indicators_summary.md`.
- No count that exists in the C5 tables was recomputed from the line list.
- No CFR, fitted delay distribution or bed-occupancy figure appears as a
  finding; the deferrals are stated by skill name.
- Skipped indicators are listed with the missing data that caused each skip.
- The script reruns cleanly from the project root; no personal identifiers
  in any output.

## Limitations and caveats

Flag all of the following issues that are relevant, and any others that may
be important for interpretation of the results. Be clear which of these
issues are supported (or strongly suggested) by data, and which are the AI's
speculation based on other data of this kind:

- Recent delays and incidence are right-truncated: check whether there are
  delays in the same order of magnitude as the data-collection period.
  Crude timeliness summaries are biased short for recent periods;
  `estimate-delays` corrects this formally.
- Any crude case-fatality figure quoted for context is not delay-adjusted:
  the true value lies between the naive and resolved estimates. The headline
  severity estimate is `estimate-severity`'s, not this skill's.
- Incubation period is estimable only for cases with a recorded exposure
  window, who may differ from other cases (and its fitting belongs to
  `estimate-delays`).
- Suspected or unconfirmed cases not included in a numerator change the
  indicator; state which case sets each indicator used.
- Unstable small-stratum estimates: flag strata with small denominators
  rather than interpreting them.
- Negative delays that are logically impossible (e.g. a contact traced
  before the case who named them was reported): count and report them;
  they signal data or process errors.
- Indicators measure the *system*, not the disease: a rise in cases found
  on contact lists can reflect better tracing, not more transmission.
