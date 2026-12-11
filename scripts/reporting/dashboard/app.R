# Time, place, person dashboard for the scenario B influenza A(H5N12) outbreak,
# built from epishiny modules, with extra tabs for the saved modelling outputs.
#
# Run from the project root:
#   R -e "shiny::runApp('scripts/reporting/dashboard')"
# Needs the files written by scripts/reporting/dashboard/prepare_data.R in
# outputs/reporting/dashboard/data/ (project layout: app code under scripts/,
# prepared data under outputs/).
#
# Settings (title, columns, labels, CFR levels) come from meta.rds, which
# prepare_data.R writes from its CONFIGURATION block. Edit this file only for
# layout, wording of the caveats, or the extra modules registered below.
# Shiny loads every .R file in the app's R/ folder automatically.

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
# The prepared data lives under outputs/reporting/dashboard/data (relative to the
# repo root). shiny::runApp() sets the working directory to this app folder
# (scripts/reporting/dashboard), so both locations are tried.
data_dir <- local({
  cands <- c(
    "outputs/reporting/dashboard/data",         # wd = repo root (e.g. shiny::testServer)
    "../../../outputs/reporting/dashboard/data" # wd = this app folder (shiny::runApp)
  )
  hit <- Filter(dir.exists, cands)
  if (!length(hit)) {
    stop("Dashboard data not found. From the repo root, run:\n",
         "  Rscript scripts/reporting/dashboard/prepare_data.R")
  }
  normalizePath(hit[[1]])
})
extra_path <- function(name) file.path(data_dir, "extra", paste0(name, ".csv"))

ll    <- readRDS(file.path(data_dir, "linelist.rds"))
areas <- readRDS(file.path(data_dir, "areas.rds"))
zones <- if (file.exists(file.path(data_dir, "zones.rds"))) readRDS(file.path(data_dir, "zones.rds"))
meta  <- readRDS(file.path(data_dir, "meta.rds"))

# Describe cases only (confirmed + suspected). "Not a case" rows (ruled-out
# alerts) are left out. Add levels to case_levels in prepare_data.R to show them.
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

# Two boundary layers: wards and health zones (the user switches between them in
# the map options). join_by: LHS = column in the sf, RHS = column in the data.
geo_data <- Filter(Negate(is.null), list(
  geo_layer(
    layer_name = meta$place_label,
    sf = areas,
    name_var = meta$geo_name_var,
    pop_var = meta$geo_pop_var,
    join_by = setNames("place", meta$geo_name_var)
  ),
  if (!is.null(zones)) geo_layer(
    layer_name = meta$geo2_label,
    sf = zones,
    name_var = meta$geo2_name_var,
    pop_var = meta$geo2_pop_var,
    join_by = setNames(meta$geo2_name_var, meta$geo2_name_var)
  )
))

