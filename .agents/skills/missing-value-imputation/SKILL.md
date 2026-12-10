---
name: missing-value-imputation
description: Fills missing values in a line list or any table only by copying them from other rows of the same person or entity, when those rows all agree (for example a missing name from rows with the same case ID, or a missing sex from rows with the same ID and name). It never estimates values statistically. Marks every filled value in a <column>_imputed column, lists what stays missing for review, and writes a change log in the pipeline's shared format and a report. Use when the user asks to fill or complete missing values, or as optional stage 7 of linelist-cleaning-pipeline. Can run audit-only.
---

# Missing-value imputation

Answers: **which missing values can be recovered from the data itself, and
which must stay missing?** A value is filled only when other rows of the
same entity give one consistent answer. Everything else stays missing and
is listed for review.

The skill is generic. The tables, columns to fill and matching keys come
from a config confirmed by the user, never from a scenario README.

Based on the `Data-Missing Information` draft by Hanran, rewritten with a
bundled Python script so it follows the pipeline contract.

## When to run

This stage is optional in `linelist-cleaning-pipeline` and off by default.
Run it only when the user asks for imputation. Run it after deduplication so
that exact copies do not count as independent sources.

## Inputs

- **Data file** (`.xlsx`): the stage 6 output in the pipeline, or any workbook.
- **Config** (`imputation_config.yaml`), from
  `references/imputation_config_template.yaml`. Required. The script stops
  unless `confirmed_by_user: true`.
- Optional: `<out root>/input-validation/run_config.yaml`:
  - `missing_value_tokens` (empty cells and whitespace always count as missing);
  - `personal_data_columns`, whose values are never written to the logs.

## Setup: draft the config, then ask once

1. List the columns with missing values from
   `data-profiling/column_profile.csv` and the issues routed to this skill.
2. For each column, choose the key that identifies the same entity. Usually
   that is the ID, or the ID plus name for attributes of a person. Order the
   rules so that a value filled earlier can be used by a later rule (for
   example the name first, then sex and age).
3. Do not fill columns that may legitimately differ between rows of the
   same entity (dates, outcome, classification).
4. Show the draft in one message and ask the user to confirm or correct it.
   Then set `confirmed_by_user: true`. Never confirm it yourself.

## Run

```bash
python .agents/skills/missing-value-imputation/scripts/impute_missing.py \
  --input <data file> --config <imputation_config.yaml> \
  --out-root <scenario folder>/cleaned
```

`--out-root` defaults to the nearest `cleaned/` folder, else
`<data-scenario folder>/cleaned/`, else `<data root>/cleaned/`. Needs
`openpyxl` and `pyyaml`.

## Rules

| Rule | What happens | Action |
|---|---|---|
| `M2_SAME_ENTITY` | The cell is missing. Other rows with the same filled `match_on` values all give the same value (ignoring case and spaces), so it is copied. | imputed, HIGH |
| `M3_KEY_MISSING` | A `match_on` value is missing on this row | flagged, left missing |
| `M3_NO_SOURCE` | No other row of the same entity has a value | flagged, left missing |
| `M3_CONFLICTING_SOURCES` | Rows of the same entity disagree | flagged, left missing |

Existing values are never changed. Set `flag_unresolved: false` to keep
the unresolved cells out of `changes.csv`; they are still listed in
`needs_review.csv`.

## Outputs

A new folder per run, `<out root>/missing-value-imputation/<yyyyMMdd_HHmmss>/`:

- `<input name>.xlsx`: the filled copy.
  - Filled cells are highlighted blue.
  - Each configured column gets an indicator column `<column>_imputed`
    (true or false), so analysts can exclude imputed values.
  - Rows and their order are unchanged.
- `changes.csv`: `row_id, table, column, old_value, new_value, action, rule,
  skill` plus `confidence, explanation, cleaned_at`. For personal columns
  `new_value` reads `(filled from <row_id>)` instead of the value.
- `needs_review.csv`: one row per value left missing, with `row_id, table,
  column, rule, reason`.
- `imputation_report.md`: missing before and after, and filled, per column.
  It ends with a verification re-read from the saved file: same row count,
  and no existing value overwritten.
- `imputation_config.yaml` (the copy used) and `run_command.txt`.

The input is never edited. The run exits with code 2 if the input changed
or the verification fails.

## In the pipeline

Stage 7 of `linelist-cleaning-pipeline`: the input is the stage 6 output,
and the output is the workbook above. Record it in `pipeline_state.json` as
`{"skill": "missing-value-imputation", "status": "done", "output": "<run folder>/<input name>.xlsx"}`.

## Rules for the agent

- Never estimate a value (no mean, mode, model or guess). If the data do not
  give one answer, leave it missing.
- Do not show names or other personal values in chat.
- In the report to the user, say how many values were filled and how many
  stay missing, and remind them about the `_imputed` columns.
