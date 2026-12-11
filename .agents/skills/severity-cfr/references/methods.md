# CFR methods and their biases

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

### Competing-outcomes model (headline)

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

## Optional Bayesian cross-check (cfrnow)
`scripts/cfr_cfrnow.R` fits the cfrnow mixture-cure model (epiforecasts): the CFR
and the onset-to-death and onset-to-recovery delays are estimated together, with
interval-censored onset dates and right truncation at the reference date. It is a
cross-check, not the headline, because it cannot use records with an outcome date
but no outcome type; its fits treating them as deaths or recoveries give the same
kind of range as the competing-outcomes model. Report convergence (Rhat, ESS,
divergences) from `cfrnow_log.txt`. If the two methods differ by more than their
CIs, say so and explain which records drive the difference.

## Delay distribution

- **Fitting:** fitted to anchor-to-death delays among fatal cases. Both dates are recorded to the day, so the true delay of a whole-day delay d lies in (d − 1, d + 1) (double interval censoring, `delay_pmf`).
- **Right truncation:** the likelihood is conditioned on death having happened by T (Σ log f(dᵢ) − log F(T − tᵢ)). Without this, a growing epidemic shows mostly short delays, and the CFR is then biased upwards.
- **Distribution:** gamma by default. Use the `delay-distributions` skill to compare gamma, lognormal and Weibull and pass the best fit with `--delay-json`.
- **Uncertainty:** the bootstrap resamples cases and refits the delay, so the CI includes delay uncertainty. The analytic (beta) CI treats the delay as known and is narrower.

## Checks before interpreting

1. **Duplicates.** Duplicate cases inflate the denominator and duplicate deaths inflate the numerator. Report how many were removed.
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

The CFR is computed among *detected* cases. If mild infections are missed, the infection fatality ratio (IFR) is lower. Use the `infection-severity-serosurvey` skill when serology is available.
