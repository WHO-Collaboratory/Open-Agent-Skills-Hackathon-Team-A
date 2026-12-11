# Missingness module report (clean-linelist module 5): CLEAN (values filled)

Cleaning time: 2026-12-11T11:33:00+01:00

- Input: `data-scenario-A/processed/outbreak_data_2027-01-09_schema_20261211_113224_places_20261211_113234_dates_20261211_113241_duplicates_20261211_113248.xlsx` (SHA-256 `b303a10e3140…`, unchanged after the run: yes)
- Output: `data-scenario-A/processed/outbreak_data_2027-01-09_schema_20261211_113224_places_20261211_113234_dates_20261211_113241_duplicates_20261211_113248_missingness_20261211_113300.xlsx` (SHA-256 `a58616ae25dc…`)
- Run config (C1): `outputs/data-management/intake/20261211_112505/run_config.yaml`
- Missing tokens: '', '-', '?', 'n/a', 'na', 'none', 'null'
- Method: copy a value only from rows of the same entity that all agree. No statistical estimation.

## Rules

| Table | Fill | Match on |
|---|---|---|
| Linelist | `sex`, `age_years`, `sub_county` | `case_id` + `name` |
| Linelist | `onset_date`, `date_notified`, `date_test` | `case_id` + `name` |

## Per column

| Column | Missing before | Filled | Missing after |
|---|---|---|---|
| Linelist.sex | 174 | 0 | 174 |
| Linelist.age_years | 191 | 0 | 191 |
| Linelist.sub_county | 0 | 0 | 0 |
| Linelist.onset_date | 169 | 0 | 169 |
| Linelist.date_notified | 157 | 0 | 157 |
| Linelist.date_test | 130 | 0 | 130 |

## Unresolved (left missing, in `needs_review.csv`)

| Reason | Count |
|---|---|
| M3_KEY_MISSING Linelist.age_years | 39 |
| M3_KEY_MISSING Linelist.date_notified | 43 |
| M3_KEY_MISSING Linelist.date_test | 20 |
| M3_KEY_MISSING Linelist.onset_date | 39 |
| M3_KEY_MISSING Linelist.sex | 48 |
| M3_NO_SOURCE Linelist.age_years | 152 |
| M3_NO_SOURCE Linelist.date_notified | 114 |
| M3_NO_SOURCE Linelist.date_test | 110 |
| M3_NO_SOURCE Linelist.onset_date | 130 |
| M3_NO_SOURCE Linelist.sex | 126 |

## Verification (re-read from the saved workbook)

| Table | Rows in | Rows out | Existing values overwritten |
|---|---|---|---|
| Linelist | 1778 | 1778 | 0 |

## Review before use

- Filled cells are highlighted blue and marked in `<column>_imputed`; analysts can exclude them.
- Matching assumes one ID (or ID + name) is one person. Check suspected ID reuse in the duplicates module's review file.
- Values of personal columns (Contacts.Case, Contacts.Contact, Contacts.case_name, Contacts.contact_name, Linelist.Name, Linelist.name, Serosurvey.contact_name, Serosurvey.named_by) are not written to `changes.csv`.
