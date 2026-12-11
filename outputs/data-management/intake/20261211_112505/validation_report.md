# Input validation: **WARN**

Checked 2026-12-11T11:25:06. Inputs were read only; their SHA-256 fingerprints are in `manifest.json`.

## Inputs

| File | Role | Table | Type (inferred) | Rows | Columns | ID columns |
|---|---|---|---|---|---|---|
| `data-scenario-A/raw/outbreak_data_2027-01-09.xlsx` | data | Linelist | case_linelist | 1801 | 15 | Case ID |
| `data-scenario-A/raw/outbreak_data_2027-01-09.xlsx` | data | Contacts | contacts | 3561 | 10 | – |
| `data-scenario-A/raw/outbreak_data_2027-01-09.xlsx` | data | Serosurvey | survey | 600 | 8 | participant_id |
| `data-scenario-A/raw/outbreak_data_2027-01-09.xlsx` | data | Alerts | aggregated_counts | 980 | 5 | – |
| `data-scenario-A/raw/outbreak_data_2027-01-09.xlsx` | data | Hospitals | facilities | 5 | 6 | – |
| `data-scenario-A/raw/outbreak_data_2027-01-09.xlsx` | data | Population | population | 20 | 3 | – |
| `data-scenario-A/raw/outbreak_data_2027-01-09.xlsx` | data | Mixing | other | 25 | 3 | – |
| `data-scenario-A/raw/outbreak_data_2027-01-09.xlsx` | dictionary | Dictionary | | | | |
| `data-scenario-A/raw/areas.geojson` | reference | | | | | |

## Run parameters to confirm

Values marked **inferred** or **default** were not given by the user. Full list in `run_config.yaml`.

| Parameter | Value | Source |
|---|---|---|
| context.study_period.end | 2027-01-09 | **inferred** |
| context.data_languages | ['en', 'fr'] | **inferred** |
| context.date_convention | infer | **default** |
| data.required_columns | [] | **default** |
| reference.boundary_file | data-scenario-A/raw/areas.geojson | **inferred** |
| reference.name_attribute | sub_county | **inferred** |
| reference.codebook | default | **default** |
| cleaning_rules.missing_value_tokens | ['', 'NA', 'N/A', 'null', 'none', '-', '?'] | **default** |
| cleaning_rules.age_range | [0, 120] | **default** |
| cleaning_rules.duplicate_keys | all_except_ids | **default** |
| cleaning_rules.on_uncertain | flag | **default** |
| security.sharing_level | internal | **default** |
| security.secure_dir | data-scenario-A/secure/ | **default** |
| security.personal_data_columns | 5 columns (listed below) | **inferred** |
| security.external_services_allowed | False | **default** |
| data.tables[].type, id_columns | see Inputs table | **inferred** |
| data.link_keys | 5 links (listed below) | **inferred** |

## Dictionary comparison (non-exact only)

| Table | In data | In dictionary | Match |
|---|---|---|---|
| Serosurvey | `'Sub-county'` | `'sub_county'` | near |

## Reference files

- `data-scenario-A/raw/areas.geojson`: 5 features, MultiPolygon, CRS urn:ogc:def:crs:OGC:1.3:CRS84, 0 coordinates out of range.
  - Place-name attribute: `sub_county`. Numeric attributes: population, area_km2.
  - Place names: Surte, Lova, Tesasa, Bartebar, Selteli.

  | Data column | Exact match | After normalising |
  |---|---|---|
  | Linelist.Sub-county | 87% | 97% |
  | Contacts.Sub-county | 100% | 100% |
  | Serosurvey.Sub-county | 100% | 100% |
  | Alerts.Sub-county | 100% | 100% |
  | Hospitals.Sub-county | 100% | 100% |
  | Population.sub_county | 100% | 100% |
  | Mixing.origin | 100% | 100% |
  | Mixing.destination | 100% | 100% |

## Personal data (column names and counts only)

| Column | Non-blank values | Detected by |
|---|---|---|
| Linelist.Name | 1618 | column name, dictionary, value shape |
| Contacts.Case | 3561 | dictionary |
| Contacts.Contact | 3561 | dictionary, value shape |
| Serosurvey.contact_name | 600 | column name, dictionary, value shape |
| Serosurvey.named_by | 600 | column name, dictionary, value shape |

Inferred links between tables (by shared values):

- Linelist.Name ↔ Contacts.Case: 86% of values shared
- Linelist.Name ↔ Serosurvey.named_by: 87% of values shared
- Contacts.Case ↔ Serosurvey.named_by: 100% of values shared
- Contacts.Contact ↔ Serosurvey.contact_name: 100% of values shared
- Contacts.Contact ↔ Serosurvey.named_by: 53% of values shared

## Security checks

| Check | Result | Detail |
|---|---|---|
| git ignores outputs/data-management/ | WARN | NOT ignored: files written there with personal data could be committed |
| git ignores data-scenario-A/secure/ | OK | ignored |
| cloud-synced folder | OK | none |
| input file permissions | WARN | 2 input files readable by every user on this machine |
| secure folder permissions | OK | checked |
| input integrity (SHA-256 unchanged) | OK | unchanged |

## Issues

| Severity | Table | Column | Message |
|---|---|---|---|
| WARN | Linelist | `'Outcome '` | Column name has leading/trailing spaces: 'Outcome ' |
| WARN | Serosurvey | `'Sub-county'` | Dictionary spells it 'sub_county' |
| WARN |  |  | 5 columns appear to hold personal data |
| WARN |  |  | Security: git ignores outputs/data-management/: NOT ignored: files written there with personal data could be committed |
| WARN |  |  | Security: input file permissions: 2 input files readable by every user on this machine |

## Assumptions

- Extract date 2027-01-09 taken from the file name (user); confirm it.
- Table types, ID columns, the place-name attribute, links and personal-data columns are inferred from names, the dictionary and value shapes.
- Values were not judged. Phase 2 (profile_data.py) profiles them into this same run folder.
