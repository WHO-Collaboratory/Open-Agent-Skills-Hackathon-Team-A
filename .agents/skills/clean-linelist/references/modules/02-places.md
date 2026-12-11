# Module 2 — places

Answers: **does every location point to a real, known area?** Place names
are standardised to the boundary names, coordinates are checked against the
polygons, and the boundary file is checked against itself and the population
table — all under the user-confirmed `places:` section of the single
cleaning config. The boundary file, the area-name property, the columns to
check and confirmed spellings come from that config, never from a scenario
README. (Checks adapted from `outbreak-geocode-cleaning-skill`, original
checks by fitznerj.)

## Drafting the config section

1. The boundary file and its area-name property default to
   `reference.boundary_file` / `reference.name_attribute` in the run config
   (C1 from `data-intake`).
2. List as `place_name_columns` every column whose values are mostly those
   names (see data-intake's `value_variants.csv`).
3. List as `points` each table with longitude/latitude columns, and its area
   column when it has one.
4. Add `population_table` if a table holds population by area.
5. **Confirm-first loop:** after the first run, show the MEDIUM and flagged
   variants from the report. Add the spellings the user confirms to
   `aliases` and re-run. Never confirm a spelling yourself — the script
   enforces the `confirmed_by_user` gate and stops without it.

## Run

```bash
python .agents/skills/clean-linelist/scripts/validate_geolocation.py \
  --input <module 1 output> --config <cleaning_config.yaml> \
  --run-dir outputs/data-management/cleaning/<timestamp>
```

Needs `openpyxl`, `pyyaml`; `rapidfuzz` is used when installed (else
`difflib`). Point-in-polygon is pure Python (no GDAL).

## Rules

| Rule | What happens | Action |
|---|---|---|
| `GEO_NAME_FORMAT` | Same as a boundary name after removing case, spaces, accents and punctuation (for example `NORTH  district` for `North District`) | fixed, HIGH |
| `GEO_NAME_ALIAS` | Listed in the confirmed `aliases` | fixed, HIGH |
| `GEO_NAME_FUZZY` | One boundary name is clearly closest: two neighbouring letters swapped, or similarity ≥ `fuzzy_min_ratio` and ahead of the next by `fuzzy_margin` | fixed, MEDIUM |
| `AMBIGUOUS_PLACE_NAME` / `UNKNOWN_PLACE_NAME` | Two names equally close, or none close enough (placeholders included) | flagged, unchanged |
| `GEO_TEXT_TO_NUMBER` | Coordinate stored as text | fixed, HIGH |
| `GEO_LATLON_SWAP` | \|lat\| > 90 while \|lon\| ≤ 90: the only valid reading is swapped | fixed, HIGH |
| `UNREADABLE_COORDINATES`, `OUT_OF_WGS84_BOUNDS` | Missing, non-numeric or impossible coordinates | flagged |
| `POINT_OUTSIDE_CLAIMED_AREA` / `POINT_OUTSIDE_ALL_AREAS` | Point not in the area its row names; the note says if a swap or sign flip would match | flagged, never moved |
| `OPEN_RING`, `AREA_MISMATCH`, `POPULATION_MISMATCH`, `POPULATION_MISSING`, `LEGACY_CRS`, … | Boundary file problems (area tolerance `area_tolerance_km2`, default 5; the computed km² is a planar approximation) | flagged; the boundary file is never edited |

## Outputs

- Cleaned workbook: `<data folder>/processed/<input stem>_places_<timestamp>.xlsx`
  (fixed cells yellow, flagged orange; `row_id` added to data sheets that
  lack it).
- In `<run dir>/02-places/`: `changes.csv` (shared C2 format; boundary
  findings use the area name as `row_id` and `boundaries` as `table`),
  `boundary_checks.csv` (one row per area: closed, area reported vs
  computed, population boundary vs table, status), `geolocation_report.md`,
  the config copy and `run_command.txt`.

The report ends with a **verification re-read from the saved file** (filled
cells per place-name column, and how many are still not a boundary name).
The inputs are never edited; the run exits with code 2 if a hash changed.

## Stop conditions

- The config is not confirmed; the boundary file has no features or lacks
  the name property; an alias target is not a boundary name; a configured
  sheet/column is missing.
- An input file no longer matches the run config's fingerprints (C1).

## Rules for the agent

- Never guess a place: if two areas are possible, flag it.
- Never move a point to fit its area, or rename an area to fit its point.
- Place and facility names are fine to show; do not show a person's
  coordinates or address in chat.
