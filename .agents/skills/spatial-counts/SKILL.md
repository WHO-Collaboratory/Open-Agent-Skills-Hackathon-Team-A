---
name: spatial-counts
description: >
  Produce spatial (geographic) count datasets for descriptive epidemiology
  from clean outbreak data, using R and the tidyverse. Use this skill whenever
  the user asks for counts, aggregates or rates by area — by sub-county,
  district, region, admin level, health zone or any geographic unit — or for
  data "ready for mapping", choropleth-ready tables, attack rates by place, or
  a description of an outbreak "by place". Also use it when the user asks to
  check whether spatial variables in a dataset match a reference geography or
  how many records are missing location information.
---

# Spatial counts for descriptive epidemiology

Aggregate clean epidemiological data into counts over the spatial units
available in the data, producing (1) tidy datasets for further analysis and
(2) a geometry file ready for mapping, with explicit data-quality checks on
the spatial variables.

## Inputs

- Required — **clean data**: one or more tabular datasets (linelist, contacts,
  alerts, lab results, survey...). Use the *processed/clean* version when both
  raw and processed exist. Never modify the input files.
- Optional — **reference geography**: a boundary file (geojson/shapefile)
  giving the spatial units, ideally with population (and area) attributes. If
  none is provided, look for one in the project; if there is none, still
  produce the count tables and say that no geometry/population was available.
- Optional — **data dictionary**: a sheet or file describing columns. If the
  clean data carries one, read it first and take variable meanings and
  indicator definitions from it rather than guessing from column names; cite
  it for any definition that matters (e.g. what a record represents, what each
  classification value means).

## Tools and resources

- **R with tidyverse**: `dplyr`, `tidyr`, `readr`, plus `readxl` for Excel and
  `sf` for geometries; `janitor::clean_names()` on import.
- Write one self-contained script at **`scripts/spatial_counts.R`** with
  **relative paths only** (no `setwd()`, no absolute paths), run it from the
  project root, and fix errors until it runs cleanly.

## Instructions

1. **Identify spatial variables and levels.** Read every sheet/table (and the
   data dictionary first, if there is one). List the columns that carry
   spatial information (residence, reporting area, facility,
   origin/destination...) and the spatial levels they support. Typical levels:
   the finest unit in the data (e.g. sub-county), any coarser units it nests
   in (e.g. district = the whole study area), and facilities if coordinates
   exist. Produce counts at **every level the data supports**, not just the
   finest. Do not invent levels the data cannot support.

2. **Check the spatial variables — always, before counting.** These checks
   protect every map and table downstream: a value that does not match the
   reference geography silently disappears from a choropleth, and records with
   missing location silently shrink every count. Make both visible. For
   **each dataset and each spatial variable**:
   1. **Unmatched values**: compare the variable's distinct values against the
      reference geography's unit names (`anti_join` both ways). Report every
      value that cannot be mapped, with its record count, and every reference
      unit that receives no records. Do not silently drop or recode unmatched
      values; if an obvious fix exists (case, spacing, accents), apply it,
      report it, and keep a record of the original value.
   2. **Missing spatial info**: count records with a missing (NA/empty) value
      in the spatial variable, as n and % of the dataset.

   Write the results to `outputs/spatial-counts/checks_spatial_variables.csv`
   with columns: `dataset`, `variable`, `check` (`unmatched_value`,
   `unmatched_reference_unit`, `missing`), `value`, `n`, `pct`. Also state the
   headline numbers in the final reply. Records with missing or unmatched
   locations stay in the denominators and appear in count tables as an
   explicit `(missing)` / original-value row — never silently excluded.

