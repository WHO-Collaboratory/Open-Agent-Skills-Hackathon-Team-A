# Extra modules: adding other analyses to the dashboard

Read this before adding anything beyond the filter, time, place and person
modules. The core dashboard comes first: build and check it (SKILL.md steps
1-6) before adding extra modules.

## 1. Decide what to add

Add an extra module only when the user asks for it, or asks for "everything" /
"all the analyses", and the content exists or can be computed simply from the
linelist. Look for analysis outputs already in the project before building
anything, for example:

```bash
find . -path ./runs -prune -o \( -name "*.csv" -o -name "*.json" -o -name "*.rds" -o -name "*.md" \) -print \
  | grep -iE "output|result|analysis|forecast|nowcast|delay|severity|cfr|hospital|transmission|rt|chain|contact|sero"
```

Read each candidate's report (`*_report.md`), `metadata.json` or log first, to
know what it contains, the data date it was run on, and its caveats. Never
re-run a model inside the app: show its saved outputs. If the user asks for an
analysis that has no outputs, say so and suggest running that analysis first,
instead of improvising a model in the dashboard.

Typical outputs and what to show:

| Analysis | Typical files | Show | Filter-aware? |
|---|---|---|---|
| Severity / CFR | `cfr_summary.csv`, `cfr_by_stratum.csv`, `cfr_by_period.csv` | headline table + estimates by stratum with CIs | Tab with saved estimates; **plus** optional live crude CFR from the linelist (`templates/modules/mod_outcome_ratio.R`) |
| Hospital burden | `hospital_ratios.csv`, `occupancy_daily.csv`, `capacity.csv`, `length_of_stay.csv` | occupancy vs beds over time, ratios table | Tab, saved outputs; live admissions by hospital can follow the filters |
| Delay distributions | `<delay>_fits.csv`, `<delay>.json`, `summary.csv` | table of mean/median/95th with CIs, fitted density | Tab, saved outputs (a live empirical histogram of the delay can follow the filters) |
| Transmission (Rt, growth) | `timeseries.csv`, `summary.csv` | Rt over time with 50/90% bands, R = 1 line, latest estimate | Tab, saved outputs (`mod_model_timeseries.R`) |
| Nowcast / forecast | `nowcast.csv`, `forecast_timeseries.csv`, `forecast_summary.csv` | observed bars + median line + bands, forecast period shaded | Tab, saved outputs (`mod_model_timeseries.R`) |
| Intervention impact | `intervention_summary.csv`, `intervention_timeseries.csv` | Rt before/after with the intervention date marked | Tab, saved outputs |
| Transmission chains / contacts | contact list, `chains.csv`, edges/nodes | network (e.g. `visNetwork`, `epicontacts`), chain size table | Filter-aware if built from linelist ids: keep nodes whose case is in the filtered `df` |
| Serosurvey | `seroprevalence.csv`, `ascertainment_ifr.csv` | seroprevalence by area/age with CIs | Tab, saved outputs |

## 2. Tab or filter-aware?

The epishiny filters are **row filters on the case linelist**. A module can take
part in that filtering only if its content is computed from those rows.

Filter-aware (reads `ctx$df()`, follows the sidebar and the map/epicurve clicks):
- quantities computed live from the filtered linelist rows: crude CFR or
  admission ratio by group, empirical delays, admissions by hospital, case
  tables, chains built from case ids,
- cheap to recompute (well under a second); no model fitting.

Separate tab, **not** filtered (the default for anything precomputed):
- model outputs (Rt, nowcast, forecast, fitted delay distributions, adjusted
  CFR), which were estimated on a fixed dataset and cannot be recomputed for a
  subset,
- outputs from other data sources (serosurvey, lab, capacity).

Halfway option: a precomputed output stratified by place (a `region` column
with the same values as the linelist place) can follow the **map click**,
showing the clicked area when one is selected and the overall series
otherwise. `mod_model_timeseries.R` does this when given `region_col`. Do not
fake other filters on precomputed outputs.

