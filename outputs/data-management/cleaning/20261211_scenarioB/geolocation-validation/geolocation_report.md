# Geolocation validation report: CLEAN (fixes applied)

Cleaning time: 2026-12-11T13:59:59+01:00

- Input: `data-scenario-B/cleaned/schema-standardization/20261211_134826/outbreak_data_2026-04-29.xlsx` (SHA-256 `8469cb5a2a25…`)
- Boundaries: `data-scenario-B/raw/areas.geojson` (SHA-256 `4d440d46808f…`), 30 areas named by `ward`
- Inputs unchanged after the run: yes
- Output: `data-scenario-B/cleaned/geolocation-validation/20261211_135959/outbreak_data_2026-04-29.xlsx` (SHA-256 `87284e4326a1…`)

## Boundary checks

| Area | Closed | Reported km² | Computed km² | Population (boundary / table) | Status |
|---|---|---|---|---|---|
| Anrentor | yes | 36.47 | 36.47 | 39400.0 / 39400.0 | ok |
| Ilvelko | yes | 50.09 | 50.09 | 83900.0 / 83900.0 | ok |
| Sakari | yes | 60.42 | 60.42 | 15400.0 / 15400.0 | ok |
| Koli | yes | 48.34 | 48.34 | 6800.0 / 6800.0 | ok |
| Vami | yes | 45.28 | 45.28 | 8800.0 / 8800.0 | ok |
| Barko | yes | 63.97 | 63.97 | 30400.0 / 30400.0 | ok |
| Mimo | yes | 37.54 | 37.54 | 69800.0 / 69800.0 | ok |
| Lilo | yes | 41.55 | 41.55 | 13900.0 / 13900.0 | ok |
| Dabel | yes | 61.03 | 61.03 | 53100.0 / 53100.0 | ok |
| Torve | yes | 60.84 | 60.84 | 7400.0 / 7400.0 | ok |
| Ostsa | yes | 45.71 | 45.71 | 38800.0 / 38800.0 | ok |
| Feka | yes | 21.21 | 21.21 | 1300.0 / 1300.0 | ok |
| Nosmi | yes | 26.09 | 26.09 | 6000.0 / 6000.0 | ok |
| Renlo | yes | 62.08 | 62.08 | 9900.0 / 9900.0 | ok |
| Lira | yes | 40.07 | 40.07 | 52000.0 / 52000.0 | ok |
| Vakir | yes | 25.92 | 25.92 | 34700.0 / 34700.0 | ok |
| Nosbelli | yes | 31.12 | 31.12 | 7700.0 / 7700.0 | ok |
| Sanos | yes | 35.04 | 35.04 | 24500.0 / 24500.0 | ok |
| Feumlo | yes | 31.37 | 31.37 | 24600.0 / 24600.0 | ok |
| Velbelfe | yes | 23.88 | 23.88 | 28900.0 / 28900.0 | ok |
| Veil | yes | 20.24 | 20.24 | 33700.0 / 33700.0 | ok |
| Feostfe | yes | 39.63 | 39.63 | 55600.0 / 55600.0 | ok |
| Dateri | yes | 20.95 | 20.95 | 11300.0 / 11300.0 | ok |
| Tabar | yes | 18.72 | 18.72 | 31700.0 / 31700.0 | ok |
| Umanve | yes | 41.09 | 41.09 | 30200.0 / 30200.0 | ok |
| Marte | yes | 37.4 | 37.4 | 19800.0 / 19800.0 | ok |
| Kopolko | yes | 49.4 | 49.4 | 63600.0 / 63600.0 | ok |
| Pollitor | yes | 22.61 | 22.61 | 11600.0 / 11600.0 | ok |
| Zenmisa | yes | 36.96 | 36.96 | 10600.0 / 10600.0 | ok |
| Dukir | yes | 31.49 | 31.49 | 32500.0 / 32500.0 | ok |

## Place-name variants

| Value found | Standardised to | Rule | Rows |
|---|---|---|---|
| `BARKO` | Barko | GEO_NAME_FORMAT | 108 |
| `Barko ` | Barko | GEO_NAME_FORMAT | 107 |
| `barko` | Barko | GEO_NAME_FORMAT | 88 |
| `tabar` | Tabar | GEO_NAME_FORMAT | 92 |
| `Tabar ` | Tabar | GEO_NAME_FORMAT | 92 |
| `TABAR` | Tabar | GEO_NAME_FORMAT | 83 |
| `Bakro` | Barko | GEO_NAME_FUZZY | 104 |
| `Taabr` | Tabar | GEO_NAME_FUZZY | 87 |

## Points

| Table | Rows | Matched area | Mismatch | Text→number | Swapped | Unreadable | Out of bounds |
|---|---|---|---|---|---|---|---|
| facilities | 30 | 30 | 0 | 0 | 0 | 0 | 0 |

## What was done

761 values changed and 1 flags in `changes.csv`.

| Rule | Count |
|---|---|
| GEO_NAME_FORMAT (HIGH) | 570 |
| GEO_NAME_FUZZY (MEDIUM) | 191 |

## Verification (re-read from the saved workbook)

| Column | Filled cells | Not a boundary name |
|---|---|---|
| linelist.ward | 52957 | 0 |
| contacts.ward | 6354 | 0 |
| vaccinations.ward | 1080 | 0 |
| alerts.ward | 1740 | 0 |
| serosurvey.ward | 542 | 0 |
| facilities.ward | 30 | 0 |
| population.ward | 120 | 0 |
| mobility.origin | 900 | 0 |
| mobility.destination | 900 | 0 |

## Review before use

- Check every MEDIUM (fuzzy) standardisation in the variants table; add confirmed spellings to `aliases` and re-run.
- Values left unchanged (unknown or ambiguous) need the data owner; they are in `changes.csv` as flagged.
- Point/area mismatches are never moved: decide whether the coordinates or the area name is wrong.
- Boundary area and population mismatches concern the reference file, not the line list.
