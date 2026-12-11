---
name: linelist-cleaning-pipeline
description: Runs the whole data-cleaning pipeline on an outbreak dataset (line list, contacts, surveys and related tables) by executing the cleaning skills in order, namely input-validation, data-profiling, schema-standardisation, geolocation-validation, date-cleaning, linelist-deduplication, missing-value-imputation and data-anonymisation, passing each stage's output to the next. Then checks consistency and reconciles the totals, and produces one clean dataset, one combined cleaning log, a list of unresolved issues and a pipeline report. Skips stages whose skill is not installed and says so. Use when the user asks to clean, process or prepare a line list or outbreak dataset end to end, or to run the cleaning pipeline.
---

# Line-list cleaning pipeline

Runs the cleaning skills **in order** and hands each one's output to the
next. It adds the final checks that no single skill owns: consistency
between fields and between tables, reconciliation with expected totals, and
the list of what could not be resolved.

The pipeline never cleans values itself. Each stage's skill does that. The
pipeline decides the order, passes the data on, keeps the shared record,
and stops when a stage fails.

It is generic. Nothing about a particular disease, country, year or dataset
is written here. Context comes from the user, the run config and the data.

## Inputs
- Required: the data. This is one or more files (`.xlsx`, `.csv`), with its
  dictionary if there is one (a sheet in the workbook or a separate file).
- Optional:
  - Reference files: boundaries (`.geojson`) or lists of valid place names.
  - A `run_config.yaml` from the user, as in
    `input-validation/references/run_config_template.yaml`, for example
    with the extract date, expected totals or sharing level.
  - **Stages to run**: by default, all available. The user can ask to
    skip stages, run only some, or resume from a stage.
  - **Shareable version**: whether to finish with `data-anonymisation`, and
    at which sharing level. The default is no. The clean dataset is then
    for the data-management team only.

## Tools and resources
- The stage skills, each in `.agents/skills/<name>/`. Follow each stage's
  own `SKILL.md`, and use its bundled script when it has one.
- **Bundled script**: [scripts/pipeline_checks.py](scripts/pipeline_checks.py)
  carries out stage 8 and writes all the final outputs (steps 5, 6 and 8).
  Run it from the project root:
  ```
  python .agents/skills/linelist-cleaning-pipeline/scripts/pipeline_checks.py --scenario <scenario folder>
  ```
  It reads the outputs of stages 1–2, the `changes.csv` of every cleaning
  stage that ran, `pipeline_state.json` and the confirmed checks file. It
  refuses to run if the checks are not confirmed.
- [references/checks_template.yaml](references/checks_template.yaml): the
  format of `pipeline_checks.yaml` (date order, fields that go together,
  values that require another field, ages, expected totals).
- Python 3 with `pandas`, `openpyxl` and `pyyaml`. Save any other script
  written for the pipeline's own steps in `<scenario folder>/cleaned/`.

## File locations
Every result and output of the pipeline goes in a folder named
**`cleaned`** inside the scenario folder.
- **Scenario folder**: the nearest folder above the input data whose name
  is, or starts with, `data-scenario`. For
  `data-scenario-A/raw/outbreak_data.xlsx` it is `data-scenario-A/`. If no
  such folder exists, use the folder holding the input data instead, or
  its parent if that folder is named `raw`, `processed`, `input`,
  `original` or `source`.
- **Output folder**: `<scenario folder>/cleaned/`. Create it if it does
  not exist.
  - The final results (the clean dataset, the cleaning log, the unresolved
    issues, the report and the state file) go **directly** in `cleaned/`.
  - Each stage writes to its own subfolder, `cleaned/<stage-skill>/`, or
    to a timestamped run folder inside it
    (`cleaned/<stage-skill>/<yyyyMMdd_HHmmss>/`) so earlier runs are kept.
    Record the exact data file in `pipeline_state.json`; the stage's
    `changes.csv` is read from the same folder.
    - For stages with a bundled script, pass
      `--out-root <scenario folder>/cleaned` to it.
    - For stages without a script, tell the stage to use that folder.

    This way every stage agrees with the pipeline on where files go.
