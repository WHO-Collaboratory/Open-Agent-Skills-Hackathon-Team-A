---
name: schema-standardization
description: Explore imported outbreak surveillance datasets, check for an existing data dictionary, and standardize schemas, controlled vocabularies, dates, identifiers, and metadata using WHO Go.Data for individual-level tables, complementary public-health/geospatial standards for aggregate and reference tables, and lightweight clinical/lab terminologies (ICD-10, LOINC, SNOMED CT, ISO 8601). Use when importing raw outbreak files, auditing or building a data dictionary, or harmonizing multi-sheet epidemiological data for downstream analysis. Inside linelist-cleaning-pipeline it runs as stage 3 (pipeline mode): column names, category codes, units and ID format only.
---

# Outbreak Data Schema Standardization

## Two modes

| | Standalone mode | Pipeline mode (stage 3) |
|---|---|---|
| When | The user wants one-step standardisation outside the pipeline | Run by `linelist-cleaning-pipeline` as stage 3 |
| Script | `scripts/standardize_outbreak.py` / `clean_outbreak_data.R` | `scripts/standardize_schema.py` |
| Does | Everything in the Instructions below | Column names, category codes, numbers with units, ID format, dictionary sheet |
| Leaves to later stages | — | Place names (stage 4), dates (5), duplicates (6), missing values (7), pseudonymisation (9) |

### Pipeline mode (stage 3)

The later stages need every row, the names and a `row_id`, so this mode
**never removes or merges rows, never drops or pseudonymises columns and
does not touch dates or place names.**

1. Draft `<scenario folder>/cleaned/schema_config.yaml` from
   `references/schema_config_template.yaml`:
   - `columns`: standard names from `references/godata-schema.md` (person-level
     tables) and `references/complementary-standards.md` (other tables).
     Keep personal-name columns (e.g. `name`, `contact_name`); they are
     pseudonymised in stage 9.
   - `value_maps`: from `data-profiling/value_variants.csv` and the option
     sets in the references. Map only variants whose meaning is clear;
     leave the rest out, and they are flagged.
   - `age_columns`, `id_columns`, `dictionary`.
2. Show the draft in one message, and set `confirmed_by_user: true` only after
   the user confirms.
3. Run:
   ```bash
   python .agents/skills/schema-standardization/scripts/standardize_schema.py \
     --input <raw workbook> --config <schema_config.yaml> \
     --out-root <scenario folder>/cleaned
   ```
4. The output goes to `cleaned/schema-standardization/<yyyyMMdd_HHmmss>/`:
   - the workbook: same sheets and rows, new column names, a `row_id`
     column first in every data sheet, and changed cells highlighted;
   - `column_map.csv` (`table, old_name, new_name`);
   - `changes.csv` in the pipeline's shared format;
   - `schema_report.md`, which ends with a verification re-read from the
     saved file: same row counts, the names as mapped, and no other cell
     changed;
   - the config copy and `run_command.txt`.
5. Record it in `pipeline_state.json` as `{"skill": "schema-standardization",
   "status": "done", "output": "<run folder>/<input name>.xlsx"}`. Later
   stages, and the stage 8 checks, use the new names and codes.

The rest of this file describes the standalone mode.

## Inputs
- **Required**: One or more raw outbreak data files (Excel `.xlsx`, `.csv`/`.tsv`, and/or `.geojson`/`.gpkg`), typically containing individual-level records (e.g., case line list, contacts, lab/serosurvey) and/or aggregate/reference tables (e.g., alerts, health facilities, population denominators, mixing matrices, administrative boundaries).
- **Optional**:
  - An existing data dictionary (sheet or external file) to audit against the imported data.
  - Target standard preference (default: **WHO Go.Data** for person-level & lab tables + complementary standards for non-Go.Data tables + optional lightweight terminology codes).
  - Outbreak/pathogen context (e.g., disease name, extract date, known assay sensitivity/specificity) if not embedded in the files.

