# How deadly is it? Case fatality ratio — kentrovirus, Ante District

Data: cleaned linelist, extract 2027-01-09, complete to 2027-01-08.
Primary analysis: **confirmed cases only** (694 cases, 352 deaths, 176
recoveries, 166 without an outcome type). Delays taken from the C6 cache
written by `estimate-delays`: onset→death gamma mean 8.4 d
(`onset_to_death`), onset→recovery lognormal mean 25.1 d
(`onset_to_recovery`). Deduplication was off (`dedupe.enabled: false`) —
the data came through `clean-linelist`.

## Headline

**Competing-outcomes CFR 60.5% (95% CI 56.6–64.4%)**, bootstrap CI
56.5–63.9%. Across the three ways of treating the 54 records that carry an
outcome date but no outcome type, the headline ranges **54.2–62.6%**.

This is a very high CFR, in the range reported for Ebola and Marburg
virus disease rather than for a mild respiratory pathogen.

## Bounds and cross-check

| estimator | estimate | 95% CI |
|---|---|---|
| Naive (deaths ÷ all cases) | 50.7% | 47.0–54.4% |
| **Competing outcomes (headline)** | **60.5%** | **56.6–64.4%** |
| Delay-adjusted (Nishiura) | 54.5% | 50.6–58.4% |
| Resolved (deaths ÷ resolved) | 66.7% | 62.5–70.6% |

The naive and resolved estimates bracket the truth as expected: naive is
too low while 166 cases have no outcome yet, resolved too high because
deaths resolve in ~8 days and recoveries in ~25. The Nishiura cross-check
sits below the headline because it cannot use the untyped outcomes.
`expected_resolved_share` is 0.94, well above the 0.5 stop threshold.

## Who and when

No clear differences. By age the competing-outcomes CFR runs 51–62%
(65+ 51%, 15–64 62%) with overlapping CIs and a heterogeneity test of
χ²=1.55, df=3, p=0.67. By sex, female 62.7% vs male 58.1% (p=0.60). By
sub-county, Bartebar 49.1% to Surte 64.7% (p=0.63) — Surte is the highest
and also the most under-tested area (81% testing coverage, 70% positivity),
so its CFR is the one most likely inflated by missed mild cases, but the
CIs overlap and this is **a signal to check, not a difference**. By month
the headline moves between 55% and 64% from September on, with no trend;
August (n=5) and January (n=31, 26 still pending) are too small to read.

## Checks done

- **Duplicates**: none removed here; 5 repeated ids remain from cleaning
  (records differ in other fields) — flagged to data management.
- **Codes**: every classification and outcome value mapped; none unmapped.
- **Official totals**: none were supplied, so nothing was reconciled.
- **Inconsistent outcome fields**: 133 records have an outcome date but no
  outcome type; 156 have an outcome but no date (excluded from delay fits).
- **Dates**: onset missing for 169 of 1,778 records; imputed for 153 as
  report − 6 days (the median onset→report gap); 16 had no usable anchor
  and are excluded from the delay-adjusted estimate only. Out-of-order
  dates: 26 report-before-onset, 10 admission-before-onset, 7
  outcome-before-onset.
- **Follow-up, two groups kept apart**: of the 166 cases without an outcome
  type, 112 are truly pending (no outcome, no date) and **54 carry an
  outcome date but no type**. The untyped group's median onset→outcome is
  8 days, matching deaths (8 d) rather than recoveries (17 d) — so they
  are more likely unrecorded deaths, which is why the headline's upper
  range (62.6%) is the more plausible end. Of the truly pending, 41 are
  older than 16 days (the 95th percentile of the delay to death): those
  are unlikely to die now and are probably unrecorded recoveries or loss
  to follow-up.
- **Non-cases**: records that tested negative are excluded from the
  primary analysis by definition (`not_a_case`).

## Sensitivity analyses

| analysis | competing-outcomes CFR |
|---|---|
| Primary: confirmed | 60.5% (56.6–64.4) |
| Confirmed + suspected (all) | 57.8% (54.1–61.4) |
| Unconfirmed weighted by test positivity by area | 58.7% (54.9–62.4) |
| Complete cases only (no imputed onset) | 61.1% (57.0–65.1) |
| 54 untyped outcomes counted as **deaths** | 62.6% (58.8–66.4) |
| 54 untyped outcomes counted as **recoveries** | 54.2% (50.3–58.0) |
| Nishiura excluding the untyped records | 59.3% (55.2–63.3) |

None of these changes the conclusion that the CFR is between roughly 54%
and 63%. Adding suspected cases lowers it by ~3 points, as expected if some
suspected cases are not infected.

## Other unusual findings

- Surte holds 45% of confirmed cases on 16% of the population and has the
  lowest testing coverage; if mild cases there are being missed, the
  district CFR is biased upward.
- Outcome recording does not stop at any point, but December contributes
  106 of the 112 truly pending cases, as expected for recent cases.
- 7 records have an outcome date before onset — date errors that should go
  back to data management.

## Assumptions and limitations

A CFR is **not** an IFR: it is deaths among detected cases, and detected
cases here are skewed towards the severe end because testing coverage is
incomplete and contacts are followed actively. Deaths are assumed fully
recorded — community deaths that never reach the line list would raise the
true figure, and nothing in this dataset can rule them out. The delays to
death and to recovery are assumed the same for everyone and constant over
time (the split test in `estimate-delays` found no clear change). Untyped
and pending outcomes are assumed missing at random given their delay.
Changes in testing or case definition would move the CFR without any change
in the disease.

## What a person must check before use

The code mapping (especially that `negative`/`discarded` really mean
not-a-case), the extract and reference dates, the 54 untyped outcomes
against source records — they drive the 8-point headline range — and the
7 outcome-before-onset records.

Files: `cfr_summary.csv`, `cfr_by_stratum.csv`, `cfr_by_period.csv`,
`cfr_figure.png`, `delay_used.json`, `recovery_delay_used.json`,
`cfr_log.txt`, `severity_config.json`.
