# Data profile

Inputs: data-scenario-B/raw/outbreak_data_2026-04-29.xlsx, data-scenario-B/raw/areas.geojson, data-scenario-B/raw/health_zones.geojson (fingerprints match input validation). Extract date 2026-04-29. Values from personal-data columns are not shown.

## Tables

| Table | Rows | Columns | Columns with issues | Identical rows | Identical except IDs |
|---|---|---|---|---|---|
| linelist | 52957 | 18 | 16 | 407 | 425 |
| contacts | 6354 | 11 | 5 | 0 | 0 |
| vaccinations | 1080 | 4 | 1 | 0 | 0 |
| serosurvey | 542 | 9 | 1 | 0 | 0 |
| alerts | 1740 | 6 | 3 | 0 | 0 |
| facilities | 30 | 6 | 1 | 0 | 0 |
| population | 120 | 3 | 0 | 0 | 0 |
| mobility | 900 | 3 | 0 | 0 | 0 |

## Top issues by table

**linelist**

| Column | Issue | Rows | Examples | Routed to |
|---|---|---|---|---|
| date_first_contact | missing values: 98% of rows | 52039 |  | missing-value-imputation |
| date_last_contact | missing values: 98% of rows | 52028 |  | missing-value-imputation |
| date_admission | missing values: 96% of rows | 50848 |  | missing-value-imputation |
| hospital | missing values: 96% of rows | 50719 |  | missing-value-imputation |
| date_vaccination | missing values: 84% of rows | 44631 |  | missing-value-imputation |
| ward | 32 rare values not matched to a frequent value (need a codebook) | 27787 | Anrentor; Ostsa; Vakir; Veil; Umanve | schema-standardisation |
| sex | 9 spellings of 'F' | 19315 | f; female; Female; FEMALE; female  | schema-standardisation |
| sex | 10 spellings of 'M' | 18038 | m; Male; male; MALE; Masculin | schema-standardisation |
| outcome | missing values: 21% of rows | 11214 |  | missing-value-imputation |
| date_outcome | missing values: 21% of rows | 11193 |  | missing-value-imputation |
| vaccination_status | missing values: 8% of rows | 4275 |  | missing-value-imputation |
| id | blank identifiers | 3734 |  | linelist-deduplication |
| sex | missing values: 6% of rows | 3020 |  | missing-value-imputation |
| date_reporting | missing values: 6% of rows | 3009 |  | missing-value-imputation |
| age | missing values: 5% of rows | 2912 |  | missing-value-imputation |
| case_name | missing values: 5% of rows | 2901 | *** | missing-value-imputation |
| date_onset | missing values: 5% of rows | 2829 |  | missing-value-imputation |
| case_type | 8 rare values not matched to a frequent value (need a codebook) | 2441 | Suspected case; negative; discarded; suspect; susp | schema-standardisation |
| id | identifiers with an unusual length | 1540 | ID-45718; 4689; ID-380207; 9715; 120791  | linelist-deduplication |
| age | numbers with units: ans=391, yrs=379, years=372, y=365 | 1507 | 2 years; 1 years; 1y; 15 years; 3 years | schema-standardisation |
| hospital | 25 rare values not matched to a frequent value (need a codebook) | 1034 | Lira Hospital; Feostfe Hospital; Mimo Hospital; Vakir Hospital; Anrentor Hospita | schema-standardisation |
| id | repeated identifiers (495 IDs used more than once) | 990 | 208728; 27091; 328773; 359696; 222946 | linelist-deduplication |
| (table) | rows identical except for ['id'] | 850 |  | linelist-deduplication |
| (table) | rows identical in every column | 814 |  | linelist-deduplication |
| outcome | 7 rare values not matched to a frequent value (need a codebook) | 738 | Discharged; discharged; alive; died; Deceased | schema-standardisation |
| case_type | 4 spellings of 'Not a case' | 663 | not a case; NOT A CASE; Not case | schema-standardisation |
| outcome | 5 spellings of 'recovered' | 608 | RECOVERED; recov; recovered ; Recovered | schema-standardisation |
| id | identifiers with leading zeros | 307 | 00450421; 0078039; 0089397; 00108883; 0049340 | linelist-deduplication |
| id | identifiers with a decimal ending (.0) | 298 | 405174.0; 194390.0; 356257.0; 315859.0; 8216.0 | linelist-deduplication |
| case_type | 6 spellings of 'Confirmed case' | 249 | conf; Conf.; confirmed ; CONFIRMED; lab confirmed | schema-standardisation |
| ward | place names not in the reference list | 191 | Taabr; Bakro | geolocation-validation |
| sex | 1 rare values not matched to a frequent value (need a codebook) | 64 | Woman | schema-standardisation |
| hospital | 2 spellings of 'Dabel Hospital' | 8 | Dateri Hospital | schema-standardisation |

