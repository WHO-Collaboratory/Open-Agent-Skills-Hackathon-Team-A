---
name: input-validation
description: Pre-flight check of the files handed to a data-cleaning pipeline, before any profiling or cleaning. Collects the run parameters (context such as disease, extract date and study period; cleaning rules; security settings) into a run_config.yaml that later skills read. Confirms the data files can be read, checks their structure, compares the columns against the data dictionary in both directions, checks reference boundary files (GeoJSON), fingerprints the inputs, checks that the storage is safe, and warns about personal data. Returns PASS, WARN or STOP with a manifest. Use when the user asks to validate, check or inspect input files, or before running data-profiling or linelist-cleaning on a new dataset. Does not change any data.
---

# Input validation

Answers one question: **can the cleaning start, with what, and safely?** It
does three things:
- it collects the run parameters into `run_config.yaml`,
- it checks the inputs and the place where they are stored,
- it writes a manifest that the other cleaning skills reuse.

It never changes, fixes or copies data values. Problems with values
(spellings, formats, duplicates) belong to `data-profiling`.

The skill is generic. No disease, country, year or dataset is written into
it. Those details come in as **run parameters**, given by the user or
inferred from the files, and each one is recorded with where it came from.

## Inputs
- Required: one or more data files: `.xlsx`, `.xls`, `.csv` or `.tsv`. A
  workbook may hold several tables, one per sheet.
- Optional: a `run_config.yaml` filled in by the user, following
  [references/run_config_template.yaml](references/run_config_template.yaml).
  If there is none, the skill builds it. The parameters, all optional, are:

  | Group | Parameters | Used by |
  |---|---|---|
  | Context | disease, geography, extract date, study period, data languages, date convention (day or month first) | reports, `date-cleaning`, `schema-standardisation` |
  | Data | file roles, table types, ID columns, link keys between tables, required columns, expected totals | all skills, final reconciliation |
  | Reference | boundary file, place-name attribute, admin level, codebook | `geolocation-validation`, `schema-standardisation` |
  | Cleaning rules | missing-value placeholders, age range, expected order of date columns, duplicate keys, policy for uncertain changes (flag or fix) | `data-profiling`, cleaning skills |
  | Security | sharing level, output and secure folders, personal-data columns, whether external services may be used, access, retention | `data-anonymisation`, every skill |

## Tools and resources
- **Bundled script**: [scripts/validate_inputs.py](scripts/validate_inputs.py)
  carries out steps 2–10 and writes all the outputs. Run it from the
  project root:
  ```
  python .agents/skills/input-validation/scripts/validate_inputs.py <data files> <reference files> [--extract-date YYYY-MM-DD] [--out-root DIR]
  ```
  Pass `--extract-date` only if the user gave it. If the script cannot
  handle an input (for example an unusual layout), carry out the steps by
  hand. Save any script you write in the output folder.
- Python 3 with `pandas`, `openpyxl` and `pyyaml`. If they are missing,
  install them in a virtual environment (`python3 -m venv .venv`).
- [references/run_config_template.yaml](references/run_config_template.yaml):
  the list of parameters, with their defaults.
- Every table is read with all values as text, so that nothing is converted
  or lost while checking.

## File locations
All the cleaning skills use the same layout, worked out from where the
input data is:
- **Data root**: the folder holding the input data. If that folder is
  named `raw`, `processed`, `input`, `original` or `source`, the data root
  is its parent. For data in `data-scenario-A/raw/`, the data root is
  `data-scenario-A/`.
- **Outputs**: `<data root>/cleaned/<skill-name>/`, for example
  `data-scenario-A/cleaned/input-validation/`.
- **Secure folder**, for keys and secrets only: `<data root>/secure/`. It is
  git-ignored and only its owner can read it.
- Never write into the folder holding the input data, or into another
  version of it (for example `raw/` or `processed/`).
- The user can choose another output folder (`--out-root`). It is recorded
  in `run_config.yaml` as `security.output_dir`.

