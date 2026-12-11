# Pipeline report: linelist-cleaning-pipeline

> **⚠ Partly cleaned.** 1 of the 5 cleaning stages were skipped; `outbreak_data_2026-04-29_clean.xlsx` is only partly clean.

Input: `data-scenario-B/raw/outbreak_data_2026-04-29.xlsx` (SHA-256 `648dac3f2b64…`, unchanged: yes). Extract date: 2026-04-29 (user). Clean dataset: `data-scenario-B/cleaned/outbreak_data_2026-04-29_clean.xlsx`.

## Stages

| # | Stage | Status | Rows in → out | Changes logged | Issues routed |
|---|---|---|---|---|---|
| 1 | input-validation | done |  |  |  |
| 2 | data-profiling | done |  |  |  |
| 3 | schema-standardisation | done | 63723 → 63723 | 48548 | 14 |
| 4 | geolocation-validation | done | 63723 → 63723 | 762 | 1 |
| 5 | date-cleaning | done | 63723 → 63723 | 941 | 0 |
| 6 | linelist-deduplication | done | 63723 → 63325 | 606 | 7 |
| 7 | missing-value-imputation | skipped (user chose report-only: missing values are reported, not filled) | 63325 → 63325 | 0 | 20 |
| 8 | consistency and reconciliation | done |  |  |  |
| 9 | data-anonymisation | done |  |  |  |

## Input-validation warnings

-  6 columns appear to hold personal data
-  Security: input file permissions: 3 input files readable by every user on this machine
-  Security: secure folder permissions: checked

## Stage 8: consistency and reconciliation

Run on `data-scenario-B/cleaned/linelist-deduplication/20261211_140153/outbreak_data_2026-04-29.xlsx`. Dates were parsed only to compare them; values that could not be parsed are counted, not checked. Every finding is flagged, never fixed.

**Date order**

| Check | compared | flagged | unparsed |
|---|---|---|---|
| linelist: date_first_contact ≤ date_last_contact | 865 | 0 | 0 |
| linelist: date_onset ≤ date_reporting | 46919 | 0 | 0 |
| linelist: date_onset ≤ date_test | 47898 | 0 | 0 |
| linelist: date_onset ≤ date_admission | 1980 | 1 | 0 |
| linelist: date_onset ≤ date_outcome | 39245 | 4 | 0 |
| linelist: date_admission ≤ date_outcome | 1279 | 0 | 0 |
| contacts: date_first_contact ≤ date_last_contact | 5895 | 0 | 0 |

**Fields that should go together**

| Check | flagged |
|---|---|
| linelist: `outcome` filled but `date_outcome` blank | 2223 |
| linelist: `date_outcome` filled but `outcome` blank | 2249 |
| linelist: `date_admission` filled but `hospital` blank | 0 |
| linelist: `hospital` filled but `date_admission` blank | 129 |

**Values that require another field**

| Check | flagged |
|---|---|
| linelist: case_type in ['Confirmed case', 'Not a case'] but date_test blank | 0 |
| linelist: case_type in ['Suspected case'] but date_test filled | 0 |
| linelist: vaccination_status in ['vaccinated'] but date_vaccination blank | 0 |
| linelist: vaccination_status in ['unvaccinated'] but date_vaccination filled | 0 |

**Ranges**

| Check | flagged |
|---|---|
| linelist.age outside 0-120 | 0 |
| contacts.contact_age outside 0-120 | 0 |
| serosurvey.age outside 0-120 | 0 |

**Links between tables**

| Link (shared values, as a share of the smaller column) | Before cleaning | After |
|---|---|---|
| linelist.case_name ↔ contacts.from | 91% | 91% |
| linelist.case_name ↔ serosurvey.named_by | 92% | 92% |
| contacts.from ↔ serosurvey.named_by | 100% | 100% |
| contacts.to ↔ serosurvey.contact_name | 100% | 100% |

**Totals**

| Check | Expected | Found | Difference |
|---|---|---|---|
| linelist: records | 51673 | 52559 | 886 |
| linelist.case_type = Confirmed case | 8642 | 8790 | 148 |
| linelist.case_type = Not a case | 41103 | 41814 | 711 |
| linelist.case_type = Suspected case | 1928 | 1955 | 27 |

Differences are reported, never corrected by changing data.

## Unresolved issues

`unresolved_issues.csv`: 302885 rows (one per record and issue).

| Source | Rows |
|---|---|
| data-profiling → missing-value-imputation | 297269 |
| stage 8: consistency | 4606 |
| data-profiling → linelist-cleaning-pipeline | 613 |
| stage 6: linelist-deduplication | 208 |
| stage 3: schema-standardization | 183 |
| stage 5: date-cleaning | 5 |
| stage 4: geolocation-validation | 1 |

## Notes

- Check skipped: column linelist.vaccination_status_vaccinated not found in the current dataset.

## Before this data is used

- Install and run the skipped cleaning stages, then re-run the pipeline.
- Confirm the inferred link keys and personal-data columns in `input-validation/validation_report.md`.
- Spot-check changed and removed records through `cleaning_log.csv` (by `row_id`).
- `cleaned/` holds personal data: keep it out of version control and do not share it unless anonymised.
- Shareable copy (stage 9): `data-scenario-B/cleaned/data-anonymisation/outbreak_data_2026-04-29_clean_anon.xlsx`. Read its `anonymisation_report.md` (re-identification risk, leak scan) before sharing; the key is in `secure/`.
