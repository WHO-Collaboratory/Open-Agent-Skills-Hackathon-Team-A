# Hospital severity and burden — scenario A (data as of 2027-01-08)

## 1. Summary for decision-makers
- **The system is at or beyond capacity.** In the main scenario all five hospitals breached their outbreak-bed capacity at least once in the last month; the system-wide peak was 96 occupied against 70 beds on 2027-01-01, and 3 of 5 hospitals were over capacity within the last 7 days (Selteli on all 7).
- **About two thirds of confirmed cases need a bed** (CHR 69.2%, 95% CI 65.4–72.8% among cases with complete follow-up).
- **Hospitalised patients die often**: HFR 65.7–72.2% (range across Nishiura and Aalen–Johansen; widest CI 61.0–76.8%).
- **18.5% of deaths occur without admission** (65/352) — community deaths that argue for more beds and earlier referral, and for checking death surveillance.
- Current occupancy (67/70 system-wide, main scenario) is **uncertain in both directions**: admissions in the last ~16 days are incomplete (push up), while 75 pending patients counted as still admitted may have left (push down). A hospital census is needed.

## 2. Capacity (main scenario, with lower–upper range)
| hospital | beds | peak (range) | peak date | current (range) | days over capacity | over in last 7 d |
|---|---|---|---|---|---|---|
| Bartebar | 8 | 13 (13–13) | 2026-12-15 | 3 (3–4) | 20 | 1 |
| Lova | 10 | 17 (14–18) | 2026-12-15 | 8 (7–9) | 24 | 5 |
| Selteli | 7 | 15 (15–17) | 2027-01-04 | 11 (11–13) | 18 | 7 |
| Surte | 23 | 32 (24–32) | 2027-01-01 | 22 (12–23) | 20 | 2 |
| Tesasa (referral) | 22 | 32 (28–38) | 2026-12-30 | 23 (21–28) | 18 | 5 |
| **Total** | **70** | **96 (80–106)** | **2027-01-01** | **67 (54–77)** | **25** | **5** |

Referral load: Tesasa admits from every sub-county (69/142 of its patients, 49%, come from outside Tesasa).

## 3. Severity
- CHR: 69.2% (65.4–72.8) among the 601 cases past the 95th percentile of onset→admission; naive 66.1%.
- HFR headline: **65.7% (Nishiura) to 72.2% (Aalen–Johansen)**; naive 62.5% and resolved 76.9% as bounds. Deciding between them requires knowing whether blank/pending outcomes are unrecorded deaths (→AJ) or unrecorded discharges (→Nishiura).
- CFR among never-admitted cases: 27.7% (22.3–33.7) — lower than in hospital, consistent with admission selecting severe cases.
- Length of stay: see `length_of_stay.csv` (admission→death median 4 d; admission→discharge median 12 d, right-truncated).

## 4. Checks done
1. Duplicates: removed upstream by the pipeline; 5 repeated ids remain with differing fields (flagged to data management).
2. Admission fields: 63 admitted patients lacked an admission date — imputed as onset + 4 d (median); 0 left out of occupancy.
3. Outcome fields: 133 records outcome-date-without-outcome (33 among admitted); 156 outcome-without-date (outcome date stands in for discharge where present).
4. Long-pending: 2 patients admitted >44 d ago (p95 stay) still pending — probably missing follow-up; 75 pending counted as still in hospital.
5. Reporting delay: admission→line-list median 5 d, p90 16 d. **Admissions in the last 16 days are incomplete; the recent occupancy plateau must not be read as a real fall.**

## 5. Sensitivity analyses
- HFR (AJ) with 33 blank-dated outcomes as deaths: 74.0%; as recoveries: 65.8% — brackets the headline range.
- HFR (AJ) confirmed+suspected: 72.3% — unchanged conclusion.
- Occupancy scenarios: lower (confirmed only) and upper (all admitted alerts) bracket the main line; capacity statements above use the main scenario, as ruled-out patients occupy beds until their negative test.

## 6. Other findings
- Residence×hospital flows show each sub-county's hospital serving its own residents, plus Tesasa's referral role; no hospital's admissions stop abruptly.
- Admission-before-onset (10) and report-before-onset (26) records were excluded from delay fits (flagged upstream).

## 7. Assumptions and limitations
Occupancy is reconstructed from the line list (imputed dates, outbreak patients only; no general-ward census). Outcome date stands in for discharge. Admission criteria may have tightened as beds filled, which changes CHR/HFR over time.

## 8. What a person must check
- Bed counts and a point-census of current occupancy at each hospital, especially Selteli and Tesasa.
- Whether the 75 pending in-hospital patients are still admitted.
- The 65 community deaths: is death surveillance complete outside hospitals?