## Security rules (apply throughout, and recorded for later skills)
- Never send data values to external services: web APIs, online tools,
  online translation or online geocoding. Only the code runs locally.
- No outputs, console messages or logs contain values from personal-data
  columns. They contain only column names, counts and `row_id`s.
- Inputs are read-only. Never write into the folder that holds the raw
  data.

## Instructions
1. **Collect the run parameters.**
   - Start from the user's `run_config.yaml` if they gave one, otherwise
     from the template.
   - Fill each parameter, in this order of priority: what the user said in
     the request, then what can be inferred from the files (steps 2–7),
     then the template default. Record its `source` as `user`, `inferred`
     or `default`.
   - **Ask at most one message of questions**, and only for what cannot be
     inferred and is needed:
     - the extract date, if it is not given and not in a file name;
     - which files to use, if a folder holds several versions of the same
       data.

     Everything else is optional. Never ask about the disease or the year
     just to have them; they are only used in reports.
   - A year or study period is never assumed from the skill. If the study
     period is not given, leave it as `null`; `data-profiling` infers it
     from the data.
2. **Identify the inputs.** Use only the files the user names. If they name
   a folder, list its files and classify each one as a data file, a
   dictionary or a reference file. If the folder holds several versions of
   the same data (for example *raw* and *processed*), ask which one to
   use. Never pick one yourself.
3. **Check the files.** For each file:
   - It exists, is not empty, and opens in the format its extension says.
   - Text encoding (for CSV) and the list of sheets.
   - Compute its **SHA-256 fingerprint**, so later skills can confirm they
     are cleaning the same file.

   A file that cannot be read is a STOP for that file.
4. **Check the structure of each table:**
   - Header row: is the first row the header? Look for title rows or blank
     rows above it.
   - Column names: blank, duplicated, leading or trailing spaces, or
     differing only by case or punctuation from another column.
   - Size: number of rows and columns. Flag empty tables, fully empty
     columns and fully empty rows.
   - Table type: infer it from the columns and the dictionary (case line
     list, contacts, survey, aggregated counts, facilities, population).
   - ID columns: columns that are mostly unique, or named like *id* or
     *code*.
   - Required columns from the run config: present or missing.
5. **Compare against the dictionary**, if one exists. Parse it into
   (table, column, description). Normalise names for matching (lowercase,
   strip spaces, treat `-`, `_` and spaces alike). Classify every column:
   - `exact`: same name in the data and in the dictionary
   - `near`: matches only after normalisation (report both spellings)
   - `undocumented`: in the data, not in the dictionary
   - `missing`: in the dictionary, not in the data

   Do this for every table, in both directions. If there is no dictionary,
   say so and continue (WARN). If the dictionary says how tables are
   linked (for example "contacts are linked to cases by name"), record it
   in `link_keys`.
6. **Check the reference files.** For each GeoJSON:
   - It parses, has features, and the geometry types are Polygon or
     MultiPolygon. Points or lines are a WARN.
   - Coordinate system (`crs`). If none is given, assume WGS84 longitude and
     latitude, and say so. All coordinates fall within longitude -180..180
     and latitude -90..90.
   - Empty or missing geometries.
   - Attributes: list them. Identify the likely **place-name attribute**
     (text, one unique value per feature) and numeric attributes such as
     population or area.
   - If a place-name attribute is found, count how many of its names
     appear in each data column whose name suggests a place (for example
     *district*, *county*, *region*, *area*, *village*). This is only an
     indication; fuzzy matching belongs to `geolocation-validation`.
7. **Record the context.**
   - Extract date: from the user. Otherwise from a date in a file name
     (for example `_2027-01-09`), recorded as `inferred`. Otherwise WARN
     that the date checks in later steps will be weaker.
   - Data languages: infer them from words in the values (for example
     `ans`, `Feminin` suggest French), recording only the language, not the
     values.
   - Expected totals: record them exactly as given by the user. Do not
     check them here.
