# WHO Go.Data Schema Reference (Individual-Level Outbreak Tables)

Use this reference when standardizing **individual-level outbreak tables** (case line lists, contact lists, relationships/follow-ups, contact/case lab or serosurvey records, and outbreak locations). Based on the official **WHO Go.Data Data Dictionary** (`dataElements` and `optionSets`).

---

## 1. Core Variable Mapping (`dataElements`)

### A. Person & Case Line List (`CASE`)
| Canonical `snake_case` | Go.Data Variable Code | Type | Notes / Validation |
|---|---|---|---|
| `case_id` | `visualId` | string (PK) | Unique alert/case identifier. Preserve original ID; generate surrogate ID only when missing and log it. |
| `person_uid` | `id` | uuid/string | Internal pseudonymised person key used in analytical tables (replaces raw PII `Name`). |
| `first_name` / `last_name` | `firstName`, `middleName`, `lastName` | string (PII) | Store only in restricted PII crosswalk; strip from analytical tables. |
| `age_years` | `age.years` | integer | Non-negative integer (0–120). Strip unit text (`yrs`, `years`, `y`, `ans`). |
| `age_months` | `age.months` | integer | Optional; use for infants `< 1` year if source records months. |
| `dob` | `dob` | date (ISO 8601) | `YYYY-MM-DD`. Mutually exclusive with entered age in Go.Data UI. |
| `sex` | `gender` | enum | Controlled vocabulary (`optionSets.gender`). |
| `sub_county` / `admin_location_id` | `addresses.locationId` | string (FK) | Residence admin unit; must match canonical `Locations` / GeoJSON table. |
| `classification` | `classification` | enum | Case status by extract date (`optionSets.classification`). |
| `onset_date` | `dateOfOnset` | date (ISO 8601) | Date of symptom onset. |
| `date_notified` | `dateOfReporting` | date (ISO 8601) | Date alert was investigated / reported into line list. |
| `date_test` | `dateTesting` *(Lab entity)* | date (ISO 8601) | Date diagnostic sample was tested (blank if untested). |
| `admission_date` | `dateRanges.startDate` | date (ISO 8601) | Hospital admission date (`dateRanges.typeId = hosp`). |
| `hospital_name` | `dateRanges.centerName` | string (FK) | Admitting facility; must match canonical `Hospitals` table. |
| `outcome` | `outcomeId` | enum | Known clinical outcome by extract date (`optionSets.outcomeId`); blank = pending. |
| `outcome_date` | `dateOfOutcome` | date (ISO 8601) | Date of death or recovery. |
| `first_contact_date` | `dateOfFirstContact` *(Relationship)* | date (ISO 8601) | Earliest contact with probable source case. |
| `last_contact_date` | `dateOfLastContact` *(Relationship)* | date (ISO 8601) | Latest contact with probable source case (`≥ first_contact_date`). |

