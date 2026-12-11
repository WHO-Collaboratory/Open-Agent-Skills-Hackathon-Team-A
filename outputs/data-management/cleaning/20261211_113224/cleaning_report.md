# Cleaning report: clean-linelist

Input: `data-scenario-A/raw/outbreak_data_2027-01-09.xlsx` (SHA-256 `cfc509d820d7…`, matches the run config fingerprint: yes). Extract date: 2027-01-09. Clean dataset: `data-scenario-A/processed/outbreak_data_2027-01-09_clean_20261211_113312.xlsx`.

## Modules

| # | Module | Status | Rows in → out | Changes logged |
|---|---|---|---|---|
| 1 | schema | done | 6992 → 6992 | 7647 |
| 2 | places | done | 6992 → 6992 | 239 |
| 3 | dates | done | 6992 → 6992 | 44 |
| 4 | duplicates | done | 6992 → 6969 | 49 |
| 5 | missingness | done | 6969 → 6969 | 821 |

## Consistency and reconciliation

Run on `data-scenario-A/processed/outbreak_data_2027-01-09_schema_20261211_113224_places_20261211_113234_dates_20261211_113241_duplicates_20261211_113248_missingness_20261211_113300.xlsx`. Dates were parsed only to compare them; values that could not be parsed are counted, not checked. Every finding is flagged, never fixed.

**Date order**

| Check | compared | flagged | unparsed |
|---|---|---|---|
| Linelist: onset_date ≤ date_notified | 1468 | 26 | 0 |
| Linelist: admission_date ≤ outcome_date | 497 | 0 | 0 |
| Linelist: first_contact ≤ last_contact | 268 | 0 | 0 |
| Contacts: first_contact ≤ last_contact | 3439 | 0 | 0 |

**Fields that should go together**

| Check | flagged |
|---|---|
| Linelist: `outcome` filled but `outcome_date` blank | 156 |
| Linelist: `outcome_date` filled but `outcome` blank | 133 |
| Linelist: `admission_date` filled but `hospital` blank | 0 |
| Linelist: `hospital` filled but `admission_date` blank | 63 |

**Values that require another field**

| Check | flagged |
|---|---|
| Linelist: classification in ['confirmed', 'not_a_case'] but date_test blank | 0 |
| Linelist: classification in ['suspected'] but date_test filled | 0 |

**Ranges**

| Check | flagged |
|---|---|
| Linelist.age_years outside 0-120 | 0 |
| Contacts.age_years outside 0-120 | 0 |
| Serosurvey.age_years outside 0-120 | 0 |

**Links between tables**

| Link (shared values, as a share of the smaller column) | Before cleaning | After |
|---|---|---|
| Linelist.Name ↔ Contacts.Case | 85% | 85% |
| Linelist.Name ↔ Serosurvey.named_by | 87% | 87% |
| Contacts.Case ↔ Serosurvey.named_by | 100% | 100% |
| Contacts.Contact ↔ Serosurvey.contact_name | 100% | 100% |
| Contacts.Contact ↔ Serosurvey.named_by | 53% | 53% |

**Totals**

No expected totals were given, so nothing was reconciled against them. Records in the current dataset: Linelist 1778, Contacts 3561, Serosurvey 600, Alerts 980, Hospitals 5, Population 20, Mixing 25.

## Unresolved issues

`unresolved_issues.csv`: 22038 rows (one per record and issue).

| Source | Rows |
|---|---|
| data-intake → clean-linelist:missingness | 9825 |
| data-intake → clean-linelist:dates | 7588 |
| data-intake → clean-linelist:schema | 1542 |
| module: missingness | 821 |
| data-intake → clean-linelist | 800 |
| data-intake → clean-linelist:duplicates | 743 |
| reconciliation | 378 |
| data-intake → clean-linelist:places | 286 |
| module: dates | 28 |
| module: duplicates | 26 |
| module: places | 1 |

## Before this data is used

- Spot-check changed and removed records through `changes.csv` (by `row_id`).
- The clean dataset holds personal data: keep it inside the data folder, out of version control, and do not share it unless anonymise-data has run on it.
- Downstream skills read the clean dataset (contract C3) and never re-clean it: no re-deduplication, date repair or place matching on this file.