**contacts**

| Column | Issue | Rows | Examples | Routed to |
|---|---|---|---|---|
| date_vaccination | missing values: 79% of rows | 5000 |  | missing-value-imputation |
| ward | 25 rare values not matched to a frequent value (need a codebook) | 2844 | Feostfe; Vakir; Barko; Anrentor; Umanve | schema-standardisation |
| from | 9% of distinct values not found in linelist.case_name (possible spelling problems in a link) | 567 | *** | linelist-cleaning-pipeline |
| date_last_contact | missing values: 7% of rows | 459 |  | missing-value-imputation |
| status | possible placeholder values (unknown/99/999) — check whether they are real answers | 167 | unknown | missing-value-imputation |

**vaccinations**

| Column | Issue | Rows | Examples | Routed to |
|---|---|---|---|---|
| doses | possible placeholder values (unknown/99/999) — check whether they are real answers | 4 | 99 | missing-value-imputation |

**serosurvey**

| Column | Issue | Rows | Examples | Routed to |
|---|---|---|---|---|
| named_by | 8% of distinct values not found in linelist.case_name (possible spelling problems in a link) | 46 | *** | linelist-cleaning-pipeline |

**alerts**

| Column | Issue | Rows | Examples | Routed to |
|---|---|---|---|---|
| investigated | possible placeholder values (unknown/99/999) — check whether they are real answers | 8 | 99 | missing-value-imputation |
| alerts | possible placeholder values (unknown/99/999) — check whether they are real answers | 7 | 99 | missing-value-imputation |
| validated | possible placeholder values (unknown/99/999) — check whether they are real answers | 6 | 99 | missing-value-imputation |

**facilities**

| Column | Issue | Rows | Examples | Routed to |
|---|---|---|---|---|
| type | 1 rare values not matched to a frequent value (need a codebook) | 1 | referral | schema-standardisation |

**population**: no issues found.

**mobility**: no issues found.

## Date columns

| Column | Formats | Day first? | Range (excluding outliers) | Missing |
|---|---|---|---|---|
| linelist.date_onset | %Y-%m-%d (50128) | nan | 2026-03-02 → 2026-04-28 | 5% |
| linelist.date_reporting | %Y-%m-%d (49948) | nan | 2026-03-02 → 2026-04-28 | 6% |
| linelist.date_test | %Y-%m-%d (50985) | nan | 2026-03-02 → 2026-04-28 | 4% |
| linelist.date_admission | %Y-%m-%d (2109) | nan | 2026-03-03 → 2026-04-28 | 96% |
| linelist.date_outcome | %Y-%m-%d (41764) | nan | 2026-03-03 → 2026-04-28 | 21% |
| linelist.date_first_contact | %Y-%m-%d (918) | nan | 2026-03-11 → 2026-04-26 | 98% |
| linelist.date_last_contact | %Y-%m-%d (929) | nan | 2026-03-16 → 2026-04-28 | 98% |
| linelist.date_vaccination | %Y-%m-%d (8326) | nan | 2026-03-24 → 2026-04-28 | 84% |
| contacts.date_first_contact | %Y-%m-%d (6354) | nan | 2026-03-06 → 2026-04-27 | 0% |
| contacts.date_last_contact | %Y-%m-%d (5895) | nan | 2026-03-08 → 2026-04-28 | 7% |
| contacts.date_vaccination | %Y-%m-%d (1354) | nan | 2026-03-24 → 2026-04-28 | 79% |
| vaccinations.date | %Y-%m-%d (1080) | nan | 2026-03-24 → 2026-04-28 | 0% |
| serosurvey.date_sampled | %Y-%m-%d (542) | nan | 2026-03-25 → 2026-04-28 | 0% |
| alerts.date | %Y-%m-%d (1740) | nan | 2026-03-02 → 2026-04-28 | 0% |

