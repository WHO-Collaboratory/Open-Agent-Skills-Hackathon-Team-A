---
name: schema-standardization
description: Standardise outbreak Excel workbooks to WHO Go.Data and complementary public-health schemas, harmonising column headers, controlled vocabularies, embedded numeric units, ID formats, guarded numeric casts, optional verified terminology codes (ICD-10, LOINC, SNOMED CT), and Frictionless data dictionaries (datapackage.json). Use whenever a user has messy surveillance tables with inconsistent headers, mixed category labels (e.g. F/Female/Feminin, Conf./Confirmed), ages with text units (35 yrs, 5 ans), IDs with spaces or .0 suffixes, numeric strings, or wants to audit or build a data dictionary or align tables to Go.Data — even if they do not say "schema standardization" explicitly. Also runs as stage 3 of linelist-cleaning-pipeline. Can run audit-only. Do not use for raw profiling, deduplication, PII anonymisation, date cleaning, or geographic validation (defer to their dedicated skills).
compatibility: Requires Python 3 with openpyxl and pyyaml.
---

# Outbreak Data Schema Standardisation

Harmonise any outbreak workbook's **structure, column names, controlled vocabularies, numeric units, ID formats, and metadata** via a single user-confirmed config, while preserving every row and leaving clinical/geographic/privacy judgements to dedicated downstream skills.

Works identically **standalone** and as **stage 3 of `linelist-cleaning-pipeline`**. All table names, column mappings, option sets, and optional terminology codes come from `schema_config.yaml` and the dataset's own dictionary — never from hard-coded dataset assumptions.

## Scope boundaries (and why they matter)

Keep this stage strictly focused on **schema, types, and confirmed vocabularies**:
- **Never remove or merge rows** — downstream `linelist-deduplication` and `missing-value-imputation` rely on stable `row_id` tracking and explicit undo logs (`removed_rows.csv`).
- **Never drop or pseudonymise personal-name columns** — downstream linkage and `data-anonymisation` (keyed HMAC + leak scan) need the original name columns intact.
- **Never edit dates or fuzzy-fix place names** — `date-cleaning` proves day/month order statistically and `geolocation-validation` checks names and coordinates against boundary polygons with confirm-first rules; altering them here would break both stages.
- **Never silently coerce unmapped values** — an unmapped label or non-year unit (such as `"6 months"`) can carry critical clinical meaning; flagging it unchanged lets a local data manager decide.

## Inputs

- **Data file** (`.xlsx`): raw outbreak workbook or previous pipeline stage output.
- **Config** (`schema_config.yaml`): drafted from `references/schema_config_template.yaml`. Required; `scripts/standardize_schema.py` stops unless `confirmed_by_user: true`.
- **Optional context** (use if present):
  - Existing `Dictionary` / `Codebook` / `Metadata` sheet in the workbook.
  - Upstream `data-profiling/value_variants.csv` and `column_profile.csv`.

## Bundled resources (load on demand)

Read only the reference files relevant to the current dataset to keep context lean:
- `references/schema_config_template.yaml` — Always read when drafting `schema_config.yaml`.
- `references/godata-schema.md` — Read when the workbook contains person-level tables (cases, contacts, follow-ups, lab/serology, locations).
- `references/complementary-standards.md` — Read when the workbook contains non-Go.Data tables (aggregate alerts, health facilities, population denominators, mixing matrices, GeoJSON, or serosurvey assay metadata).
- `references/terminology-codes.md` — Read **only** when the user asks to attach ICD-10, LOINC, SNOMED CT, HL7, or HXL codes.
- `scripts/standardize_schema.py` — Deterministic Python 3 executor (`openpyxl` + `pyyaml` only).

## Workflow

### 1. Inspect the workbook and existing dictionary (read-only)
- List every sheet and its exact column headers (preserving whitespace so trailing spaces are visible).
- If a dictionary/codebook sheet exists, audit it against the actual headers, note mismatches, and extract any study-level metadata (e.g. assay sensitivity/specificity) for `study_metadata`.

### 2. Draft `schema_config.yaml` and confirm once
Draft `schema_config.yaml` from `references/schema_config_template.yaml` using **raw** column names as keys:
- `columns` (`S1`): map headers to standard names from `references/godata-schema.md` / `references/complementary-standards.md` (`auto_snake_case: true` handles unlisted headers). Keep personal-name columns intact.
- `value_maps` (`S2`): map only unambiguous categorical variants; omit uncertain values so they are flagged (`S2_UNMAPPED_VALUE`).
- `age_columns` & `age_units` (`S3`): columns holding year-unit strings (e.g. `"35 yrs"`, `"5 ans"`).
- `id_columns` (`S4`): identifier columns where whitespace and trailing `.0` should be removed while keeping leading zeros.
- `numeric_columns` (`S5`, optional): string-encoded numeric columns (e.g. coordinates, counts) to safely cast to `int` or `float`.
- `terminology_columns` (`S6`, optional): opt-in verified codes from `references/terminology-codes.md`. **Never invent an official WHO emergency ICD-10 `U00–U49` code** (those are reserved exclusively for official WHO emergency assignments); for a novel pathogen, propose `B34.9` or `B99` as provisional and flag for coder sign-off.
- `dictionary` (`S7`): existing dictionary sheet and column headers, if present.