- **Keys and secrets**: only in `<scenario folder>/secure/`, never inside
  `cleaned/`. Pass `--secure-dir <scenario folder>/secure` to
  `data-anonymisation`.
- Never write into the folder holding the input data, or into another
  version of it (for example `raw/` or `processed/`).

Layout for `data-scenario-A/raw/`:
```
data-scenario-A/
├── raw/                          input, never changed
├── secure/                       keys and secrets (git-ignored)
└── cleaned/
    ├── <input name>_clean.xlsx   final clean dataset
    ├── cleaning_log.csv
    ├── unresolved_issues.csv
    ├── pipeline_report.md
    ├── pipeline_state.json
    ├── input-validation/         stage outputs
    ├── data-profiling/
    ├── schema-standardization/
    ├── geolocation-validation/
    ├── date-cleaning/
    ├── linelist-deduplication/
    ├── missing-value-imputation/
    └── data-anonymisation/       only if a shareable copy was asked for
```

## Stages

| # | Stage skill | Input | Hands on | If the skill is missing |
|---|---|---|---|---|
| 1 | `input-validation` | raw files | `run_config.yaml`, `manifest.json` | **STOP**: the pipeline cannot run without it |
| 2 | `data-profiling` | raw files and stage 1 | `issues.csv`, each issue routed to a stage | Continue; note that issues were not routed |
| 3 | `schema-standardisation` | raw data | data with standard column names, types and categories; a column-name map | Skip; its issues stay unresolved |
| 4 | `geolocation-validation` | stage 3 data | data with checked place names | Skip; its issues stay unresolved |
| 5 | `date-cleaning` | stage 4 data | data with parsed and checked dates | Skip; its issues stay unresolved |
| 6 | `linelist-deduplication` | stage 5 data | data without duplicates; a file of the removed rows | Skip; its issues stay unresolved |
| 7 | `missing-value-imputation` | stage 6 data | data with imputed values marked as imputed | Skip; missing values are reported, not filled |
| 8 | consistency and reconciliation | stage 7 data | the pipeline's own step (below) | always runs |
| 9 | `data-anonymisation` | stage 8 data | a shareable copy | Only if asked; STOP if asked but missing |

The order matters:
- Names and categories must be standard before places are checked.
- Places and dates must be clean before duplicates are looked for, because
  copies of the same record often differ only by spelling or format.
- Imputation comes after deduplication, so duplicate records do not distort
  the values used to fill the gaps, and after date cleaning, so intervals
  between dates can be used.
- The consistency checks come after imputation, so imputed values are
  checked too.
- Anonymisation comes last, so the same person gets the same code
  everywhere.

## Contract between stages
Every cleaning stage (3–7) must:
- Read the **current dataset**, the path in `pipeline_state.json`, never the
  raw file. Stage 3 is the exception: it reads the raw file.
- Write its cleaned data to its own folder, keeping the same tables and the
  same file format, and never overwrite the stage before.
- Keep the `row_id` of every row (`{table}:{spreadsheet row}` of the raw
  file) in a column named `row_id`, so every change can be traced back to
  the original row. Stage 3 adds this column.
- Write `changes.csv` in the shared log format: `row_id`, `table`,
  `column`, `old_value`, `new_value`, `action` (`fixed`, `flagged`,
  `removed` or `imputed`), `rule`, `skill`. Extra columns (for example
  `confidence`, `explanation`, `cleaned_at`) are allowed and kept.
- List what it could not resolve in its `changes.csv` with
  `action = flagged`. It never guesses.
- `schema-standardisation` (installed as `schema-standardization`; in the
  pipeline use its stage-3 script `standardize_schema.py`, not the
  standalone one) also writes `column_map.csv` (`table, old_name,
  new_name`) next to its output. `run_config.yaml` keeps describing the raw
  input; the stage 8 script and the stages that read personal-data columns
  translate through `column_map.csv`. Draft the configs of stages 4–9 and
  the checks with the **new** column names and codes.
