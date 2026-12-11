# Schema standardisation report: CLEAN

Cleaning time: 2026-12-11T13:48:26+01:00

- Input: `data-scenario-B/raw/outbreak_data_2026-04-29.xlsx` (SHA-256 `648dac3f2b64...`, unchanged after run: yes)
- Output: `data-scenario-B/cleaned/schema-standardization/20261211_134826/outbreak_data_2026-04-29.xlsx` (SHA-256 `8469cb5a2a25...`)
- Scope: schema, column names, controlled vocabularies, units, ID formats, guarded numeric casts, optional terminology codes, and dictionary metadata.
- Deferred to sibling skills: rows are never removed/merged, PII is never pseudonymised here, and dates/place names are untouched.

## Column names

| Table | Old name | New name |
|---|---|---|

60 columns already matched the target name.

## Category values

| Table.column | Value found | Standardised to | Rows |
|---|---|---|---|
| contacts.contact_sex | `f` | F | 3318 |
| contacts.contact_sex | `m` | M | 3036 |
| linelist.case_type | `conf` | Confirmed case | 56 |
| linelist.case_type | `Conf.` | Confirmed case | 52 |
| linelist.case_type | `confirmed ` | Confirmed case | 50 |
| linelist.case_type | `CONFIRMED` | Confirmed case | 46 |
| linelist.case_type | `lab confirmed` | Confirmed case | 45 |
| linelist.case_type | `not a case` | Not a case | 252 |
| linelist.case_type | `negative` | Not a case | 235 |
| linelist.case_type | `discarded` | Not a case | 234 |
| linelist.case_type | `NOT A CASE` | Not a case | 219 |
| linelist.case_type | `Not case` | Not a case | 192 |
| linelist.case_type | `suspect` | Suspected case | 9 |
| linelist.case_type | `susp` | Suspected case | 9 |
| linelist.case_type | `Suspect` | Suspected case | 8 |
| linelist.case_type | `suspected ` | Suspected case | 7 |
| linelist.case_type | `SUSPECTED` | Suspected case | 3 |
| linelist.outcome | `alive` | (not in map: flagged) | 183 |
| linelist.outcome | `Deceased` | died | 2 |
| linelist.outcome | `dead` | died | 1 |
| linelist.outcome | `Dead` | died | 1 |
| linelist.outcome | `RECOVERED` | recovered | 217 |
| linelist.outcome | `Discharged` | recovered | 199 |
| linelist.outcome | `recov` | recovered | 192 |
| linelist.outcome | `recovered ` | recovered | 192 |
| linelist.outcome | `discharged` | recovered | 187 |
| linelist.outcome | `Recovered` | recovered | 7 |
| linelist.sex | `f` | F | 6447 |
| linelist.sex | `female` | F | 6299 |
| linelist.sex | `Female` | F | 6251 |
| linelist.sex | `FEMALE` | F | 73 |
| linelist.sex | `female ` | F | 65 |
| linelist.sex | `Woman` | F | 64 |
| linelist.sex | `Feminin` | F | 63 |
| linelist.sex | `F ` | F | 59 |
| linelist.sex | `f.` | F | 58 |
| linelist.sex | `m` | M | 5961 |
| linelist.sex | `Male` | M | 5893 |
| linelist.sex | `male` | M | 5847 |
| linelist.sex | `MALE` | M | 67 |
| linelist.sex | `Masculin` | M | 60 |
| linelist.sex | `Man` | M | 56 |
| linelist.sex | `M ` | M | 53 |
| linelist.sex | `male ` | M | 53 |
| linelist.sex | `m.` | M | 48 |

## What was done

| Rule | Count |
|---|---|
| S2 contacts.contact_sex standardised | 6354 |
| S2 linelist.case_type standardised | 1417 |
| S2 linelist.outcome not in map | 183 |
| S2 linelist.outcome standardised | 998 |
| S2 linelist.sex standardised | 37417 |
| S3 linelist.age text to number | 48538 |
| S3 linelist.age unit removed | 1507 |
| S4 linelist.id format | 604 |
| S5 facilities.latitude cast to float | 30 |
| S5 facilities.longitude cast to float | 30 |
| S5 mobility.share_of_contacts cast to float | 8 |
| S7 dictionary entries renamed | 60 |
| S1 columns renamed | 0 |

## Verification (re-read from saved workbook)

| Table | Rows in | Rows out | Column names as mapped | Other cells changed |
|---|---|---|---|---|
| linelist | 52957 | 52957 | yes | 0 |
| contacts | 6354 | 6354 | yes | 0 |
| vaccinations | 1080 | 1080 | yes | 0 |
| serosurvey | 542 | 542 | yes | 0 |
| alerts | 1740 | 1740 | yes | 0 |
| facilities | 30 | 30 | yes | 0 |
| population | 120 | 120 | yes | 0 |
| mobility | 900 | 900 | yes | 0 |

## Review before use

- Flagged values (`S2_UNMAPPED_VALUE`, `S3_AGE_NOT_READ`, `S5_NUMERIC_NOT_READ`) were left unchanged; confirm their meaning and add confirmed mappings to `schema_config.yaml`.
- Downstream stages and checks must use the new column names listed in `column_map.csv` and `datapackage.json`.
