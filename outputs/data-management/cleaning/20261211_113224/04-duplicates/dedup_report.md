# Duplicates module report (clean-linelist module 4): CLEAN (duplicates removed)

Cleaning time: 2026-12-11T11:32:48+01:00

- Input: `data-scenario-A/processed/outbreak_data_2027-01-09_schema_20261211_113224_places_20261211_113234_dates_20261211_113241.xlsx` (SHA-256 `75d08273d05b…`, unchanged after the run: yes)
- Output: `data-scenario-A/processed/outbreak_data_2027-01-09_schema_20261211_113224_places_20261211_113234_dates_20261211_113241_duplicates_20261211_113248.xlsx` (SHA-256 `b303a10e3140…`)
- Removed rows (personal data, kept with the data, not under outputs/): `data-scenario-A/processed/outbreak_data_2027-01-09_schema_20261211_113224_places_20261211_113234_dates_20261211_113241_removed_rows_20261211_113248.csv`
- Run config (C1): `outputs/data-management/intake/20261211_112505/run_config.yaml`
- Text compared trimmed and case-insensitive; missing tokens count as blank; numbers and the same digits as text are equal. Numeric IDs (leading zeros, '.0' ignored): Linelist.

## Per table

| Table | ID column | Match columns | Rows in | Removed (D1) | Rows out | ID conflicts (D2) | Repeated IDs (D3) | Same record, different ID (D4) |
|---|---|---|---|---|---|---|---|---|
| Linelist | `case_id` | 15 (`case_id`, `name`, `classification`, `sex`, `age_years`, `sub_county`, `onset_date`, `date_notified`, `date_test`, `admission_date`, `hospital`, `outcome`, `outcome_date`, `first_contact`, `last_contact`) | 1801 | 23 | 1778 | 5 | 1 | 7 |

## Verification (re-read from the saved workbook)

| Table | Check | OK | Detail |
|---|---|---|---|
| Linelist | rows in = rows out + removed | yes | 1801 = 1778 + 23 |
| Linelist | removed rows absent from the output | yes | 0 problems |
| Linelist | every removed row logged in changes.csv | yes | 23 removed |

## Review before use

- `needs_review.csv` lists every ID group that was not merged (D2 conflicts first). Check them against source records.
- `outbreak_data_2027-01-09_schema_20261211_113224_places_20261211_113234_dates_20261211_113241_removed_rows_20261211_113248.csv` (in processed/) holds the full removed rows so any removal can be undone; it contains personal data like the workbook.
- Only exact duplicates are removed. Records identical except for the ID (D4) are flagged, not removed: fix the ID at source or in the schema module, then re-run.
- Near-duplicates with typos in names or dates are not searched for.
