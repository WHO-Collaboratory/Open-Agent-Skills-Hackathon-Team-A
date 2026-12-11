---
name: outbreak-dashboard
description: "Builds an interactive R Shiny dashboard that describes an outbreak by time, place and person from the cleaned case linelist, using the filter, time, place and person modules of the epishiny package. Use when asked for an outbreak or epidemic dashboard, an interactive time-place-person (descriptive epidemiology) view of linelist data, an epicurve + map + age-sex pyramid app, or an epishiny or Shiny dashboard of cases."
compatibility: R
---

# Outbreak dashboard — epishiny time, place, person

The dashboard is a Shiny app made of four epishiny modules wired together:
**filter** (sidebar), **time** (epicurve), **place** (map) and **person**
(age-sex pyramid). Clicking a bar or a region filters the other modules. Do
not hand-build charts, maps or filters that these modules already provide.

## Inputs

- Required: the **cleaned, analysis-ready linelist** (C3) from
  `clean-linelist` — the timestamped workbook under the data folder's
  `processed/` (or the anonymised workbook when sharing rules say so). One
  row per case or alert, with at least one date column (onset is the default
  axis), a place column whose values match a boundary name, and numeric age
  plus a sex column for the person module. Never `raw/` data.
- Required for the map: boundaries readable by `sf::read_sf()` (GeoJSON,
  shapefile) with a name column matching the linelist place column, ideally
  with a population column (enables the attack-rate choropleth).
- For cross-checks: the **C5 place tables** under `outputs/descriptive/place/`
  from `descriptive-aggregates` — verify the map's counts and attack rates
  against them instead of re-deriving by hand.
- Optional: extract date, case classification column, outcome column (for
  the CFR line), hospital column, data dictionary.

## Tools and resources

- R packages: `epishiny` (>= 0.1.0), `shiny`, `bslib`, `sf`, `dplyr`,
  `readxl`. **epishiny is GitHub-only** (not on CRAN): install with
  `pak::pak("epicentre-msf/epishiny", dependencies = TRUE)` — this needs
  internet access; without it, and without a pre-installed copy, the
  dashboard cannot be built (say so and stop). Version 0.1.0 changed several
  arguments; check `packageVersion("epishiny")` and do not use pre-0.1.0
  examples from the web.
- `templates/prepare_data.R`: load, recode and check the data; save `.rds`
  files for the app. **Every dataset-specific value (paths, sheet, column
  roles, factor codes) lives in its CONFIGURATION block** — adapt only that.
- `templates/app.R`: the dashboard with the four modules wired correctly and
  its own CONFIGURATION block (title, variables shown, CFR levels, labels).
- `references/epishiny.md`: module arguments, return values, wiring and
  gotchas. Read it before changing the wiring or module arguments.
- Styling: apply `epi-figures`' `references/style-guide.md` where epishiny
  exposes it — the count/NA labels, a sequential choropleth palette aligned
  with the guide, and page typography via `bslib::bs_theme()`. Neutral
  branding by default.

## Instructions

1. **Inspect the data first.** List the sheets, columns, types and value
   sets (`table(useNA = "always")` for categories, `summary()` for dates and
   age). Never read or use values of person identifier columns (names, phone
   numbers, addresses). Read the data dictionary. Compare record counts with
   any stated totals. Do not build anything until you know which columns map
   to date, place, age, sex, classification and outcome.
2. **Create the app folder** `scripts/reporting/dashboard/` and copy both
   templates into it. Edit the copies, not the templates.
3. **Fill `prepare_data.R`'s CONFIGURATION block**: paths, sheet, column
   roles, factor codes, age bands matching the population denominators.
   Keep `dedupe = FALSE` for pipeline-cleaned (C3) data — `clean-linelist`
   already deduplicated, and removing again risks dropping legitimate
   repeats; set it TRUE only for data that bypassed the pipeline, and state
   the rule used and how many rows were removed. Turn meaningful blanks into
   explicit levels (outcome blank = "Pending", hospital blank =
   "Not admitted"); leave truly unknown values as `NA` ("Not recorded").
   Keep the checks table; stop if place names do not match the boundaries.
4. **Run it** from the project root:
   `Rscript scripts/reporting/dashboard/prepare_data.R`. Read the printed
   checks. If totals disagree with stated figures or the C5 tables, say so
   and explain the difference before going on.
