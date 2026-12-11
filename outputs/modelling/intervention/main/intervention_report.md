# Has contact tracing reduced transmission? — kentrovirus, Ante District

Intervention: **contact tracing started 2026-12-02**. Fit: the shared
calibrated `main` fit (converged; Rt indexed by **date of infection**,
generation time = the C6 serial interval 11.8 d). Comparison by paired
posterior draws, pre vs post, within draw.

## Answer

**It is too early to tell, and the data cannot yet support a verdict.**

The skill's stop condition fired: the last **well-informed** infection date
is **2026-12-05**, three days after tracing began. Everything after that
rests on partial data, so the default post-intervention window
(2026-12-14 → 2027-01-08, one generation time after the start) contains no
well-informed days. The numbers below are reported with every post row
flagged as partial data.

| measure | main analysis | 90% CrI |
|---|---|---|
| R before (2026-11-08 → 2026-12-01) | 1.42 | 1.36–1.49 |
| R after (2026-12-14 → 2027-01-08, partial data) | 1.39 | 1.23–1.51 |
| **change in R** | **−0.03** | **−0.21 to +0.11** |
| relative change | −2.1% | −14.7% to +8.2% |
| P(R lower after) | 0.70 | |
| **P(R below 1 after)** | **0.0005** | |

Sensitivity using only well-informed days (2026-12-02 → 2026-12-05, no
buffer — under one generation time, so it cannot show an effect either):
change in R −0.02 (−0.10 to +0.02), P(reduced) 0.79.

**There is no clear difference.** The credible interval for the change
spans zero in both analyses. This is *not* evidence that tracing has no
effect — it is the absence of evidence either way, which is what three
days of well-informed follow-up buys.

What is clear: **transmission is not controlled**. P(R < 1) after the
intervention is 0.0005, and the outbreak was still growing at the extract
with a doubling time near 24 days.

## The surveillance shift matters more than the point estimate

Case finding changed sharply when tracing began, which biases the
post-intervention Rt **upward** and would hide a real reduction:

| indicator | before 2026-12-02 | from 2026-12-02 |
|---|---|---|
| alerts raised per day | 33.0 | 53.1 (+61%) |
| line-list records per day | 5.9 | **18.6 (3.2×)** |
| alerts validated (of investigated) | 25.5% | 52.5% |
| testing coverage | 99.8% | 83.8% |
| test positivity | 23.4% | **71.2%** |
| onset → notification (median) | 7 days | 4 days |
| contacts traced | 36.8% | 53.1% |
| cases already on a contact list | 29.1% | 63.1% |

The tracing system is plainly *working as a detection system*: it finds
cases sooner (notification 7 → 4 days), and most new cases now come from
known contact lists (63%, and 59% of cases in the last 14 days). But the
model reads extra detected cases as extra transmission. With ascertainment
up roughly threefold, a genuine fall in transmission could easily be
cancelled out in these estimates.

Rising positivity (23% → 71%) alongside *falling* testing coverage
(99.8% → 83.8%) also suggests the testing system is now saturated and
selecting sicker, more likely-positive people — another reason the case
series is not measuring the same thing before and after.

## Assumptions and limitations

From the calibration: one well-mixed closed population, no importations;
delays and generation time constant over time and across cases; a serial
interval standing in for the generation time (more variable, so Rt is
pulled toward 1); **constant ascertainment** — violated here, as above;
Rt changes smoothly and no breakpoint was modelled; recent estimates rest
on partial data and the truncation adjustment; doubling time unstable near
r ≈ 0.

Specific to this question: **association is not causation.** Other things
changed in December too, and susceptible depletion is minimal at this
scale (≈1,800 cases in 350,000). Ramp-up lag means the intervention's full
effect would not appear in infection dates until roughly mid-December at
the earliest. No breakpoint model and no counterfactual projection were
run (neither was requested, and both would be speculative on partial data).

## What a person must check, and when to re-run

Re-run this analysis once infection dates through late December are
well informed — roughly **three to four weeks after this extract**, i.e.
from early February 2027. To make the answer interpretable then, the
response needs a way to separate detection from transmission: a stable
testing denominator, or a case series restricted to a consistently
investigated subset.

Files: `intervention_summary.csv`, `intervention_timeseries.csv`,
`metadata.json`, `assess_intervention.R`.
