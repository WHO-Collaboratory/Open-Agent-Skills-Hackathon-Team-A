---
name: build-epi-dashboard
description: Build an interactive R Shiny dashboard that describes an outbreak by time, place and person from a case linelist, using the filter, time, place and person modules of the epishiny package. Use when asked for an outbreak or epidemic dashboard, an interactive "time, place, person" (descriptive epidemiology) view of linelist data, an epicurve + map + age-sex pyramid app, or an epishiny or Shiny dashboard of cases.
---

# Build an epishiny time, place, person dashboard

The dashboard is a Shiny app made of four epishiny modules wired together:
**filter** (sidebar), **time** (epicurve), **place** (map) and **person**
(age-sex pyramid). Clicking a bar or a region filters the other modules. Do not
hand-build charts, maps or filters that these modules already provide.

## Inputs
- Required: a patient-level linelist (one row per case or alert) with
  - at least one date column (onset is the default axis),
  - a place column whose values match a boundary name,
  - numeric age and a sex column, if the person module is to work.
- Required for the map: boundaries readable by `sf::read_sf()` (geojson,
  shapefile) with a name column that matches the linelist place column, and
  ideally a population column (enables attack-rate choropleth).
- Optional: extract date, case classification column, outcome column (for the
  CFR line), hospital, data dictionary.

In this project: `data-scenario-A/processed/outbreak_data_processed_2027-01-09.xlsx`
(sheet `Linelist`, dictionary in sheet `Dictionary`) and
`data-scenario-A/processed/areas.geojson` (`sub_county`, `population`). Use the
processed files, never `raw/`.

## Tools and resources
- R packages: `epishiny` (>= 0.1.0), `shiny`, `bslib`, `sf`, `dplyr`, `readxl`.
  If epishiny is missing: `pak::pak("epicentre-msf/epishiny", dependencies = TRUE)`.
  Version 0.1.0 changed several arguments; check `packageVersion("epishiny")`
  and do not use pre-0.1.0 examples from the web.
- `templates/prepare_data.R`: load, de-duplicate, recode and check the data;
  save `.rds` files for the app.
- `templates/app.R`: the dashboard, with the four modules wired correctly.
- `references/epishiny.md`: module arguments, return values, wiring and
  gotchas, taken from the package documentation. Read it before changing the
  wiring or module arguments.

## Instructions
1. **Inspect the data first.** List the sheets, columns, types and value sets
   (`table(useNA = "always")` for categories, `summary()` for dates and age). Never
   read or use values of person identifier columns (names, phone numbers, addresses).
   Read the data dictionary. Compare record counts with any stated totals
   (briefing, README). Do not build anything until you know which columns map
   to date, place, age, sex, classification and outcome.
2. **Create the project folder** `dashboard/` and copy both templates into it:
   `dashboard/prepare_data.R` and `dashboard/app.R`. Edit the copies, not the
   templates.
3. **Adapt `prepare_data.R`** to the data:
   - Remove duplicates. Check both exact duplicate rows and rows identical
     apart from the record id; state the rule used and how many were removed.
   - Convert every date column to `Date` (Excel gives `POSIXct`).
   - Recode categories to readable labels and factors with a sensible level
     order (classification, sex, outcome). Turn meaningful blanks into explicit
     levels (for example outcome blank = "Pending", hospital blank =
     "Not admitted"); leave truly unknown values as `NA` (shown as
     "Not recorded").
   - Add an age-group column whose bands match the population denominators.
   - Drop names and other direct identifiers before saving.
   - Keep the checks table; add checks for anything else the dictionary or
     briefing makes testable. Stop if place names do not match the
     boundaries.
   - Compute the onset-to-report delay (median, 90th percentile) to mark the
     incomplete recent period.
4. **Run it** from the project root: `Rscript dashboard/prepare_data.R`. Read the
   printed checks. If totals disagree with stated figures, say so and explain
   the difference before going on.
5. **Adapt `app.R`**: title, `case_types` shown, `date_vars`, `group_vars`,
   `geo_layer()` columns, CFR numerator/denominator levels, `male_level` /
   `female_level`, age breaks, and the "About the data" text. Keep the module
   wiring exactly as in the template (see `references/epishiny.md`).
   - Describe **cases** by default (confirmed + suspected). Ruled-out alerts
     are not cases; include them only if the user asks.
   - Keep every label, the CFR definition and every caveat on the page itself.
   - Use a fill layout for the time, place and person modules, so they all fit on 
     one screen without scrolling. Put the data information in a separate tab or modal dialog.
6. **Run and check the app.** Start it in the background from the project root,
   for example `Rscript -e 'shiny::runApp("dashboard", port = 7311, launch.browser = FALSE)'`,
   open `http://127.0.0.1:7311`, and check:
   - no errors in the R console (a warning that map exports need Chrome is
     harmless),
   - the epicurve total plus the "missing date" note equals the number of
     cases shown in the subtitle,
   - clicking a map region filters the epicurve and pyramid, and the sidebar
     Reset clears it,
   - the map attack rates agree with a quick manual check (cases / population).
   Stop the server when done.
7. Stop and tell the user, instead of building, if: there is no usable date or
   place column; place names cannot be matched to boundaries; epishiny cannot be
   installed; or fewer than about 10 cases remain after cleaning.

## Outputs
- `dashboard/prepare_data.R`: data preparation and checks.
- `dashboard/app.R`: the Shiny app.
- `dashboard/data/linelist.rds`, `areas.rds`, `meta.rds`: app inputs (no names).
- `dashboard/data/data_checks.csv`: record counts, duplicates, missing values,
  date and place checks.
- Report to the user: how to launch the app, records in and out (duplicates
  removed, which classifications are shown), missing values per key field, the
  reporting delay and incomplete period, any disagreement with stated totals,
  and three or four headline findings by time, place and person.

## Success criteria
- `Rscript dashboard/prepare_data.R` runs without error and its counts match the
  stated totals, or the difference is explained.
- The app starts without errors and shows the filter sidebar and the time, place
  and person modules, all fed from `filter_server()`'s `df`.
- Map and epicurve clicks filter the other modules, and Reset clears them.
- The map shows an attack-rate choropleth (population supplied) with correct
  values.
- The page states the data source, extract date, case definition shown, CFR
  definition and the incomplete recent period.

## Limitations and human review
- epishiny's map uses web tiles; offline the map shows boundaries on a blank
  background. Boundaries with fictional coordinates sit on an unrelated real
  location (here, the Gulf of Guinea), which the base map makes visible.
- Map image export needs Chrome/Chromium on the server (`chromote`).
- The CFR line excludes pending outcomes, which biases it while the outbreak is
  growing.
- Attack rates count only investigated, validated alerts, so differences between
  places partly reflect surveillance effort.
- A person must check the de-duplication rule, the case definition shown, and any
  disagreement with official totals before the dashboard is shared.
