# epishiny 0.1.0: what the dashboard needs

Source: package help pages (`?filter_ui`, `?time_ui`, `?place_ui`,
`?person_ui`, `?geo_layer`), NEWS and README at
<https://github.com/epicentre-msf/epishiny> and
<https://epicentre-msf.github.io/epishiny/>. The package is experimental: check
`packageVersion("epishiny")` and the help pages if anything below fails.

## Wiring

```
filter_server() ── app_data$df ───────────► time_server, place_server, person_server (df)
                ── app_data$filter_info ──► time_server, place_server, person_server (filter_info)
                ── app_data$filter_reset ─► time_server, place_server (filter_reset)
time_server()  ─── bar_click ─────────────► filter_server, place_server, person_server (time_filter)
place_server() ─── map_click ─────────────► filter_server, time_server, person_server (place_filter)
```

- `filter_server()` returns a **plain list** of three reactives. Write
  `app_data$df`, never `app_data()$df`, and pass them uncalled (no `()`, no
  `reactive()` wrapper).
- `time_server()` and `place_server()` each return a reactive that is `NULL`
  until a bar or region is clicked. Pass them uncalled.
- Call order in the server: `filter_server`, `place_server`, `time_server`,
  `person_server`. `bar_click` and `map_click` are used before they are
  assigned; this works because module arguments are evaluated lazily.
- `time_server()` has no `time_filter` argument; `person_server()` has no
  `filter_reset` argument. Do not pass them.
- The same `id` links each `*_ui()` to its `*_server()`. Pass the same
  `date_vars`, `group_vars`, `date_intervals` to UI and server.

## Functions and the arguments that matter

`filter_ui(id, date_vars = NULL, group_vars = NULL, ...)`
`filter_server(id, df, date_vars = NULL, group_vars = NULL, time_filter, place_filter, reset, date_intervals, date_interval_default, show_counts = TRUE)`
- `date_vars`: **named** character vector (names = labels, values = columns).
  Second argument of `filter_ui()`, so pass `group_vars` by name.
- At least one of `date_vars` / `group_vars` is required.
- The date filter is off until the user switches it on; while on, rows with that
  date missing are excluded. Group filters have no preset selection, so restrict
  the data (for example to cases) before passing `df`.
- Default wrapper is `bslib::sidebar()`: use the UI as `page_sidebar(sidebar = filter_ui(...))`.

`time_ui(id, date_vars, count_vars = NULL, group_vars = NULL, group_var_default = NULL, title = "Time", icon, tooltip = NULL, ..., ratio_line_lab = "Show ratio line?", use_sidebar = TRUE, ...)`
`time_server(id, df, date_vars, count_vars = NULL, group_vars = NULL, show_ratio = FALSE, ratio_var, ratio_lab, ratio_numer, ratio_denom, group_pal = epi_pals()$frost, na_colour = "#666666", place_filter, filter_info, filter_reset)`
- `group_var_default` is the 5th argument, before `title`: pass `title` by name.
- Ratio line for patient-level data: `ratio_var = "outcome"`,
  `ratio_numer = "Died"`, `ratio_denom = c("Died", "Recovered")` (values of the
  column, not counts).
- `tooltip` adds hover text to the card title: put the reporting-delay caveat there.
- Date intervals: any `seq.Date()` unit (`"day"`, `"week"`, `"2 weeks"`,
  `"month"`, ...). Default "week".

`geo_layer(layer_name, sf, name_var, join_by, pop_var = NULL)`
- `sf` must be an `sf` object. `pop_var` is a column **of the sf**, and turns
  on the attack-rate choropleth.
- `join_by`: a single shared column name, or `c("<sf column>" = "<data column>")`
  (left = geo, right = data).
- Several layers: pass `list(geo_layer(...), geo_layer(...))` with unique
  `layer_name`s; the user switches between them in the map options.

`place_ui(id, geo_data, count_vars = NULL, group_vars = NULL, title = "Place", ..., choro_pal_default = "Reds", use_sidebar = TRUE, ...)`
`place_server(id, df, geo_data, count_vars = NULL, group_vars = NULL, show_parent_borders = FALSE, choro_lab_rate = "Rate /100 000", choro_opacity = 0.7, base_maps, export_width, export_height, time_filter, filter_info, filter_reset)`
- The rate is per 100,000. Change only the label via `choro_lab_rate`.
- Palette is set in the UI (`choro_pal_default`, an RColorBrewer/viridis name).
- `base_maps`: leaflet provider names. CARTO tiles need `CARTO_API_KEY`;
  the default without a key is `Esri.WorldGrayCanvas`.
- Map image export needs Chrome/Chromium (`chromote`); otherwise a one-time
  warning is printed and export is disabled.

`person_ui(id, count_vars = NULL, title = "Person", ..., use_sidebar = FALSE, ...)`
`person_server(id, df, sex_var, male_level, female_level, age_group_var = NULL, age_var = NULL, count_vars = NULL, age_breaks = c(0, 5, 18, 25, 35, 50, Inf), age_labels, age_var_lab, age_group_lab, colours, filter_info, time_filter, place_filter)`
- `age_var` must be numeric; `age_group_var` (pre-binned) overrides it.
- `male_level` / `female_level` must be values present in `sex_var`. Other
  values and `NA` are reported as missing under the chart.
- Users can change age breaks in the card options.

## Global options (set before `shinyApp()`)

| Option | Default | Use |
|---|---|---|
| `epishiny.week.start` | 1 (Monday) | First day of the epiweek |
| `epishiny.week.letter` | "W" | Week label, e.g. 2026-W49 |
| `epishiny.count.label` | "Patients" | Count label on axes and tables |
| `epishiny.na.label` | "(Missing)" | Label for missing group values |

## Pre-0.1.0 code to avoid
- `filter_ui(date_var = ...)` (now `date_vars`, named vector).
- `app_data()$df` (now `app_data$df`).
- `place_server(choro_lab = , choro_pal = )` (now `choro_lab_rate`; palette in
  `place_ui(choro_pal_default = )`).
- `mapsf` is no longer used.

## Other entry points
- `epi_dashboard(df, modules = c("place", "time", "person"), include_filter = TRUE, ...)`
  builds a whole app in one call; the template wires the modules by hand
  instead, so the layout, labels and caveats can be controlled.
- `launch_module(module = "time" | "place" | "person", ...)` runs one module
  for a quick check.
- `launch_demo_dashboard("ebola")` shows a reference app.
