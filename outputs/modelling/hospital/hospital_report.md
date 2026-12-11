# Can hospitals cope? — kentrovirus, Ante District (data to 2027-01-08)

## Summary for decision-makers

- **The district is over its outbreak bed capacity and has been for weeks.**
  Main scenario: 70 beds set aside, peak occupancy **96 on 2027-01-01**,
  **67 occupied now**, over capacity on **25 days**, including 5 of the
  last 7.
- **Selteli is the pressure point**: 7 beds, 11 patients now, over capacity
  on every one of the last 7 days. Tesasa (22 beds, 23 now) and Surte
  (23 beds, 22 now) are at or just over the line; Bartebar has room.
- **Two in three cases are admitted** (CHR 69.1%, 95% CI 65.3–72.7%) and
  **roughly seven in ten admitted patients die** (HFR 65.7–72.2%).
- **Nearly one death in five happens with no admission at all** (65 of 352,
  18.5%), and people never admitted still died at 27.7% — a sign that some
  patients are dying before or instead of reaching a bed.
- Current occupancy is **uncertain in both directions**: admissions in the
  last 16 days are incompletely reported (pushing the true figure up),
  while 75 patients counted as still in hospital may have left unrecorded
  (pushing it down). A hospital census would settle it.

## Capacity — main scenario (confirmed + unconfirmed, ruled-out counted to their negative test)

| hospital | type | beds | peak | peak date | now | days over | over in last 7 |
|---|---|---|---|---|---|---|---|
| Selteli | local | 7 | 15 | 2027-01-04 | 11 | 18 | 7 |
| Tesasa | referral | 22 | 32 | 2026-12-30 | 23 | 18 | 5 |
| Surte | local | 23 | 32 | 2027-01-01 | 22 | 20 | 2 |
| Lova | local | 10 | 17 | 2026-12-15 | 8 | 24 | 5 |
| Bartebar | local | 8 | 13 | 2026-12-15 | 3 | 20 | 1 |
| **Total** | | **70** | **96** | **2027-01-01** | **67** | **25** | **5** |

Range across scenarios at the district total: peak 80 (confirmed only) to
106 (all admitted alerts); current 54 to 77.

## Severity

| measure | estimate | 95% CI |
|---|---|---|
| CHR (cases past p95 of onset→admission) | 69.1% | 65.3–72.7% |
| CHR (all cases, naive) | 66.1% | 62.5–69.6% |
| **HFR headline range (Nishiura → Aalen–Johansen)** | **65.7% → 72.2%** | 61.0–76.8% |
| HFR naive (bound) | 62.5% | 58.0–66.8% |
| HFR resolved (bound) | 76.9% | 72.4–80.9% |
| CFR among cases never admitted | 27.7% | 22.3–33.7% |
| Share of deaths with no admission | 18.5% | 14.8–22.9% |

Length of stay (truncation-adjusted): **to death mean 4.9 d** (median 3.7,
p95 13.4, n=232); **to discharge mean 18.4 d** (median 15.4, p95 43.9,
n=69). Patients who die occupy a bed for about a quarter as long as
patients who recover, so survivors drive occupancy.

By area, CHR runs 57.9% (Bartebar) to 71.6% (Lova) — overlapping CIs, no
clear difference. Admission rates per 100,000 differ far more: **Surte 385
vs Tesasa 71**, a five-fold gap that tracks where the cases are.

## Checks done

- **Duplicates**: dedupe off — `clean-linelist` already ran; 5 repeated ids
  remain (records differ in other fields), flagged to data management.
  No official totals were supplied to compare against.
- **Admission fields**: 63 records name a hospital with no admission date,
  imputed as onset + 4 days (or the report date); none left undated.
- **Outcome fields**: 133 records have an outcome date but no outcome; 156
  have an outcome but no date.
- **Long-pending**: 2 patients pending longer than the p95 stay (44 days) —
  probably missing follow-up; 75 pending patients are counted as still in
  hospital.
- **Reporting delay**: admission → line list median 5 days, p90 16 days.
  **Admissions in the last 16 days are incomplete**, so the apparent fall
  in the week of 2027-01-04 (14 confirmed admissions vs 58 the week before)
  is a reporting artefact, not a real decline.

## Sensitivity analyses

| analysis | HFR |
|---|---|
| Aalen–Johansen (competing risks) | 72.2% (68.0–76.8) |
| Nishiura (delay-adjusted) | 65.7% (61.0–70.1) |
| AJ, 33 blank outcomes counted as deaths | 74.0% (69.6–78.9) |
| AJ, 33 blank outcomes counted as recoveries | 65.8% (60.7–70.1) |
| AJ, confirmed + suspected | 72.3% (67.4–76.9) |

The two adjusted estimates differ by 6.5 points, within the widest CI.
Nishiura treats every patient without a recorded death as a survivor;
Aalen–Johansen keeps long-pending patients at risk. Which is closer depends
on whether blank and pending outcomes are unrecorded deaths or unrecorded
discharges — a question for the hospitals, not the data.

Compared with the C6 delay cache, this script's own fits agree:
onset→admission 3.8 d here vs 3.9 d cached; admission→discharge 18.4 d in
both. No disagreement to flag.

## Other unusual findings

- **Untested admissions are rising**: suspected admissions per week went
  0 → 6 → 2 → 13 → 18 → 11 over the last six weeks while confirmed
  admissions stayed near 55–60. That is a testing backlog building at the
  wards, consistent with the low testing coverage already seen in Surte.
- **Tesasa is doing the referral work**: it admitted 142 patients, 69 of
  them (49%) residents of other sub-counties — every other hospital admits
  only its own residents. Its 22 beds are carrying district-wide overflow.
- No hospital's admissions stop; no zero-day or implausibly long stays
  beyond the pending cases noted above.

## Assumptions and limitations

Occupancy is **reconstructed from the line list**, not from a hospital
census: it depends on imputed admission dates (63 records) and on the
outcome date standing in for a discharge date, since the data carry no
discharge column. It counts outbreak patients only, so real bed pressure
is higher wherever these wards also hold other patients. Admission criteria
are assumed constant; in practice they tighten when beds fill, which would
flatten both the CHR and the occupancy curve and make this an undercount of
unmet need. Population severity (CFR, IFR) is `estimate-severity`'s, not
re-estimated here.

## What a person must check

Bed numbers and today's actual occupancy with each hospital — especially
Selteli, where 11 patients sit in 7 beds; whether the 75 pending patients
are still admitted; and whether the 65 deaths with no admission were
community deaths or admissions never recorded.

Files: `hospital_ratios.csv`, `hospital_by_stratum.csv`,
`length_of_stay.csv`, `capacity.csv`, `occupancy_daily.csv`,
`weekly_admissions_by_class.csv`, `admission_flows.csv`, `occupancy.png`,
`hospital_severity.png`, `hospital_log.txt`, `severity_config.json`.
