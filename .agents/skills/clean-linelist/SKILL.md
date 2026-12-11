---
name: clean-linelist
description: Cleans an outbreak dataset (line list, contacts, surveys and related tables) end to end through five ordered modules — schema, places, dates, duplicates, missingness — behind one confirmed config, writing one shared change log, a timestamped chain of cleaned workbooks and a final reconciliation of totals. Use when the user asks to clean, process or prepare a line list or outbreak dataset end to end, to run the cleaning pipeline, or for any single module's job — standardise the schema, columns, categories or IDs; validate places, place names, coordinates or boundaries; fix, clean, check or audit dates; deduplicate or find duplicate records or repeated IDs; fill or complete missing values. A single-module request runs that module alone, still under the shared config and log.
compatibility: Python (openpyxl, pyyaml, pandas; rapidfuzz optional)
---

# Clean linelist

The cleaning engine (stage 1 of the analysis workflow). Five ordered modules
behind **one confirmed config**, **one change-log format (contract C2)**, one
timestamped output chain and one final reconciliation of totals. Upstream,
`data-intake` fingerprints the inputs (contract C1) and proposes this skill's
config; downstream, `anonymise-data` is the sharing gate. Together they
publish **contract C3** — the analysis-ready dataset. **Downstream skills
never re-clean C3 data**: no re-deduplication, date repair or place matching
after this skill.

The skill is generic: every table, column, window and threshold comes from
the config the user confirms, never from a scenario README.

## The five modules (fixed order)

1. **schema** — columns, category codes, ages-with-units and ID formats
   mapped to the data dictionary and standards; adds `row_id`; writes
   `column_map.csv`. Never removes rows, never drops or pseudonymises
   columns, never touches dates or place names.
   → [references/modules/01-schema.md](references/modules/01-schema.md)
2. **places** — place names standardised to the boundary GeoJSON's names,
   coordinates checked (certain lat/lon swaps fixed; mismatched points
   flagged, never moved), the boundary file itself checked. Confirm-first
   loop: fuzzy matches are MEDIUM until the user confirms them as aliases.
   → [references/modules/02-places.md](references/modules/02-places.md)
3. **dates** — mixed formats become real dates (month names multilingual per
   the run config's `data_languages`), year typos corrected inside the valid
   window, one proven swap pair, everything else flagged under evidence
   rules R1–R4. Never invents a date.
   → [references/modules/03-dates.md](references/modules/03-dates.md)
4. **duplicates** — exact copies removed (undoable via the removed-rows
   file); conflicting or repeated IDs flagged, never merged; rows without an
   ID never removed.
   → [references/modules/04-duplicates.md](references/modules/04-duplicates.md)
5. **missingness** *(optional, off by default)* — missing values filled only
   by copying from agreeing rows of the same entity, marked in
   `<column>_imputed`; never estimated.
   → [references/modules/05-missingness.md](references/modules/05-missingness.md)

## One config, one confirmation

1. Read `data-intake`'s outputs: `run_config.yaml` (C1), the profiling files
   and its **proposed cleaning config** (each suspected issue routed to a
   module).
2. Draft the single `cleaning_config.yaml` from
   [references/cleaning_config_template.yaml](references/cleaning_config_template.yaml):
   a `run:` section (input workbook, run_config path, data folder, output
   root, which modules run) plus one section per module and the final
   `checks:`. Module sections 2–5 and the checks use the **new** column
   names the schema section will produce.
3. Show the whole draft in **one** message — modules to run (missingness
   only if the user wants imputation), the window, the checks — and ask the
   user to confirm or correct it. Then set `confirmed_by_user: true`.
   **Never confirm it yourself.** Every script stops without the gate. No
   later step asks anything, except the places module's alias loop.

## Run

Create one run folder and pass it to every module, each reading the previous
module's output (the schema module reads the raw workbook):

```bash
RUN=outputs/data-management/cleaning/$(date +%Y%m%d_%H%M%S)
python .agents/skills/clean-linelist/scripts/standardize_schema.py   --input <raw workbook> --config cleaning_config.yaml --run-dir $RUN
python .agents/skills/clean-linelist/scripts/validate_geolocation.py --input <module 1 output> --config cleaning_config.yaml --run-dir $RUN
python .agents/skills/clean-linelist/scripts/clean_dates.py          --input <module 2 output> --config cleaning_config.yaml --run-dir $RUN
python .agents/skills/clean-linelist/scripts/deduplicate.py          --input <module 3 output> --config cleaning_config.yaml --run-dir $RUN
python .agents/skills/clean-linelist/scripts/impute_missing.py       --input <module 4 output> --config cleaning_config.yaml --run-dir $RUN   # only if asked
python .agents/skills/clean-linelist/scripts/run_pipeline_checks.py  --config cleaning_config.yaml --run-dir $RUN
```

Each module verifies the inputs against the C1 fingerprints **before
running**, checks its `--input` is the previous module's recorded output,
records its own input/output SHA-256 in `cleaning_state.json` **after
running**, and exits 2 on any mismatch or failed verification re-read. If a
module fails, stop: never run later modules on half-cleaned data. Set
`audit_only: true` to see every proposed change without changing anything.

**Module-only invocation** ("just fix the dates"): run that one module with
a fresh `--run-dir`, the relevant config section confirmed, and
`run.modules` listing only it — it still writes the shared `changes.csv`
format and state file, and `run_pipeline_checks.py` still produces the
combined log, report and reconciliation for that run.

## Outputs (contract C3)

- Cleaned workbooks, timestamped, in the data folder's `processed/` next to
  `raw/`: one per module and the final
  `<input stem>_clean_<timestamp>.xlsx` (plus the duplicates module's
  removed-rows file — personal data stays with the data). Raw is never
  edited.
- In `outputs/data-management/cleaning/<timestamp>/`: the combined
  `changes.csv` (C2 — see
  [references/change-log.md](references/change-log.md)),
  `unresolved_issues.csv` (`row_id, table, column, issue, source,
  suggested_action`), per-module logs and reports in `01-schema/` …
  `05-missingness/`, `cleaning_state.json` and `cleaning_report.md`.
- The dictionary sheet updated to the final column names (schema module).
- A shareable copy only via `anonymise-data`, run on the clean workbook —
  this skill never pseudonymises.

**Reconciliation** (`run_pipeline_checks.py`): date order, fields that go
together, conditional fields, age and extract-date ranges, link keys before
vs after cleaning, and expected totals **only if the user gave them** —
differences are reported, never forced to match. Rows are reconciled through
the chain: rows in = rows out + rows logged `removed`, for every module.

## Success criteria

- Every selected module ran in order, or the report says why it did not.
- Every change from raw to clean is traceable in `changes.csv` by `row_id`;
  the row counts add up; every flagged item is in `unresolved_issues.csv`.
- The raw files are unchanged and still match the C1 fingerprints.
- No personal-data values in any log, report or chat message.

## Limitations and human review

- A skipped module leaves the dataset partly clean; the report says so at
  the top. Flagged items (unknown places, order violations, D2–D4 ID groups,
  unresolved missing values) need a person — this skill never guesses.
- MEDIUM-confidence changes (fuzzy place names, year corrections, swaps) and
  every blanked cell must be spot-checked against source records by
  `row_id` before analyses depend on them.
- The clean workbook still holds personal data: keep it in the data folder,
  out of version control, and share nothing before `anonymise-data` has run.
