---
name: geolocation-validation
description: Validates and cleans the location data of an outbreak dataset against a boundary file (GeoJSON). Standardises place-name columns to the official area names, checks point coordinates (text stored as numbers, swapped latitude/longitude, out-of-range values, point outside its claimed area, with swap and sign-flip hints), and checks the boundary file itself (closed rings, reported vs computed area, population vs a population table). Writes a new time-stamped cleaned workbook, a change log in the pipeline's shared format and a report. Use when place names are misspelled or inconsistent, when coordinates or boundaries need checking, or as stage 4 of linelist-cleaning-pipeline. Can run audit-only.
---

# Geolocation validation

Answers: **does every location point to a real, known area?** Place names
are standardised to the boundary names, coordinates are checked against
the polygons, and the boundary file is checked against itself and the
population table.

The skill is generic. The boundary file, the area-name property, the
columns to check and confirmed spellings come from a config confirmed by
the user, never from a scenario README.

Adapted from `outbreak-geocode-cleaning-skill` (original checks by
fitznerj), rewritten in Python and extended with place-name standardisation
so it follows the pipeline contract.

## Inputs

- **Data file** (`.xlsx`): the raw workbook, or stage 3 output when run
  inside `linelist-cleaning-pipeline`.
- **Boundary file** (GeoJSON, WGS84 lon/lat, Polygon or MultiPolygon).
- **Config** (`geolocation_config.yaml`), from
  `references/geolocation_config_template.yaml`. Required. The script stops
  unless `confirmed_by_user: true`.
- Optional: `<out root>/input-validation/manifest.json` (which sheets are
  data tables, for adding `row_id`).

## Setup: draft the config, then ask once

1. Find the boundary file in `manifest.json` (`role: reference`) and the
   feature property that holds the area names.
2. List as `place_name_columns` every column whose values are mostly those
   names (see `data-profiling/value_variants.csv`).
3. List as `points` each table with longitude/latitude columns, and its
   area column when it has one.
4. Add `population_table` if a table holds population by area.
5. Show the draft in one message and ask the user to confirm or correct it.
   Then set `confirmed_by_user: true`. Never confirm it yourself.
6. After the first run, show the MEDIUM and flagged variants from the
   report. Add the spellings the user confirms to `aliases` and re-run.

## Run

```bash
python .agents/skills/geolocation-validation/scripts/validate_geolocation.py \
  --input <data file> --config <geolocation_config.yaml> \
  --out-root <scenario folder>/cleaned
```

`--out-root` defaults to the nearest `cleaned/` folder, else
`<data-scenario folder>/cleaned/`, else `<data root>/cleaned/`. Needs
`openpyxl`, `pyyaml`; `rapidfuzz` is used when installed (else `difflib`).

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
| `OPEN_RING`, `AREA_MISMATCH`, `POPULATION_MISMATCH`, `POPULATION_MISSING`, `LEGACY_CRS`, … | Boundary file problems (area tolerance `area_tolerance_km2`, default 5) | flagged; the boundary file is never edited |

## Outputs

A new folder per run, `<out root>/geolocation-validation/<yyyyMMdd_HHmmss>/`:

- `<input name>.xlsx`: cleaned copy; fixed cells yellow, flagged orange. A
  `row_id` column (`{table}:{spreadsheet row}`) is added first to data
  sheets that lack it.
- `changes.csv`: `row_id, table, column, old_value, new_value, action,
  rule, skill` plus `confidence, explanation, cleaned_at`. Boundary
  findings use the area name as `row_id` and `boundaries` as `table`.
- `boundary_checks.csv`: one row per area (closed, area reported vs
  computed, population boundary vs table, status).
- `geolocation_report.md`: input and boundary SHA-256, boundary checks,
  every place-name variant and what it became, point results, counts per
  rule and a verification re-read from the saved file.
- `geolocation_config.yaml` (copy used) and `run_command.txt`.

The inputs are never edited; the run exits with code 2 if a hash changed.

## In the pipeline

Stage 4 of `linelist-cleaning-pipeline`: input = stage 3 output, output =
the cleaned workbook above. Record it in `pipeline_state.json` as
`{"skill": "geolocation-validation", "status": "done", "output": "<run folder>/<input name>.xlsx"}`.
Flagged rows go to the pipeline's `unresolved_issues.csv`.

## Rules for the agent

- Never guess a place: if two areas are possible, flag it.
- Never move a point to fit its area, or rename an area to fit its point.
- Place and facility names are fine to show; do not show a person's
  coordinates or address in chat.
