---
name: build-epi-dashboard
description: Build an interactive R Shiny dashboard that describes an outbreak by time, place and person from a case linelist, using the filter, time, place and person modules of the epishiny package. Use when asked for an outbreak or epidemic dashboard, an interactive "time, place, person" (descriptive epidemiology) view of linelist data, an epicurve + map + age-sex pyramid app, or an epishiny or Shiny dashboard of cases. Can add extra tabs or panels showing other analyses already in the project (severity, forecasts, nowcasts, Rt, delays, hospital burden, transmission chains).
---

# Build an epishiny time, place, person dashboard

The dashboard is a Shiny app made of four epishiny modules wired together:
**filter** (sidebar), **time** (epicurve), **place** (map) and **person**
(age-sex pyramid). Clicking a bar or a region filters the other modules. Do not
hand-build charts, maps or filters that these modules already provide.

When the user asks for it, the agent adds **extra modules** for other analyses
(for example severity, delays, forecasts, Rt, hospital burden, transmission
chains), usually built from outputs already saved in the project. Each goes in
its own tab unless it is computed from the filtered linelist rows, in which
case it also follows the epishiny filters.

## Inputs
Works with any case linelist. Get the file locations from the user or the
project (prefer cleaned/processed files over raw extracts); do not assume a path.
- Required: a patient-level linelist (one row per case or alert) in `.xlsx`,
  `.xls`, `.csv`, `.tsv`, `.rds` or `.parquet`, with
  - at least one date column (onset is the default epicurve axis),
  - a place column whose values match a boundary name.
- Required: boundaries readable by `sf::read_sf()` (geojson, shapefile,
  geopackage) with a name column matching the linelist place column, and
  ideally a population column (enables the attack-rate choropleth).
- Optional (each turns on a feature; leave it `NULL` in the configuration if absent):
  - age (numeric) **and** sex: the person module (age-sex pyramid),
  - case classification: shows cases only and groups the epicurve by class,
  - outcome: the CFR line on the epicurve,
  - report date: the reporting delay and incomplete-period caveat,
  - other categorical columns (hospital, ward...): extra group variables,
  - extract date (defaults to the latest date in the data), data dictionary.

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
- `references/extra-modules.md`: how to find other analysis outputs, decide
  between a separate tab and a filter-aware module, write and register a
  module. Read it before adding any extra module.
- `templates/R/helpers.R`: helpers for extra modules (apply map and epicurve
  clicks, describe active filters, source note, Wilson CI).
- `templates/modules/`: example extra modules. `mod_model_timeseries.R`
  (precomputed forecast, nowcast or Rt with 50/90% bands; follows the map
  click when the output is stratified by area) and `mod_outcome_ratio.R`
  (filter-aware crude CFR, or another ratio, by group).

## Instructions
1. **Inspect the data first.** List the sheets, columns, types and value sets
   (`table(useNA = "always")` for categories, `summary()` for dates and age). Never
   read or use values of person identifier columns (names, phone numbers, addresses).
   Read the data dictionary. Compare record counts with any stated totals
   (briefing, README). Do not build anything until you know which columns map
   to date, place, age, sex, classification and outcome.
2. **Create the project folder** `dashboard/` (or another name the user
   prefers) and copy both templates into it: `dashboard/prepare_data.R` and
   `dashboard/app.R`. Edit the copies, not the templates.
3. **Fill in the CONFIGURATION block of `prepare_data.R`.** It is the only
   place for dataset-specific values: file paths, column mapping (`cols`,
   `date_vars`, `report_date`), the raw-code-to-label maps
   (`sex_levels`, `classification_levels`, `outcome_levels`), which
   classification labels count as cases (`case_levels`), CFR levels, extra
   group variables, blank labels, age bands, title and place label. Set
   optional columns the data lacks to `NULL`. The rest of the script is
   generic; change it only to add checks. It:
   - removes duplicates by `dedup_rule`: `"ignore_id"` (rows identical apart
     from the id) catches re-entries but is only safe when the linelist has
     enough columns to tell cases apart; use `"exact"` for a thin linelist.
     State the rule used and how many rows were removed,
   - converts date columns to `Date` (Excel `POSIXct` or serials, ISO or
     day/month/year text) and counts values it could not parse; for messier
     dates, clean them first (for example with a date-cleaning step),
   - recodes categories to labelled factors in the order given; codes not in a
     map become `NA` ("Not recorded") and are counted in the checks,
   - renames the core fields to standard names (`place`, `classification`,
     `sex`, `age`, `age_group`, `outcome`) and keeps only the columns the
     dashboard uses, so names and other identifiers are never saved,
   - writes a checks table, stops if place names do not match the boundaries,
     and computes the onset-to-report delay (median, 90th percentile),
   - writes `meta.rds`, from which `app.R` takes its title, variables and labels.
   Choose age bands that match the population denominators. Add checks for
   anything else the dictionary or briefing makes testable.