3. **Aggregate.** Use `group_by()` + `summarise()` / `count()`. For each
   dataset, count the events it carries at each spatial level. Produce this
   **pinned indicator set** wherever the dataset carries the variables (and
   say so when a variable is absent); category breakdowns stay **complete** —
   keep pending/unknown categories as their own indicators so rows sum to the
   dataset total and denominators stay auditable:

   - **linelist**: records, cases by every classification value (e.g.
     confirmed / suspected / ruled out), deaths, recovered, outcome_pending,
     hospitalised. **Deaths/recoveries** are counted among records not ruled
     out. **Hospitalised**: use an existing hospitalisation variable if the
     data has one (e.g. `hospitalised`); otherwise derive it as a non-missing
     `date_admission`. State in the README which definition was used.
   - **alerts / surveillance**: raised, investigated, validated
   - **contacts**: named, traced, by every follow-up status value (under /
     lost / became case / unknown)
   - **surveys**: sampled, and results by every value (positive / negative /
     other)

   Alongside the counts, add the **pinned derived indicators** below. Every
   derived indicator is defined by numerator, denominator, scale and
   rounding — exactly these, within the same spatial unit:

   | indicator | type | numerator | denominator | scale | rounding |
   |---|---|---|---|---|---|
   | `pct_investigated` | percentage | investigated | raised | 100 | 1 dp |
   | `pct_validated` | percentage | validated | raised | 100 | 1 dp |
   | `pct_traced` | percentage | traced | named | 100 | 1 dp |
   | `pct_positive` | percentage | positive | sampled | 100 | 1 dp |
   | `confirmed_rate_per_10k` | rate | confirmed | population | 10,000 | 1 dp |
   | `confirmed_suspected_rate_per_10k` | rate | confirmed + suspected | population | 10,000 | 1 dp |
   | `deaths_rate_per_10k` | rate | deaths | population | 10,000 | 1 dp |

   Rules for derived indicators:

   - Rates require population; produce them only where population is
     available.
   - **Zero or missing denominator → `NA`**, never `0`, `Inf` or `NaN`.
   - Compute totals rows from summed counts, never by averaging the per-unit
     percentages or rates.
   - Do not add a derived indicator that is not in this table unless the user
     asks for it; if one is added, it must appear in
     `indicator_definitions.csv` like every other indicator — no silently
     invented numerator or denominator.

   Add a total row for each coarser level (label it clearly, e.g.
   `"<District> (total)"`) or produce one file per level.

4. **Write the outputs** listed below to `outputs/spatial-counts/` (create
   it).

5. **Stop and tell the user** when: no spatial variable can be found in any
   dataset (nothing to count by place); no reference geography exists
   (produce the count tables anyway and say geometry/population was
   unavailable); or population is missing (produce counts and percentages but
   no rates, and say so).

## Outputs

Everything goes to `outputs/spatial-counts/`:

- **One wide CSV per dataset per level**: `"{dataset}_counts_by_{level}.csv"`
  — one row per spatial unit, one column per indicator. Include every
  reference unit, with explicit zeros for units with no records.
- **One combined long CSV**: `spatial_counts_long.csv` with columns
  `spatial_level`, `area`, `dataset`, `indicator`, `value` — the handoff
  format for further analyses.
- **One mapping-ready geometry file**: the reference geometries joined with
  the main counts and rates, written as geojson
  (`spatial_counts_by_{level}.geojson`). Join on the cleaned unit name and
  verify the join loses no geometries.
- **The checks file**: `checks_spatial_variables.csv` from step 2.
- **An indicator dictionary**: `indicator_definitions.csv` with columns
  `dataset`, `indicator`, `type` (`count` / `percentage` / `rate`),
  `numerator`, `denominator`, `scale`, `rounding`, `notes` — **one row for
  every indicator in the outputs, counts included**. A count's definition is
  its filter (e.g. `deaths` = `outcome == "died"` among records not ruled
  out; `hospitalised` = whichever definition step 3 chose); a percentage's or
  rate's row restates the pinned formula. Build this table **once in the
  script as a data frame and write it out**, so the code and the
  documentation cannot drift. Anyone joining `spatial_counts_long.csv` on
  `indicator` must get the full definition.
- **A short `README.md`** in the output folder: source files, extract date,
  spatial levels produced, one line per output file, and caveats (including
  the headline check results). Its Definitions section is the
  `indicator_definitions.csv` table rendered as markdown — generated from the
  same data frame, not retyped.

Report with the outputs, in the final reply: the spatial levels found and
why, the outputs produced with paths, the headline counts per unit at the
main level, and the results of the checks (how many unmatched values, how
many records missing spatial info, per dataset). Flag anything that would
mislead a map reader (e.g. units with no records vs units with missing data).

## Success criteria

- `scripts/spatial_counts.R` runs cleanly from the project root and
  regenerates every output.
- Every indicator in every output file has a row in
  `indicator_definitions.csv`, and the README's Definitions section matches
  it.
- Per spatial unit, classification/category counts (including missing,
  pending and unknown rows) sum to the dataset's record count — nothing is
  silently excluded.
- The geojson keeps every reference geometry, and wide CSVs show explicit
  zeros for units with no records.
- `checks_spatial_variables.csv` exists and its headline numbers (unmatched
  values, % missing location per dataset) appear in the final reply.

## Limitations and human review

- The skill expects *clean* data; it reports but does not fix data-quality
  problems beyond obvious spatial-name fixes (case, spacing, accents), each
  of which is logged with the original value.
- Rates depend on the population attributes in the reference geography; their
  accuracy and reference year are not verified by the skill.
- Counts are by the spatial variable as recorded (e.g. residence vs place of
  reporting); which one a map should use is an epidemiological choice the
  user must confirm.
- A person should review before use: the unmatched values and any applied
  name fixes in `checks_spatial_variables.csv`; the hospitalisation
  definition chosen in step 3; and whether units with high missingness make
  the map misleading.