5. **Fill `app.R`'s CONFIGURATION block**: title (disease + place),
   `case_types` shown, `date_vars`, `group_vars`, geo layer columns, CFR
   numerator/denominator levels, `male_level`/`female_level`, age breaks,
   and the "About the data" text. Keep the module wiring exactly as in the
   template (see `references/epishiny.md`).
   - Describe **cases** by default (confirmed + suspected). Ruled-out alerts
     are not cases; include them only if the user asks.
   - Keep every label, the CFR definition and every caveat on the page itself.
   - Use a fill layout so the three modules fit on one screen; put the data
     information in a separate tab or modal dialog.
6. **Check the app.** Interactive check when a browser is available: start it
   in the background from the project root, e.g.
   `Rscript -e 'shiny::runApp("scripts/reporting/dashboard", port = 7311, launch.browser = FALSE)'`,
   open `http://127.0.0.1:7311`, and verify:
   - no errors in the R console (a warning that map exports need Chrome is
     harmless),
   - the epicurve total plus the "missing date" note equals the case count
     in the subtitle,
   - clicking a map region filters the epicurve and pyramid, and the sidebar
     Reset clears it,
   - the map attack rates agree with the C5 place table
     (`outputs/descriptive/place/`).
   Stop the server when done.

   **Non-interactive smoke test** (`runApp` cannot be verified headlessly):
   - Build the app object — this executes the data loading and the whole UI:
     `Rscript -e 'app <- source("scripts/reporting/dashboard/app.R")$value; stopifnot(inherits(app, "shiny.appobj")); cat("app object OK\n")'`
   - Then probe the server: start `runApp` in the background, wait a few
     seconds, and check the port answers, e.g.
     `curl -s -o /dev/null -w "%{http_code}" http://127.0.0.1:7311` returns
     `200`; kill the background process afterwards.
   - Report which check was run; a passing smoke test does not prove the
     click-filter interactions, so name them as untested.
7. **Stop and tell the user**, instead of building, if: there is no usable
   date or place column; place names cannot be matched to boundaries;
   epishiny cannot be installed (no internet, no pre-installed copy); or
   fewer than about 10 cases remain after preparation.

## Outputs

The app is code, so it lives under `scripts/` per `project-organisation`:

- `scripts/reporting/dashboard/prepare_data.R` — data preparation and checks.
- `scripts/reporting/dashboard/app.R` — the Shiny app.
- `scripts/reporting/dashboard/data/linelist.rds`, `areas.rds`, `meta.rds` —
  app inputs (no names or other direct identifiers).
- `scripts/reporting/dashboard/data/data_checks.csv` — record counts,
  duplicates, missing values, date and place checks.
- Report to the user: how to launch the app
  (`Rscript -e 'shiny::runApp("scripts/reporting/dashboard")'`), records in
  and out, missing values per key field, the reporting delay and incomplete
  period, which smoke test ran, any disagreement with stated totals or C5
  tables, and three or four headline findings by time, place and person.

## Success criteria

- `Rscript scripts/reporting/dashboard/prepare_data.R` runs without error
  and its counts match the stated totals and C5 tables, or the difference is
  explained.
- The app object builds headlessly, and (when checked interactively) the
  filter sidebar and the time, place and person modules all feed from
  `filter_server()`'s `df`; map and epicurve clicks filter the other modules
  and Reset clears them.
- The map shows an attack-rate choropleth (population supplied) agreeing
  with the C5 place table.
- The page states the data source, extract date, case definition shown, CFR
  definition and the incomplete recent period.
- No scenario- or dataset-specific value exists outside the two
  CONFIGURATION blocks.

## Limitations and human review

- **Offline limits**: epishiny installs only from GitHub, and the map's web
  tiles and image export need internet; offline, the map shows boundaries on
  a blank background. Boundaries with fictional coordinates sit on an
  unrelated real location, which the base map makes visible.
- Map image export needs Chrome/Chromium on the server (`chromote`).
- The CFR line excludes pending outcomes, which biases it while the outbreak
  is growing; the headline severity estimate belongs to `estimate-severity`,
  not this dashboard.
- Attack rates count only recorded cases, so differences between places
  partly reflect surveillance effort.
- A person must check the case definition shown, any deduplication applied,
  and any disagreement with official totals before the dashboard is shared.