8. **Flag personal data.** Find columns that probably hold names, phone
   numbers, addresses, national ID numbers or exact birth dates, using the
   column name, the dictionary description, and the shape of the values.
   Record them in `security.personal_data_columns` with `source: inferred`.
   Report the column names and counts only. **Never print the values.**
9. **Check the storage and security.** Report each check as OK or WARN:
   - **Git:** if the working folder is a git repository, are `output_dir`
     and `secure_dir` ignored (`git check-ignore`)? If personal-data
     columns exist and the cleaned data would be committed, WARN.
   - **Cloud sync:** are the inputs or `output_dir` inside a synced cloud
     folder? Look for paths containing *Dropbox*, *OneDrive*, *Google
     Drive*, *iCloud* or *Mobile Documents*. If so, WARN, because copies
     leave the machine.
   - **Permissions:** on Mac or Linux, can every user on the machine read
     the input files? If so, WARN.
   - **Secure folder:** if `secure_dir` exists, is it ignored by git and
     restricted to its owner? Do not create it here; `data-anonymisation`
     does.
   - **Integrity:** at the end of the run, recompute each input's SHA-256
     and confirm it is unchanged.
10. **Decide the status.**
    - **STOP**: no data table can be read, a required column is missing,
      or an input fingerprint changed during the run. Tell the user what is
      wrong and stop. Do not continue to profiling.
    - **WARN**: the data can be read, but there is no dictionary, a
      mismatch with the dictionary, a header problem, no extract date,
      personal data, or a storage warning from step 9.
    - **PASS**: none of the above.
11. Stop after writing the outputs. Do not fix anything and do not start
    profiling unless the user asks. End with the list of parameters marked
    `inferred` or `default` that the user should confirm.

## Outputs
All outputs go in `<data root>/cleaned/input-validation/` (see File
locations):
- `run_command.txt`: the exact command used, so the check can be repeated.
- `run_config.yaml`: the run parameters with their sources, as in the
  template. Read by every later skill. It contains no secrets and no data
  values.
- `manifest.json`: what was found. It holds:
  - `status` and `checked_at`
  - `inputs`: one entry per file, with its role, its SHA-256, and its
    tables, each with its type, row and column counts, ID columns and
    column names written exactly, including any spaces
  - `dictionary_comparison`
  - `reference_files`: the place-name attribute and the numeric attributes
  - `security_checks`: the results of step 9
  - `issues`: each with `severity`, `file`, `table`, `column` and `message`
- `validation_report.md`: a short report for the user. It contains:
  - the status, on the first line
  - a table of the inputs
  - the run parameters, with those to confirm in bold
  - the dictionary comparison (only the non-exact rows)
  - the reference files
  - the security checks
  - the issues, most severe first
  - the assumptions made (for example an assumed coordinate system)

## Success criteria
- Every table and every column in the inputs appears in `manifest.json`,
  with the column names written exactly as in the file.
- Every mismatch between the dictionary and the data is listed, in both
  directions, including names that differ only by spaces or case.
- `run_config.yaml` has a value and a source for every parameter, and no
  disease, place or year appears in it unless the user gave it or the files
  contain it.
- Every input has a SHA-256 in the manifest, and the fingerprints are
  unchanged at the end of the run.
- No value from a personal-data column appears in any output or console
  message.
- The status matches the rules in step 10, and a STOP gives the user a
  reason they can act on.

## Limitations and human review
- Personal-data detection uses rules of thumb. A person must confirm the
  list before outputs are shared.
- Inferred parameters (table types, ID columns, link keys, place-name
  attribute, languages, an extract date from a file name) are guesses. A
  person must confirm them before the cleaning skills use them.
- The storage checks look for common problems only. They do not replace
  the organisation's data-protection rules. Who may access the data, and
  for how long it is kept, are recorded as the user states them, not
  enforced.
- This skill does not judge whether values are correct. A file can PASS
  and still be full of errors. That is `data-profiling`'s job.