# ---- Text --------------------------------------------------------------------------
fmt_date <- function(d) format(d, "%d %b %Y")
time_note <- if (!is.null(meta$delay_p90)) {
  sprintf(
    "Half of cases are reported within %s days of onset and 90%% within %s days, so onsets from %s are incomplete and the latest bars will rise as reports arrive (see the Nowcast tab).",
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

# ---- Headlines for the extra tabs (read from the copied outputs) --------------------
# Transmission: latest Rt and P(Rt > 1) from the transmission summary.
tr_sum <- utils::read.csv(extra_path("transmission_summary"), stringsAsFactors = FALSE)
rt_headline <- sprintf(
  "Rt on %s: %s; P(Rt > 1) = %s",
  fmt_date(as.Date(tr_sum$target_date[tr_sum$measure == "R"][1])),
  tr_sum$estimate_formatted[tr_sum$measure == "R"][1],
  tr_sum$estimate_formatted[tr_sum$measure == "prob_growing"][1]
)

# Intervention: campaign effect on Rt from the intervention summary (primary window).
iv_sum <- utils::read.csv(extra_path("intervention_summary"), stringsAsFactors = FALSE)
iv_pri <- iv_sum[iv_sum$comparison == "primary", , drop = FALSE]
iv_d   <- iv_pri[iv_pri$measure == "delta_R", , drop = FALSE][1, ]
iv_headline <- sprintf(
  "Campaign effect: delta Rt = %.2f (90%% CrI %.2f to %.2f); P(reduced) = %.0f%%",
  iv_d$median, iv_d$lower_90, iv_d$upper_90,
  100 * iv_pri$mean[iv_pri$measure == "prob_reduced"][1]
)

# Hospital: current system-wide occupancy against total beds (main scenario).
occ_head <- utils::read.csv(extra_path("occupancy"), stringsAsFactors = FALSE, check.names = FALSE)
cap_head <- utils::read.csv(extra_path("capacity"), stringsAsFactors = FALSE)
# capacity.csv carries one row per hospital plus a system "Total" row.
beds_total <- cap_head$beds[cap_head$scenario == "main" & cap_head$hospital == "Total"][1]
if (is.na(beds_total)) beds_total <- sum(cap_head$beds[cap_head$scenario == "main"])
occ_main <- occ_head[occ_head$scenario == "main", , drop = FALSE]
occ_cur  <- occ_main$Total[which.max(as.Date(occ_main$date))]
hosp_headline <- sprintf(
  "System occupancy: %d%% of %s beds (%s, main scenario)",
  round(100 * occ_cur / beds_total), format(beds_total, big.mark = ","),
  fmt_date(max(as.Date(occ_main$date)))
)

# ---- Extra modules ----------------------------------------------------------------
# One tab per saved analysis. All are precomputed model/analysis outputs, so
# none follows the sidebar filters (each tab says so). See
# references/extra-modules.md in the build-epi-dashboard skill.
extra_modules <- list(

  list(
    id = "transmission", title = "Transmission (Rt)", icon = "viruses", placement = "tab",
    ui = function(id) model_timeseries_ui(
      id, title = "Effective reproduction number Rt, by date of infection",
      headline = rt_headline
    ),
    server = function(id, ctx) model_timeseries_server(
      id, ctx, file = extra_path("transmission"), extra_name = "transmission",
      filter = list(variable = "R"),
      observed_col = NULL, type_col = "type",
      shade_types = c("estimate based on partial data", "forecast"),
      shade_label = "light = estimate based on partial (right-truncated) data, dark = forecast (Rt held at its latest value)",
      y_label = "Rt", ref_line = 1, ref_line_label = "Rt = 1",
      vlines = list(list(date = "2026-03-24", label = "Vaccination campaign start")),
      note = paste(
        "EpiNow2 estimates from confirmed cases by date of onset, shifted to date of",
        "infection; bands are 50% and 90% credible intervals; the dashed red line marks",
        "Rt = 1 (growth above, decline below)."
      )
    )
  ),

  list(
    id = "nowcast", title = "Nowcast", icon = "clock-rotate-left", placement = "tab",
    ui = function(id) model_timeseries_ui(
      id, title = "Confirmed cases by date of onset: observed vs nowcast (reporting-delay adjusted)"
    ),
    server = function(id, ctx) model_timeseries_server(
      id, ctx, file = extra_path("nowcast"), extra_name = "nowcast",
      observed_col = "observed_confirm", observed_name = "Observed (reported so far)",
      type_col = "is_nowcast_window", shade_types = "TRUE",
      shade_label = "grey = nowcast window (last 21 days, counts still accumulating)",
      extra_bands = list(list(
        from = "2026-04-27", to = "2026-04-28", color = "rgba(192,57,43,0.10)",
        label = "red = last 2 days, where the estimate rests almost entirely on the delay model and is highly uncertain - read these two bars with caution"
      )),
      y_label = "Cases per day",
      note = paste(
        "EpiNow2 truncation model (onset-to-report delay, median 4 days) on confirmed",
        "cases with onset and report dates; bands are 50% and 90% credible intervals.",
        "The nowcast estimates how many cases with recent onsets are still unreported."
      )
    )
  ),

  list(
    id = "forecast", title = "Forecast", icon = "chart-line", placement = "tab",
    ui = function(id) bslib::layout_columns(
      col_widths = c(12, 12), row_heights = c("440px", "auto"),
      model_timeseries_ui(
        paste0(id, "_chart"),
        title = "14-day projection of reported cases (baseline scenario)"
      ),
      forecast_table_ui(paste0(id, "_tbl"))
    ),
    server = function(id, ctx) {
      model_timeseries_server(
        paste0(id, "_chart"), ctx, file = extra_path("forecast"), extra_name = "forecast",
        filter = list(variable = "reported_cases", scenario = "baseline"),
        observed_col = "observed_confirm", type_col = "type",
        shade_types = c("estimate based on partial data", "forecast"),
        shade_label = "light = estimate based on partial (right-truncated) data, dark = 14-day forecast",
        y_label = "Reported cases per day",
        note = paste(
          "EpiNow2 posterior predictions with future Rt held at its latest estimate;",
          "bands are 50% and 90% credible intervals. LOW RELIABILITY beyond ~2 generation",
          "times (~6 days): treat week 2 as indicative only."
        )
      )
      forecast_table_server(paste0(id, "_tbl"), ctx,
                            file = extra_path("forecast_summary"),
                            extra_name = "forecast_summary")
    }
  ),

  list(
    id = "severity", title = "Severity", icon = "heart-pulse", placement = "tab",
    ui = function(id) severity_ui(id),
    server = function(id, ctx) severity_server(
      id, ctx,
      cfr_summary_file = extra_path("cfr_summary"),
      cfr_stratum_file = extra_path("cfr_by_stratum"),
      ifr_file = extra_path("ascertainment_ifr")
    )
  ),

  list(
    id = "hospital", title = "Hospital burden", icon = "bed-pulse", placement = "tab",
    ui = function(id) hospital_ui(id, headline = hosp_headline),
    server = function(id, ctx) hospital_server(
      id, ctx,
      occupancy_file = extra_path("occupancy"),
      capacity_file = extra_path("capacity")
    )
  ),

  list(
    id = "surveillance", title = "Surveillance", icon = "clipboard-check", placement = "tab",
    ui = function(id) surveillance_ui(id),
    server = function(id, ctx) surveillance_server(id, ctx, file = extra_path("indicators"))
  ),

  list(
    id = "intervention", title = "Intervention", icon = "syringe", placement = "tab",
    ui = function(id) model_timeseries_ui(
      id, title = "Rt around the reactive vaccination campaign (started 24 Mar 2026)",
      headline = iv_headline
    ),
    server = function(id, ctx) model_timeseries_server(
      id, ctx, file = extra_path("intervention"), extra_name = "intervention",
      filter = list(variable = "R"),
      type_col = "type",
      shade_types = c("estimate based on partial data", "forecast"),
      shade_label = "light = estimate based on partial data, dark = forecast",
      y_label = "Rt", ref_line = 1, ref_line_label = "Rt = 1",
      vlines = list(
        list(date = "2026-03-24", label = "Campaign start"),
        list(date = "2026-04-07", label = "Earliest protection (campaign + 14 d lag)")
      ),
      note = paste(
        "Pre/post comparison of the same EpiNow2 fit by date of infection (no breakpoint",
        "model): Rt fell by about 0.12 (-8%) after the campaign plus the 14-day single-dose",
        "protection lag, with P(reduction) = 100%, but stayed above 1, so the epidemic kept",
        "growing. The smooth model cannot fully separate the campaign from other changes."
      )
    )
  )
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
          "Source: %s (anonymised linelist, pseudonymised names; no name is loaded into the app). %s duplicate rows were removed here; the upstream cleaning pipeline had already de-duplicated the linelist.",
          meta$source, meta$n_dups
        )),
        tags$li(sprintf(
          "Shown: %s (10,745 of 52,559 records). 'Not a case' rows are ruled-out alerts and are excluded. Suspected cases met the clinical definition but have no positive test (most were never tested or results are pending).",
          shown_text
        )),
        tags$li(time_note),
        if (meta$has_outcome) tags$li(sprintf(
          "CFR line: %s / (%s + %s). Cases with any other outcome (alive, in care) or a pending outcome are left out, which biases the crude line while the outbreak grows; the Severity tab holds the adjusted estimates.",
          tolower(meta$death_level), tolower(meta$death_level), tolower(meta$recovered_level)
        )),
        if (!is.null(meta$geo_pop_var)) tags$li(
          "Map attack rates are per 100,000 population of each ward or health zone (the per-100,000 scale is fixed by the mapping package; divide by 10 for a per-10,000 rate). Differences between areas partly reflect surveillance and testing effort."
        ),
        tags$li(
          "A reactive single-dose vaccination campaign started on 24 Mar 2026 (ward-by-ward); its estimated effect is on the Intervention tab."
        ),
        tags$li(
          "The extra tabs (Transmission, Nowcast, Forecast, Severity, Hospital burden, Surveillance, Intervention) show saved analysis outputs computed on the full dataset to 28 Apr 2026: the sidebar filters do not apply to them."
        ),
        tags$li(
          "Clicking a bar on the epicurve or an area on the map filters the other charts on the Dashboard tab. Reset in the sidebar clears all filters."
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
