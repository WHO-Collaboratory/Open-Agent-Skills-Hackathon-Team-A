# Deduplication report: CLEAN (duplicates removed)

Cleaning time: 2026-12-11T14:01:53+01:00

- Input: `data-scenario-B/cleaned/date-cleaning/20261211_140111/outbreak_data_2026-04-29.xlsx` (SHA-256 `c96faf6f5db3…`, unchanged after the run: yes)
- Output: `data-scenario-B/cleaned/linelist-deduplication/20261211_140153/outbreak_data_2026-04-29.xlsx` (SHA-256 `74aa34d47ab1…`)
- Text compared trimmed and case-insensitive; missing tokens count as blank; numbers and the same digits as text are equal. Numeric IDs (leading zeros, '.0' ignored): linelist.

## Per table

| Table | ID column | Match columns | Rows in | Removed (D1) | Rows out | ID conflicts (D2) | Repeated IDs (D3) | Same record, different ID (D4) |
|---|---|---|---|---|---|---|---|---|
| linelist | `id` | 18 (`id`, `case_name`, `case_type`, `sex`, `age`, `health_zone`, `ward`, `date_onset`, `date_reporting`, `date_test`, `date_admission`, `hospital`, `outcome`, `date_outcome`, `date_first_contact`, `date_last_contact`, `vaccination_status`, `date_vaccination`) | 52957 | 398 | 52559 | 15 | 85 | 4 |
| serosurvey | `participant_id` | 9 (`participant_id`, `contact_name`, `named_by`, `health_zone`, `ward`, `date_sampled`, `age`, `sex`, `result`) | 542 | 0 | 542 | 0 | 0 | 0 |

## Verification (re-read from the saved workbook)

| Table | Check | OK | Detail |
|---|---|---|---|
| linelist | rows in = rows out + removed | yes | 52957 = 52559 + 398 |
| linelist | removed rows absent from the output | yes | 0 problems |
| linelist | every removed row logged in changes.csv | yes | 398 removed |
| serosurvey | rows in = rows out + removed | yes | 542 = 542 + 0 |
| serosurvey | removed rows absent from the output | yes | 0 problems |
| serosurvey | every removed row logged in changes.csv | yes | 0 removed |

## Review before use

- `needs_review.csv` lists every ID group that was not merged (D2 conflicts first). Check them against source records.
- `removed_rows.csv` holds the full removed rows so any removal can be undone; it contains personal data like the workbook.
- Only exact duplicates are removed. Records identical except for the ID (D4) are flagged, not removed: fix the ID at source or in schema-standardisation, then re-run.
- Near-duplicates with typos in names or dates are not searched for.
