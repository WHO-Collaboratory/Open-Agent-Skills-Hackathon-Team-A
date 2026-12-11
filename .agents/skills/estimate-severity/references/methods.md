# Severity methods and their biases

Two sections: Module A (CFR) and Module B (serosurvey → ascertainment →
IFR). Read the relevant section before writing each report.

---

# Module A — CFR methods

## Four estimators

| Estimator | Formula | Bias during an outbreak |
|---|---|---|
| Naive | deaths / all cases | **Too low**: cases still ill are counted as survivors. |
| Resolved | deaths / (deaths + recoveries) | **Too high** when death comes sooner than recovery (deaths are resolved first), or when recoveries are not recorded. |
| Delay-adjusted (Nishiura et al. 2009) | deaths / Σᵢ F(T − tᵢ) | Unbiased if the delay distribution F is right and deaths are recorded. **Counts every record without a recorded death as a non-death**, so records with an outcome date but no outcome type bias it low. |
| **Competing outcomes (headline)** | maximum likelihood of p over all records (below) | Uses deaths, recoveries, pending cases and untyped outcomes. Needs a recovery delay as well as a death delay. |

- tᵢ is each case's anchor date (onset), T is the reference date, and
  F is the cumulative distribution of the anchor-to-death delay.
- Σ F(T − tᵢ) is the number of cases whose death, *if* fatal, would already
  have been observed. It is the effective denominator.
- The naive and resolved CFRs give rough lower and upper bounds.

## Competing-outcomes model (headline)

Each case dies with probability p after a delay with distribution F_d, or recovers
after a delay with distribution F_r. With x the whole-day delay to the recorded
outcome and t = T − tᵢ, each record contributes p·a + (1 − p)·b:

| Record | a | b |
|---|---|---|
| death on day x | f_d(x) | 0 |
| recovery on day x | 0 | f_r(x) |
| outcome date, no outcome type | f_d(x) | f_r(x) |
| death, no date | F_d(t) | 0 |
| recovery, no date | 0 | F_r(t) |
| no outcome, no date (pending) | 1 − F_d(t) | 1 − F_r(t) |

- f and F are the day-censored pmf and cdf (`delay_pmf`, `obs_cdf`).
- p is estimated on a grid; the 95% CI comes from the profile likelihood (and from a bootstrap that refits both delays).
- A record with a date but no type counts as a death or a recovery in proportion to how well its delay fits each. A pending record that is already long past most deaths counts mostly towards survival, but only as much as the recovery delay allows. That is the gap between this and Nishiura, which counts it fully as a survivor.
- Both delays are fitted with right truncation. The recovery delay uses the best of gamma, lognormal and Weibull by AIC (or `--recovery-delay-json`).
- **Assumption:** untyped outcomes and pending cases are missing at random given their delay. Report the range from counting untyped outcomes all as deaths and all as recoveries.
- **Fallback:** with fewer than 10 dated recoveries the model is not fitted. The headline is then Nishiura with untyped outcomes excluded.
- Similar to the joint estimators of Ghani et al. (2005, *Am J Epidemiol* 162:479) and Lipsitch et al. (2015, *PLoS Negl Trop Dis* 9:e0003846).

Reference: Nishiura H, Klinkenberg D, Roberts M, Heesterbeek JAP (2009). Early
epidemiological assessment of the virulence of emerging infectious diseases: a
case study of an influenza pandemic. *PLoS ONE* 4(8): e6852.

## Delay distribution

- **Fitting:** fitted to anchor-to-death delays among fatal cases. Both dates are recorded to the day, so the true delay of a whole-day delay d lies in (d − 1, d + 1) (double interval censoring, `delay_pmf`).
- **Right truncation:** the likelihood is conditioned on death having happened by T (Σ log f(dᵢ) − log F(T − tᵢ)). Without this, a growing epidemic shows mostly short delays, and the CFR is then biased upwards.
- **Distribution:** gamma by default. Prefer an accepted fit from the
  `estimate-delays` cache (`outputs/modelling/cache/delays/<delay_id>/
  delay_params.json`), passed with `--delay-json`; it compares gamma,
  lognormal and Weibull and records diagnostics.
- **Uncertainty:** the bootstrap resamples cases and refits the delay, so the CI includes delay uncertainty. The analytic (beta) CI treats the delay as known and is narrower.

## Checks before interpreting

