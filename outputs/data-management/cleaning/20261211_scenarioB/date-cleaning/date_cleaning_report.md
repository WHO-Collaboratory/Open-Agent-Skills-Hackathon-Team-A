# Date cleaning report: CLEAN (fixes applied)

Cleaning time: 2026-12-11T14:01:11+01:00 (UTC 2026-12-11T13:01:11+00:00)

- Input: `data-scenario-B/cleaned/geolocation-validation/20261211_135959/outbreak_data_2026-04-29.xlsx` (SHA-256 `87284e4326a1…`, unchanged after the run: yes)
- Output: `data-scenario-B/cleaned/date-cleaning/20261211_140111/outbreak_data_2026-04-29.xlsx` (SHA-256 `c96faf6f5db3…`)
- Numeric date order: **DMY** (ASSUMED: no numeric date with a day above 12; confirm with the data owner)
- Valid window: 2026-02-20 (config) to 2026-04-28 (config); lead of 14 days for linelist.date_first_contact, linelist.date_last_contact, contacts.date_first_contact, contacts.date_last_contact
- Unparseable date cells: 0 of 222072 (0.0%)

## Formats found

| Column | Formats |
|---|---|
| linelist.date_onset | YYYY-MM-DD 50128 |
| linelist.date_reporting | YYYY-MM-DD 49948 |
| linelist.date_test | YYYY-MM-DD 50985 |
| linelist.date_outcome | YYYY-MM-DD 41764 |
| linelist.date_admission | YYYY-MM-DD 2109 |
| linelist.date_first_contact | YYYY-MM-DD 918 |
| linelist.date_last_contact | YYYY-MM-DD 929 |
| linelist.date_vaccination | Excel date 8326 |
| contacts.date_first_contact | Excel date 6354 |
| contacts.date_last_contact | Excel date 5895 |
| contacts.date_vaccination | Excel date 1354 |
| vaccinations.date | Excel date 1080 |
| serosurvey.date_sampled | Excel date 542 |
| alerts.date | Excel date 1740 |

## What was done

195845 text dates converted to real dates (same calendar day, R1). 936 values changed and 5 flags in `changes.csv`.

| Rule | Count |
|---|---|
| R3 swapped (MEDIUM) | 468 |
| R4 date_admission before date_onset | 1 |
| R4 date_outcome before date_onset | 4 |

## Verification (re-read from the saved workbook)

| Table | Text dates left | Outside the window | Order violations left (flagged) |
|---|---|---|---|
| linelist | 0 | 0 | date_outcome before date_onset 4, date_admission before date_onset 1 |
| contacts | 0 | 0 | 0 |
| vaccinations | 0 | 0 | 0 |
| serosurvey | 0 | 0 | 0 |
| alerts | 0 | 0 | 0 |

## Review before use

- Check every MEDIUM change and every blanked cell against source records (rows in `changes.csv`).
- Order violations that were flagged are not corrected: a spike date in a later column is a likely backlog/default date.
- If the numeric date order is ASSUMED, confirm it with the data owner.
