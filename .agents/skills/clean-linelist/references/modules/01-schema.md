# Module 1 — schema

Answers: **do the tables speak the dictionary's language?** Column names,
category codes, numbers-with-units and ID formats are mapped to the data
dictionary and public-health standards, under the user-confirmed `schema:`
section of the single cleaning config.

Because the later modules need every row, the names and a `row_id`, this
module **never removes or merges rows, never drops or pseudonymises columns
and does not touch dates or place names.** Places belong to module 2, dates
to module 3, duplicates to module 4, missing values to module 5, and
pseudonymisation to `anonymise-data` (the sharing gate, after cleaning).
The one-step standalone scripts of the old `schema-standardization` skill
(`standardize_outbreak.py`, `clean_outbreak_data.R`) are retired: they
hard-coded one dataset's sheets and columns and re-did the other modules'
jobs with weaker safeguards.

## Drafting the config section

1. `columns`: standard names from
   [../standards/godata-schema.md](../standards/godata-schema.md)
   (person-level tables) and
   [../standards/complementary-standards.md](../standards/complementary-standards.md)
   (aggregate, facility, population, mixing and boundary tables). For
   optional clinical/lab codes see
   [../standards/terminology-codes.md](../standards/terminology-codes.md) —
   and **never invent an official ICD/LOINC/SNOMED code** for a novel or
   fictional pathogen: use the provisional/unspecified code and flag it for
   coder review. Keep personal-name columns (e.g. `name`, `contact_name`):
   they are pseudonymised later by `anonymise-data`.
2. `value_maps`: from data-intake's `value_variants.csv` and the option sets
   in the standards references. Map only variants whose meaning is clear;
   leave the rest out, and they are flagged.
3. `age_columns`, `id_columns`, `dictionary` (the dictionary sheet to update
   with the new names).

Use **raw column names as keys**. The confirmation happens once, for the
whole cleaning config (see SKILL.md), never per module.

## Run

```bash
python .agents/skills/clean-linelist/scripts/standardize_schema.py \
  --input <raw workbook> --config <cleaning_config.yaml> \
  --run-dir outputs/data-management/cleaning/<timestamp>
```

## Rules

| Rule | What happens | Action |
|---|---|---|
| `S1_COLUMN_RENAMED` | Headers trimmed and renamed to the confirmed standard names (`columns`); unlisted columns to snake_case when `auto_snake_case`. Stops if two columns would collide. | fixed, HIGH |
| `S2_VALUE_STANDARDISED` | Category variants mapped to one code per value (`value_maps`, keys compared ignoring case, spaces and a trailing dot). | fixed, HIGH |
| `S2_UNMAPPED_VALUE` | A value not in the confirmed map: left unchanged. Add it to `value_maps` once its meaning is confirmed. | flagged |
| `S3_AGE_UNIT_REMOVED` / `S3_TEXT_TO_NUMBER` | Ages written with year units ("34 yrs", "12y", "5 ans") become numbers (`age_columns`, `age_units`). | fixed, HIGH |
| `S3_AGE_NOT_READ` | Not a number of years (other unit or text): left unchanged. | flagged |
| `S4_ID_FORMAT` | " 4809 " or "4809.0" becomes "4809" (`id_columns`). Leading zeros are kept. | fixed, HIGH |
| S5 | The dictionary sheet, if configured, gets the new column names. | fixed |

## Outputs

- Cleaned workbook: `<data folder>/processed/<input stem>_schema_<timestamp>.xlsx` —
  same sheets and rows, new column names, a `row_id` column
  (`{table}:{spreadsheet row}`) first in every data sheet, changed cells
  highlighted.
- In `<run dir>/01-schema/`: `column_map.csv` (`table, old_name, new_name` —
  the later modules, the checks and `anonymise-data` translate raw column
  references through it), `changes.csv` (shared C2 format),
  `schema_report.md`, the config copy and `run_command.txt`.

The report ends with a **verification re-read from the saved file**: same
row counts, the names as mapped, and no other cell changed. The input is
never edited; the run exits with code 2 if its hash changed or the
verification fails.

## Stop conditions

- The config is not confirmed, a configured sheet/column is missing, or two
  columns would be renamed to the same name.
- An input file no longer matches the run config's fingerprints (C1).

## Rules for the agent

- Later modules and the checks must use the **new** column names
  (`column_map.csv`); draft their config sections with the new names.
- Flagged values are unchanged: confirm their meaning with the user and add
  them to the config rather than guessing.
