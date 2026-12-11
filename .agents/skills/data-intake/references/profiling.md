# Data intake — profiling, readiness and routing detail

Detail for phases 2 and 3 of `data-intake`. `scripts/profile_data.py`
implements the measurements; the interpretation steps (missingness
explanations, anomaly reasons, the readiness verdict, the proposed cleaning
config) are the agent's work on top of the script's outputs.

## Shared conventions

- **`row_id`** = `{table}:{row}`, where `{row}` is the row number as shown
  in the spreadsheet (the header is row 1, so the first data row is row 2).
  The dataset's own identifiers can be blank or repeated, so they are never
  used as the row key.
- Every table is read with all values as **text**. Type conversion hides the
  errors profiling must find, such as `16242.0`, `0011998` or `24 ans`.
- Values from personal-data columns never appear in any output; only column
  names, counts and `row_id`s do.

## What the script measures (per column)

- Inferred type — identifier, numeric, date, category, free text or personal
  name — with the share of values fitting it.
- Missingness: empty and whitespace-only cells plus the configured
  missing-value tokens; the placeholders `unknown`, `99`, `999` are counted
  as missing but reported separately, because they can be real answers.
- Distinct values, most frequent values (masked for personal columns),
  min/max for numeric and date columns.
- **Format patterns**: each digit becomes `9`, each letter `a`
  (`05/08/2019` → `99/99/9999`, `24 ans` → `99 aaa`). More than one pattern
  in a column means mixed formats.
- Category variants: values identical after lowercasing / trimming /
  removing punctuation and accents, close by string similarity, or a prefix
  of a frequent value — grouped with a suggested standard (the most frequent
  clean spelling). Suggestions only.
- Units inside numbers (`24 ans`, `3 months`), with unit suffixes that mean
  a different unit flagged; ages outside the configured range.
- Date columns: formats found with counts; day/month order proven from
  values above 12 or left "unclear"; years far from the bulk of the column;
  dates after the extract date.
- Identifiers: blank, repeated, decimal endings (`.0`), leading zeros,
  unusual lengths.
- Duplicates per table: rows identical in every column, and identical in
  every column except the identifier columns, with example `row_id`s.
- Links between tables (pairs of columns sharing many values) and place
  columns compared against the boundary file's name list.

## Missingness explanations and anomaly reasons (agent)

For each column with missing values, label the gap **expected** or
**unexpected**, with the reason and the implication:

- *Expected*: the dictionary or the data's logic explains it — a test date
  blank because no test was done, an outcome blank because it is pending.
  Implication: usually none, but say if an analysis (e.g. delays, CFR)
  will undercount recent records because of it.
- *Unexpected*: no explanation in the dictionary or the data. Implication:
  name the analyses the column feeds and whether the gap biases them.
- Check whether missingness differs across key groups (place, category,
  time period); differential missingness is itself a finding.

For each anomaly give the **most likely reason**, chosen from: data entry
error, duplicate record, definition or coding issue, reporting delay,
linkage problem, or a real but unusual event. A likely reason is a
hypothesis from the data, not a confirmed cause.

## Analysis-readiness verdict (agent)

Prefer the whole dataset. Recommend a subset only when a table is too large
to load, a table or column is too broken to use (more than half of a key
column missing, fewer than 10 rows — the profile itself is then
unreliable), or a specific analysis needs it. State the decision, the
reason, and exactly what is kept or set aside. Check any reference facts
(expected totals, extract date, study period) against the data and list
every difference.

## Issue routing (phase 3)

Each suspected issue is routed to the module of `clean-linelist` that would
fix it, or to `anonymise-data`:

| Issue type | Routed to |
|---|---|
| Column names, category variants, units inside numbers, wrong types | `clean-linelist:schema` |
| Place names, coordinates, population figures | `clean-linelist:places` |
| Mixed date formats, day/month order unclear, implausible dates | `clean-linelist:dates` |
| Identifier formats, duplicate rows, near-duplicate names | `clean-linelist:duplicates` |
| Missing values (5% or more of a column), placeholder values such as `unknown` or `99` | `clean-linelist:missingness` |
| Contradictions between fields, unmatched links between tables | `clean-linelist` (cross-module reconciliation) |
| Personal data (names, phones, addresses, ID numbers) | `anonymise-data` |

## Proposed cleaning config format

`proposed_cleaning_config.yaml`, written to the run folder and confirmed by
the user before `clean-linelist` runs (it is a *proposal*: `clean-linelist`
owns the confirmed config):

```yaml
confirmed_by_user: false        # clean-linelist sets true after the user confirms
run_config: <run folder>/run_config.yaml   # the C1 this proposal was built from
modules:
  schema:       # column/vocabulary/ID mapping
    run: true
    issues: [I003, I007]        # issue_ids from issues.csv
    notes: ""                   # e.g. variant groups to confirm
  places:       # names vs boundary GeoJSON, coordinates
    run: false
    issues: []
    notes: ""
  dates:        # format repair, year typos, proven swaps
    run: true
    issues: [I001]
    notes: ""                   # e.g. proposed date order
  duplicates:   # exact removal only, conflicts flagged
    run: true
    issues: [I005]
    notes: ""
  missingness:  # copy-only filling from agreeing rows
    run: false
    issues: []
    notes: ""
anonymise_data:                 # personal-data issues, for anonymise-data
  issues: [I009]
  columns: []                   # table.column, from run_config security.personal_data_columns
```

Every issue in `issues.csv` must appear exactly once, under a module or
under `anonymise_data`. A module with no issues gets `run: false`.