Present the complete draft (highlighting any Go.Data option-set extensions such as `confirmed` or `unknown`) in **one consolidated message** and wait for user approval. Set `confirmed_by_user: true` **only after the user confirms** — never confirm it yourself.

### 3. Execute `standardize_schema.py`
```bash
python .agents/skills/schema-standardization/scripts/standardize_schema.py \
  --input <workbook.xlsx> --config <schema_config.yaml> \
  --out-root <output root>
```
`--out-root` defaults to the nearest `cleaned/` ancestor, else `<parent of raw/input folder>/cleaned/`. Pass relative paths from the project root so logs and `schema_report.md` stay portable. Add `--audit-only` (or `audit_only: true`) to preview all proposed fixes without modifying cell values.

### 4. Rules enforced by the script

| Rule | Action | Log codes |
|---|---|---|
| `S1` Column names | Trims whitespace and renames via `columns` + `auto_snake_case`; stops on name collision. | `S1_COLUMN_RENAMED` |
| `S2` Controlled vocabularies | Maps `value_maps` variants (case/whitespace/trailing-dot insensitive); leaves unlisted values untouched. | `S2_VALUE_STANDARDISED`, `S2_UNMAPPED_VALUE` |
| `S3` Numbers with units | Converts `age_columns` matching `age_units` to numbers; leaves non-year or unreadable text untouched. | `S3_AGE_UNIT_REMOVED`, `S3_AGE_NOT_READ` |
| `S4` ID formats | Strips whitespace and trailing `.0` on `id_columns`; keeps leading zeros and stores IDs as text. | `S4_ID_FORMAT` |
| `S5` Guarded numeric casts | Casts `numeric_columns` (`int`/`float`) inside `try/except`; never crashes on dirty strings. | `S5_NUMERIC_CAST`, `S5_NUMERIC_NOT_READ` |
| `S6` Optional terminology codes | Appends confirmed coded columns (`terminology_columns`); leaves ruled-out/unmapped rows blank. | `S6_TERMINOLOGY_ADDED` |
| `S7` Dictionary & metadata | Renames entries in the configured dictionary sheet and writes `data_dictionary.csv` + `datapackage.json`. | metadata output |

### 5. Stop conditions
Stop immediately and report to the user if:
- `confirmed_by_user` is not `true`,
- a configured sheet or raw column does not exist in the workbook,
- two columns in a sheet map to the same standardised name,
- `numeric_columns` specifies a type other than `int` or `float`,
- the input SHA-256 changes during execution or the verification re-read detects unexpected cell changes (script exits with code `2`).

## Outputs

Each run creates a new timestamped folder `<out root>/schema-standardization/<yyyyMMdd_HHmmss>/`:
- `<input name>.xlsx` — Standardised workbook (`row_id` first on every data sheet; yellow = fixed, orange = flagged; identical row counts).
- `column_map.csv` — `table, old_name, new_name` for downstream stages.
- `changes.csv` — Shared 11-column audit log (`row_id, table, column, old_value, new_value, action, rule, skill, confidence, explanation, cleaned_at`).
- `data_dictionary.csv` — Flat dictionary covering every output table and column (original name, inferred type, standard, allowed enums/terminology).
- `datapackage.json` — Machine-readable Frictionless Data Package schema (`source_sha256`, `study_metadata`, constraints, terminology).
- `schema_report.md` — Input/output SHA-256 hashes, column renames, variant counts, rule totals, and a **verification re-read** from the saved workbook.
- `schema_config.yaml` (exact copy used) and `run_command.txt`.

## Pipeline handoff (`linelist-cleaning-pipeline`)

When run as stage 3, record in `pipeline_state.json`:
`{"skill": "schema-standardization", "status": "done", "output": "<run folder>/<input name>.xlsx"}`.
Flagged cells (`action == "flagged"` in `changes.csv`) flow to the pipeline's `unresolved_issues.csv`.

## Success criteria

1. **Verified integrity**: Input SHA-256 is unchanged; `schema_report.md` verification re-read shows `Rows in == Rows out`, `Column names as mapped = yes`, and `Other cells changed = 0` on every data sheet.
2. **Confirmed-only edits**: Every modification traces to `schema_config.yaml` and `changes.csv`; unmapped or unreadable values are flagged unchanged.
3. **Complete metadata**: `data_dictionary.csv` and `datapackage.json` document 100% of output tables and columns.
4. **Strict stage isolation**: Zero rows dropped or merged, zero PII columns stripped, and zero date or place-name cells edited.

## Limitations and human review

- **Human confirmation required for flagged cells**: Review `S2_UNMAPPED_VALUE`, `S3_AGE_NOT_READ`, and `S5_NUMERIC_NOT_READ` in `changes.csv`, add confirmed mappings to `schema_config.yaml`, and re-run if needed.
- **PII remains present after this stage**: Personal names are intentionally kept for downstream deduplication and linkage; run `data-anonymisation` before sharing externally, and never print identifiable personal values in chat.
- **Provisional codes & option-set extensions**: Any provisional ICD-10 code (`B34.9`/`B99`) or extension to default WHO Go.Data option sets requires medical-coder or domain-expert sign-off before external reporting or Go.Data import.