4. **Run it** from the project root: `Rscript dashboard/prepare_data.R`. Read the
   printed checks. Fix the configuration if any values are unrecognised or
   unparsed. If totals disagree with stated figures, say so and explain the
   difference before going on.
5. **Review `app.R`.** It reads its settings from `data/meta.rds` and normally
   needs no data-specific edits; it drops the person module, CFR line and
   attack rates when the data has no age/sex, outcome or population. Adjust
   only the wording of the caveats in "About the data" (for example what
   suspected cases mean for this disease) and the layout. Keep the module
   wiring exactly as in the template (see `references/epishiny.md`).
   - Describe **cases** by default (the `case_levels` in the configuration).
     Ruled-out alerts are not cases; include them only if the user asks.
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
   If no browser is available, at least confirm the server answers
   (`curl -s -o /dev/null -w "%{http_code}" http://127.0.0.1:7311` gives 200)
   and the R log has no errors. If the port is busy, pick another one.
   Stop the server when done.
7. **Add extra modules if the user asked for them** (for example "include the
   forecast", "add the severity results", "show everything we have"). Follow
   `references/extra-modules.md`:
   - find the existing outputs and read their reports or metadata (data date,
     method, caveats); do not re-run models in the app. If a requested
     analysis has no outputs, say so and suggest running it first,
   - decide for each: **separate tab** (the default, for precomputed model
     outputs and other data sources, marked "Not affected by the sidebar
     filters"), or **filter-aware** (only for quantities computed live and
     cheaply from the filtered linelist rows; these read `ctx$df()` and apply
     the map and epicurve clicks),
   - list the files under `extra_outputs` in `prepare_data.R` and re-run it,
     copy `templates/R/helpers.R` and the module files you need to
     `dashboard/R/`, and register each module in `extra_modules` in `app.R`,
   - state on each module the source file and its data date, the method in
     one line, what the bands mean and the main caveat; warn if the analysis
     was run on older data than the dashboard extract,
   - check each module as in step 6 and against one or two values in its source file.
8. Stop and tell the user, instead of building, if: there is no usable date or
   place column; place names cannot be matched to boundaries; epishiny cannot be
   installed; or fewer than about 10 cases remain after cleaning.

## Outputs
- `dashboard/prepare_data.R`: data preparation and checks.
- `dashboard/app.R`: the Shiny app.
- `dashboard/data/linelist.rds`, `areas.rds`, `meta.rds`: app inputs (no names).
- `dashboard/data/data_checks.csv`: record counts, duplicates, missing values,
  date and place checks.
- If extra modules were added: `dashboard/R/helpers.R`, `dashboard/R/mod_*.R`
  and the copied outputs in `dashboard/data/extra/`.
- Report to the user: how to launch the app, records in and out (duplicates
  removed, which classifications are shown), missing values per key field, the
  reporting delay and incomplete period, any disagreement with stated totals,
  and three or four headline findings by time, place and person. For extra
  modules: which were added, where each output came from and its data date,
  which follow the filters and which do not, and any requested analysis that
  was not available.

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
- Each extra module shows values that match its source file, states its source,
  data date and method, and either follows the filters correctly or says it is
  not affected by them.

## Limitations and human review
- epishiny's map uses web tiles; offline the map shows boundaries on a blank
  background. Boundaries with fictional or projected coordinates sit on an
  unrelated real location, which the base map makes visible; transform them to
  WGS84 (`sf::st_transform(4326)`) if they are projected.
- Map image export needs Chrome/Chromium on the server (`chromote`).
- Extra modules show saved outputs as they were computed: they can be out of
  date relative to the linelist, and model outputs cannot be recomputed for a
  filtered subset. A person must check that each analysis matches the data
  extract and case definition used on the dashboard.
- The person module needs both age and sex; with only one of them it is left
  out.
- The CFR line excludes pending outcomes, which biases it while the outbreak is
  growing.
- Attack rates count only reported cases, so differences between places partly
  reflect surveillance and testing effort.
- A person must check the de-duplication rule, the case definition shown, and any
  disagreement with official totals before the dashboard is shared.