- `missing-value-imputation` also keeps imputed values recognisable in the
  data itself. It adds an indicator column `<column>_imputed` (true or
  false) for every column it fills, so analysts can exclude imputed values.
  It never fills identifiers, names, or columns where a blank has a meaning
  given in the dictionary (for example "blank means pending" or "blank
  until tested").

If a stage skill does not follow the contract (for example it writes no
`changes.csv`), record that in the pipeline report and continue.

## Instructions
1. **Set up.**
   - Work out the scenario folder (see File locations) and create
     `<scenario folder>/cleaned/`.
   - Check which stage skills are installed (`.agents/skills/<name>/SKILL.md`;
     the `-ization` spelling also counts, e.g. `schema-standardization`).
   - Read each installed stage's `SKILL.md` and check, **before** running
     it, that it can work as that stage: it writes one data file with the
     same tables and file format, keeps or adds `row_id`, writes
     `changes.csv`, and does not do the work of a later stage (for example
     removing rows, dropping names or pseudonymising before stage 6). A
     skill that cleans everything in one go breaks the later stages and the
     row reconciliation: list it as skipped with the reason "does not
     follow the stage contract", and say so to the user.
   - Draft `<scenario folder>/cleaned/pipeline_checks.yaml` from the data
     dictionary, following the template. Include:
     - the date order (which dates must not go backwards);
     - fields that should go together (for example an outcome and its
       date);
     - values that require another field (for example a classification
       that requires a test date);
     - the age columns;
     - expected totals, only if the user gave them.

     Use the column names the checks will run on: after
     `schema-standardisation` these are the new names. If that stage is not
     installed, they are the raw names.
   - List for the user, in **one** message:
     - the stages that will run and the ones that will be skipped;
     - the extract date, if not given;
     - whether missing values should be imputed (only if
       `missing-value-imputation` is installed). The default is no, in
       which case missing values are only reported;
     - whether a shareable version is wanted;
     - the drafted checks, for confirmation.

     Ask everything in that single message, then go on. Set
     `confirmed_by_user: true` in the checks file only after the user
     confirms. No later step asks the user anything, except the
     confirmations that the stage skills themselves require.
   - If `pipeline_state.json` already exists and the user asks to resume,
     continue from the first stage not marked `done`.
2. **Run stage 1, `input-validation`.** On **STOP**, stop the pipeline and
   pass its reason to the user. On **WARN**, continue, and carry the
   warnings into the pipeline report.
3. **Run stage 2, `data-profiling`.** Read `issues.csv`. Count the issues
   routed to each stage. For stages that are not installed, copy their
   issues into the unresolved list now.
4. **Run stages 3–7, in order.** Skip stage 7 if the user did not want
   imputation. For each stage:
   - Tell the stage skill which dataset to read (the current dataset) and
     which issues were routed to it.
   - Follow its `SKILL.md`, including any confirmation it asks the user
     for.
   - Check the contract: there is a data file, `changes.csv`, and every
     `row_id` that was not removed is still present.
   - Record the stage in `pipeline_state.json`, under `stages`, as
     `{"skill": <name>, "status": "done" | "skipped" | "failed", "output":
     <path of its data file>, "reason": <if skipped or failed>}`. The
     bundled script adds the fingerprints and row counts.
   - Update the current dataset.
   - If a stage fails, stop and report which stage failed and why. Do not
     run later stages on half-cleaned data.
5. **Stage 8: check consistency and reconcile** the current dataset by
   running the bundled script. Each finding is `flagged`, never fixed. It
   checks:
   - **Date order**, from the confirmed checks file. It counts the records
     where a later event is dated before an earlier one.
   - **Fields that go together** and **values that require another
     field**, from the checks file. It counts the records that have one
     without the other.
   - **Ranges**: ages within `cleaning_rules.age_range`. No event date after
     the extract date or outside the study period, if one was given.
   - **Links between tables**: for each `link_keys` pair, the share of values
     found in the other table, before cleaning (from profiling) and after.
     Report whether cleaning improved it.
   - **Expected totals**: if the user gave them, compare record counts and
     counts per category. Report each difference. Never change data to make
     the numbers match.
   - **Rows through the pipeline**: rows in and out per stage. Every removed
     row must appear in a `changes.csv` with `action = removed`.
6. **Write the clean dataset**, but **only if at least one cleaning stage
   (3–7) ran**. The bundled script copies the current dataset to
   `<scenario folder>/cleaned/<input name>_clean.<ext>`.
   - If no cleaning stage ran, no `_clean` file is written. A copy of the
     raw data under a "clean" name would mislead. The report says so at
     the top.
   - If some stages were skipped, the report says the file is only partly
     clean.
   - If the input workbook had a dictionary sheet, update it to the final
     column names.
7. **Stage 9, `data-anonymisation`**, only if the user asked for a
   shareable version. Run it on the clean dataset, following its own
   confirmation step, with `--out-root <scenario folder>/cleaned` and
   `--secure-dir <scenario folder>/secure`. Then record it in
   `pipeline_state.json` (`{"skill": "data-anonymisation", "status":
   "done", "output": <path of the anonymised file>}`) and run the stage 8
   script again, so the pipeline report and state include stage 9.
8. **Write the outputs** (below) and finish with a short summary to the
   user: the stages run and skipped, the rows in and out, the number of
   changes by stage, the number of unresolved issues, and the most
   important points for a person to review.

## Outputs
Directly in `<scenario folder>/cleaned/` (for example
`data-scenario-A/cleaned/`), next to the stage subfolders:
- `<input name>_clean.<ext>`: the clean dataset, for the data-management
  team. It is only written if at least one cleaning stage ran. It still contains personal data unless stage 9 ran; the shareable
  copy is then in `cleaned/data-anonymisation/`.
- `cleaning_log.csv`: all stages' `changes.csv` files combined, in the
  shared format, in stage order.
- `unresolved_issues.csv`, with the columns `row_id`, `table`, `column`,
  `issue`, `source` (stage or check) and `suggested_action`. It holds:
  - the flagged changes,
  - the issues from stages that did not run, one row per record, taken
    from profiling's `issue_rows.csv`,
  - the stage 8 findings.

  This is the record of what could not be resolved.
- `pipeline_state.json`: the stages, their status, output paths,
  fingerprints and row counts. Used to resume.
- `pipeline_checks.yaml`: the checks confirmed by the user for stage 8.
- `run_command.txt`: the exact command used for stage 8 and the final
  outputs.
- `pipeline_report.md`, which gives:
  - the inputs and the extract date,
  - a table of stages (status, rows in and out, changes and flags),
  - the input-validation warnings,
  - the stage 8 results (date order, pairs, ranges, links before and
    after, totals against expected),
  - the unresolved issues by type,
  - the assumptions made, and what a person must review before the data
    is used.

  It contains no values from personal-data columns.

## Success criteria
- Every installed stage ran in order, or the report says why it did not.
  Skipped stages are listed with the number of issues left unresolved.
- Every change from the raw file to the clean dataset can be traced
  through `cleaning_log.csv` by `row_id`. The row counts in the report add
  up.
- Every issue in profiling's `issues.csv` ends up either fixed (in the log)
  or in `unresolved_issues.csv`.
- If expected totals were given, the report compares them and explains
  each difference. No data were changed to force a match.
- The raw input files are unchanged: their fingerprints match
  `manifest.json`.
- No personal-data values appear in the report or the unresolved-issues
  file.

## Limitations and human review
- The pipeline is only as good as its stages. If a stage is skipped, the
  dataset is only partly clean. The report must make this obvious at the
  top.
- Consistency rules inferred from the dictionary are suggestions. A person
  confirms the date order and the pairs before the results are relied on.
- Duplicates removed and values changed should be spot-checked by a
  person, using the `row_id`s in the log, before analyses depend on them.
- The clean dataset holds personal data. Store it in the output folder
  only, and do not share it outside the data-management team unless it
  has been anonymised.
