# Precomputed model time series (forecast, nowcast, Rt, estimated infections)
# as a median line with 50% and 90% bands, optional observed counts as bars,
# and a shaded forecast / partial-data period.
#
# Not filter-aware: the sidebar filters do not apply. If the file has a region
# column whose values match the linelist place, the chart follows the map click.
# Copy to dashboard/R/mod_model_timeseries.R and register it in app.R, e.g.:
#   list(id = "forecast", title = "Forecast", icon = "chart-line", placement = "tab",
#        ui = function(id) model_timeseries_ui(id, "Forecast of reported cases"),
#        server = function(id, ctx) model_timeseries_server(
#          id, ctx, file = "data/extra/forecast.csv", extra_name = "forecast",
#          filter = list(variable = "reported_cases", scenario = "central"),
#          observed_col = "observed_confirm", type_col = "type",
#          shade_types = c("forecast"), region_col = "region",
#          y_label = "Reported cases per day",
#          note = "EpiNow2 forecast; bands are 50% and 90% credible intervals."))

model_timeseries_ui <- function(id, title) {
  ns <- NS(id)
  bslib::card(
    full_screen = TRUE,
    bslib::card_header(title),
    highcharter::highchartOutput(ns("chart"), height = "100%"),
    bslib::card_footer(uiOutput(ns("note")))
  )
}

model_timeseries_server <- function(id, ctx, file, extra_name = NULL,
                                    filter = list(),
                                    date_col = "date", median_col = "median",
                                    lower_50 = "lower_50", upper_50 = "upper_50",
                                    lower_90 = "lower_90", upper_90 = "upper_90",
                                    observed_col = NULL, type_col = NULL,
                                    shade_types = c("forecast"),
                                    region_col = NULL, overall_region = "overall",
                                    y_label = "Cases", ref_line = NULL, note = "") {
  dat <- utils::read.csv(file, stringsAsFactors = FALSE)
  dat[[date_col]] <- as.Date(dat[[date_col]])
  # Fixed selections, e.g. list(variable = "R", scenario = "central")
  for (v in names(filter)) dat <- dat[dat[[v]] %in% filter[[v]], , drop = FALSE]
  if (!nrow(dat)) stop("model_timeseries: no rows left in ", file, " after filtering")
  by_area <- !is.null(region_col) && any(dat[[region_col]] != overall_region)
  shaded <- if (!is.null(type_col)) intersect(shade_types, unique(dat[[type_col]])) else character(0)

  moduleServer(id, function(input, output, session) {
    region <- reactive({
      if (is.null(region_col)) return(NULL)
      pf <- ctx$place_filter()
      if (length(pf) && pf$region_select %in% dat[[region_col]]) pf$region_select else overall_region
    })

    plot_dat <- reactive({
      d <- dat
      if (!is.null(region_col)) d <- d[d[[region_col]] == region(), , drop = FALSE]
      d$x <- highcharter::datetime_to_timestamp(d[[date_col]])
      d[order(d$x), , drop = FALSE]
    })

    output$chart <- highcharter::renderHighchart({
      d <- plot_dat()
      validate(need(nrow(d) > 0, "No estimates for this selection."))
      hc <- highcharter::highchart() |>
        highcharter::hc_title(text = NULL) |>
        highcharter::hc_xAxis(type = "datetime") |>
        highcharter::hc_yAxis(title = list(text = y_label), min = 0) |>
        highcharter::hc_tooltip(shared = TRUE, valueDecimals = 2, xDateFormat = "%d %b %Y")
      if (!is.null(observed_col) && observed_col %in% names(d)) {
        hc <- hc |> highcharter::hc_add_series(
          d, "column", highcharter::hcaes(x = x, y = .data[[observed_col]]),
          name = "Observed", color = "#B0B7C3", pointPadding = 0, groupPadding = 0
        )
      }
      hc <- hc |>
        highcharter::hc_add_series(d, "arearange",
          highcharter::hcaes(x = x, low = .data[[lower_90]], high = .data[[upper_90]]),
          name = "90% interval", color = "#4C78A8", fillOpacity = 0.2, lineWidth = 0) |>
        highcharter::hc_add_series(d, "arearange",
          highcharter::hcaes(x = x, low = .data[[lower_50]], high = .data[[upper_50]]),
          name = "50% interval", color = "#4C78A8", fillOpacity = 0.35, lineWidth = 0) |>
        highcharter::hc_add_series(d, "line",
          highcharter::hcaes(x = x, y = .data[[median_col]]),
          name = "Median", color = "#1F3A5F", marker = list(enabled = FALSE))
      if (!is.null(type_col)) {
        sh <- d[d[[type_col]] %in% shade_types, , drop = FALSE]
        if (nrow(sh)) {
          hc <- hc |> highcharter::hc_xAxis(plotBands = list(list(
            from = min(sh$x), to = max(sh$x), color = "rgba(0,0,0,0.06)"
          )))
        }
      }
      if (!is.null(ref_line)) {
        hc <- hc |> highcharter::hc_yAxis(plotLines = list(list(
          value = ref_line, color = "#C0392B", dashStyle = "Dash", width = 1, zIndex = 5)))
      }
      hc
    })

    output$note <- renderUI({
      tags$small(
        class = "text-muted",
        if (by_area) tags$div(sprintf(
          "Showing: %s. Click an area on the map to show its estimates; Reset in the sidebar returns to the overall series.",
          region()
        )),
        if (length(shaded)) tags$div(sprintf("Shaded: %s.", paste(shaded, collapse = ", "))),
        tags$div(note, " Not affected by the sidebar filters."),
        if (!is.null(extra_name)) tags$div(source_note(ctx$meta, extra_name))
      )
    })
  })
}
