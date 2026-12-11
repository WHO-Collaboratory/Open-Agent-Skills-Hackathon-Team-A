---
name: data-intake
description: "One read-only intake pass over a delivered dataset: collects the run context into run_config.yaml, checks every file against the data dictionary and boundary GeoJSON, fingerprints the inputs (SHA-256), profiles every table and column, delivers an analysis-readiness verdict and proposes the cleaning config for clean-linelist. Use when the user asks to validate, check or inspect input files, to profile, explore, describe or assess the quality of a dataset, asks what is in the data or whether it is ready for analysis, or before cleaning or anonymising a new dataset. Changes nothing."
compatibility: Python 3 with pandas, openpyxl, pyyaml, rapidfuzz
---

# Data intake

The first gate of the data chain: one read-only pass that answers **can the
cleaning start, with what, and safely?** (phase 1), **what is in the data
and what looks wrong?** (phase 2), and **what should `clean-linelist` be
configured to fix?** (phase 3). It never changes, fixes or copies data
values; fixing belongs to `clean-linelist`, sharing to `anonymise-data`.

The skill is generic: no disease, country, year or dataset name is written
into it. Those details enter as run parameters, each recorded with its
source (`user`, `inferred` or `default`).

## Inputs
- Required: one or more data files (`.xlsx`, `.xls`, `.csv`, `.tsv`). A
  workbook may hold several tables, one per sheet.
- Optional: a data dictionary (a sheet or file named like *dictionary*,
  *codebook*, *metadata*); a boundary GeoJSON; a user-filled
  `run_config.yaml` following
  [references/run_config_template.yaml](references/run_config_template.yaml);
  expected totals or a briefing with reference facts.

## Tools and resources
- [scripts/validate_inputs.py](scripts/validate_inputs.py) runs phase 1 and
  writes the run folder. From the project root:
  `python .agents/skills/data-intake/scripts/validate_inputs.py <files> [--extract-date YYYY-MM-DD] [--out-root DIR]`
- [scripts/profile_data.py](scripts/profile_data.py) runs phase 2's
  measurements into the same run folder:
  `python .agents/skills/data-intake/scripts/profile_data.py [--intake-dir DIR]`
  It **stops if phase 1's `manifest.json` is absent or any input's SHA-256
  has changed**: run phase 1 first; never profile unvalidated files.
- If a script cannot handle an input (unusual layout), do the steps by hand
  per [references/profiling.md](references/profiling.md); save any script
  you write in the run folder. Every table is read with all values as text,
  so nothing is converted or lost while checking.

## File locations and security
- Outputs: `outputs/data-management/intake/<yyyyMMdd_HHmmss>/` (one folder
  per run, the C1 contract location; per `project-organisation`).
- Secure folder for later keys/secrets: `<data root>/secure/`, git-ignored;
  checked here, created by `anonymise-data`.
- Inputs are read-only; never write into the folder holding them.
- Never send data values to external services. No output, console message or
  log contains values from personal-data columns — only column names, counts
  and `row_id`s (`row_id` = `{table}:{spreadsheet row}`, header = row 1).

## Phase 1 — validate and configure (gate)
1. Collect the run parameters into `run_config.yaml`: user's answers first,
   then what the files show, then template defaults. **Ask at most one
   message of questions**, only for what is needed and cannot be inferred:
   the extract date if absent from the request and file names, and which
   files to use if a folder holds several versions (never pick one
   yourself).
2. Run `validate_inputs.py`. It verifies each file opens and parses;
   detects header and column-name problems; compares every table's columns
   against the data dictionary **in both directions** (exact / near /
   undocumented / missing); checks the boundary GeoJSON (geometries, CRS,
   coordinate ranges, place-name attribute vs the data's place columns);
   records context (extract date, languages); flags probable personal-data
   columns; checks storage (git-ignore, cloud sync, permissions); and
   fingerprints every input with SHA-256, re-checked at the end of the run.
3. Gate: **STOP** — no data table can be read, a required column is missing,
   or a fingerprint changed during the run; tell the user and go no
   further. **WARN** — readable but with dictionary mismatches, no
   dictionary, header problems, no extract date, personal data, or a
   storage warning. **PASS** — none of the above.

## Phase 2 — profile and readiness
4. Run `profile_data.py`, then interpret per
   [references/profiling.md](references/profiling.md). It profiles every
   table and column: inferred types, missingness, placeholders, value
   variants, mixed formats, units inside numbers, date-format and
   day/month-order problems, identifier problems, duplicate rows,
   cross-table links and place names vs the reference list — each
   suspected issue routed to the module that would fix it.
5. Explain the missingness: label each gap **expected** (the dictionary or
   the data's logic explains it, for example a pending outcome) or
   **unexpected**, with the reason and the implication for analysis; give
   each anomaly its most likely reason (entry error, duplicate, coding
   issue, reporting delay, linkage problem, or a real event).
6. Deliver the **analysis-readiness verdict**: analyse the full dataset or
   a subset, with reasoning (reference facts checked, tables too small or
   too empty to profile reliably, columns too broken to use).

## Phase 3 — propose the cleaning config
7. Write `proposed_cleaning_config.yaml` (format in
   [references/profiling.md](references/profiling.md)): every suspected
   issue routed, with its issue id, to the `clean-linelist` module that
   would fix it — `schema`, `places`, `dates`, `duplicates` or
   `missingness` — or to `anonymise-data` for personal data.
8. End with **one consolidated message**: the gate status, the parameters
   marked `inferred` or `default` to confirm, the readiness verdict, and
   the proposed cleaning config for confirmation. Do not start cleaning.

## Outputs
In `outputs/data-management/intake/<timestamp>/`:
- `run_config.yaml` (**contract C1**): parameters with sources, SHA-256
  fingerprints; read by every later skill; no secrets, no data values.
- `manifest.json`: status, inputs with fingerprints and per-table structure,
  dictionary comparison, reference files, security checks, issues.
- `validation_report.md`: phase 1 for the user, status on the first line.
- `column_profile.csv`, `value_variants.csv`, `issues.csv`, `issue_rows.csv`
  (every affected `row_id` per issue, no values), and `profile_report.md`:
  tables, top issues, duplicates, links, missingness explanations,
  readiness verdict, modules needed.
- `proposed_cleaning_config.yaml` and `run_command.txt`.

## Success criteria
- Every table and column appears in `manifest.json` (names written exactly)
  and in `column_profile.csv`; every input has a SHA-256, unchanged at the
  end of the run; the inputs themselves are unchanged.
- Every dictionary mismatch is listed in both directions; every column with
  mixed formats or variants has a row in `issues.csv` routed to a module.
- No value from a personal-data column appears in any output or message.
- The status matches the gate rules; the run ends with the readiness
  verdict and a proposed cleaning config covering every issue.

## Limitations and human review
- Inferred parameters, personal-data detection, variant groups, suggested
  standards and issue routing are informed guesses; a person confirms them
  before `clean-linelist` or `anonymise-data` acts on them. Placeholders
  like `unknown` or `99` can be real answers; check before treating them
  as missing.
- A dataset can PASS and still be wrong: profiling finds what *looks* wrong
  and cannot prove a plausible value correct. The storage checks catch
  common problems only; they do not replace data-protection rules.