## Tools and resources
- **Packages**:
  - **Python**: `openpyxl` + standard library (optional `pandas`, `geopandas`).
  - **R**: `readxl`, `dplyr`, `stringr`, `readr`, `jsonlite`, `writexl` (optional `sf`).
- **Bundled scripts (optional deterministic pipeline)**:
  - `scripts/standardize_outbreak.py` — Deterministic Python standardization pipeline (writes all 4 output folders and exports both Python and R reproducible scripts into `2_scripts/`). Run via `python3 <skill-path>/scripts/standardize_outbreak.py --input-dir <raw-dir> --output-dir <out-dir>`.
  - `scripts/clean_outbreak_data.R` — Equivalent reproducible R standardization script using relative paths (also copied into `2_scripts/`).
  - If `scripts/` is absent (SKILL-only mode), implement the workflow directly and generate both `.py` and `.R` reproducible cleaning scripts in `2_scripts/`.
- **Bundled reference files** (read only the files relevant to the tables detected):
  - `references/godata-schema.md` — WHO Go.Data core variables, option sets, and permissible extensions for Cases, Contacts/Relationships, Follow-ups, Lab/Serology, and Locations.
  - `references/complementary-standards.md` — Target schemas and validation rules for tables outside Go.Data (EWARS/IDSR/DHIS2 Alerts, WHO MFL/HeRAMS Facilities, OCHA COD-PS Population, Epiverse/socialmixr Mixing Matrices, RFC 7946/COD-AB GeoJSON, WHO Unity Serosurvey metadata, Frictionless Data Package).
  - `references/terminology-codes.md` — Lightweight, practical terminology mappings for **ICD-10/ICD-11**, **LOINC** (lab/serology results), **SNOMED CT** (qualitative findings & vital status), **HL7 Administrative Gender**, **ISO 8601**, and **HXL**.

## Instructions

1. **Inventory imported data and check for an existing data dictionary**
   - Read every sheet/file without modifying raw sources. Record row counts, column names (preserving exact whitespace to catch trailing spaces), inferred types, missingness, and distinct values for low-cardinality fields.
   - Check whether a `Dictionary` / `Metadata` / `Codebook` sheet or file exists:
     - If **present**: compare every documented table and column against the actual imported headers; flag missing definitions, undocumented columns, and name/casing mismatches.
     - If **absent**: note this explicitly and prepare to generate a complete machine-readable dictionary from scratch.

2. **Classify each table by domain and map to standards**
   - Assign each imported table/layer to its domain:
     - **Individual-level (Go.Data scope)**: Case line list, Contacts & follow-up, Lab / Serosurvey records → read `references/godata-schema.md`.
     - **Aggregate, reference & spatial (Non-Go.Data scope)**: Daily/weekly alerts, Health facilities/hospitals, Population denominators, Contact/mixing matrices, Admin boundary GeoJSON → read `references/complementary-standards.md`.
   - When adding standardized clinical/lab/demographic codes (ICD-10, LOINC, SNOMED CT, HXL), read `references/terminology-codes.md`.

3. **Confirm standardization mode (interactive vs. non-interactive)**
   - Summarize the detected tables, dictionary status, and proposed target standard (WHO Go.Data + complementary standards + optional terminology codes).
   - If the user has not already specified preferences and the conversation is interactive, ask briefly whether to:
     1. Apply **WHO Go.Data** variable names & option-set codes for person-level tables (or keep clean `snake_case` native column names mapped to Go.Data in the dictionary),
     2. Append lightweight **ICD-10 / LOINC / SNOMED CT** coded columns, and
     3. Pseudonymise personal names into surrogate IDs (recommended whenever PII is present).
   - If running non-interactively or preferences were already given, apply the recommended defaults (clean `snake_case` columns mapped to Go.Data + complementary standards, ISO 8601 dates, pseudonymised analytical tables, and terminology mappings recorded in the dictionary/coded columns) and state the choices clearly.

