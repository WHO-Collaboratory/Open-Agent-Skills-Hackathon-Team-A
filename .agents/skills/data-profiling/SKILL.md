---
name: data-profiling
description: Profiles every table and column of a dataset (a line list, contact list, survey or any other table) before cleaning, without changing it. Reports types, missing values, value variants, mixed formats, units inside numbers, identifier problems, duplicates and links between tables. Produces a list of suspected issues, each routed to the cleaning skill that should handle it. Use when the user asks to profile, explore, describe or assess the quality of a dataset, or before cleaning a dataset. Does not fix anything.
---

# Data profiling

Answers: **what is in the data, and what looks wrong?** Profiles the values
of every column and lists suspected issues. Each issue is routed to the
cleaning skill that should handle it. Nothing is changed.

The skill is generic. Variants, formats and problems are found in the data
itself, never from a list prepared for one dataset.

## Inputs
- Required: the data files (`.xlsx`, `.xls`, `.csv`, `.tsv`).
- Optional:
  - `<data root>/cleaned/input-validation/manifest.json` and
    `run_config.yaml` (see File locations). If
    they exist, use the manifest's list of files, tables, dictionary and
    reference files, and the run config's extract date, study period, data
    languages, date convention, missing-value placeholders, age range and
    personal-data columns. Before profiling, check each input's SHA-256
    against the manifest; if it differs, stop and tell the user. If there
    is no manifest, read the files directly and note in the report that
    input validation was not run.
  - Extract date: used to flag dates in the future.
  - Lists of valid values, for example the place names from a boundary
    file.

## Tools and resources
- **Bundled script**: [scripts/profile_data.py](scripts/profile_data.py)
  carries out steps 1–12 and writes all the outputs. It needs the
  input-validation outputs, so if they do not exist, run `input-validation`
  first. Run it from the project root:
  ```
  python .agents/skills/data-profiling/scripts/profile_data.py <one of the data files> [--out-root DIR]
  ```
  If the script cannot handle the data, carry out the steps by hand. Save
  any script you write in the output folder.
- Python 3 with `pandas`, `openpyxl`, `pyyaml` and `rapidfuzz`. If they are
  missing, install them in a virtual environment.
- Every table is read with all values as text. Type conversion hides the
  errors that profiling must find, such as `16242.0`, `0011998` or `24 ans`.

## File locations
These are the same for all the cleaning skills:
- **Data root**: the folder holding the input data. If that folder is
  named `raw`, `processed`, `input`, `original` or `source`, the data root
  is its parent. For data in `data-scenario-A/raw/`, the data root is
  `data-scenario-A/`.
- Inputs from earlier skills: `<data root>/cleaned/input-validation/`.
- **Outputs**: `<data root>/cleaned/data-profiling/`.
- Never write into the folder holding the input data, or into another
  version of it.

## Shared conventions
These are the same across all the cleaning skills, so that their outputs
can be joined:
- **`row_id`** = `{table}:{row}`, where `{row}` is the row number as shown
  in the spreadsheet (the header is row 1, so the first data row is row 2).
  The dataset's own identifiers can be blank or repeated, so they are never
  used as the row key.
- **Issue routing**: each issue names the skill that should act on it:

  | Issue type | Routed to |
  |---|---|
  | Column names, category variants, units inside numbers, wrong types | `schema-standardisation` |
  | Place names, coordinates, population figures | `geolocation-validation` |
  | Mixed date formats, day/month order unclear, implausible dates | `date-cleaning` |
  | Identifier formats, duplicate rows, near-duplicate names | `linelist-deduplication` |
  | Missing values (5% or more of a column), placeholder values such as `unknown` or `99` | `missing-value-imputation` |
  | Contradictions between fields, unmatched links between tables | `linelist-cleaning-pipeline` |
  | Personal data (names, phones, addresses, ID numbers) | `data-anonymisation` |

## Instructions
1. **Load** each table as text and compute `row_id`. Count the rows and
   columns of each table.
2. **Treat placeholder values as missing.** Treat as missing: empty strings,
   whitespace only, and placeholders such as `NA`, `N/A`, `null`, `none`,
   `-`, `?`, `unknown`, `99`, `999`. Report each placeholder found and its
   count separately, because some of them (for example `unknown`) can be
   real answers.
