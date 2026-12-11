# Severity: case fatality ratio (CFR) — scenario B

Data: `data-scenario-B/processed/outbreak_data_2026-04-29_clean_anon.xlsx` (sheet `linelist`), extract 2026-04-29, complete through **2026-04-28**. Primary analysis: **confirmed cases**. Delays from the `delay-distributions` skill: onset→death gamma, mean 13.0 d, p95 23.7 d, n=102, truncation-adjusted (family uncertain: Weibull and lognormal within ~2 AIC); onset→recovery gamma, mean 9.8 d, n=4,282, truncation-adjusted.

## 1. Headline

**Competing-outcomes CFR 3.3% (95% profile CI 2.7–3.8%; bootstrap 2.7–3.9%)** among 8,790 confirmed cases, data as of 2026-04-28. Range across treatments of the 322 confirmed records with an outcome date but no outcome type: **3.1–11.0%**.

**Provisional — reliability threshold not met.** Only **44.5%** of final outcomes are expected to be observable by the extract date (`expected_resolved_share` = 0.445 < 0.5, the skill's stop threshold), because the epidemic is growing explosively (3,299 of 8,790 confirmed cases had onset in the last complete week alone). The estimate leans heavily on the delay model and should be re-run on the next extract. Mitigating: outcomes actually observed (56.0%, 4,921/8,790) exceed the expected share, and the delay-adjusted estimate was stable across the four reliable mid-outbreak weeks (3.0–3.5%).

Cross-check: Nishiura delay-adjusted CFR **3.0% (2.5–3.6%)**; excluding the 322 untyped outcomes, **3.2% (2.6–3.8%)**. The competing-outcomes headline sits slightly above Nishiura because Nishiura counts untyped outcomes and all pending cases fully as non-deaths. Bayesian cfrnow cross-check **not run** (R package `cfrnow` not installed).

## 2. Bounds

| Estimate | Value | 95% CI | Numerator/denominator |
|---|---|---|---|
| Naive (lower bound) | 1.33% | 1.11–1.59% | 117 / 8,790 confirmed |
| Resolved (upper-ish bound) | 2.38% | 1.99–2.84% | 117 / 4,921 (117 deaths + 4,804 recoveries) |

They differ because 3,869 confirmed cases have no outcome type yet (naive counts them as survivors; resolved drops them, and deaths resolve ~3 d sooner than recoveries).

## 3. Who and when

**No stratum row is flagged `reliable = True`** (expected resolved share < 0.7 everywhere), so all breakdowns are signals, not findings.

- **Age (strong signal, U-shaped):** competing-outcomes CFR 0–4 y **5.7%** (4.2–7.6), 5–14 y 2.7% (1.9–3.6), 15–64 y **2.0%** (1.4–2.9), 65+ **5.5%** (2.7–9.6). Heterogeneity chi² = 27.1, df 3, p < 0.001, and the 0–4 vs 15–64 CIs do not overlap — a consistent signal that under-5s and the elderly fare worst.
- **Sex:** no clear difference — F 3.3% (2.6–4.2) vs M 3.2% (2.4–4.1); chi² p = 0.76.
- **Area:** no clear difference (chi² p = 0.38; all CIs overlap). Lifelo is highest (3.5%, 2.6–4.6; naive 1.8%) and Mita lowest (2.4%, 1.6–3.6). Lifelo also has the highest test positivity (23.6% vs 11–20% elsewhere), so part of its excess may be under-ascertainment of mild cases.
- **Time (reliable weeks only):** w/c 16 Mar 7.1% (1.8–17.4, 42 cases), 23 Mar 1.2%, 30 Mar 3.0%, 6 Apr 3.5% (2.5–4.6). No supported trend; later weeks are unreliable (expected resolved share ≤ 0.49).

## 4. Checks done

1. **Duplicates:** dedupe disabled (`"enabled": false`) — data come from the cleaning pipeline (`linelist-deduplication`), so duplicates were not removed twice. **99 ids appear twice** with differing fields; flagged for data management.
2. **Codes:** all mapped, none unmapped. Classification: Confirmed 8,790, Suspected 1,955, Not a case 41,814. Outcome: died 168, recovered 41,081, **alive 183 (ambiguous — treated as unknown/pending, documented choice)**, blank 11,127 (pending).
3. **Totals vs official (not forced to match):** records 52,559 vs **51,673 validated alerts** (+886); confirmed 8,790 vs **8,642** (+148); typed deaths among alerts not ruled out 121 (117 confirmed + 4 suspected) vs **122 official** (−1) — plus 47 deaths among "Not a case" (excluded) and 322 confirmed untyped outcomes that may conceal more deaths.
4. **Inconsistent outcome fields:** **2,419 records with an outcome date but no outcome** (2,249 blank + 170 "alive" with a date; 322 of them confirmed) and 2,210 with an outcome but no date. Also 129 records name a hospital with no admission date.
5. **Dates:** 2,811 missing onset; 2,651 imputed as report − 4 d (median gap); 160 with no usable anchor excluded from the delay-adjusted estimates only; 4 outcome dates before onset and 1 admission before onset excluded from delay fits.
6. **Follow-up, two groups:** *Untyped outcomes* (confirmed): 322; median onset→outcome **7 d vs 9 d for deaths and 7 d for recoveries** — timing resembles recoveries more than deaths, but a share of unrecorded deaths cannot be excluded; the headline weights each by its delay. *Truly pending* (no outcome, no date): 3,547, of which only **9** are older than the p95 of the death delay (24 d) — follow-up of older cases is essentially complete; the pending pile is recent cases.
7. **Non-cases:** 41,814 ruled-out records excluded; **47 deaths** among them (not in any CFR).

## 5. Sensitivity analyses

| Analysis | Cases | Deaths | Naive | Resolved | Nishiura (CI) | Competing-outcomes (CI) |
|---|---|---|---|---|---|---|
| Primary: confirmed | 8,790 | 117 | 1.33% | 2.38% | 3.00% (2.48–3.58) | **3.30% (2.75–3.85)** |
| Nishiura excl. 322 untyped | 8,468 | 117 | 1.38% | 2.38% | 3.15% (2.61–3.76) | — |
| + suspected (all) | 10,745 | 121 | 1.13% | 2.25% | 2.94% (2.45–3.50) | 3.25% (2.70–3.80) |
| Unconfirmed weighted by positivity | 9,131 | 118 | 1.29% | 2.35% | 2.99% (2.48–3.57) | 3.25% (2.75–3.85) |
| Complete cases (no imputed onset) | 8,348 | 110 | 1.32% | 2.36% | 2.97% (2.45–3.57) | 3.25% (2.70–3.85) |
| 322 untyped counted as deaths | 8,790 | 439 | 4.99% | 8.37% | 11.22% (10.25–12.25) | 11.00% (10.10–11.94) |
| 322 untyped counted as recoveries | 8,790 | 117 | 1.33% | 2.23% | 3.00% (2.48–3.58) | 3.10% (2.60–3.65) |
| Delay fitted without right-truncation correction* | 8,790 | 117 | 1.33% | 2.38% | 2.19% (1.82–2.62) | 2.40% (2.00–2.80) |

\* From a companion run with the delay fitted internally (gamma n=109, trunc-adjusted mean 12.5 d → unadjusted 9.7 d; its primary was Nishiura 2.86%, CO 3.10%). The truncation correction raises the CFR by ~0.7–0.9 pp — material, and the corrected estimate is the right one during growth.

**Which matter:** only the "untyped as deaths" extreme changes the conclusion (upper range 11.0%); everything else stays at 3.0–3.3%.

## 6. Other unusual findings

- The untyped share of newly resolved confirmed outcomes **rises over time**: 0–2% through March, 5.8% in w/c 20 Apr, 7.3% in the final days — outcome-type recording is falling behind the caseload, so the untyped group (and the headline's upper range) will keep growing.
- 7 confirmed deaths have no onset date (onset imputed from report).
- Outcome recording does not stop early: outcome dates run to 2026-04-28.

## 7. Assumptions and limitations

This is a **CFR among detected, confirmed cases, not an IFR**; with 11–24% test positivity, milder infections are likely missed and the IFR is lower. Deaths are assumed fully notified (47 deaths sit among ruled-out alerts; community deaths unverified). Delays are assumed identical across groups and time; the death-delay family is uncertain (gamma/Weibull/lognormal within ~2 AIC, n=102). Untyped and pending outcomes are assumed missing at random given their delay. "Alive" was treated as unknown/pending, not recovered. Expected resolved share 0.445 < 0.5: treat the headline as provisional.

## 8. What a person must check before use

The code mapping (especially "alive" → pending), the reference date (2026-04-28), the +886/+148/−1 discrepancies with the official figures, whether the 322 confirmed untyped outcomes are deaths or recoveries (this alone spans 3.1–11.0%), the 99 repeated ids, and whether community deaths are being notified. Re-estimate on the next extract, when more outcomes have resolved.