### B. Contacts, Relationships & Follow-up (`CONTACT` / `RELATIONSHIP`)
| Canonical `snake_case` | Go.Data Variable Code | Type | Notes / Validation |
|---|---|---|---|
| `contact_id` | `visualId` / `targetPerson.id` | string (PK) | Surrogate unique contact ID (replaces linking by raw contact name). |
| `source_case_id` | `sourcePerson.id` | string (FK) | Links to `Linelist.case_id` / `person_uid` (resolved from naming case's name). |
| `sub_county` | `addresses.locationId` | string (FK) | Sub-county of residence of the naming case (or contact, per source dictionary). |
| `age_years` | `age.years` | integer | Contact age in years. |
| `sex` | `gender` | enum | Contact sex (`male`, `female`, `unknown`). |
| `first_contact_date` | `dateOfFirstContact` | date (ISO 8601) | First exposure date with naming case. |
| `last_contact_date` | `dateOfLastContact` | date (ISO 8601) | Last exposure date (`≥ first_contact_date`). |
| `became_case` | `wasContact` (on Case) / `dateBecomeCase` | boolean | Whether contact converted to a notified case. |
| `followup_status` | `followUp.status` | enum | Contact follow-up status (`optionSets.followUp.status`). |
| `date_traced` | `followUp.startDate` / follow-up `date` | date (ISO 8601) | Date contact was reached and placed in quarantine/follow-up. |

### C. Laboratory & Contact Serosurvey (`LAB_RESULT`)
Go.Data allows attaching laboratory records to both **Cases** and **Contacts**:

| Canonical `snake_case` | Go.Data Variable Code | Type | Notes / Validation |
|---|---|---|---|
| `sample_id` / `participant_id` | `sampleIdentifier` | string (PK) | Unique laboratory or serosurvey participant/sample ID. |
| `contact_id` | `personId` | string (FK) | Links to pseudonymised contact record (`Contacts.contact_id`). |
| `source_case_id` | `sourcePerson.id` | string (FK) | Links to naming case (`Linelist.case_id`). |
| `sub_county` | `addresses.locationId` | string (FK) | Residence admin unit of naming case/participant. |
| `date_sampled` | `dateSampleTaken` | date (ISO 8601) | Date blood/specimen sample was collected. |
| `sample_type` | `sampleType` | enum | e.g., `blood` for serosurvey; `nasopharyngeal_swab`, `sputum`, etc. |
| `test_type` | `testType` | enum | e.g., `serology`, `rt_pcr`, `pcr`, `whole_sequencing`, `other`. |
| `result` | `result` | enum | `positive`, `negative`, `inconclusive`, `positive_other`. |

### D. Outbreak Locations (`LOCATIONS`)
| Canonical `snake_case` | Go.Data Variable Code | Type | Notes |
|---|---|---|---|
| `location_name` | `name` | string | Canonical admin unit name. |
| `location_code` | `identifiers.code` | string | Standard P-code or admin code. |
| `admin_level` | `geographicalLevelId` | string | e.g., `Admin Level 2` / `Admin Level 3`. |
| `latitude` / `longitude` | `geoLocation.lat`, `geoLocation.lng` | float | WGS 84 decimal degrees. |
| `synonyms` | `synonyms` | string | Known alternate spellings/typos mapped during cleaning. |

---

## 2. Controlled Vocabularies (`optionSets`) & Permissible Extensions

Go.Data option sets are configurable per outbreak. Use standard Go.Data codes whenever they fit cleanly; document any extension in the schema module's `schema_report.md` and the updated data dictionary.

### `gender` (Sex)
| Canonical Code | Go.Data Label | Typical Raw Variants to Map |
|---|---|---|
| `female` | Female | `F`, `f`, `f.`, `F `, `Female`, `female`, `FEMALE`, `Woman`, `Feminin`, `Féminin` |
| `male` | Male | `M`, `m`, `m.`, `M `, `Male`, `male`, `MALE`, `Man`, `Masculin` |
| `unknown` *(extension)* | Unknown | `U`, `Unk`, `Unknown`, blank (or leave `null` if missingness is tracked separately) |

### `classification` (Case Classification)
| Canonical Code | Go.Data Default | Typical Raw Variants to Map |
|---|---|---|
| `confirmed` *(extension when symptom status isn't split)* | `confirmed_sympt` / `confirmed_asymp` | `Confirmed case`, `CONFIRMED`, `confirmed`, `conf`, `Conf.`, `lab confirmed` |
| `probable` | `probable` | `Probable`, `Probable case`, `prob` |
| `suspect` | `suspect` | `Suspected case`, `SUSPECTED`, `Suspect`, `suspect` |
| `not_a_case` | `not_a_case` | `Not a case`, `not a case`, `NOT A CASE`, `Not case`, `discarded`, `negative`, `ruled out` |

### `outcomeId` (Clinical Outcome)
| Canonical Code | Go.Data Default | Typical Raw Variants to Map |
|---|---|---|
| `deceased` | `deceased` | `died`, `died `, `DIED`, `dead`, `Dead`, `Deceased`, `death` |
| `recovered` | `recovered` | `recovered`, `recovered `, `RECOVERED`, `recov`, `Discharged`, `discharged` |
| `alive` | `alive` | `alive`, `Alive` *(Note: distinguish `alive` [still ill/unknown recovery] vs. `recovered` if source differentiates them; document rule)* |
| `null` (blank) | *(pending)* | Blank / pending outcome by extract date |

### `followUp.status` (Contact Follow-up Status)
| Canonical Code | Go.Data Default | Typical Raw Variants to Map |
|---|---|---|
| `under_fup` | `under_fup` | `under_followup`, `Under Follow-up`, `active` |
| `lost_fup` | `lost_fup` | `lost_to_followup`, `Lost to Follow-up`, `not reached` |
| `completed` | `completed` | `completed`, `Follow-up Completed` |
| `case` *(extension)* | *(handled via contact-to-case conversion)* | `case`, `became_case` |
| `unknown` *(extension)* | *(not in default list)* | `unknown` (e.g., named before tracing began or not yet reached) |

### `result` (Laboratory / Serology Result)
| Canonical Code | Go.Data Default | Typical Raw Variants to Map |
|---|---|---|
| `positive` | `positive` | `positive`, `Positive`, `POS`, `+` |
| `negative` | `negative` | `negative`, `Negative`, `NEG`, `-` |
| `inconclusive` | `inconclusive` | `inconclusive`, `indeterminate`, `equivocal` |

---

## 3. Core Logical & Chronological Checks (Go.Data Entities)
Flag violations in `unresolved_issues.csv` rather than silently overwriting dates:
1. `onset_date ≤ date_notified` (allow small exceptions only if explicitly documented, e.g., pre-symptomatic traced contacts).
2. `onset_date ≤ date_test`, `onset_date ≤ admission_date`, `onset_date ≤ outcome_date`.
3. `admission_date ≤ outcome_date` (when both present).
4. `first_contact_date ≤ last_contact_date`.
5. No dates after the dataset extract date (e.g., extract date if known from metadata/filename).
6. If `classification == "confirmed"` or `"not_a_case"`, check whether `date_test` is populated; if `classification == "suspect"`, check whether `date_test` is unexpectedly populated.
7. If `outcome` is populated, check whether `outcome_date` is present (and vice versa).
