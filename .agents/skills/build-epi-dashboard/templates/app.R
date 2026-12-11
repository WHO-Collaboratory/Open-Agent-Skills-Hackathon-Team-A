# Time, place, person dashboard built from epishiny modules.
#
# Run from the project root:  Rscript -e 'shiny::runApp("dashboard")'
# Needs the files written by dashboard/prepare_data.R in dashboard/data/.
# Paths below are relative to this app folder (runApp sets the working directory).
#
# Settings (title, columns, labels, CFR levels) come from data/meta.rds, which
# prepare_data.R writes from its CONFIGURATION block. Edit this file only for
# layout, wording of the caveats, or extra modules (see "Extra modules" below
# and references/extra-modules.md in the skill). Shiny loads every .R file in
# the app's R/ folder automatically: put extra module code there.

library(shiny)
library(bslib)
library(sf)
library(dplyr)
library(epishiny)

`%||%` <- function(x, y) if (is.null(x)) y else x

# ---- Options -----------------------------------------------------------------------
options(
  epishiny.week.start = 1,             # epiweeks start on Monday
  epishiny.count.label = "Cases",      # y-axis and table label (default "Patients")
  epishiny.na.label = "Not recorded"   # label for missing values in groups
)

# ---- Data ----------------------------------------------------------------------------
ll    <- readRDS("data/linelist.rds")
areas <- readRDS("data/areas.rds")
meta  <- readRDS("data/meta.rds")

# Describe cases only. Rows whose classification is not a case level (for
# example ruled-out alerts) are left out. Add levels to meta$case_levels in
# prepare_data.R to show them.
df <- ll
if (!is.null(meta$case_levels)) {
  df <- df |>
    filter(classification %in% meta$case_levels) |>
    mutate(classification = droplevels(classification))
}

# ---- Variables passed to the modules -----------------------------------------------
# Names are the labels the user sees; values are column names.
date_vars  <- meta$date_vars
group_vars <- meta$group_vars

# One boundary layer. join_by: LHS = column in the sf, RHS = column in the data.
geo_data <- geo_layer(
  layer_name = meta$place_label,
  sf = areas,
  name_var = meta$geo_name_var,
  pop_var = meta$geo_pop_var,
  join_by = setNames("place", meta$geo_name_var)
)

# ---- Text --------------------------------------------------------------------------
fmt_date <- function(d) format(d, "%d %b %Y")
time_note <- if (!is.null(meta$delay_p90)) {
  sprintf(
    "Half of cases are reported within %s days of onset and 90%% within %s days, so onsets from %s are incomplete and the latest bars will rise as reports arrive.",
    meta$delay_median,
    ceiling(meta$delay_p90),
    fmt_date(meta$extract_date - ceiling(meta$delay_p90))
  )
} else {
  "No report date was available, so the incomplete recent period could not be estimated. Recent weeks are likely to be under-counted."
}
shown_text <- if (!is.null(meta$case_levels)) {
  paste(tolower(paste(meta$case_levels, collapse = ", ")), "cases")
} else {
  "records"
}
subtitle <- sprintf(
  "%s %s. Data extract %s.",
  format(nrow(df), big.mark = ","),
  shown_text,
  fmt_date(meta$extract_date)
)

# ---- Extra modules ----------------------------------------------------------------
# Other analyses, one list entry each (empty = core dashboard only):
#   id        unique module id
#   title     tab title (or card title for placement "dashboard")
#   icon      Font Awesome icon name
#   placement "tab" (default: its own tab) or "dashboard" (a card under the
#             core modules; only for small filter-aware modules)
#   width     bootstrap columns for placement "dashboard" (default 12)
#   ui        function(id) returning a card
#   server    function(id, ctx); ctx holds the reactives df, filter_info,
#             filter_reset, time_filter, place_filter, and the meta list
extra_modules <- list(
  # list(id = "cfr", title = "Severity", icon = "heart-pulse", placement = "tab",
  #      ui = function(id) outcome_ratio_ui(id, "Crude CFR by group", group_vars),
  #      server = function(id, ctx) outcome_ratio_server(id, ctx))
)
placement <- function(m) m$placement %||% "tab"
extra_tabs <- Filter(\(m) placement(m) == "tab", extra_modules)
extra_cards <- Filter(\(m) placement(m) == "dashboard", extra_modules)

