---
name: outbreak-geocode-cleaning-skill
description: Audits, validates, and cleans geolocation data in outbreak
  surveillance datasets (facility/case longitude and latitude coordinates and
  GeoJSON administrative boundary files). Use when checking coordinates for text
  storage, out-of-range values, swapped lat/lon, sign errors, or point-in-polygon
  mismatches against claimed administrative units, or when producing a cleaned
  copy with a timestamped change archive.
---

# Outbreak Geocode Cleaning Skill

## Inputs
- **Required:**
  - Tabular file (`.xlsx` or `.csv`) containing point coordinates (e.g., `Hospitals` sheet with `longitude`, `latitude`, and an administrative unit column such as `Sub-county`).
  - Administrative boundary file (`.geojson`) containing `Polygon` or `MultiPolygon` features with matching administrative unit names (e.g., `sub_county`).
- **Optional:**
  - `sheet_name`: Worksheet containing coordinates (defaults to `Hospitals`, or auto-detected by coordinate column names).
  - `expected_bounds`: Bounding box `[min_lon, max_lon, min_lat, max_lat]` if points must lie within a known real-world region (note: synthetic/fictional datasets may intentionally be centered near `(0, 0)`).
  - `auto_fix`: Whether to apply high-confidence automated fixes (`true` by default: casts text coordinates to numeric floats and swaps `lat`/`lon` only when strictly proven by range or polygon membership) or run in audit-only mode (`false`).
  - `output_dir`: Destination folder for the cleaned copy, audit log, and timestamped change summary (defaults to a sibling `cleaned/` or `processed/` folder; never overwrites raw files).

## Tools and resources
- **Runtime / packages:**
  - Preferred: Python (`openpyxl`, `geopandas`, `shapely`, `pandas`) or R (`sf`, `readxl`, `writexl`).
  - Zero-dependency Windows fallback: PowerShell 5.1 with .NET `System.IO.Compression`, `System.Xml`, and ray-casting point-in-polygon geometry checks (when Python/R are unavailable).
- **Bundled scripts:** `scripts/clean_geocodes.ps1` (bundled in this skill folder) validates GeoJSON polygons, audits all point coordinates against their claimed polygons, converts text-stored coordinates to native numeric Excel cells, flags anomalies without fabricating locations, and exports a timestamped audit CSV (`geocode_cleaning_log_<YYYYMMDD_HHMMSS>.csv`) plus a timestamped Markdown change-explanation report (`geocode_cleaning_summary_<YYYYMMDD_HHMMSS>.md`) for archiving.
- **Reference data:** Workbook `Dictionary` and `Population` sheets (if present) to verify coordinate definitions, fictional-coordinate notes, and GeoJSON population totals.

## Instructions
1. **Inspect coordinate tables, GeoJSON, and metadata first.** Read the `Dictionary` sheet (or README) to check whether coordinates are real-world or fictional (e.g., centered near `(0, 0)`), and inspect raw cell types (`inlineStr` text vs. numeric) so type issues are not hidden by automatic parsing.
2. **Validate GeoJSON boundary geometry and attributes.** For every feature in `.geojson`, check:
   - Geometry type (`Polygon` / `MultiPolygon`), ring closure (first vertex equals last vertex), and part counts.
   - Coordinate validity (`-180 <= lon <= 180`, `-90 <= lat <= 90`, no `NaN`/null vertices).
   - Calculated polygon area vs. reported `area_km2` (if present) and feature `population` vs. workbook `Population` sheet sums (if present).
   - Presence of deprecated RFC 7946 `crs` fields (note as informational).
3. **Audit point coordinates (`longitude`, `latitude`).** For each record, check:
   - Missing, unparsable, or text-stored numeric strings (e.g., `inlineStr` in `.xlsx`).
   - Out-of-range values (`|lon| > 180` or `|lat| > 90`) or exact `(0, 0)` null-island placeholders (unless the dataset is explicitly fictional and centered near `(0, 0)`).
   - **Point-in-polygon check:** Test whether `(longitude, latitude)` falls inside its claimed administrative unit polygon.
   - **Diagnostic checks for misplaced points:** If a point falls outside its claimed polygon, test whether swapping `(latitude, longitude)` or flipping the sign of `lon` or `lat` places it inside the claimed polygon.
   - **Stop and ask the user** if >20% of points fall outside all polygons and the coordinate reference system (CRS) appears projected (e.g., UTM meters rather than WGS84 degrees) rather than decimal degrees.
