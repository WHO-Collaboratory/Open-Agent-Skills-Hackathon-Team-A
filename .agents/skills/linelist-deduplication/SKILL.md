---
name: linelist-deduplication
description: Removes exact duplicate records from a line list or any table with a record ID, and flags IDs that need a person to decide (one ID with conflicting names, one ID on several different rows, the same record under two IDs). Writes a new time-stamped deduplicated workbook, the removed rows so any removal can be undone, a review file, a change log in the pipeline's shared format and a report. Use when the user asks to deduplicate, find duplicate cases or check repeated IDs, or as stage 6 of linelist-cleaning-pipeline. Can run audit-only.
---

# Linelist deduplication

Answers: **which rows are the same record entered twice, and which IDs need
a person to decide?** Only exact copies are removed. Everything else is
flagged and left in the data.

The skill is generic. The table, ID column, match columns and conflict
columns come from a config confirmed by the user, never from a scenario
README.

Based on the `Data-Deduplication` draft by Hanran, rewritten with a bundled
Python script so it follows the pipeline contract.

## Inputs

- **Data file** (`.xlsx`): the raw workbook, or the stage 5 output when run
  inside `linelist-cleaning-pipeline`. Run it after date cleaning so that the
  same date written in two formats compares equal.
- **Config** (`dedup_config.yaml`), from
  `references/dedup_config_template.yaml`. Required. The script stops unless
  `confirmed_by_user: true`.
- Optional: `<out root>/input-validation/run_config.yaml` for the missing
  value tokens. Missing tokens count as blank.

## Setup: draft the config, then ask once

1. Take the ID column of each table from `run_config.yaml` (`id_columns`)
   and the duplicate-key hints from `duplicate_keys`.
2. Choose the `match_columns`: the ID plus the fields that define the
   record (name, key dates, facility, outcome). Leave out fields that change
   legitimately between updates.
3. Set `conflict_columns`: a field that must be the same for one ID,
   usually the name.
4. Set `numeric_id: true` only if the IDs are numbers, so that `004809`,
   `4809.0` and `4809` count as the same ID.
5. Show the draft in one message and ask the user to confirm or correct it.
   Then set `confirmed_by_user: true`. Never confirm it yourself.

## Run

```bash
python .agents/skills/linelist-deduplication/scripts/deduplicate.py \
  --input <data file> --config <dedup_config.yaml> \
  --out-root <scenario folder>/cleaned
```

`--out-root` defaults to the nearest `cleaned/` folder, else
`<data-scenario folder>/cleaned/`, else `<data root>/cleaned/`. Needs
`openpyxl` and `pyyaml`.

## Rules

Text is compared after trimming spaces and ignoring case (`normalise_text`).
A number and the same digits stored as text are equal.

| Rule | What happens | Action |
|---|---|---|
| `D1_EXACT_DUPLICATE` | Rows with a filled ID that agree on every match column. The first row is kept; the later copies are removed. | removed |
| `D2_ID_CONFLICT` | One ID with more than one distinct value of a conflict column (e.g. two names). Possible ID reuse. | flagged |
| `D3_ID_REPEATED` | One ID on several rows that are not exact copies, with no conflict. Possible update, repeat episode or entry error. | flagged |
| `D4_SAME_RECORD_DIFFERENT_ID` | Rows identical on every other match column (conflict columns filled) but with different IDs. The note says if the IDs differ by one character or two swapped characters. | flagged, never removed |

Rows without an ID are never removed.

## Outputs

A new folder per run, `<out root>/linelist-deduplication/<yyyyMMdd_HHmmss>/`:

- `<input name>.xlsx`: the copies are removed; the rows keep their original
  order; other sheets are untouched.
- `removed_rows.csv`: every removed row in full, with `removed_row_id` and
  `kept_row_id`, so any removal can be undone. **It contains personal
  data**, like the workbook.
- `needs_review.csv`: `row_id, table, column, rule, group, group_rows,
  reason` for every D2–D4 group. Values are not repeated here.
- `changes.csv`: `row_id, table, column, old_value, new_value, action, rule,
  skill` plus `confidence, explanation, cleaned_at`. A removed row has
  `action = removed` and `new_value = duplicate of <kept row_id>`.
- `dedup_report.md`: counts per table, plus a verification re-read from the
  saved file:
  - rows in = rows out + rows removed;
  - the removed rows are no longer in the data;
  - every removed row is logged.
- `dedup_config.yaml` (the copy used) and `run_command.txt`.

The input is never edited. The run exits with code 2 if the input changed
or a verification check fails.

## In the pipeline

Stage 6 of `linelist-cleaning-pipeline`: the input is the stage 5 output,
and the output is the workbook above. Record it in `pipeline_state.json` as
`{"skill": "linelist-deduplication", "status": "done", "output": "<run folder>/<input name>.xlsx"}`.
The pipeline checks that every row that disappeared is logged as `removed`.

## Rules for the agent

- Never merge rows or change an ID. D2–D4 go to a person.
- Do not show names or other personal values in chat. Point to the row_ids
  in `needs_review.csv`.
- Keep `removed_rows.csv` inside `cleaned/`, which git ignores; never commit it.
