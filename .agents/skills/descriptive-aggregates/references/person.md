# Person module — who is affected

Tabulates the included records by person characteristics in
`outputs/descriptive/person/`: age-group × sex (pyramid-ready), status,
outcome, other categorical variables, and matrix-ready crosstabs.

## Decide what to tabulate

From the inventory (SKILL.md step 1) and the data dictionary, list the
person-level categorical variables: age group (or continuous age with
confirmed cut-offs), sex, case classification/status, outcome, and any other
epidemiologically meaningful categorical the data carry (e.g. occupation,
vaccination status, hospitalisation). Tabulate what the data support plus
anything the user asked for; do not invent variables, and say which standard
tables were skipped for lack of a variable.

The denominator for every table is the set of included records confirmed at
the ask-gate (case classifications; duplicate handling). Missing values in
any variable are kept as an explicit `"Missing"` category.

## Tables and schemas

In `outputs/descriptive/person/`:

- **`person_age_sex.csv`** — the age–sex pyramid table. Tidy long format
  with columns `age_group`, `sex`, `count` (integer). The grid is
  **complete**: every age group × sex combination appears, zero-filled, with
  `"Missing"` levels included, and age groups ordered as a factor from
  youngest to oldest. `epi-figures` builds the pyramid from this file
  without reshaping beyond negating one sex's counts.
- **`person_counts_by_<variable>.csv`** — one per categorical variable (e.g.
  `person_counts_by_classification.csv`, `person_counts_by_outcome.csv`,
  `person_counts_by_sex.csv`), with columns `<variable>`, `count`, `pct`
  (percentage of included records, 1 dp, computed from the summed counts).
  Every observed level appears, plus `"Missing"`; counts sum to the included
  record total.
- **`person_crosstab_<rows>_by_<cols>.csv`** — matrix-ready wide crosstabs
  for each pair the user requests or that is epidemiologically standard for
  the data (e.g. `person_crosstab_age_group_by_outcome.csv`,
  `person_crosstab_classification_by_sex.csv`): first column `<rows>` (one
  row per level, `"Missing"` included), one column per level of `<cols>`
  (`"Missing"` included), integer zero-filled counts. A heatmap or matrix
  figure can be drawn from the file as-is.

## Verification

- `person_age_sex.csv` and every crosstab sum to the included record count.
- Each `person_counts_by_<variable>.csv` sums to the included record count
  and its `pct` column to 100 (within rounding).
- Re-read the written files to verify; fix and re-run on any failure.

## Rules

- Categories stay complete: pending/unknown/missing levels are rows of their
  own, never folded into another level and never dropped, so denominators
  stay auditable.
- Percentages and totals are computed from summed counts (SKILL.md shared
  rules); the small-cell disclosure rule in SKILL.md applies to every table
  here — crosstabs reach small cells fastest.
- Counts only: risks, ratios and rates built *across* tables or fields
  (attack rates by age, CFR, positivity) belong to `surveillance-indicators`
  and `estimate-severity`, not here. Rates by area live in the place module.
- No personal identifiers in any output.