1. **Duplicates.** Duplicate cases inflate the denominator and duplicate deaths inflate the numerator. Report how many were removed — and when the data came through the cleaning pipeline, that dedupe was off here because it already ran there.
2. **Non-cases.** Alerts that tested negative are a different illness. They are never in the denominator. Report their deaths separately if large.
3. **Unconfirmed cases.** Suspected or probable cases are part true cases and part other illnesses. Two sensitivity analyses: (a) include them all; (b) weight each by test positivity among tested records (by area where testing differs).
4. **Pending: keep two groups apart.**
   - *Untyped outcomes*: an outcome date but no outcome type. These are resolved, not pending. Compare their median delay with deaths' and recoveries': if it looks like deaths', say they are probably unrecorded deaths, and the Nishiura CFR is biased low.
   - *Truly pending*: no outcome and no outcome date. Those older than the 95th percentile of the delay to death are unlikely to die. Many of them means outcome follow-up is incomplete (the resolved CFR is inflated).
   - Never describe untyped outcomes as "pending past the delay" or as evidence of missing recoveries.
5. **Reliability.** Groups or periods where `expected_resolved_share` < 0.7 or there are fewer than 10 closed outcomes are flagged `reliable = False`. Do not interpret their CFR.
6. **Time trend.** A CFR that rises or falls by onset period may be a real change (care, variant, case mix) or a change in ascertainment (more mild cases detected → CFR falls). Present it with that caveat.
7. **Heterogeneity.** A chi-square test on resolved outcomes is reported for each stratum. With small groups, look at the overlap of the CIs and do not rely on the p-value.

## CFR is not IFR

The CFR is computed among *detected* cases. If mild infections are missed,
the infection fatality ratio (IFR) is lower. Run Module B (`sero_ifr.py`)
when serology is available.

---

# Module B — serosurvey methods

## Assay correction (Rogan–Gladen)

    corrected prevalence = (raw prevalence + Sp − 1) / (Se + Sp − 1), truncated to [0, 1]

- **Low prevalence is mostly false positives:** with Sp = 98%, 2% of uninfected
  people test positive. Specificity therefore usually matters most; the script varies it.
- **Assay uncertainty:** when validation sample sizes are given, the bootstrap draws Se
  and Sp from beta distributions. Otherwise they are treated as exact, and only the
  sensitivity rows show their effect.

Reference: Rogan WJ, Gladen B (1978). *Am J Epidemiol* 107(1): 71–76.

## Ascertainment: why serology is used on both sides

Antibodies take about 1–3 weeks to appear. In a contact survey, many recently ill
contacts are bled before they could have antibodies.

**Main estimate (unbiased by timing):**

    ascertainment = corrected infected among confirmed participants
                    / corrected infected among all participants

- **Both counts use serology,** so an infection too recent to show antibodies is
  missing from both, whether or not it was detected as a case.
- **Assumption:** detected and undetected infections seroconvert at the same speed.

**Upper bound (biased upwards when sampling is early):**

    ascertainment = confirmed participants / (confirmed + corrected infected among the rest)

- **What goes wrong:** it counts every confirmed contact as infected, but finds
  undetected infections by serology only.
- **Effect:** recent undetected infections are missed while recent detected ones are
  counted, so ascertainment (and the IFR) is too high.

**Timing cross-check:**

    ascertainment = confirmed participants with onset ≥ seroconversion_days before sampling
                    / corrected infected among all participants

## Clustered uncertainty

Contacts named by the same case (or living in the same household) are correlated.
Resampling individuals understates uncertainty. The bootstrap resamples whole clusters
when `columns.cluster` is given.

## IFR

    IFR ≈ CFR × ascertainment

- **CFR:** the headline CFR among confirmed cases from Module A's
  `cfr_summary.csv` (competing-outcomes if available, otherwise Nishiura),
  with its bootstrap CI, handed over with `--cfr-summary`.
- **Survivor bias:** participants who died before sampling should be missing from the
  survey. Check sample date against death date for every linked death. Deaths dated
  before sampling are impossible and signal a linkage or date error. Report them, and
  do not draw conclusions about survivor bias until they are resolved.
- **Contacts:** contacts are detected more often than the general population, so the
  population IFR is probably lower.
- **Reporting:** give the main IFR, its CI, and the range across sensitivity rows.

## Alternative for contact-based surveys (check only)

    infected contacts ≈ corrected prevalence × (contacts − deaths) + deaths
    IFR(contacts) = deaths among contacts / infected contacts

This needs the serosurvey to be a random sample of surviving contacts.
