# Places module report (clean-linelist module 2): CLEAN (fixes applied)

Cleaning time: 2026-12-11T11:32:34+01:00

- Input: `data-scenario-A/processed/outbreak_data_2027-01-09_schema_20261211_113224.xlsx` (SHA-256 `f1d51a640a57…`)
- Boundaries: `data-scenario-A/raw/areas.geojson` (SHA-256 `72c7074f4ea1…`), 5 areas named by `sub_county`
- Run config (C1): `outputs/data-management/intake/20261211_112505/run_config.yaml`
- Inputs unchanged after the run: yes
- Output: `data-scenario-A/processed/outbreak_data_2027-01-09_schema_20261211_113224_places_20261211_113234.xlsx` (SHA-256 `61dae6128d3f…`)

## Boundary checks

| Area | Closed | Reported km² | Computed km² (planar approx.) | Population (boundary / table) | Status |
|---|---|---|---|---|---|
| Surte | yes | None | 934.01 | 56400.0 / None | ok |
| Lova | yes | None | 676.79 | 87900.0 / None | ok |
| Tesasa | yes | None | 648.34 | 102600.0 / None | ok |
| Bartebar | yes | None | 485.31 | 68100.0 / None | ok |
| Selteli | yes | None | 573.92 | 35000.0 / None | ok |

## Place-name variants

| Value found | Standardised to | Rule | Rows |
|---|---|---|---|
| `Setleli` | Selteli | GEO_NAME_ALIAS | 9 |
| `Sutre` | Surte | GEO_NAME_ALIAS | 49 |
| `SELTELI` | Selteli | GEO_NAME_FORMAT | 19 |
| `Selteli ` | Selteli | GEO_NAME_FORMAT | 18 |
| `selteli` | Selteli | GEO_NAME_FORMAT | 16 |
| `SURTE` | Surte | GEO_NAME_FORMAT | 45 |
| `surte` | Surte | GEO_NAME_FORMAT | 39 |
| `Surte ` | Surte | GEO_NAME_FORMAT | 33 |

## Points

| Table | Rows | Matched area | Mismatch | Text→number | Swapped | Unreadable | Out of bounds |
|---|---|---|---|---|---|---|---|
| Hospitals | 5 | 5 | 0 | 10 | 0 | 0 | 0 |

## What was done

238 values changed and 1 flags in `changes.csv`.

| Rule | Count |
|---|---|
| GEO_NAME_ALIAS (HIGH) | 58 |
| GEO_NAME_FORMAT (HIGH) | 170 |
| P GEO_TEXT_TO_NUMBER | 10 |

## Verification (re-read from the saved workbook)

| Column | Filled cells | Not a boundary name |
|---|---|---|
| Linelist.sub_county | 1801 | 0 |
| Contacts.sub_county | 3561 | 0 |
| Serosurvey.sub_county | 600 | 0 |
| Alerts.sub_county | 980 | 0 |
| Hospitals.sub_county | 5 | 0 |
| Population.sub_county | 20 | 0 |
| Mixing.origin | 25 | 0 |
| Mixing.destination | 25 | 0 |

## Review before use

- Check every MEDIUM (fuzzy) standardisation in the variants table; add confirmed spellings to `aliases` and re-run.
- Values left unchanged (unknown or ambiguous) need the data owner; they are in `changes.csv` as flagged.
- Point/area mismatches are never moved: decide whether the coordinates or the area name is wrong.
- Boundary area and population mismatches concern the reference file, not the line list.
- The computed km² is a planar approximation, good for spotting gross errors, not for surveying.
