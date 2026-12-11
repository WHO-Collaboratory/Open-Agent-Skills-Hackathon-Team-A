# Place module — counts and rates by geographic unit

Aggregates the data into counts over the spatial units available, producing
tidy tables and a map-ready geometry file in `outputs/descriptive/place/`,
with explicit data-quality checks on the spatial variables.

## Extra inputs

- **Reference geography** (optional): a boundary file (GeoJSON/shapefile)
  giving the spatial units, ideally with population (and area) attributes.
  If none was provided, look for one in the project; if there is none, still
  produce the count tables and say that no geometry/population was
  available.

## Identify spatial variables and levels

List the columns that carry spatial information in every table (residence,
reporting area, facility, origin/destination...) and the spatial levels they
support: the finest unit in the data, any coarser units it nests in, and
facilities if coordinates exist. Produce counts at **every level the data
support**, not just the finest. Do not invent levels the data cannot
support. Residence vs place of reporting is an ask-gate item when both exist
(SKILL.md step 2).

## Check the spatial variables — always, before counting

These checks protect every map and table downstream: a value that does not
match the reference geography silently disappears from a choropleth, and
records with missing location silently shrink every count. Make both
visible. For **each dataset and each spatial variable**:

1. **Unmatched values**: compare the variable's distinct values against the
   reference geography's unit names (`anti_join` both ways). Report every
   value that cannot be mapped, with its record count, and every reference
   unit that receives no records. Do not silently drop or recode unmatched
   values; if an obvious fix exists (case, spacing, accents), apply it,
   report it, and keep a record of the original value. Anything beyond that
   is `clean-linelist`'s job — C3 data is never re-cleaned here.
2. **Missing spatial info**: count records with a missing (NA/empty) value
   in the spatial variable, as n and % of the dataset.

Write the results to `outputs/descriptive/place/checks_spatial_variables.csv`
with columns: `dataset`, `variable`, `check` (`unmatched_value`,
`unmatched_reference_unit`, `missing`), `value`, `n`, `pct`. Also state the
headline numbers in the final reply. Records with missing or unmatched
locations stay in the denominators and appear in count tables as an explicit
`(missing)` / original-value row — never silently excluded.

## Aggregate

Use `group_by()` + `summarise()` / `count()`. For each dataset, count the
events it carries at each spatial level. Produce this **pinned indicator
set** wherever the dataset carries the variables (and say so when a variable
is absent); category breakdowns stay **complete** — keep pending/unknown
categories as their own indicators so rows sum to the dataset total and
denominators stay auditable:

- **linelist**: records, cases by every classification value (e.g.
  confirmed / suspected / ruled out), deaths, recovered, outcome_pending,
  hospitalised. **Deaths/recoveries** are counted among records not ruled
  out. **Hospitalised**: use an existing hospitalisation variable if the
  data has one (e.g. `hospitalised`); otherwise derive it as a non-missing
  admission date. State in the README which definition was used.
- **alerts / surveillance**: raised, investigated, validated
- **contacts**: named, traced, by every follow-up status value (under /
  lost / became case / unknown)
- **surveys**: sampled, and results by every value (positive / negative /
  other)

Alongside the counts, add the **pinned derived indicators** below. Every
derived indicator is defined by numerator, denominator, scale and rounding —
exactly these, within the same spatial unit:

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
`"<Study area> (total)"`) or produce one file per level.

## Outputs

Everything goes to `outputs/descriptive/place/` (create it):

- **One wide CSV per dataset per level**: `{dataset}_counts_by_{level}.csv`
  — one row per spatial unit, one column per indicator. Include every
  reference unit, with explicit zeros for units with no records.
- **One combined long CSV**: `spatial_counts_long.csv` with columns
  `spatial_level`, `area`, `dataset`, `indicator`, `value` — the handoff
  format for further analyses (`surveillance-indicators` reads this).
- **One mapping-ready geometry file**: the reference geometries joined with
  the main counts and rates, written as GeoJSON
  (`spatial_counts_by_{level}.geojson`). Join on the cleaned unit name and
  **verify the join loses no geometries**.
- **The checks file**: `checks_spatial_variables.csv` (above).
- **An indicator dictionary**: `indicator_definitions.csv` with columns
  `dataset`, `indicator`, `type` (`count` / `percentage` / `rate`),
  `numerator`, `denominator`, `scale`, `rounding`, `notes` — **one row for
  every indicator in the outputs, counts included**. A count's definition is
  its filter (e.g. `deaths` = `outcome == "died"` among records not ruled
  out; `hospitalised` = whichever definition was chosen); a percentage's or
  rate's row restates the pinned formula. Build this table **once in the
  script as a data frame and write it out**, so the code and the
  documentation cannot drift. Anyone joining `spatial_counts_long.csv` on
  `indicator` must get the full definition.
- **A short `README.md`** in the output folder: source files, extract date,
  spatial levels produced, one line per output file, and caveats (including
  the headline check results). Its Definitions section is the
  `indicator_definitions.csv` table rendered as markdown — generated from
  the same data frame, not retyped.

**`sf` fallback:** `sf` drags in GDAL/GEOS/PROJ system libraries. If `sf`
will not install, produce the CSV outputs only, skip the GeoJSON, and say so
explicitly in the README and the final reply — never let the GeoJSON fail
silently.

## Stop and tell the user when

- no spatial variable can be found in any dataset (nothing to count by
  place);
- no reference geography exists (produce the count tables anyway and say
  geometry/population was unavailable);
- population is missing (produce counts and percentages but no rates, and
  say so).

## What to report

The spatial levels found and why, the headline counts per unit at the main
level, and the results of the checks (how many unmatched values, how many
records missing spatial info, per dataset). Flag anything that would mislead
a map reader (e.g. units with no records vs units with missing data).

## Limitations

- Rates depend on the population attributes in the reference geography;
  their accuracy and reference year are not verified by this module.
- Counts are by the spatial variable as recorded; which one a map should use
  is an epidemiological choice confirmed at the ask-gate.
- A person should review before use: the unmatched values and any applied
  name fixes in `checks_spatial_variables.csv`; the hospitalisation
  definition chosen; and whether units with high missingness make the map
  misleading.
