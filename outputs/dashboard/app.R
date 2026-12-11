# Time, place, person dashboard built from epishiny modules.
#
# Run from the project root:  Rscript -e 'shiny::runApp("dashboard")'
# Needs the files written by dashboard/prepare_data.R in dashboard/data/.
# Paths below are relative to this app folder (runApp sets the working directory).

library(shiny)
library(bslib)
library(sf)
library(dplyr)
library(epishiny)

# ---- Options -----------------------------------------------------------------------
options(
  epishiny.week.start = 1, # epiweeks start on Monday
  epishiny.count.label = "Cases", # y-axis and table label (default "Patients")
  epishiny.na.label = "Not recorded" # label for missing values in groups
)

# ---- Data ------------------------------------------------------------------------------
ll <- readRDS("data/linelist.rds")
areas <- readRDS("data/areas.rds")
meta <- readRDS("data/meta.rds")

# Classifications shown. Ruled-out alerts are not cases, so they are left out of
# a time, place, person description. Add "Not a case" here to show all alerts.
case_types <- c("Confirmed case", "Suspected case")
df <- ll |>
  filter(case_type %in% case_types) |>
  mutate(case_type = droplevels(case_type))

# ---- Variables passed to the modules -----------------------------------------------
# Names are the labels the user sees; values are column names.
date_vars <- c(
  "Date of onset" = "date_of_onset",
  "Date of report" = "date_of_notification",
  "Date of admission" = "date_of_admission",
  "Date of outcome" = "date_of_outcome"
)
group_vars <- c(
  "Classification" = "case_type",
  "Sub-county" = "sub_county",
  "Sex" = "sex",
  "Age group" = "age_group",
  "Outcome" = "outcome",
  "Hospital" = "hospital"
)

# One boundary layer. join_by: LHS = column in the sf, RHS = column in the data.
geo_data <- geo_layer(
  layer_name = "Sub-county",
  sf = areas,
  name_var = "sub_county",
  pop_var = "population",
  join_by = c("sub_county" = "sub_county")
)

# ---- Text --------------------------------------------------------------------------
fmt_date <- function(d) format(d, "%d %b %Y")
incomplete_from <- meta$extract_date - ceiling(meta$delay_p90)
time_note <- sprintf(
  "Half of cases are reported within %s days of onset and 90%% within %s days, so onsets from %s are incomplete and the latest bars will rise as reports arrive.",
  meta$delay_median,
  ceiling(meta$delay_p90),
  fmt_date(incomplete_from)
)
subtitle <- sprintf(
  "%s confirmed and suspected cases. Data extract %s.",
  format(nrow(df), big.mark = ","),
  fmt_date(meta$extract_date)
)

# ---- UI ------------------------------------------------------------------------------
ui <- page_navbar(
  title = tags$span(
    "Outbreak dashboard — scenario A (5 sub-counties)",
    tags$small(class = "text-muted ms-2", subtitle)
  ),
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
    layout_columns(
      col_widths = c(12, 7, 5),
      row_heights = c("520px", "560px"),
      time_ui(
        id = "time",
        title = "Time",
        tooltip = time_note,
        date_vars = date_vars,
        group_vars = group_vars,
        group_var_default = "case_type",
        ratio_line_lab = "Show CFR line?"
      ),
      place_ui(
        id = "place",
        title = "Place",
        geo_data = geo_data,
        group_vars = group_vars,
        choro_pal_default = "Reds"
      ),
      person_ui(
        id = "person",
        title = "Person"
      )
    )
  ),
  nav_panel(
    title = "About the data",
    icon = icon("table"),
    value = "data",
    card(
      card_header("About the data"),
      tags$ul(
        tags$li(sprintf(
          "Source: %s, one row per validated alert. %s duplicate rows were removed.",
          meta$source,
          meta$n_dups
        )),
        tags$li(
          "Shown: confirmed and suspected cases. Suspected cases have not been tested yet, and most tested alerts are ruled out, so suspected counts are an upper bound."
        ),
        tags$li(time_note),
        tags$li("CFR line: deaths / (deaths + recoveries). Cases with a pending outcome are left out."),
        tags$li(
          "Map attack rates use the whole sub-county population. Investigation rates differ between sub-counties, so differences partly reflect surveillance effort."
        ),
        tags$li(
          "Clicking a bar on the epicurve or a sub-county on the map filters the other charts. Reset in the sidebar clears all filters."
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
    show_ratio = TRUE,
    ratio_var = "outcome",
    ratio_lab = "CFR",
    ratio_numer = "Died",
    ratio_denom = c("Died", "Recovered"),
    place_filter = map_click,
    filter_info = app_data$filter_info,
    filter_reset = app_data$filter_reset
  )

  person_server(
    id = "person",
    df = app_data$df,
    sex_var = "sex",
    male_level = "Male",
    female_level = "Female",
    age_var = "age",
    age_breaks = c(0, 5, 15, 25, 35, 45, 55, 65, Inf),
    time_filter = bar_click,
    place_filter = map_click,
    filter_info = app_data$filter_info
  )
}

shinyApp(ui, server)
