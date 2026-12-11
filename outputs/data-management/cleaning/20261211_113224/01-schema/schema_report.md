# Schema module report (clean-linelist module 1): CLEAN

Cleaning time: 2026-12-11T11:32:24+01:00

- Input: `data-scenario-A/raw/outbreak_data_2027-01-09.xlsx` (SHA-256 `cfc509d820d7…`, unchanged after the run: yes)
- Output: `data-scenario-A/processed/outbreak_data_2027-01-09_schema_20261211_113224.xlsx` (SHA-256 `f1d51a640a57…`)
- Run config (C1): `outputs/data-management/intake/20261211_112505/run_config.yaml`
- Rows are never removed, merged or pseudonymised here; dates and place names are left to later modules.

## Column names

| Table | Old name | New name |
|---|---|---|
| Linelist | `Case ID` | `case_id` |
| Linelist | `Name` | `name` |
| Linelist | `Classification` | `classification` |
| Linelist | `Sex` | `sex` |
| Linelist | `Age (years)` | `age_years` |
| Linelist | `Sub-county` | `sub_county` |
| Linelist | `Date notified` | `date_notified` |
| Linelist | `Hospital` | `hospital` |
| Linelist | `Outcome ` | `outcome` |
| Contacts | `Case` | `case_name` |
| Contacts | `Sub-county` | `sub_county` |
| Contacts | `Contact` | `contact_name` |
| Contacts | `Age (years)` | `age_years` |
| Contacts | `Sex` | `sex` |
| Contacts | `Became case` | `became_case` |
| Contacts | `Status` | `status` |
| Contacts | `Date traced` | `date_traced` |
| Serosurvey | `Sub-county` | `sub_county` |
| Serosurvey | `age` | `age_years` |
| Alerts | `Date` | `date` |
| Alerts | `Sub-county` | `sub_county` |
| Alerts | `Alerts` | `alerts` |
| Alerts | `Investigated` | `investigated` |
| Alerts | `Validated` | `validated` |
| Hospitals | `Hospital` | `hospital` |
| Hospitals | `Sub-county` | `sub_county` |
| Hospitals | `Type` | `type` |
| Hospitals | `Beds` | `beds` |

22 columns already had the standard name.

## Category values

| Table.column | Value found | Standardised to | Rows |
|---|---|---|---|
| Contacts.sex | `f` | female | 1749 |
| Contacts.sex | `m` | male | 1812 |
| Linelist.classification | `Confirmed case` | confirmed | 674 |
| Linelist.classification | `CONFIRMED` | confirmed | 11 |
| Linelist.classification | `conf` | confirmed | 9 |
| Linelist.classification | `Conf.` | confirmed | 6 |
| Linelist.classification | `confirmed ` | confirmed | 4 |
| Linelist.classification | `lab confirmed` | confirmed | 2 |
| Linelist.classification | `Not a case` | not_a_case | 907 |
| Linelist.classification | `not a case` | not_a_case | 14 |
| Linelist.classification | `NOT A CASE` | not_a_case | 12 |
| Linelist.classification | `Not case` | not_a_case | 11 |
| Linelist.classification | `discarded` | not_a_case | 10 |
| Linelist.classification | `negative` | not_a_case | 8 |
| Linelist.classification | `Suspected case` | suspected | 127 |
| Linelist.classification | `SUSPECTED` | suspected | 4 |
| Linelist.classification | `Suspect` | suspected | 1 |
| Linelist.classification | `suspect` | suspected | 1 |
| Linelist.outcome | `died ` | died | 6 |
| Linelist.outcome | `death` | died | 6 |
| Linelist.outcome | `Deceased` | died | 5 |
| Linelist.outcome | `DIED` | died | 4 |
| Linelist.outcome | `dead` | died | 3 |
| Linelist.outcome | `Dead` | died | 3 |
| Linelist.outcome | `Discharged` | recovered | 13 |
| Linelist.outcome | `recovered ` | recovered | 11 |
| Linelist.outcome | `RECOVERED` | recovered | 9 |
| Linelist.outcome | `alive` | recovered | 7 |
| Linelist.outcome | `discharged` | recovered | 6 |
| Linelist.outcome | `recov` | recovered | 6 |
| Linelist.sex | `Female` | female | 206 |
| Linelist.sex | `F` | female | 197 |
| Linelist.sex | `f` | female | 186 |
| Linelist.sex | `F ` | female | 6 |
| Linelist.sex | `f.` | female | 5 |
| Linelist.sex | `Feminin` | female | 4 |
| Linelist.sex | `FEMALE` | female | 3 |
| Linelist.sex | `Woman` | female | 3 |
| Linelist.sex | `female ` | female | 3 |
| Linelist.sex | `m` | male | 210 |
| Linelist.sex | `Male` | male | 200 |
| Linelist.sex | `M` | male | 187 |
| Linelist.sex | `Man` | male | 6 |
| Linelist.sex | `M ` | male | 4 |
| Linelist.sex | `Masculin` | male | 2 |
| Linelist.sex | `male ` | male | 2 |
| Linelist.sex | `m.` | male | 2 |
| Linelist.sex | `MALE` | male | 2 |
| Serosurvey.sex | `f` | female | 284 |
| Serosurvey.sex | `m` | male | 316 |

## What was done

| Rule | Count |
|---|---|
| S2 Contacts.sex standardised | 3561 |
| S2 Linelist.classification standardised | 1801 |
| S2 Linelist.outcome standardised | 79 |
| S2 Linelist.sex standardised | 1228 |
| S2 Serosurvey.sex standardised | 600 |
| S3 Linelist.age_years text to number | 1446 |
| S3 Linelist.age_years unit removed | 163 |
| S4 Linelist.case_id format | 187 |
| S5 dictionary entries renamed | 49 |
| S1 columns renamed | 28 |

## Verification (re-read from the saved workbook)

| Table | Rows in | Rows out | Column names as mapped | Other cells changed |
|---|---|---|---|---|
| Linelist | 1801 | 1801 | yes | 0 |
| Contacts | 3561 | 3561 | yes | 0 |
| Serosurvey | 600 | 600 | yes | 0 |
| Alerts | 980 | 980 | yes | 0 |
| Hospitals | 5 | 5 | yes | 0 |
| Population | 20 | 20 | yes | 0 |
| Mixing | 25 | 25 | yes | 0 |

## Review before use

- Flagged values (`S2_UNMAPPED_VALUE`, `S3_AGE_NOT_READ`) are unchanged; confirm their meaning and add them to the config.
- Later modules and checks must use the new column names (`column_map.csv`).
