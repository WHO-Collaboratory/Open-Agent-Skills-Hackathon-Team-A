# Complementary Standards Reference (Non-Go.Data Outbreak Tables)

WHO Go.Data covers individual-level cases, contacts, follow-ups, and lab samples. Use the standards below for **aggregate surveillance, health facility, demographic, modelling-matrix, geospatial, and package-metadata** tables.

---

## 1. Aggregate Surveillance Alerts (`Alerts`)
**Standards**: **WHO EWARS / IDSR** + **DHIS2 Aggregate Data Model**

| Canonical Column | Type | Standard Alignment / Rules |
|---|---|---|
| `alert_date` | date (`YYYY-MM-DD`) | ISO 8601 reporting period (optionally add `epi_week` as ISO `YYYY-Www`). |
| `admin_code` / `sub_county` | string (FK) | DHIS2 `orgUnit` / OCHA P-code; must match canonical admin boundaries. |
| `alerts_total` | integer (`≥ 0`) | Total alerts with this date of alert. |
| `alerts_investigated` | integer (`≥ 0`) | Subset of those alerts investigated. |
| `alerts_validated` | integer (`≥ 0`) | Subset of investigated alerts validated. |

**Validation checks**:
- `alerts_total ≥ alerts_investigated ≥ alerts_validated ≥ 0` on every row.
- Complete panel check: every `(alert_date, sub_county)` pair exists with no duplicate composite keys.
- Cross-check sum of `alerts_validated` against `Linelist` row count (note and explain any lag/extract-window discrepancy rather than forcing equality).

---

## 2. Health Facilities / Hospitals (`Hospitals`)
**Standards**: **WHO Master Facility List (MFL)** / **HeRAMS** (or **HL7 FHIR `Location`**) + **WGS 84 (`EPSG:4326`)**

| Canonical Column | Type | Standard Alignment / Rules |
|---|---|---|
| `facility_id` | string (PK) | Stable facility identifier (generated deterministically if absent). |
| `facility_name` | string | Canonical hospital/treatment-unit name (join target for `Linelist.hospital_name`). |
| `admin_code` / `sub_county` | string (FK) | Admin unit where facility is located. |
| `facility_type` | enum | Controlled vocabulary: `local`, `referral` (or MFL tier: `primary`, `secondary`, `tertiary`). |
| `outbreak_beds` | integer (`≥ 0`) | Dedicated outbreak/isolation bed capacity. |
| `longitude` | float | Numeric WGS 84 decimal degrees (`-180` to `180`); cast from string if needed. |
| `latitude` | float | Numeric WGS 84 decimal degrees (`-90` to `90`); cast from string if needed. |

**Validation checks**:
- Coordinates are numeric floats (not strings) and fall inside the bounding box/polygon of their declared `sub_county` in `areas.geojson` (flag mismatches).

---

## 3. Population Denominators (`Population`)
**Standards**: **OCHA COD-PS** (Common Operational Dataset – Population Statistics) + **HXL**

| Canonical Column | Type | Standard Alignment / Rules |
|---|---|---|
| `admin_code` / `sub_county` | string (FK) | Canonical admin unit key (`#adm2+code` / `#adm2+name`). |
| `age_group` | string | Standardized bracket (e.g., `0-4`, `5-14`, `15-64`, `65+`); verify exhaustive, non-overlapping bands. |
| `population` | integer (`> 0`) | Resident census count (`#population`). |

**Validation checks**:
- Unique `(sub_county, age_group)` composite key.
- Sum of `population` per `sub_county` reconciles with `areas.geojson` `population` attribute (flag any discrepancy).

---

## 4. Spatial / Demographic Contact & Mixing Matrices (`Mixing`)
**Standards**: **Epiverse / `socialmixr`** long-form contact matrix convention

| Canonical Column | Type | Standard Alignment / Rules |
|---|---|---|
| `origin` | string (FK) | Admin unit (or age group) of residence. |
| `destination` | string (FK) | Admin unit (or age group) of contacted individuals. |
| `share_of_contacts` | float | Proportion in `[0.0, 1.0]`. |

**Validation checks**:
- Complete Cartesian product (`N × N` pairs for `N` admin units, no duplicates).
- For every `origin`, `sum(share_of_contacts)` equals `1.0` within floating-point tolerance (`±0.001`).

---

## 5. Geospatial Administrative Boundaries (`areas.geojson`)
**Standards**: **RFC 7946 (GeoJSON)** + **OCHA COD-AB** (Administrative Boundaries & P-codes)

- **CRS**: WGS 84 (`EPSG:4326`), numeric coordinates `[lon, lat]`.
- **Properties**: Standardized `snake_case` keys (`admin_code`, `sub_county`, `population`, `area_km2`).
- **Validation checks**:
  - Valid geometries (`is_valid == True`, non-empty `Polygon`/`MultiPolygon`).
  - Exact 1-to-1 match of `sub_county` / `admin_code` across `areas.geojson`, `Population`, `Hospitals`, `Alerts`, `Mixing`, `Linelist`, `Contacts`, and `Serosurvey`.

---

## 6. Serosurvey Study & Assay Metadata (`Serosurvey` header metadata)
**Standards**: **WHO Unity Studies** / **SeroTracker** metadata conventions

Capture study-level metadata in `datapackage.json` (and `standardization_report.md`), because row-level tables do not store assay performance parameters:
- `assay_target` (e.g., pathogen-specific antibodies),
- `assay_sensitivity` (numeric in `[0, 1]`, e.g., `0.95`),
- `assay_specificity` (numeric in `[0, 1]`, e.g., `0.98`),
- `sampling_frame` (e.g., contacts sampled 2–4 weeks post-last-contact),
- `sero_window_days` (e.g., `[14, 28]`).

---

## 7. Multi-Table Packaging & Governance
**Standards**: **Frictionless Data Package (`datapackage.json` / Table Schema)** + **ISO 8601** + **WHO Data Sharing Policy (Pseudonymisation)**

Include in `datapackage.json`:
- Package metadata (`name`, `title`, `created`, `extract_date`, `standards_applied`),
- One `resources` entry per standardized table/GeoJSON with `schema.fields` (`name`, `type`, `format`, `description`, `constraints.enum`, `constraints.required`, `custom.standard_source`, `custom.standard_field`, `custom.terminology_code`),
- `primaryKey` and `foreignKeys` linking tables across the package,
- Explicit separation of PII (`pii_id_crosswalk.csv`) from analytical tables.
