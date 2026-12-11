# CFR report — scenario A (data as of 2027-01-08, extract 2027-01-09)

## 1. Headline
**Competing-outcomes CFR among confirmed cases: 60.5% (95% profile CI 56.5–64.3%)**, n = 694 confirmed cases, 352 deaths. Range across treatments of the 54 records with an outcome date but no outcome type: **54.1–62.6%**. Cross-check: Nishiura delay-adjusted CFR 54.5% (50.5–58.4%); the gap arises because the competing-outcomes model uses the dated-but-untyped outcomes and models recovery delays explicitly, while Nishiura only adjusts the naive count for deaths yet to occur.

## 2. Bounds
- Naive (deaths/all cases): 50.7% (47.0–54.4%) — too low: 166 cases without a typed outcome are implicitly counted as survivors.
- Resolved (deaths/deaths+recoveries): 66.7% (62.5–70.6%) — too high: deaths (mean delay 8.4 d) are recorded sooner than recoveries (mean 25.1 d).
The truth lies between; the competing-outcomes headline sits inside these bounds. Expected resolved share: 93.5% (follow-up largely complete except the last weeks).

## 3. Who and when (reliable rows only)
- **Area:** Surte 64.5% (58.9–69.9) vs Bartebar 49.1% (37.0–61.4) — CIs overlap: a signal to check, not an established difference. Other areas lie between.
- **Age:** 15–64 y 61.4% (56.6–66.1); 0–4 y 55.8% (41.0–69.9); 5–14 y 60.6% (49.8–70.8). No clear differences. 65+ unreliable (19 cases).
- **Sex:** female 62.5% (56.7–68.1) vs male 58.1% (52.1–64.0) — no clear difference.
- **Time:** monthly competing-outcomes CFR stable at ~55–64% from Oct through Dec (reliable months). 2027-01 is unreliable (23% of outcomes expected so far).

## 4. Checks done
1. Duplicates: removal disabled in config — the cleaning pipeline removed 23 exact duplicates upstream; no repeated ids remained in the analysis set.
2. Codes: all classification (confirmed/suspected/not_a_case) and outcome (died/recovered) values mapped; zero unmapped.
3. Official totals: none provided; no comparison possible.
4. Inconsistent outcome fields: 133 records with an outcome date but no outcome type (54 among confirmed used by the models); 156 with an outcome but no date (flagged upstream).
5. Dates: 153 confirmed cases had missing onset imputed as report − 6 days (median onset→report gap); complete-case sensitivity changes the headline by <1 point. Date-order violations (46) were flagged upstream and left as recorded.
6. Follow-up: 166 confirmed without typed outcome = 112 truly pending + 54 untyped-dated. Of the truly pending, 41 are older than the 95th percentile of the delay to death (16 d): likely unrecorded recoveries or loss to follow-up — this pushes the headline slightly upward if they are recoveries (the low end of the reported range).
7. Non-cases: deaths among tested-negative records excluded by design (not counted in any numerator).

## 5. Sensitivity analyses (competing-outcomes column)
| analysis | CFR | 95% CI |
|---|---|---|
| Primary: confirmed | 60.5% | 56.5–64.3 |
| + suspected (all) | 57.7% | 54.0–61.4 |
| Unconfirmed weighted by positivity | 58.6% | 54.8–62.4 |
| Complete cases only | 61.0% | 56.9–65.0 |
| Untyped outcomes as deaths | 62.6% | 58.8–66.3 |
| Untyped outcomes as recoveries | 54.1% | 50.3–58.0 |
None of these changes the conclusion of a very high CFR (>50%).

## 6. Other findings
- The January dip in naive monthly CFR (12.9%) is a right-truncation artefact, not an improvement: only 23% of January outcomes are expected to be resolved.
- Surte combines the highest attack rate and the highest point CFR — consistent with health-system strain; worth field verification.

## 7. Assumptions and limitations
This is a **CFR, not an IFR**: it applies to detected, confirmed cases (seroprevalence work estimates the infection-level severity separately). Deaths are assumed fully notified; community deaths missed by surveillance would bias the CFR in either direction. Delays to death/recovery assumed identical across groups and over time. Untyped and pending outcomes assumed missing at random given their delay.

## 8. What a person must check
- The 54 dated-but-untyped outcomes and 156 outcome-without-date records (unresolved_issues.csv) — recovering their types narrows the headline range.
- Whether community deaths are captured by surveillance.
- The onset imputation rule (report − 6 d) for the 153 records.