## Links between tables (shared values)

| From | To | Share of From found in To | Share of To found in From |
|---|---|---|---|
| linelist.case_name | contacts.from | 8% | 91% |
| linelist.case_name | serosurvey.named_by | 1% | 92% |
| linelist.health_zone | contacts.health_zone | 100% | 100% |
| linelist.health_zone | vaccinations.health_zone | 100% | 100% |
| linelist.health_zone | serosurvey.health_zone | 100% | 100% |
| linelist.health_zone | alerts.health_zone | 100% | 100% |
| linelist.hospital | facilities.hospital | 100% | 100% |
| contacts.from | serosurvey.named_by | 10% | 100% |
| contacts.health_zone | vaccinations.health_zone | 100% | 100% |
| contacts.health_zone | serosurvey.health_zone | 100% | 100% |
| contacts.health_zone | alerts.health_zone | 100% | 100% |
| contacts.to | serosurvey.contact_name | 8% | 100% |
| vaccinations.health_zone | serosurvey.health_zone | 100% | 100% |
| vaccinations.health_zone | alerts.health_zone | 100% | 100% |
| serosurvey.health_zone | alerts.health_zone | 100% | 100% |

## Place names against the reference boundary file

| Column | Exact | After normalising | No match |
|---|---|---|---|
| linelist.ward | 52395 | 371 | 191 |
| contacts.ward | 6354 | 0 | 0 |
| vaccinations.ward | 1080 | 0 | 0 |
| serosurvey.ward | 542 | 0 | 0 |
| alerts.ward | 1740 | 0 | 0 |
| facilities.ward | 30 | 0 | 0 |
| population.ward | 120 | 0 | 0 |
| mobility.origin | 900 | 0 | 0 |
| mobility.destination | 900 | 0 | 0 |

## Skills needed

- **geolocation-validation**: 1 issues, e.g. linelist.ward place names not in the reference list
- **linelist-cleaning-pipeline**: 2 issues, e.g. contacts.from 9% of distinct values not found in linelist.case_name (possible spelling problems in a link); serosurvey.named_by 8% of distinct values not found in linelist.case_name (possible spelling problems in a link)
- **linelist-deduplication**: 7 issues, e.g. linelist.id blank identifiers; linelist.id identifiers with an unusual length; linelist.id repeated identifiers (495 IDs used more than once)
- **missing-value-imputation**: 20 issues, e.g. linelist.date_first_contact missing values: 98% of rows; linelist.date_last_contact missing values: 98% of rows; linelist.date_admission missing values: 96% of rows
- **schema-standardisation**: 14 issues, e.g. linelist.ward 32 rare values not matched to a frequent value (need a codebook); linelist.sex 9 spellings of 'F'; linelist.sex 10 spellings of 'M'

## Notes

- Variant groups and suggested standards are guesses; confirm them before `schema-standardisation` applies them.
- Values `unknown`, `99`, `999` were counted as missing (skill step 2) but listed separately: check whether they are real answers.
- Personal-data columns are profiled by counts only.
