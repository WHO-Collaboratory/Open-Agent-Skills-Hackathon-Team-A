# Module 4 — duplicates

Answers: **which rows are the same record entered twice, and which IDs need a
person to decide?** Only exact copies are removed. Everything else is flagged
and left in the data. The table, ID column, match columns and conflict
columns come from the user-confirmed `duplicates:` section of the single
cleaning config, never from a scenario README. (Based on the
`Data-Deduplication` draft by Hanran.)

Runs **after** the dates module, so that the same date written in two
formats compares equal, and after the places and schema modules, because
copies of the same record often differ only by spelling or format.

## Drafting the config section

1. Take the ID column of each table from the run config (`id_columns` in
   `data.tables`) and the duplicate-key hints from
   `cleaning_rules.duplicate_keys`.
2. Choose the `match_columns`: the ID plus the fields that define the record
   (name, key dates, facility, outcome). Leave out fields that change
   legitimately between updates. Use the **new** column names from the
   schema module's `column_map.csv`.
3. Set `conflict_columns`: a field that must be the same for one ID, usually
   the name.
4. Set `numeric_id: true` only if the IDs are numbers, so that `004809`,
   `4809.0` and `4809` count as the same ID.

## Run

```bash
python .agents/skills/clean-linelist/scripts/deduplicate.py \
  --input <module 3 output> --config <cleaning_config.yaml> \
  --run-dir outputs/data-management/cleaning/<timestamp>
```

Needs `openpyxl` and `pyyaml`. Missing-value tokens come from the run
config's `cleaning_rules.missing_value_tokens` plus `duplicates.missing_tokens`.

## Rules

Text is compared after trimming spaces and ignoring case (`normalise_text`).
A number and the same digits stored as text are equal.

| Rule | What happens | Action |
|---|---|---|
| `D1_EXACT_DUPLICATE` | Rows with a filled ID that agree on every match column. The first row is kept; the later copies are removed. | removed |
| `D2_ID_CONFLICT` | One ID with more than one distinct value of a conflict column (e.g. two names). Possible ID reuse. | flagged |
| `D3_ID_REPEATED` | One ID on several rows that are not exact copies, with no conflict. Possible update, repeat episode or entry error. | flagged |
| `D4_SAME_RECORD_DIFFERENT_ID` | Rows identical on every other match column (conflict columns filled) but with different IDs. The note says if the IDs differ by one character or two swapped characters. | flagged, never removed |

**Rows without an ID are never removed.**

## Outputs

- Deduplicated workbook: `<data folder>/processed/<input stem>_duplicates_<timestamp>.xlsx`
  — the copies are removed; the rows keep their original order; other
  sheets are untouched.
- `<data folder>/processed/<input stem>_removed_rows_<timestamp>.csv`: every
  removed row in full, with `removed_row_id` and `kept_row_id`, so **any
  removal can be undone**. It contains personal data, like the workbook, so
  it stays with the data (git-ignored), never under `outputs/`.
- In `<run dir>/04-duplicates/`:
  - `needs_review.csv`: `row_id, table, column, rule, group, group_rows,
    reason` for every D2–D4 group. Values are not repeated here.
  - `changes.csv` (shared C2 format): a removed row has `action = removed`
    and `new_value = duplicate of <kept row_id>`.
  - `dedup_report.md`, the config copy and `run_command.txt`.

The report ends with a **verification re-read from the saved file**:
- rows in = rows out + rows removed;
- the removed rows are no longer in the data;
- every removed row is logged.

The input is never edited. The run exits with code 2 if the input changed,
a verification check fails, or a fingerprint (C1) no longer matches.

## Rules for the agent

- Never merge rows or change an ID. D2–D4 go to a person.
- Do not show names or other personal values in chat. Point to the row_ids
  in `needs_review.csv`.
- The removed-rows file has the same sensitivity as the data; never commit it.
- Near-duplicates with typos in names or dates are not searched for; say so
  if the user expects it.