3. **Profile each column**, writing one row per column:
   - Inferred type: identifier, numeric, date, category, free text, or
     personal name. Infer it from what most of the values look like, and
     give the share of values that fit.
   - Number of values, number and share missing, number of distinct values.
   - The most frequent values with their counts (not for personal-data
     columns).
   - Minimum and maximum, for numeric and date columns, after parsing what
     can be parsed.
   - **Format patterns**: replace each digit with `9` and each letter with
     `a` (`05/08/2026` → `99/99/9999`, `24 ans` → `99 aaa`). Report every
     pattern and its count. More than one pattern in a column means mixed
     formats.
4. **Find category variants** in category columns. Group values that are
   the same after lowercasing, trimming spaces, removing punctuation and
   removing accents (for example `F`, `f`, `f.`, `F `). Then group values
   that are close by string similarity (for example `Surte`, `Sutre`), or
   that are a prefix of a frequent value (`conf`, `Conf.`). Report each
   group with its likely standard value, the most frequent clean spelling.
   These are suggestions only.
5. **Find units inside numbers** in columns that are mostly numeric. List
   the values that become numbers once a text suffix or prefix is removed,
   and list the suffixes found (`y`, `yrs`, `years`, `ans`, `months`…).
   Flag suffixes that mean a different unit (months or days instead of
   years). Report values outside a plausible range for the column's
   meaning (for example an age below 0 or above 120).
6. **Profile date columns** (columns that are mostly dates by pattern):
   - The date formats found, with their counts.
   - Whether the day/month order is clear: for each `a/b/yyyy` or `a-b-yyyy` or `yyyy/b/a` or `yyyy-b-a`
     pattern, check whether `a` or `b` is ever above 12.
   - Years that are far from the bulk of the dates, and dates after the
     extract date, with examples.
   - Do not judge the order between date columns here. That is
     `date-cleaning`'s job.
7. **Profile identifier columns** (mostly unique values, or a name like
   *id*, *code*, *number*). Count blank IDs and repeated IDs. Count IDs with
   a decimal ending (`.0`), leading zeros, or a different length from most
   IDs.
8. **Find duplicates.** In each table count:
   - (a) rows that are identical in every column, and
   - (b) rows that are identical in every column except the identifier
     columns.

   Give examples by `row_id` (no personal data).
9. **Find links between tables.** Find pairs of columns in different tables
   that share many values, such as names, IDs or places. Report the share
   of values in one column that are found in the other. A low share
   suggests spelling problems in the linking column.
10. **Compare with reference lists**, if given. For each place column,
    count values that match the reference exactly, after normalisation, or
    not at all.
11. **Write the issue list.** One row per issue: `issue_id`, `table`,
    `column`, `issue_type`, `n_rows`, `example_values` (masked for
    personal-data columns), `example_row_ids`, `routed_to`. Order the rows
    by the number of rows affected. Also write **every** affected `row_id`
    of each issue to `issue_rows.csv`, not just the examples.
12. Stop. Do not clean, recode or remove anything. If more than half of a
    table's values are missing, or a table has fewer than 10 rows, say so
    clearly in the report, because the profile is then unreliable.

## Outputs
All outputs go in `<data root>/cleaned/data-profiling/`:
- `run_command.txt`: the exact command used, so the profile can be
  repeated.
- `column_profile.csv`: one row per table and column, with the measures
  from step 3.
- `value_variants.csv`: from step 4, with columns `table`, `column`,
  `group`, `value`, `count` and `suggested_standard`.
- `issues.csv`: from step 11, with an `issue_id` for each issue.
- `issue_rows.csv`: every affected row of every issue, with the columns
  `issue_id` and `row_id`. It contains no data values. Later stages and
  the pipeline use it to trace each issue down to the individual record.
- `profile_report.md`: a summary for the user. It covers each table's
  size, the top issues per table, the duplicates, the links between tables,
  and a section **"Skills needed"** listing which cleaning skills this
  dataset needs, and why.

## Success criteria
- Every column of every table has one row in `column_profile.csv`.
- Every column with more than one format pattern, or with category
  variants, has at least one row in `issues.csv`, routed to a skill.
- The duplicate counts (a) and (b) are reported for every table.
- No value from a personal-data column appears in any output. Only counts
  and `row_id`s do.
- The input files are unchanged.

## Limitations and human review
- Variant groups and their suggested standard values are guesses. Values
  that look alike can mean different things. A person confirms them before
  `schema-standardisation` applies them.
- Placeholder values like `99` or `unknown` can be real answers in some
  columns. Check before treating them as missing.
- Links between tables are found by overlap of values, not from
  documentation. Confirm the intended keys.
- Profiling finds what looks wrong. It cannot prove that a value which
  looks plausible is correct.
