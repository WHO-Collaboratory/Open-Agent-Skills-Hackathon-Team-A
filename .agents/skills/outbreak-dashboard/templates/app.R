# Time, place, person dashboard built from epishiny modules.
#
# Run from the project root:
#   Rscript -e 'shiny::runApp("scripts/reporting/dashboard")'
# Needs the files written by prepare_data.R in ./data/.
# Paths below are relative to this app folder (runApp sets the working directory).
#
# Adapt ONLY the CONFIGURATION block; keep the module wiring exactly as it is
# (see references/epishiny.md).

library(shiny)
library(bslib)
library(sf)
library(dplyr)
library(epishiny)

# ---- CONFIGURATION -----------------------------------------------------------
# Every dataset-specific value lives here.
app_title    <- "<Disease> outbreak, <Area>"   # disease + place, no file names

# Classifications shown. Ruled-out alerts are not cases, so they are left out
# of a time, place, person description; add the "not a case" label to show all.
case_types   <- c("Confirmed case", "Suspected case")

# Names are the labels the user sees; values are column names in linelist.rds.
date_vars <- c(
  "Date of onset"     = "<date_onset column>",
  "Date of report"    = "<date_report column>"
  # , "Date of admission" = "<date_admission column>"
  # , "Date of outcome"   = "<date_outcome column>"
)
group_vars <- c(
  "Classification" = "case_type",
  "Area"           = "<area column>",
  "Sex"            = "sex",
  "Age group"      = "age_group",
  "Outcome"        = "outcome"
  # , "Hospital"     = "hospital"
)

geo_layer_name <- "<area unit label>"      # e.g. the admin level's name
geo_name_var   <- "<area name column>"     # in areas.rds
geo_pop_var    <- "<population column>"    # in areas.rds
geo_join_by    <- c("<geo column>" = "<linelist column>")  # LHS = sf, RHS = data

# CFR ratio line (values of the outcome column)
cfr_numer    <- "Died"
cfr_denom    <- c("Died", "Recovered")

# Person module
sex_var      <- "sex"
male_level   <- "Male"
female_level <- "Female"
age_var      <- "<numeric age column>"
age_breaks   <- c(0, 5, 15, 25, 35, 45, 55, 65, Inf)

count_label  <- "Cases"           # y-axis and table label (default "Patients")
choro_pal    <- "Blues"           # RColorBrewer/viridis name; keep it aligned
                                  # with the style guide's sequential ramp
# -------------------------------------------------------------------------------

# ---- Options (style guide: epi-figures/references/style-guide.md) -------------
options(
  epishiny.week.start  = 1,               # epiweeks start on Monday
  epishiny.count.label = count_label,
  epishiny.na.label    = "Not recorded"   # label for missing values in groups
)

# ---- Data ----------------------------------------------------------------------
ll    <- readRDS("data/linelist.rds")
areas <- readRDS("data/areas.rds")
meta  <- readRDS("data/meta.rds")

df <- ll |>
  filter(case_type %in% case_types) |>
  mutate(case_type = droplevels(case_type))

# One boundary layer. join_by: LHS = column in the sf, RHS = column in the data.
geo_data <- geo_layer(
  layer_name = geo_layer_name,
  sf         = areas,
  name_var   = geo_name_var,
  pop_var    = geo_pop_var,
  join_by    = geo_join_by
)

# ---- Text ------------------------------------------------------------------------
fmt_date <- function(d) format(d, "%d %b %Y")
incomplete_from <- meta$extract_date - ceiling(meta$delay_p90)
time_note <- sprintf(
  "Half of cases are reported within %s days of onset and 90%% within %s days, so onsets from %s are incomplete and the latest bars will rise as reports arrive.",
  meta$delay_median,
  ceiling(meta$delay_p90),
  fmt_date(incomplete_from)
)
subtitle <- sprintf(
  "%s cases shown (%s). Data extract %s.",
  format(nrow(df), big.mark = ","),
  paste(tolower(case_types), collapse = " and "),
  fmt_date(meta$extract_date)
)

# ---- UI --------------------------------------------------------------------------
ui <- page_navbar(
  title = tags$span(
    app_title,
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
        choro_pal_default = choro_pal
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
          "Source: %s, one row per record. %s duplicate rows were removed in preparation.",
          meta$source,
          meta$n_dups
        )),
        tags$li(sprintf(
          "Shown: %s. Suspected cases have not been confirmed by testing, so suspected counts are an upper bound.",
          paste(tolower(case_types), collapse = " and ")
        )),
        tags$li(time_note),
        tags$li("CFR line: deaths / (deaths + recoveries). Cases with a pending outcome are left out, which biases the CFR while the outbreak is growing."),
        tags$li(
          "Map attack rates use the whole area population. Investigation rates differ between areas, so differences partly reflect surveillance effort."
        ),
        tags$li(
          "Clicking a bar on the epicurve or an area on the map filters the other charts. Reset in the sidebar clears all filters."
        )
      )
    )
  )
)

# ---- Server ------------------------------------------------------------------------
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
    ratio_numer = cfr_numer,
    ratio_denom = cfr_denom,
    place_filter = map_click,
    filter_info = app_data$filter_info,
    filter_reset = app_data$filter_reset
  )

  person_server(
    id = "person",
    df = app_data$df,
    sex_var = sex_var,
    male_level = male_level,
    female_level = female_level,
    age_var = age_var,
    age_breaks = age_breaks,
    time_filter = bar_click,
    place_filter = map_click,
    filter_info = app_data$filter_info
  )
}

shinyApp(ui, server)