# ---- UI ------------------------------------------------------------------------------
module_cards <- list(
  time_ui(
    id = "time",
    title = "Time",
    tooltip = time_note,
    date_vars = date_vars,
    group_vars = group_vars,
    group_var_default = if ("classification" %in% group_vars) "classification",
    ratio_line_lab = "Show CFR line?"
  ),
  place_ui(
    id = "place",
    title = "Place",
    geo_data = geo_data,
    group_vars = group_vars,
    choro_pal_default = "Reds"
  ),
  if (meta$has_person) person_ui(id = "person", title = "Person")
)
module_cards <- Filter(Negate(is.null), module_cards)
core_widths <- if (meta$has_person) c(12, 7, 5) else c(12, 12)
module_cards <- c(module_cards, lapply(extra_cards, \(m) m$ui(m$id)))
col_widths <- c(core_widths, vapply(extra_cards, \(m) m$width %||% 12, numeric(1)))
row_heights <- c("520px", "560px", rep("500px", length(extra_cards)))

extra_panels <- lapply(extra_tabs, \(m) nav_panel(
  title = m$title, icon = icon(m$icon %||% "chart-simple"), value = m$id,
  class = "bslib-page-dashboard", m$ui(m$id)
))

ui <- page_navbar(
  title = tags$span(meta$title, tags$small(class = "text-muted ms-2", subtitle)),
  fillable = TRUE,
  sidebar = filter_ui(
    id = "filter",
    date_vars = date_vars,
    group_vars = group_vars
  ),
  nav_panel(
    title = "Dashboard",
    icon = icon("chart-column"),
    value = "dashboard",
    class = "bslib-page-dashboard",
    do.call(layout_columns, c(
      list(col_widths = col_widths, row_heights = row_heights),
      module_cards
    ))
  ),
  !!!extra_panels,
  nav_panel(
    title = "About the data",
    icon = icon("table"),
    value = "data",
    card(
      card_header("About the data"),
      tags$ul(
        tags$li(sprintf(
          "Source: %s. %s duplicate rows were removed.",
          meta$source, meta$n_dups
        )),
        tags$li(if (!is.null(meta$case_levels)) sprintf("Shown: %s.", shown_text) else "Shown: all records (the data has no case classification)."),
        tags$li(time_note),
        if (meta$has_outcome) tags$li(sprintf(
          "CFR line: %s / (%s + %s). Cases with any other or missing outcome are left out.",
          tolower(meta$death_level), tolower(meta$death_level), tolower(meta$recovered_level)
        )),
        if (!is.null(meta$geo_pop_var)) tags$li(sprintf(
          "Map attack rates are per 100,000 population of each %s. Differences between areas partly reflect surveillance and testing effort.",
          tolower(meta$place_label)
        )),
        tags$li(
          "Clicking a bar on the epicurve or an area on the map filters the other charts. Reset in the sidebar clears all filters."
        )
      )
    )
  )
)

# ---- Server ----------------------------------------------------------------------------
server <- function(input, output, session) {
  # Returns a plain list of reactives: pass app_data$df etc. without calling them.
  # bar_click and map_click are defined below; lazy evaluation makes this work.
  app_data <- filter_server(
    id = "filter",
    df = df,
    date_vars = date_vars,
    group_vars = group_vars,
    time_filter = bar_click,
    place_filter = map_click
  )

  map_click <- place_server(
    id = "place",
    df = app_data$df,
    geo_data = geo_data,
    group_vars = group_vars,
    choro_lab_rate = "Attack rate /100 000",
    time_filter = bar_click,
    filter_info = app_data$filter_info,
    filter_reset = app_data$filter_reset
  )

  bar_click <- time_server(
    id = "time",
    df = app_data$df,
    date_vars = date_vars,
    group_vars = group_vars,
    show_ratio = meta$has_outcome,
    ratio_var = "outcome",
    ratio_lab = "CFR",
    ratio_numer = meta$death_level,
    ratio_denom = c(meta$death_level, meta$recovered_level),
    place_filter = map_click,
    filter_info = app_data$filter_info,
    filter_reset = app_data$filter_reset
  )

  if (meta$has_person) {
    person_server(
      id = "person",
      df = app_data$df,
      sex_var = "sex",
      male_level = meta$male_level,
      female_level = meta$female_level,
      age_var = "age",
      age_breaks = meta$pyramid_breaks,
      time_filter = bar_click,
      place_filter = map_click,
      filter_info = app_data$filter_info
    )
  }

  # Extra modules, after the core ones so bar_click and map_click exist.
  ctx <- list(
    df = app_data$df,
    filter_info = app_data$filter_info,
    filter_reset = app_data$filter_reset,
    time_filter = bar_click,
    place_filter = map_click,
    meta = meta
  )
  for (m in extra_modules) m$server(m$id, ctx)
}

shinyApp(ui, server)
