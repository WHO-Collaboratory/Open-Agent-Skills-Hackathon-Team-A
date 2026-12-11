# Contract C2 — the shared change log

One format for **every change any skill makes to data** in this project.
`clean-linelist` owns this contract; `anonymise-data` uses the same action
vocabulary but logs per column (see below). Downstream skills never write a
change log of their own invention.

## Files

- Per module: `<run dir>/<NN-module>/changes.csv`
  (`<run dir>` = `outputs/data-management/cleaning/<yyyyMMdd_HHmmss>/`).
- Combined, in module order: `<run dir>/changes.csv`, written by
  `run_pipeline_checks.py`.
- `anonymise-data` logs per **column**, not per row: its
  `transformation_log.csv` (`table`, `column`, `class`, `action`, `detail`,
  `rows_affected`) uses this contract's action vocabulary — `pseudonymised`,
  `suppressed` (its `dropped` means a whole column suppressed),
  `generalised`, plus `kept` for unchanged columns — and never writes cell
  values. Row-level old/new logging of identifiers would itself be a leak,
  so this column-level form is the one sanctioned deviation from the
  row-level format.

## Columns

| Column | Content |
|---|---|
| `row_id` | `{table}:{spreadsheet row of the raw file}` (e.g. `Linelist:214`). Header changes use `{table}:header`; boundary-file findings use the area name, with `boundaries` as `table`. The `row_id` column the schema module adds to every data sheet keeps this traceable through the whole chain. |
| `table` | Sheet (table) name. |
| `column` | Column concerned, using the name **current at that module** (standard names from the schema module onwards). A change touching several columns lists them comma-separated. |
| `old_value` | The value before the change (masked for personal columns, see below). Empty for flags that change nothing. |
| `new_value` | The value after (masked for personal columns). For a removed row: `duplicate of <kept row_id>`. For proposals in audit mode: `(proposed) <value>`. |
| `action` | One of the **single documented enum** below. |
| `rule` | The module rule that produced the entry (`S1_COLUMN_RENAMED`, `GEO_NAME_FUZZY`, `R2_YEAR_TYPO`, `D1_EXACT_DUPLICATE`, `M2_SAME_ENTITY`, …). |
| `module` | Which module (or skill) wrote the entry: `schema`, `places`, `dates`, `duplicates`, `missingness`, `checks`, `anonymise`. |
| `confidence` | `HIGH`, `MEDIUM` or empty (flags). Every MEDIUM change needs a person's review. |
| `explanation` | One sentence saying why, with no personal values. |
| `cleaned_at` | ISO 8601 timestamp of the module run (the shared timestamp column). |

Extra columns are allowed and kept; the eleven above are required, in this
order, for every writer.

## The action enum

| `action` | Meaning | Written by |
|---|---|---|
| `fixed` | A value was changed (including a blanked cell, whose original stays in `old_value`). | schema, places, dates |
| `flagged` | Nothing changed; a person must decide. Also used for every proposal in audit mode. | all modules, checks |
| `removed` | A whole row was removed (exact duplicate only; the full row is in `removed_rows.csv` so it can be undone). | duplicates |
| `imputed` | A missing value was filled by copying from agreeing rows of the same entity (marked in `<column>_imputed`). | missingness |
| `pseudonymised` | An identifier was replaced by a pseudonym (key kept in the secure folder). | anonymise-data |
| `suppressed` | A value or column was removed for sharing. | anonymise-data |
| `generalised` | A value was coarsened for sharing (e.g. age to an age band). | anonymise-data |

No other value is permitted. A reader may rely on: every row that disappears
from the data has a `removed` entry; every filled blank has an `imputed`
entry; everything not `flagged` was applied under a user-confirmed config.

## Personal values are masked

Values of personal-data columns (the run config's
`security.personal_data_columns`, followed through the schema module's
`column_map.csv`) are **never written** to `changes.csv`, any report, the
unresolved-issues list, or chat. The log writes a placeholder instead, e.g.
`new_value = (filled from Linelist:87)`. The only files that hold personal
values are the workbooks themselves and `removed_rows.csv`, which live in the
data folder (git-ignored), never under `outputs/`.
