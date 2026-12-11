# Input validation: **WARN**

Checked 2026-12-11T13:46:05. Inputs were read only; their SHA-256 fingerprints are in `manifest.json`.

## Inputs

| File | Role | Table | Type (inferred) | Rows | Columns | ID columns |
|---|---|---|---|---|---|---|
| `data-scenario-B/raw/outbreak_data_2026-04-29.xlsx` | data | linelist | case_linelist | 52957 | 18 | id |
| `data-scenario-B/raw/outbreak_data_2026-04-29.xlsx` | data | contacts | contacts | 6354 | 11 | – |
| `data-scenario-B/raw/outbreak_data_2026-04-29.xlsx` | data | vaccinations | other | 1080 | 4 | – |
| `data-scenario-B/raw/outbreak_data_2026-04-29.xlsx` | data | serosurvey | survey | 542 | 9 | participant_id |
| `data-scenario-B/raw/outbreak_data_2026-04-29.xlsx` | data | alerts | aggregated_counts | 1740 | 6 | – |
| `data-scenario-B/raw/outbreak_data_2026-04-29.xlsx` | data | facilities | facilities | 30 | 6 | – |
| `data-scenario-B/raw/outbreak_data_2026-04-29.xlsx` | data | population | population | 120 | 3 | – |
| `data-scenario-B/raw/outbreak_data_2026-04-29.xlsx` | data | mobility | other | 900 | 3 | – |
| `data-scenario-B/raw/outbreak_data_2026-04-29.xlsx` | dictionary | data_dictionary | | | | |
| `data-scenario-B/raw/areas.geojson` | reference | | | | | |
| `data-scenario-B/raw/health_zones.geojson` | reference | | | | | |

## Run parameters to confirm

Values marked **inferred** or **default** were not given by the user. Full list in `run_config.yaml`.

| Parameter | Value | Source |
|---|---|---|
| context.study_period.end | 2026-04-29 | **inferred** |
| context.data_languages | ['en', 'fr'] | **inferred** |
| context.date_convention | infer | **default** |
| data.required_columns | [] | **default** |
| reference.boundary_file | data-scenario-B/raw/areas.geojson | **inferred** |
| reference.name_attribute | ward | **inferred** |
| reference.admin_level | ward | **inferred** |
| reference.codebook | default | **default** |
| cleaning_rules.missing_value_tokens | ['', 'NA', 'N/A', 'null', 'none', '-', '?'] | **default** |
| cleaning_rules.age_range | [0, 120] | **default** |
| cleaning_rules.duplicate_keys | all_except_ids | **default** |
| cleaning_rules.on_uncertain | flag | **default** |
| security.sharing_level | internal | **default** |
| security.secure_dir | data-scenario-B/secure/ | **default** |
| security.personal_data_columns | 6 columns (listed below) | **inferred** |
| security.external_services_allowed | False | **default** |
| data.tables[].type, id_columns | see Inputs table | **inferred** |
| data.link_keys | 4 links (listed below) | **inferred** |

## Dictionary comparison (non-exact only)

All columns match the dictionary exactly.

## Reference files

- `data-scenario-B/raw/areas.geojson`: 30 features, MultiPolygon, CRS urn:ogc:def:crs:OGC:1.3:CRS84, 0 coordinates out of range.
  - Place-name attribute: `ward`. Numeric attributes: population, area_km2.
  - Place names: Lifelo, Mita, Ostan, Renna, Renren.

  | Data column | Exact match | After normalising |
  |---|---|---|
  | linelist.ward | 99% | 100% |
  | contacts.ward | 100% | 100% |
  | vaccinations.ward | 100% | 100% |
  | serosurvey.ward | 100% | 100% |
  | alerts.ward | 100% | 100% |
  | facilities.ward | 100% | 100% |
  | population.ward | 100% | 100% |
  | mobility.origin | 100% | 100% |
  | mobility.destination | 100% | 100% |
- `data-scenario-B/raw/health_zones.geojson`: 5 features, MultiPolygon, Polygon, CRS urn:ogc:def:crs:OGC:1.3:CRS84, 0 coordinates out of range.
  - Place-name attribute: `health_zone`. Numeric attributes: population, area_km2.
  - Place names: Lifelo, Mita, Ostan, Renna, Renren.

  | Data column | Exact match | After normalising |
  |---|---|---|
  | linelist.health_zone | 100% | 100% |
  | linelist.ward | 0% | 0% |
  | contacts.health_zone | 100% | 100% |
  | contacts.ward | 0% | 0% |
  | vaccinations.health_zone | 100% | 100% |
  | vaccinations.ward | 0% | 0% |
  | serosurvey.health_zone | 100% | 100% |
  | serosurvey.ward | 0% | 0% |
  | alerts.health_zone | 100% | 100% |
  | alerts.ward | 0% | 0% |
  | facilities.ward | 0% | 0% |
  | population.ward | 0% | 0% |

## Personal data (column names and counts only)

| Column | Non-blank values | Detected by |
|---|---|---|
| linelist.case_name | 50056 | column name, dictionary, value shape |
| contacts.from | 6354 | dictionary, value shape |
| contacts.to | 6354 | dictionary, value shape |
| serosurvey.contact_name | 542 | column name, dictionary, value shape |
| serosurvey.named_by | 542 | column name, dictionary, value shape |
| facilities.hospital | 30 | value shape |

Inferred links between tables (by shared values):

- linelist.case_name ↔ contacts.from: 91% of values shared
- linelist.case_name ↔ serosurvey.named_by: 92% of values shared
- contacts.from ↔ serosurvey.named_by: 100% of values shared
- contacts.to ↔ serosurvey.contact_name: 100% of values shared

## Security checks

| Check | Result | Detail |
|---|---|---|
| git ignores data-scenario-B/cleaned/ | OK | ignored |
| git ignores data-scenario-B/secure/ | OK | ignored |
| cloud-synced folder | OK | none |
| input file permissions | WARN | 3 input files readable by every user on this machine |
| secure folder permissions | WARN | checked |
| input integrity (SHA-256 unchanged) | OK | unchanged |

## Issues

| Severity | Table | Column | Message |
|---|---|---|---|
| WARN |  |  | 6 columns appear to hold personal data |
| WARN |  |  | Security: input file permissions: 3 input files readable by every user on this machine |
| WARN |  |  | Security: secure folder permissions: checked |

## Assumptions

- Extract date 2026-04-29 taken from the file name (user); confirm it.
- Table types, ID columns, the place-name attribute, links and personal-data columns are inferred from names, the dictionary and value shapes.
- Values were not judged. Run `data-profiling` next.