4. **Standardize structure, types, values, and linkages**
   - **Headers & types**: Trim whitespace, standardize column names consistently across all tables, cast numeric fields (strip embedded units like `yrs`/`ans`/`y` from age into numeric `age_years`; cast coordinates to WGS 84 floats).
   - **Dates (ISO 8601)**: Parse all date strings to `YYYY-MM-DD`. Never silently guess ambiguous numeric dates (`DD/MM/YYYY` vs. `MM/DD/YYYY`): infer convention from unambiguous dates in the same column/format family, and if still ambiguous, flag the record in the unresolved-issues log.
   - **Controlled vocabularies & typos**: Map raw categorical variants (case, whitespace, synonyms, abbreviations, multilingual terms, obvious admin-name typos) to canonical option-set codes from `references/godata-schema.md` and `references/complementary-standards.md`. Log every mapping rule and count.
   - **Lightweight terminologies**: Apply verified codes from `references/terminology-codes.md` (e.g., LOINC answer codes for qualitative lab/serology results, SNOMED CT vital status, ICD-10 disease code). **Never invent an official ICD code** for a novel or fictional pathogen—use the appropriate unspecified/provisional code and flag it for WHO/national coding review.
   - **Deduplication & pseudonymisation**:
     - Detect exact and probable duplicates (matching ID, name, demographics, and dates); merge or flag conflicts rather than silently dropping non-identical duplicates.
     - Treat personal names as PII even if fictional. Resolve name-based cross-table links (e.g., Contacts and Serosurvey linked to Linelist) into stable surrogate IDs (`case_id`, `contact_id`, `participant_id`), output analytical tables without PII, and store any name-to-ID crosswalk separately if needed.
   - **Row-level cleaning comments (high-signal, PII-safe)**: Append a `cleaning_comment` column to every standardized row recording **only row-specific fixes and flags** (non-standard categorical variants, age unit stripping, float ID trimming, admin typos/casing fixes, duplicate removals/merges, generated surrogate IDs, and `FLAG:` unresolved issues—never raw personal names). Omit routine table-wide operations already documented in `standardization_log.csv` (standard date reformatting, routine pseudonymisation, routine coded-column enrichments) and leave clean rows blank. Export non-blank rows to `3_cleansing_summary/row_level_changes.csv`.
   - **Cross-table & logical validation**: Check referential integrity across tables (sub-county names/codes across GeoJSON, Population, Hospitals, Alerts, Mixing, Linelist; case–contact links), chronological plausibility (`onset_date ≤ date_notified`, `first_contact ≤ last_contact`, `admission_date ≤ outcome_date`), aggregate funnel bounds (`Alerts ≥ Investigated ≥ Validated`), and mixing matrix row sums (`≈ 1.0`).

5. **When to stop and escalate to the user**
   - Stop before finalizing automated fixes (and log as unresolved) if:
     - More than 10% of dates in a column have unresolvable `DD/MM` vs. `MM/DD` ambiguity,
     - Non-exact duplicate records have conflicting clinical outcomes, classifications, or onset dates,
     - Unrecognized categorical values or sub-county names cannot be mapped unambiguously,
     - Source files are corrupted, unreadable, or missing required columns.

6. **Write standardized outputs and audit trail**
   - Save cleaned data, machine-readable schema/dictionary, and logs using relative paths inside the project output directory (never overwrite raw input files).

## Outputs
Save all outputs under `standardized_output/` (or the user-specified output folder) using **relative paths** organized into 4 clear sections:

1. **`1_clean_data/` — Cleaned analytical datasets (no PII)**
   - `1_clean_data/clean_outbreak_data.xlsx` — Multi-sheet standardized workbook (all cleaned analytical tables + updated `Dictionary` sheet).
   - `1_clean_data/tables/*.csv` — Per-table UTF-8 CSV exports (`linelist.csv`, `contacts.csv`, `serosurvey.csv`, `alerts.csv`, `hospitals.csv`, `population.csv`, `mixing.csv`).
   - `1_clean_data/areas_standardized.geojson` — Validated RFC 7946 / WGS 84 GeoJSON with canonical admin names and P-codes (if geospatial boundaries were provided).
   - `1_clean_data/restricted/pii_id_crosswalk.csv` — Restricted lookup table mapping surrogate IDs to original personal names (kept separate from analytical tables).
