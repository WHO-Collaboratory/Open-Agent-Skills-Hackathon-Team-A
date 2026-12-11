# Module 5 — missingness

Answers: **which missing values can be recovered from the data itself, and
which must stay missing?** A value is filled only when other rows of the same
entity give one consistent answer. Everything else stays missing and is
listed for review. The tables, columns to fill and matching keys come from
the user-confirmed `missingness:` section of the single cleaning config,
never from a scenario README. (Based on the `Data-Missing Information` draft
by Hanran.)

## When to run

This module is **optional and off by default**: it runs only when listed in
`run.modules` because the user asked for imputation. Run it after the
duplicates module, so that exact copies do not count as independent sources,
and after the dates module, so intervals between dates can be used.

## Drafting the config section

1. List the columns with missing values from data-intake's
   `column_profile.csv` and the issues routed to this module.
2. For each column, choose the key that identifies the same entity. Usually
   that is the ID, or the ID plus name for attributes of a person. Order the
   rules so that a value filled earlier can be used by a later rule (for
   example the name first, then sex and age). Use the **new** column names
   from the schema module's `column_map.csv`.
3. Do not fill columns that may legitimately differ between rows of the same
   entity (dates, outcome, classification), nor identifiers, nor columns
   where a blank has a meaning given in the dictionary (for example "blank
   means pending" or "blank until tested").

## Run

```bash
python .agents/skills/clean-linelist/scripts/impute_missing.py \
  --input <module 4 output> --config <cleaning_config.yaml> \
  --run-dir outputs/data-management/cleaning/<timestamp>
```

Needs `openpyxl` and `pyyaml`. Missing tokens come from the run config's
`cleaning_rules.missing_value_tokens` plus `missingness.missing_tokens`
(empty cells and whitespace always count as missing). Personal columns come
from `missingness.personal_columns` or the run config's
`security.personal_data_columns`, followed through the schema module's
`column_map.csv`; their values are never written to the logs.

## Rules

| Rule | What happens | Action |
|---|---|---|
| `M2_SAME_ENTITY` | The cell is missing. Other rows with the same filled `match_on` values all give the same value (ignoring case and spaces), so it is copied. | imputed, HIGH |
| `M3_KEY_MISSING` | A `match_on` value is missing on this row | flagged, left missing |
| `M3_NO_SOURCE` | No other row of the same entity has a value | flagged, left missing |
| `M3_CONFLICTING_SOURCES` | Rows of the same entity disagree | flagged, left missing |

Existing values are never changed. Set `flag_unresolved: false` to keep the
unresolved cells out of `changes.csv`; they are still listed in
`needs_review.csv`.

## Outputs

- Filled workbook: `<data folder>/processed/<input stem>_missingness_<timestamp>.xlsx`.
  - Filled cells are highlighted blue.
  - Each configured column gets an indicator column `<column>_imputed`
    (true or false), so analysts can exclude imputed values.
  - Rows and their order are unchanged.
- In `<run dir>/05-missingness/`: `changes.csv` (shared C2 format; for
  personal columns `new_value` reads `(filled from <row_id>)` instead of the
  value), `needs_review.csv` (one row per value left missing, with `row_id,
  table, column, rule, reason`), `imputation_report.md` (missing before and
  after, and filled, per column), the config copy and `run_command.txt`.

The report ends with a **verification re-read from the saved file**: same
row count, and no existing value overwritten. The input is never edited; the
run exits with code 2 if the input changed, the verification fails, or a
fingerprint (C1) no longer matches.

## Rules for the agent

- Never estimate a value (no mean, mode, model or guess). If the data do not
  give one answer, leave it missing.
- Do not show names or other personal values in chat.
- In the report to the user, say how many values were filled and how many
  stay missing, and remind them about the `_imputed` columns.
