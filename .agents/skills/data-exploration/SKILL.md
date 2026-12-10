---
name: data-exploration
description: Explores any tabular dataset (Excel, CSV, Parquet, JSON, GeoJSON) before analysis. Identifies the data type of every column, summarises each table, measures missing data, finds anomalies and explains their likely cause, and decides whether to analyse the whole dataset or a subset. Use when the user asks to explore, profile, check, or understand a dataset, or asks "what is in the data".
---

# Data exploration

## Inputs
- Required: the data to explore — a file or a folder. In order:
  1. Use the path the user gives, if any.
  2. Otherwise use the default folder `data-scenario-A/processed/`
     (relative to the repository root), if it exists, and read every
     data file in it.
  3. Otherwise look for data files in the workspace (e.g. `*.xlsx`,
     `*.csv`, `*.parquet`, `*.json`, `*.geojson`) and ask the user which
     to use if more than one candidate exists.
  State which path was used in `report.md`.
- Optional: a data dictionary or codebook (a sheet or file whose name
  contains "dictionary", "codebook", "metadata" or "readme").
- Optional: a briefing or README describing the data, including any
  reference figures (expected totals, date of extract, study period).

## Tools
- Python with `pandas` (plus `openpyxl` for Excel, `pyarrow` for Parquet,
  `geopandas` for spatial files if present). Install what is missing.

## Instructions

### 1. Discover the data
1. List every file, and every sheet within each workbook. Treat each sheet
   or file as one table. If a data dictionary exists, read it and use it to understand each column. If not, infer meaning from column names and values, and say so.
2. From the briefing or dictionary, note any **reference facts** to check
   the data against: expected row counts or totals, the extract or cut-off
   date, the study start date, valid categories, units. Record where each
   came from. If none are given, derive the date range from the data itself.

### 2. Identify data types
For each column record the type it was loaded as. Check for:
- dates stored as numbers (e.g. Excel serial numbers around 30000–60000)
  or as text in mixed formats; convert them and state how
- numbers stored as text, or text mixed into numeric columns
- the same concept named differently across tables (e.g. `Sub-county`
  vs `sub_county`), or differently from the dictionary

### 3. Summarise each table
Report rows, columns, and what one row represents. Then for each column:
- numbers: min, median, max
- categories: each value with its count (top 20 if many)
- dates: earliest and latest
- identifiers: number unique and number duplicated

### 4. Missing data
1. Count and percent missing for every column. 
2. Label each gap **expected** or **unexpected**. A gap is expected when
   the dictionary or the logic of the data explains it (e.g. a test date
   is blank because no test was done yet, an outcome is blank because it
   is still pending). Give the reason.
3. Check whether missingness differs across key groups (e.g. place,
   category, time period).

### 5. Anomalies
Run these checks where the columns exist. For each finding give the rows
affected, example ids, and the **most likely reason** (data entry error,
duplicate record, definition or coding issue, reporting delay, linkage
problem, or a real but unusual event):
- Totals that do not match the reference facts from step 1.
- Duplicate ids, or the same entity (e.g. same name, age, sex) appearing more than once.
- Dates in an impossible order (e.g. an event recorded before the event it follows).
- Dates after the extract date or before the study start.
- Out-of-range or impossible values (e.g. negative ages, ages over 110,
  proportions outside 0–1, counts below 0).
- Category values with inconsistent spelling or case, or not in the dictionary.
- Values in one table that should match another table but do not
  (e.g. place names, ids, names used to link records).
- Count hierarchies that are broken (e.g. a subset count larger than its total).
- Statistical outliers in numeric columns (beyond 3 IQR from the quartiles),
  reported but not assumed to be errors.

Do not fix or delete anything. Only report it.

### 6. Whole data or subset
Prefer the whole dataset. Use a subset only if a table is too large to load
in memory, or a specific analysis needs it. State the decision, the reason, and what is kept.

### 7. When to stop and ask
Stop and tell the user if no data file can be found, a file cannot be read,
a table is empty, or more than half of a key column (an id, a date, or a
grouping variable) is missing.

## Outputs
- `explore.py` — the script that produced everything below
-  missingness, anomalies, summary csvs of the data
- `data_exploration_summary.md` — in plain language: what is in the data, the main
  gaps, the main anomalies and their likely causes, the whole-vs-subset
  decision, and what a person should check next

## Success criteria
1. Every column has a missingness count, labelled expected or unexpected with a reason.
2. Every reference fact found in step 1 is checked against the data, and
   any difference is listed in anomalies file.
3. Each anomaly has rows affected, example ids and a likely reason.
4. `data_exploration_summary.md` states whether the whole data or a subset is used, and why.
5. Running `explore.py` again gives the same outputs, and the input files are unchanged.

## Limitations and human review
- "Likely reason" is a hypothesis from the data, not a confirmed cause.
  A person must confirm with the data owner before records are corrected.
- Matching names or text across tables can miss spelling variants.
- If the data contains personal information, do not print names or other
  identifying details in `report.md`; refer to records by id.
