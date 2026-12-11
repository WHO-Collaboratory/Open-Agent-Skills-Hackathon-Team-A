# Delay distributions — influenza A(H5N12), Kirmi City (scenario B)

Data: `data-scenario-B/processed/outbreak_data_2026-04-29_clean_anon.xlsx` (sheet `linelist`, 52,559 rows), extract 2026-04-29, reference (data-complete-to) date 2026-04-28. Main class: confirmed cases (n = 8,790). All fits use double interval censoring (dates recorded to the day) and a right-truncation adjustment for the ongoing outbreak. Path note: per the project layout, outputs are in `outputs/modelling/delays/` instead of the skill default `outputs/delays/`; file names are unchanged and `severity_config.json` sits in the same folder. The `area` role in the config and in `*_by_area.csv` is the `health_zone` column. The skill's `admission_to_outcome` is split into `admission_to_death` and `admission_to_discharge` (recovered) so the ambiguous `alive` outcome never enters a fit.

## 1. Results (confirmed cases, truncation-adjusted)

| Delay | Best fit | n usable | Mean d (95% CI) | Median | p95 |
|---|---|---|---|---|---|
| Onset → death | gamma* | 102 | 13.0 (10.9–15.8) | 12.2 | 23.7 |
| Onset → recovery | gamma | 4,282 | 9.8 (9.5–10.1) | 8.7 | 20.6 |
| Onset → admission | gamma | 1,199 | 2.20 (2.13–2.26) | 2.0 | 4.2 |
| Admission → death | weibull* | 84 | 10.8 (9.1–14.3) | 10.2 | 20.6 |
| Admission → discharge (recovered) | weibull | 558 | 7.6 (7.0–8.4) | 6.7 | 17.1 |

\* model choice uncertain (see check 5). Each delay applies only to people who had that end event.

## 2. Checks

1. **Duplicates / official totals.** Dedupe was **disabled** (data came from the cleaning pipeline); the script warns that 99 repeated ids remain (rows differ in other fields; documented upstream). Linelist 52,559 rows vs 51,673 validated alerts (**+886**); confirmed 8,790 vs 8,642 (**+148**); not a case 41,814 vs 41,103 (**+711**); suspected 1,955 vs 1,928 (**+27**). Deaths among confirmed + suspected 121 (117 + 4) vs official 122 among alerts not ruled out (**−1**); the linelist also holds 47 deaths among "Not a case" (168 total). Differences are consistent with residual duplicates and were not forced to match.
2. **Exclusions per delay** (mutually exclusive, summing to eligible): onset→death (117 eligible): 102 usable, 7 missing onset, 8 missing outcome date, 0 negative. Onset→recovery (4,804): 4,282 usable, 22 missing both, 248 missing onset, 251 missing outcome date, 1 negative. Onset→admission (8,790 confirmed): 1,199 usable, 396 missing both, 72 missing onset only, 7,123 missing admission (mostly never admitted), 0 negative. Admission→death (117): 84 usable, 2 missing both, 25 missing admission, 6 missing outcome date. Admission→discharge (4,804): 558 usable, 246 missing both, 3,973 missing admission (not admitted), 27 missing outcome date.
3. **Inconsistent outcome fields.** 2,419 records have an outcome date but no outcome (treated as pending — possibly unrecorded deaths/recoveries); 2,210 have an outcome but no date (excluded). 183 records coded `alive` (170 with an outcome date) are an ambiguous residue, treated as unknown/pending and **excluded from all death and recovery fits**. Also: 129 records name a hospital with no admission date; 1 admission before onset and 4 outcome dates before onset excluded.
4. **Truncation.** The delay-by-onset-date panels show the observable limit cutting recent long delays. The correction raised the mean by **+3.3 d** (onset→death), **+2.4 d** (onset→recovery), **+0.03 d** (onset→admission), **+3.2 d** (admission→death), **+2.1 d** (admission→discharge). Corrections of 25–30% of the mean are large: death and stay delays are still uncertain this early (outbreak only 8 weeks old).
5. **Model choice (AIC).** Onset→recovery: gamma by 62; onset→admission: gamma by 16; admission→discharge: weibull by 5.5 — clear. Onset→death: gamma 493.8, weibull 495.3, lognormal 495.8 — **all within 2; choice uncertain**; p95 = 23.7 (gamma), 20.3 (weibull), 32.7 (lognormal). Admission→death: weibull 404.2 vs gamma 405.9 — **within 2; uncertain**; p95 = 20.6 (weibull), 27.1 (gamma).

## 3. Sensitivity analyses (means, 95% CI)

| Delay | No trunc. corr. | Long follow-up (≥45 d) | Before 2026-03-24 | From 2026-03-24 | Confirmed+suspected |
|---|---|---|---|---|---|
| Onset→death | 9.7 | n<10 | n=3, too few | 13.8 (11.6–17.7) | 13.0 (11.4–15.4) |
| Onset→recovery | 7.4 | n=17: 7.1 (5.3–9.4) | 9.1 (7.7–10.6) | 9.8 (9.5–10.1) | 9.8 (9.4–10.1) |
| Onset→admission | 2.17 | n<10 | 1.9 (1.5–2.5) | 2.2 (2.1–2.3) | 2.2 (2.1–2.3) |
| Admission→death | 7.6 | n<10 | n=2, too few | 11.2 (9.3–15.5) | 10.8 (8.7–14.1) |
| Admission→discharge | 5.5 | n<10 | n=7, too few | 7.6 (7.0–8.4) | 7.7 (6.9–8.5) |

The outbreak began 2026-03-02, so ≥60/75-day follow-up windows are empty and only recovery has ≥10 records at ≥45 d. That observed mean, 7.1 (5.3–9.4), **does not agree** with the corrected fit, 9.8 (9.5–10.1): the correction may overshoot, or very early cases recovered faster. Before vs from the vaccination-campaign start (2026-03-24): overlapping CIs for recovery and admission — no clear difference; the before groups for death and stay delays are too small to fit. Adding suspected cases changes nothing materially.

## 4. Other unusual findings

- **Renna** health zone: onset→death mean 25.2 d and admission→death 18.8 d, far above other zones (~10–14 d), but n = 14/13 (`reliable = False`, unstable bootstrap CIs) — not interpretable; worth a data check.
- Same-day events: 28 admissions on the onset day, 17 outcomes on the admission day; no zero-day onset→death. Maximum onset→death 24 d — no implausibly long delays.
- Outcome completeness falls with recency (35% missing for onsets of 13–19 Apr, 74% for 20–26 Apr) — expected pending outcomes, not a recording stop.

## 5. Assumptions and limitations

Daily-resolution double interval censoring and right truncation are both handled. Only records with both dates contribute (selection bias if missing dates relate to severity or recency). Delays may change over time; the split tests one date only and supports no causal claim. Death and length-of-stay fits rest on ≤102 records with large truncation corrections: treat as provisional. Incubation period/serial interval are out of scope (use `estimate-delays`). No personal identifiers appear in outputs.

## 6. What a person must check

- The 886-row excess vs taskforce totals and the 99 repeated ids (with data management).
- The 2,419 dated-but-uncoded outcomes and 183 `alive` codes — reclassify and refit.
- Renna's long but unreliable death delays.
- That onset→death vs admission→death suits the intended severity use before feeding `severity-cfr --delay-json`.