2. **`2_scripts/` — Reproducible cleaning scripts (Python and R)**
   - `2_scripts/clean_outbreak_data.py` — Self-contained Python cleaning script using relative paths only.
   - `2_scripts/clean_outbreak_data.R` — Self-contained R cleaning script using relative paths only (no `setwd()`).
3. **`3_cleansing_summary/` — Audit trail & unresolved issues**
   - `3_cleansing_summary/cleansing_summary.md` — Concise report of source audit, existing dictionary gaps, standards applied, assumptions, option-set extensions, and unresolved issue counts.
   - `3_cleansing_summary/standardization_log.csv` — Rule-level log of every transformation (renames, typo fixes, vocabulary mappings, date coercions, deduplications, and row counts).
   - `3_cleansing_summary/row_level_changes.csv` — Per-row change log (`table`, `record_id`, `raw_row`, `action_count`, `cleaning_comment`) mirroring the PII-safe `cleaning_comment` column on every cleaned table.
   - `3_cleansing_summary/unresolved_issues.csv` — Records with missing critical fields, chronological violations, conflicting duplicates, or unmapped values requiring human review.
4. **`4_data_dictionary/` — Human- and machine-readable data dictionary**
   - `4_data_dictionary/data_dictionary.csv` — Complete tabular dictionary covering every output table and column (data type, standard source, controlled vocabulary/enum, terminology codes).
   - `4_data_dictionary/datapackage.json` — Frictionless Data Package schema with primary/foreign keys, study/assay metadata, and ISO/Go.Data/ICD-10/LOINC/SNOMED mappings.

## Success criteria
1. **Zero raw-file mutation & 4-part layout**: Original raw files remain untouched; all 4 output folders (`1_clean_data/`, `2_scripts/`, `3_cleansing_summary/`, `4_data_dictionary/`) are populated with uniform `snake_case` headers, numeric types, and 100% ISO 8601 (`YYYY-MM-DD`) dates.
2. **Vocabulary & referential integrity**: Every categorical column contains only documented canonical codes (zero unmapped variants or admin-name typos), and 100% of admin/sub-county keys match across all tables and GeoJSON.
3. **Complete data dictionary**: `4_data_dictionary/datapackage.json`, `4_data_dictionary/data_dictionary.csv`, and the workbook `Dictionary` sheet cover 100% of output tables and columns, explicitly recording the applied standard (Go.Data vs. complementary standard), terminology codes, and any option-set extensions.
4. **Privacy & deduplication hygiene**: Analytical tables in `1_clean_data/` contain no raw personal names (linked via surrogate IDs with crosswalk isolated under `1_clean_data/restricted/`), exact duplicates are removed, and conflicting near-duplicates are preserved/flagged in `3_cleansing_summary/unresolved_issues.csv`.
5. **Dual-language reproducibility & traceability**: Both `2_scripts/clean_outbreak_data.py` and `2_scripts/clean_outbreak_data.R` use relative paths only, and `3_cleansing_summary/` accounts for every automated transformation and unresolved anomaly.

## Limitations and human review
- **No automated clinical judgment**: Date-order inversions (e.g., notification before onset), conflicting duplicate records, and missing mandatory fields are flagged—not fabricated or guessed.
- **Novel/emerging pathogens**: Official ICD-10/ICD-11 or pathogen-specific LOINC test codes may not exist for a newly identified pathogen; provisional/unspecified codes must be reviewed by a medical coder or WHO focal point.
- **Go.Data option-set extensions**: Where source data lacks Go.Data sub-categories (e.g., symptomatic vs. asymptomatic confirmed cases, or pre-tracing `unknown` contact status), custom extensions are used and must be verified before importing into a live Go.Data instance.
- **Human sign-off required**: A data manager or epidemiologist should review `unresolved_issues.csv`, confirm any fuzzy typo mappings (especially admin names and near-duplicate people), and verify PII separation before sharing analytical tables with downstream teams.
