# Dates module report (clean-linelist module 3): CLEAN (fixes applied)

Cleaning time: 2026-12-11T11:32:41+01:00 (UTC 2026-12-11T10:32:41+00:00)

- Input: `data-scenario-A/processed/outbreak_data_2027-01-09_schema_20261211_113224_places_20261211_113234.xlsx` (SHA-256 `61dae6128d3f…`, unchanged after the run: yes)
- Output: `data-scenario-A/processed/outbreak_data_2027-01-09_schema_20261211_113224_places_20261211_113234_dates_20261211_113241.xlsx` (SHA-256 `75d08273d05b…`)
- Run config (C1): `outputs/data-management/intake/20261211_112505/run_config.yaml`
- Numeric date order: **DMY** (set in the config)
- Month-name languages: en, fr (from dates.month_languages)
- Valid window: 2026-06-20 (config) to 2027-01-08 (config); lead of 14 days for Linelist.last_contact, Linelist.first_contact, Contacts.last_contact, Contacts.first_contact
- Unparseable date cells: 0 of 17864 (0.0%)

## Formats found

| Column | Formats |
|---|---|
| Linelist.onset_date | DD Mon YYYY 340, YYYY/MM/DD 248, DD/MM/YYYY 255, DD-MM-YYYY 280, DD Month YYYY 266, YYYY-MM-DD 240 |
| Linelist.date_notified | DD Mon YYYY 327, YYYY/MM/DD 247, DD/MM/YYYY 259, DD-MM-YYYY 277, DD Month YYYY 282, YYYY-MM-DD 249 |
| Linelist.date_test | DD Mon YYYY 300, YYYY/MM/DD 229, DD/MM/YYYY 241, YYYY-MM-DD 381, DD-MM-YYYY 254, DD Month YYYY 263 |
| Linelist.admission_date | DD Mon YYYY 125, YYYY/MM/DD 93, DD Month YYYY 119, YYYY-MM-DD 87, DD/MM/YYYY 99, DD-MM-YYYY 108 |
| Linelist.outcome_date | DD Mon YYYY 263, YYYY/MM/DD 224, DD/MM/YYYY 216, DD-MM-YYYY 231, DD Month YYYY 234, YYYY-MM-DD 213 |
| Linelist.first_contact | YYYY/MM/DD 44, DD Mon YYYY 65, DD-MM-YYYY 60, DD Month YYYY 40, DD/MM/YYYY 40, YYYY-MM-DD 51 |
| Linelist.last_contact | YYYY/MM/DD 48, DD Mon YYYY 66, DD-MM-YYYY 57, DD/MM/YYYY 43, DD Month YYYY 44, YYYY-MM-DD 55 |
| Contacts.first_contact | Excel date 3561 |
| Contacts.last_contact | Excel date 3439 |
| Contacts.date_traced | Excel date 1721 |
| Serosurvey.date_sampled | Excel date 600 |
| Alerts.date | Excel date 980 |

## What was done

7547 text dates converted to real dates (same calendar day, R1). 16 values changed and 28 flags in `changes.csv`.

| Rule | Count |
|---|---|
| R2 year corrected (HIGH) | 13 |
| R2 year corrected (MEDIUM) | 3 |
| R4 ambiguous day/month | 2 |
| R4 date_notified before onset_date | 26 |

## Verification (re-read from the saved workbook)

| Table | Text dates left | Outside the window | Order violations left (flagged) |
|---|---|---|---|
| Linelist | 0 | 0 | date_notified before onset_date 26 |
| Contacts | 0 | 0 | 0 |
| Serosurvey | 0 | 0 | 0 |
| Alerts | 0 | 0 | 0 |

## Review before use

- Check every MEDIUM change and every blanked cell against source records (rows in `changes.csv`).
- Order violations that were flagged are not corrected: a spike date in a later column is a likely backlog/default date.
- If the numeric date order is ASSUMED, confirm it with the data owner.