4. **Create a non-destructive cleaned copy.** Copy the raw workbook to `output_dir` (never edit raw files in place).
5. **Apply only high-confidence, deterministic fixes (when `auto_fix=true`):**
   - **Text-to-numeric casting:** Convert text-stored numeric `longitude` and `latitude` cells to native numeric cells (preserving full decimal precision).
   - **Unambiguous `lat`/`lon` swap:** Swap only when `|lat| > 90` and `|lon| <= 90` AND swapping places the point inside its claimed polygon (or when explicitly confirmed by the user).
   - **Never fabricate missing coordinates or silently move ambiguous points** (e.g., points near a border or inside an adjacent sub-county—flag them for human review instead).
6. **Annotate, log, and archive a timestamped change explanation.** Append a `geocode_cleaning_notes` column to the cleaned coordinate sheet, export `geocode_cleaning_log_<YYYYMMDD_HHMMSS>.csv` (`Sheet`, `Row`, `RecordID`, `Column`, `Action`, `OldValue`, `NewValue`, `Reason`), and write a timestamped Markdown report `geocode_cleaning_summary_<YYYYMMDD_HHMMSS>.md` with the ISO 8601 run timestamp, input/output SHA-256 hashes, GeoJSON validation summary, itemized fixes, and unresolved flags.
7. **Run post-cleaning verification.** Re-read the cleaned output file to confirm 0 text-stored numeric coordinates remain, all values are within valid bounds, and point-in-polygon results match the audit log.

## Outputs
- **Cleaned dataset:** `<output_dir>/<original_name>_cleaned_geocodes.xlsx` (or `.csv`), preserving all other sheets and columns, with numeric coordinates and a `geocode_cleaning_notes` column.
- **Timestamped audit log:** `<output_dir>/geocode_cleaning_log_<YYYYMMDD_HHMMSS>.csv` listing every automated fix and every unresolved spatial/attribute flag.
- **Timestamped change-explanation report (for archiving):** `<output_dir>/geocode_cleaning_summary_<YYYYMMDD_HHMMSS>.md` with ISO 8601 timestamp, SHA-256 hashes, GeoJSON polygon checks, point-in-polygon summary, itemized fixes, and remaining flags.
- **Summary report in chat:** Concise overview of spatial validity, fixes applied, GeoJSON checks, and links to archived outputs.

## Success criteria
- Raw input files (`.xlsx` and `.geojson`) are completely unchanged (verified by SHA-256 hash).
- 0 valid numeric coordinates remain stored as text strings in the cleaned coordinate columns.
- Every coordinate record has been tested for WGS84 bounds and point-in-polygon membership against its claimed administrative unit.
- Every GeoJSON feature has been checked for ring closure, valid bounds, and area/population consistency (where attributes exist).
- Every modified cell and unresolved spatial anomaly is recorded in both `geocode_cleaning_log_<YYYYMMDD_HHMMSS>.csv` and `geocode_cleaning_summary_<YYYYMMDD_HHMMSS>.md`.

## Limitations and human review
- **Fictional vs. real-world coordinates:** Automated checks cannot distinguish intentional synthetic coordinates near `(0, 0)` from accidental "Null Island" defaults without dataset metadata (`Dictionary` or README).
- **Border proximity & administrative updates:** A facility genuinely located near a sub-county border (or serving a sub-county from just outside its boundary) may fail a strict point-in-polygon check; never auto-move such points without field verification.
- **Human review required before downstream use:**
  1. Confirm any flagged points outside their claimed polygon (or swapped/sign-flipped candidates) against source facility registries before mapping or spatial modelling.
  2. Review any GeoJSON area or population discrepancies and confirm whether multi-part polygons (exclaves/islands) are expected.
  3. Confirm whether legacy `crs` keys in GeoJSON should be stripped for strict RFC 7946 compliance.
