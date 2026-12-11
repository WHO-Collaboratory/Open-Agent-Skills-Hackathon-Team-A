# Hospital severity and burden — scenario B

Line list extract 2026-04-29, complete through **2026-04-28** (reference date). 52,559 records: 8,790 confirmed, 1,955 suspected, 41,814 not-a-case. 1,344 confirmed cases admitted; 2,222 admissions across all classes to 30 hospitals (29 local + Ilvelko referral, 840 outbreak beds).

## 1. Summary for decision-makers

- **System-wide occupancy is 727 of 840 outbreak beds (87%; range 589–794)** and still rising; the network has roughly one peak week of headroom left.
- **Seven hospitals are over capacity now (main scenario)**, including the **Ilvelko referral hospital (256/242 beds, over capacity 5 of the last 7 days; range 210–273)**; worst relative strain at Nosmi (10/8), Renlo (18/15) and Torve (8/7).
- **~15% of confirmed cases are hospitalised** (CHR 15.5%, 95% CI 14.7–16.3%), but testing favours severe cases, so this overstates the ratio among all symptomatic cases.
- **HFR headline 17.0–17.1%** (Nishiura to Aalen–Johansen; widest 95% CI 13.2–20.6%); naive 7.0% and resolved 13.2% bracket it. **1 in 5 recorded deaths occurred outside hospital** (23/117).
- **Admissions in the last 8 days are incomplete** (reporting delay p90 = 8 days): the apparent fall in the final week is not evidence of decline, and current occupancy is likely an underestimate on that side.

## 2. Capacity (main scenario, with lower–upper range)

Main scenario = confirmed + suspected, ruled-out patients counted until their negative test. Full table: `capacity.csv`; daily series: `occupancy_daily.csv`.

| Hospital | Beds | Current (range) | Peak (date) | Days over capacity | Over in last 7 d |
|---|---|---|---|---|---|
| **Ilvelko (referral)** | 242 | **256** (210–273) | 268 (26 Apr) | 5 | 5 |
| Nosmi | 8 | 10 (6–10) | 13 (24 Apr) | 8 | 7 |
| Renlo | 15 | 18 (15–18) | 21 (26 Apr) | 6 | 6 |
| Barko | 22 | 24 (21–25) | 28 (27 Apr) | 4 | 4 |
| Torve | 7 | 8 (4–8) | 8 (27 Apr) | 2 | 2 |
| Veil | 24 | 25 (20–27) | 26 (27 Apr) | 2 | 2 |
| Lira | 39 | 40 (33–44) | 40 (28 Apr) | 1 | 1 |
| Zenmisa | 10 | 9 (8–9) | 11 (25 Apr) | 3 | 3 |
| Feumlo | 11 | 11 (9–12) | 14 (25 Apr) | 1 | 1 |
| **Total** | 840 | **727** (589–794) | 781 (26 Apr) | 0 | 0 |

Also at ≥85% now: Kopolko (49/55), Ostsa (39/42), Vakir (26/29), Nosbelli (6/7).

## 3. Severity

- **CHR (cases past p95 onset→admission): 15.5% (14.7–16.3%)**; naive all-case CHR 15.3%. Ascertainment caveat: testing favours severe cases, so the CHR among confirmed cases overstates the symptomatic-case hospitalisation ratio.
- **HFR**: naive 7.0% (5.7–8.5%); resolved 13.2% (10.9–15.9%); Nishiura 17.1% (14.1–20.6%); Aalen–Johansen 17.0% (13.2–21.1%). **Headline range 17.0–17.1% (13.2–20.6%)**.
- Deaths without admission: 23/117 (19.7%). CFR among never-admitted cases 0.31%.
- CHR is highest at the age extremes: 0–4 years 25.0%, 65+ 31.7% (vs 10.5–13.1% at 5–64). HFR (resolved) is similar by sex and health zone (10.1–15.4%).
- **Length of stay (gamma fits, truncation-adjusted)**: admission→death mean 12.5 d (median 10.9, observed median 8); admission→discharge mean 8.2 d (median 6.8, observed median 5). These match the delay-distributions fits (admission_to_death weibull mean 10.8 d; admission_to_discharge weibull mean 7.6 d); the script fits its own, so the JSONs serve as a cross-check. Onset→admission gamma mean 2.2 d (median 2.0, p95 4.2; n=1,199) — identical to the cached fit.