Put every extra module in its own tab (`placement = "tab"`) by default. The
main Dashboard tab keeps time, place and person filling one screen. Add a card
to the Dashboard tab (`placement = "dashboard"`) only for a small, filter-aware
element the user asked to see there, and then check that the page still fits.
Because the sidebar is page-level, a filter-aware module in its own tab still
follows the filters.

Every module states on the page, in a card footer or note:
- the source file and the date of the data it was run on; warn if it differs
  from the dashboard extract date,
- the method in one line, what the bands are (e.g. 90% credible interval), and
  the main caveat,
- for precomputed modules: "Not affected by the sidebar filters", plus the
  population it covers (e.g. confirmed cases only); for filter-aware modules:
  the active filters (use `filter_note()`).

## 3. How to add a module

1. **Copy the outputs into the app.** In the CONFIGURATION block of
   `prepare_data.R`, list each file under `extra_outputs` (name = short
   name, value = path). The script copies them to `dashboard/data/extra/` and
   records the source path and modification time in `meta$extra`, so the app
   folder is self-contained and the page can show where each came from.
   Convert or slim large files there if needed (e.g. keep only the columns shown).
2. **Write the module** in `dashboard/R/mod_<name>.R` (Shiny loads every `.R`
   file in `R/` automatically). A module is two functions:
   - `<name>_ui(id)`: returns a `bslib::card()` (or `navset_card_tab()`),
   - `<name>_server(id, ctx, ...)`: `ctx` is a list holding the reactives
     `df`, `filter_info`, `filter_reset`, `time_filter`, `place_filter` and the
     `meta` list. Precomputed modules ignore the reactives.
   Start from a template in `templates/modules/` where one fits; copy
   `templates/R/helpers.R` to `dashboard/R/helpers.R` too.
3. **Register it** in `extra_modules` in `app.R`:
   ```r
   extra_modules <- list(
     list(id = "forecast", title = "Forecast", icon = "chart-line", placement = "tab",
          ui = function(id) model_timeseries_ui(id, title = "Forecast of reported cases"),
          server = function(id, ctx) model_timeseries_server(id, ctx, file = "data/extra/forecast.csv", ...))
   )
   ```
   `ui` and `server` take the id given; the app adds the tabs and calls the
   servers after the core modules. For `placement = "dashboard"` also give
   `width` (bootstrap columns, default 12).
4. **Check** each module as in SKILL.md step 6: no console errors, the numbers
   on the page match the source file (check one or two values by hand), and
   for filter-aware modules, a map click and a sidebar filter change the
   content and Reset restores it.

## 4. Writing filter-aware modules correctly

- `ctx$df()` holds the sidebar filters (date range and group filters). It is
  only updated when the user presses "update", and can be `NULL` at start:
  `req()` it.
- Map and epicurve clicks are **not** in `ctx$df()`; each module applies them.
  Use `apply_click_filters(df, ctx$time_filter(), ctx$place_filter())` from
  `R/helpers.R`. `time_filter()` is `NULL` or a list with `date_var`, `from`,
  `to`; `place_filter()` is `NULL` or a list with `geo_col` (the linelist place
  column) and `region_select`.
- `filter_note(ctx$filter_info(), ctx$time_filter(), ctx$place_filter())`
  returns the "Filters applied" text for the card footer.
- Small groups: show counts next to every ratio, and give ratios with fewer
  than ~10 in the denominator as "too few" or flag them. Keep table text ASCII:
  `renderTable` drops some non-ASCII characters such as an en dash.
- Keep heavy work out of reactives: precompute in `prepare_data.R` anything
  that does not depend on the filters.

## 5. Charts and packages

- Use `highcharter` for interactive charts (epishiny already depends on it,
  so the look matches) or `ggplot2` + `renderPlot`. Use `shiny::tableOutput`
  or `DT` for tables. Check a package is installed before using it, and list
  any new one in the report to the user.
- Plot uncertainty as bands (50% and 90%) around the median, never the median
  alone. Shade the forecast or "partial data" period and say what it is.
- Keep labels and colours consistent with the core modules (same case
  classes, same place names).
