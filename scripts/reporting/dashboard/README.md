# Scenario B outbreak dashboard (epishiny)

Interactive time / place / person dashboard for the influenza A(H5N12) outbreak
in Kirmi City (data to 2026-04-28), with extra tabs for the saved modelling
outputs. Built with the `build-epi-dashboard` skill using
[epishiny](https://epicentre-msf.github.io/epishiny/) 0.1.0.

## Layout (project path override)

The skill's default is a self-contained `dashboard/` folder; this project keeps
code under `scripts/` and generated data under `outputs/`:

| Skill default                 | This project                                  |
|-------------------------------|-----------------------------------------------|
| `dashboard/app.R`             | `scripts/reporting/dashboard/app.R`           |
| `dashboard/prepare_data.R`    | `scripts/reporting/dashboard/prepare_data.R`  |
| `dashboard/R/*.R` (modules)   | `scripts/reporting/dashboard/R/*.R`           |
| `dashboard/data/*.rds` + checks | `outputs/reporting/dashboard/data/`         |
| `dashboard/data/extra/*`      | `outputs/reporting/dashboard/data/extra/`     |

`app.R` resolves the data folder relative to the repo root: it tries
`outputs/reporting/dashboard/data` (when the working directory is the repo
root) and `../../../outputs/reporting/dashboard/data` (when `shiny::runApp()`
has set the working directory to the app folder).

## How to launch

From the repo root:

```sh
# 1. Prepare the data (only needed again if the linelist or analyses change)
Rscript scripts/reporting/dashboard/prepare_data.R

# 2. Run the app
R -e "shiny::runApp('scripts/reporting/dashboard')"
# or on a fixed port:
R -e "shiny::runApp('scripts/reporting/dashboard', port = 7311, launch.browser = FALSE)"
```

Requires R >= 4.6 with `epishiny` (>= 0.1.0), `shiny`, `bslib`, `sf`, `dplyr`,
`readxl`, `highcharter`, `ggplot2`.

## Inputs

- Linelist: `data-scenario-B/processed/outbreak_data_2026-04-29_clean_anon.xlsx`
  (sheet `linelist`, anonymised; the pseudonymised `case_name` column is never
  loaded into the app data).
- Boundaries: `data-scenario-B/raw/areas.geojson` (30 wards, population) and
  `data-scenario-B/raw/health_zones.geojson` (5 health zones, population).
- Extra tabs: saved outputs under `outputs/modelling/` and
  `outputs/descriptive/indicators/`, copied to
  `outputs/reporting/dashboard/data/extra/` by `prepare_data.R` (each tab
  states its source file and date).

## What the app shows

- **Dashboard** (follows the sidebar filters, map clicks and epicurve clicks):
  epicurve (day/week/month, groupable by classification, ward, zone, sex, age
  group, outcome, hospital, vaccination status; optional crude CFR line),
  choropleth map (ward and health-zone layers; case counts and attack rates),
  age-sex pyramid. Sidebar filters: date (any of 6 date columns),
  classification, ward, health zone, sex, outcome, age group, hospital,
  vaccination status. Confirmed + suspected cases only (10,745 of 52,559 rows;
  "Not a case" rows are excluded).
- **Transmission (Rt)**, **Nowcast**, **Forecast**, **Severity**,
  **Hospital burden**, **Surveillance**, **Intervention**: precomputed
  analyses, each marked "Not affected by the sidebar filters".
- **About the data**: source, case definitions, reporting-delay caveat, CFR
  definition, attack-rate note.

## Known compromises

- epishiny's attack-rate choropleth is fixed at per 100,000 population (the
  multiplier is hard-coded in the package); the requested per-10,000 rate is
  the shown value divided by 10, and the map and About tab say so.
- Extra tabs show saved model outputs as computed on the full dataset to
  2026-04-28; they cannot be recomputed for a filtered subset.
