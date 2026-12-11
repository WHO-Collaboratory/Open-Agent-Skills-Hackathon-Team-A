# Delay distributions — kentrovirus outbreak, Ante District (data to 2027-01-08)

Input: cleaned linelist `outbreak_data_2027-01-09_clean_20261211_113312.xlsx`
(SHA-256 in each `metadata.json`); cases = confirmed + suspected;
`obs_date` 2027-01-09. Both engines handle **double interval censoring**
(daily; full exposure windows for incubation) and **right truncation**.
Bayesian: `EpiNow2::estimate_dist()` 1.9.0.9000 (rstan, seed 20261211);
frequentist: bundled `fit_delays.py` (gamma/lognormal/Weibull by AIC,
bootstrap CIs). Cache: `outputs/modelling/cache/delays/<delay_id>/`
(C6: `dist_spec.rds` + `delay_params.json` each).

## Accepted fits (Bayesian, posterior median and 95% CrI; days)

| delay | family | n | mean | median | 95th pct | R̂max | ESSmin |
|---|---|---|---|---|---|---|---|
| incubation | lognormal | 242 | 13.2 (12.2–14.3) | 11.7 | 26.1 | 1.003 | 803 |
| serial_interval | gamma | 272 | 11.8 (11.1–12.5) | 11.0 | 21.9 | 1.006 | 698 |
| onset_to_report | gamma | 678 | 9.3 (8.2–10.7) | — | — | 1.003 | 1242 |
| onset_to_death | gamma | 319 | 8.4 (7.9–8.9) | 7.7 | 16.2 | 1.015 | 457 |
| onset_to_recovery | gamma | 161 | 23.4 (20.8–27.0) | — | — | 1.003 | 600 |
| onset_to_admission | gamma | 422 | 3.9 (3.7–4.1) | 3.6 | 7.4 | 1.003 | 739 |
| admission_to_discharge | gamma | 75 | 18.5 (14.8–25.5) | — | — | 1.002 | 844 |

Frequentist cross-check (confirmed only unless noted): onset_to_report
gamma 8.7 (7.8–9.9); onset_to_death gamma 8.4 (8.0–8.9); onset_to_recovery
lognormal 25.1; onset_to_admission Weibull 3.8; admission_to_discharge
gamma 18.4. **All engine pairs agree** (overlapping CIs). Incubation and
serial interval are Bayesian-only: the frequentist engine supports neither
multi-day exposure windows nor linked pairs — stated per the skill.

## Checks

- **Duplicates/totals**: none re-removed (C3 already deduplicated); no
  official totals supplied to reconcile against.
- **Exclusions** (mutually exclusive, sum to eligible): onset_to_death —
  290 usable frequentist / 352 eligible (1 missing both dates, 28 missing
  onset, 30 missing outcome_date, 3 negative); onset_to_report — 566/694
  (6+59+53+10 negative); onset_to_admission — 378/694 (33+32+248 not
  admitted/missing, 3 negative); onset_to_recovery — 143/176;
  admission_to_discharge — 69/176. Incubation: 245 window pairs, 3 excluded
  (exposure after onset). Serial interval: 272 of 427 became-case contacts
  linked by name (64%); 0 negative.
- **Inconsistent outcome fields** (from cleaning reconciliation): 156
  outcome without date, 133 date without outcome — those records cannot
  contribute and are in the exclusion counts.
- **Truncation correction**: +0.3 d on onset_to_death mean (8.4 vs 8.1
  uncorrected); +1.8 d on onset_to_report; +5.4 d on onset_to_recovery;
  +3.9 d on admission_to_discharge; none on onset_to_admission.
- **AIC**: gamma best for report/death/discharge; lognormal for recovery
  (gamma within 2 AIC → choice uncertain; p95 57 vs ~52); Weibull for
  admission (gamma within 2 AIC; p95 identical to 1 dp).
- **MCMC**: all accepted fits R̂ ≤ 1.015, ESS ≥ 457, 0 divergences. Three
  first-pass fits failed ESS < 400 and were retried once with samples
  4000 (logged); all passed.
- **Cache reuse**: none (first fit of this fingerprint).

## Sensitivity analyses

- **Without right-truncation correction**: see above; directionally as
  expected (uncorrected shorter).
- **Long follow-up** (onset ≥45/60/75 d before reference): agree with the
  corrected fits everywhere (e.g. death 8.8/8.6/9.3 vs 8.4; report
  8.5/8.3/7.6 vs 8.7; recovery 23.7/24.6/27.0 vs 25.1).
- **Split at 2026-12-02** (contact tracing start): onset_to_death 8.8
  (8.3–9.4) before vs 8.0 (7.4–8.6) after — overlapping CIs, **no clear
  difference**; onset_to_admission 3.9 vs 3.7 — no clear difference. The
  post-split onset_to_report subset (mean 19.1) is truncation-dominated
  (recent, short window) and not interpretable.
- **Confirmed vs confirmed+suspected**: means within 0.8 d everywhere.

## Other findings

- The lognormal onset_to_report fit produced an implausible
  truncation-corrected mean (31.6 d Bayesian; 35.0 frequentist, AIC +74)
  from an unstable heavy tail; **gamma was chosen** and agrees across
  engines. Noted in `metadata.json`.
- 10 negative onset→report delays (2%) dropped and counted (slight upward
  bias in the mean); 14 reported at the indicator stage.
- admission_to_discharge uses outcome_date among recovered as a discharge
  proxy (no discharge column) — it includes any post-discharge
  convalescence recorded before "recovered" was entered.

## Assumptions and limitations

Stationary parametric delays are assumed — one distribution for all ages,
areas and severities, constant over the outbreak (the split test probes one
change only; no strong shift seen except truncation artefacts). The serial
interval is fitted from onset pairs: it has the generation time's mean but
more variance, so using it as the generation time tends to pull Rt toward 1
for a given growth rate. Exposure windows may carry recall bias, and the 242
incubation pairs (cases with known exposure) may not represent all cases.
Only records with both dates contribute: if dates are missing more for
severe or recent cases, fits are biased. Each delay applies only to people
who experienced the end event. Name-based serial-interval linkage (64%
linked) may select pairs within better-investigated chains.

**Human review**: confirm the pairings and `obs_date`; check the fitted
tails (recovery p95 ≈ 57 d drives bed occupancy) before downstream use.

Citations: EpiNow2; primarycensored; Park et al. 2024
(doi:10.1101/2024.01.12.24301247); Charniga et al. 2024
(doi:10.1371/journal.pcbi.1012520).