## 4. Checks done

1. **De-duplication off** (data from the cleaning pipeline; dedupe already done there). 99 repeated ids remain with differing fields — flag to data management. No official brief totals supplied to compare; data totals as above.
2. **Admission fields**: 129 named a hospital without an admission date; 128 imputed as onset + 2 d (median onset→admission) or report date; 1 had no date and is excluded from occupancy.
3. **Outcome fields**: 2,419 records (45 among confirmed admitted) have an outcome date but no outcome (treated pending; sensitivity below); 2,210 have an outcome but no date (excluded from delay fits).
4. **Long-pending patients**: 1 pending patient admitted more than 27 d ago (p95 stay) — given the median stay; 790 pending patients counted as still in hospital.
5. **Reporting delay** admission→line list: median 2 d, p90 8 d. **Admissions and occupancy in the last 8 days before 2026-04-28 are underestimates; the final-week fall is not evidence of decline.**

## 5. Sensitivity analyses

- **Adjusted HFRs agree**: Nishiura 17.1% vs AJ 17.0% — well within each other's CIs, so pending-patient handling barely matters here.
- **Blank outcomes (45 with a date) as deaths**: HFR (AJ) 21.7% (17.8–25.4%); **as recoveries**: 16.1% (12.3–19.8%).
- **Including suspected cases**: HFR (AJ) 17.0% (13.4–20.8%) — unchanged.
- **Occupancy scenarios (current / peak, total)**: lower (confirmed only) 589/653; **main 727/781**; upper (all admitted alerts) 794/839. Capacity statements use the main scenario with this range.

## 6. Other unusual findings

- **Suspected share of weekly admissions jumped from ~1% to 14% (week of 20 Apr) and 35% (incomplete final week)** — consistent with a testing backlog; occupancy classification may shift as results return.
- **Dabel ward has the highest admission rate (465/100,000)**, then Feka (385) and Renlo (343), vs 34–43 in the lowest wards; overall 157/100,000.
- 31 zero-day stays (same-day admission and outcome) and one 37-day stay; no negative stays. No hospital's admissions have stopped.

## 7. Assumptions and limitations

- No discharge date: the outcome date stands in for discharge (assumes discharge at recovery, death in hospital).
- Occupancy is reconstructed from the line list (imputed admission/end dates; outbreak patients only); error runs both ways — missing recent admissions push it up, the 790 pending patients counted as in hospital may include unrecorded exits. **Current occupancy is uncertain in both directions.**
- Admission criteria may have tightened as beds filled, which changes CHR and HFR over time.
- CHR reflects confirmed (test-ascertained) cases only.

## 8. What a person must check

- Hospital census today at Ilvelko, Nosmi, Renlo, Barko, Torve, Veil, Lira (over capacity in the reconstruction).
- Fate of the 45 admitted confirmed patients with an outcome date but no outcome, and of long-pending patients (decides between 16.1% and 21.7% HFR).
- Bed numbers in the facilities sheet; whether surge beds exist beyond the 840.
- The 99 repeated ids; the testing backlog behind the surge in suspected admissions.

## Referral load

All 216 confirmed cross-ward admissions went to **Ilvelko referral hospital: 437 confirmed admissions, 221 (51%) from its own ward, 216 (49%) referred from 28 other wards** (largest flows: Dabel 52, Lira 20, Ostsa 16, Kopolko 14). Local hospitals admit only their own ward's patients. Full matrix: `admission_flows.csv`.
