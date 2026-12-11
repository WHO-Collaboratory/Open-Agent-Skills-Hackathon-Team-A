# Precomputed model time series (forecast, nowcast, Rt, estimated infections)
# as a median line with 50% and 90% bands, optional observed counts as bars,
# shaded periods by `type`, optional reference line, vertical event lines and
# extra shaded bands. Extended from the skill template
# (templates/modules/mod_model_timeseries.R) with:
#   headline     text shown on the right of the card header (key estimate)
#   vlines       list(list(date=, label=, color=)) vertical lines (e.g. campaign start)
#   extra_bands  list(list(from=, to=, color=, label=)) extra shaded x ranges
#   shade_colors one colour per shade_types entry
#   shade_label  wording of the "Shaded: ..." note (defaults to the type names)
#
# Not filter-aware: the sidebar filters do not apply (precomputed model output).

model_timeseries_ui <- function(id, title, headline = NULL) {
  ns <- NS(id)
  bslib::card(
    full_screen = TRUE,
    bslib::card_header(
      class = "d-flex justify-content-between align-items-center",
      tags$span(title),
      if (!is.null(headline)) tags$span(class = "badge text-bg-light fw-normal", headline)
    ),
    highcharter::highchartOutput(ns("chart"), height = "100%"),
    bslib::card_footer(uiOutput(ns("note")))
  )
}

model_timeseries_server <- function(id, ctx, file, extra_name = NULL,
                                    filter = list(),
                                    date_col = "date", median_col = "median",
                                    lower_50 = "lower_50", upper_50 = "upper_50",
                                    lower_90 = "lower_90", upper_90 = "upper_90",
                                    observed_col = NULL, observed_name = "Observed",
                                    type_col = NULL,
                                    shade_types = c("forecast"),
                                    shade_colors = NULL, shade_label = NULL,
                                    region_col = NULL, overall_region = "overall",
                                    y_label = "Cases", ref_line = NULL,
                                    ref_line_label = NULL,
                                    vlines = list(), extra_bands = list(),
                                    note = "") {
  dat <- utils::read.csv(file, stringsAsFactors = FALSE)
  dat[[date_col]] <- as.Date(dat[[date_col]])
  # Fixed selections, e.g. list(variable = "R", scenario = "baseline")
  for (v in names(filter)) dat <- dat[dat[[v]] %in% filter[[v]], , drop = FALSE]
  if (!nrow(dat)) stop("model_timeseries: no rows left in ", file, " after filtering")
  by_area <- !is.null(region_col) && any(dat[[region_col]] != overall_region)
  shaded <- if (!is.null(type_col)) {
    shade_types[shade_types %in% as.character(unique(dat[[type_col]]))]
  } else character(0)
  if (is.null(shade_colors)) {
    shade_colors <- rep(c("rgba(0,0,0,0.05)", "rgba(0,0,0,0.12)"), length.out = length(shade_types))
  }
  names(shade_colors) <- shade_types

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

      # One shaded x band per shaded type, plus any extra bands and event lines.
      plot_bands <- lapply(shaded, function(ty) {
        sh <- d[as.character(d[[type_col]]) == ty, , drop = FALSE]
        if (!nrow(sh)) return(NULL)
        list(from = min(sh$x), to = max(sh$x), color = unname(shade_colors[[ty]]))
      })
      plot_bands <- c(Filter(Negate(is.null), plot_bands), lapply(extra_bands, function(b) {
        list(from = highcharter::datetime_to_timestamp(as.Date(b$from)),
             to = highcharter::datetime_to_timestamp(as.Date(b$to) + 1),
             color = b$color %||% "rgba(192,57,43,0.08)")
      }))
      plot_lines <- lapply(vlines, function(v) {
        list(value = highcharter::datetime_to_timestamp(as.Date(v$date)),
             color = v$color %||% "#6C7A89", dashStyle = "ShortDash", width = 1.5, zIndex = 4,
             label = list(text = v$label, style = list(color = "#6C7A89", fontSize = "10px"),
                          rotation = 270, textAlign = "right"))
      })

      hc <- highcharter::highchart() |>
        highcharter::hc_title(text = NULL) |>
        highcharter::hc_xAxis(type = "datetime", plotBands = plot_bands, plotLines = plot_lines) |>
        highcharter::hc_yAxis(
          title = list(text = y_label), min = 0,
          plotLines = if (!is.null(ref_line)) list(list(
            value = ref_line, color = "#C0392B", dashStyle = "Dash", width = 1, zIndex = 5,
            label = list(text = ref_line_label, style = list(color = "#C0392B", fontSize = "10px"))
          ))
        ) |>
        highcharter::hc_tooltip(shared = TRUE, valueDecimals = 2, xDateFormat = "%d %b %Y")
      if (!is.null(observed_col) && observed_col %in% names(d)) {
        hc <- hc |> highcharter::hc_add_series(
          d, "column", highcharter::hcaes(x = x, y = .data[[observed_col]]),
          name = observed_name, color = "#B0B7C3", pointPadding = 0, groupPadding = 0
        )
      }
      hc |>
        highcharter::hc_add_series(d, "arearange",
          highcharter::hcaes(x = x, low = .data[[lower_90]], high = .data[[upper_90]]),
          name = "90% interval", color = "#4C78A8", fillOpacity = 0.2, lineWidth = 0) |>
        highcharter::hc_add_series(d, "arearange",
          highcharter::hcaes(x = x, low = .data[[lower_50]], high = .data[[upper_50]]),
          name = "50% interval", color = "#4C78A8", fillOpacity = 0.35, lineWidth = 0) |>
        highcharter::hc_add_series(d, "line",
          highcharter::hcaes(x = x, y = .data[[median_col]]),
          name = "Median", color = "#1F3A5F", marker = list(enabled = FALSE))
    })

    output$note <- renderUI({
      tags$small(
        class = "text-muted",
        if (by_area) tags$div(sprintf(
          "Showing: %s. Click an area on the map to show its estimates; Reset in the sidebar returns to the overall series.",
          region()
        )),
        if (length(shaded) || length(extra_bands)) tags$div(paste0(
          "Shaded: ",
          shade_label %||% paste(shaded, collapse = ", "),
          if (length(extra_bands)) paste0(
            if (length(shaded)) "; " else "",
            paste(vapply(extra_bands, \(b) b$label %||% "", ""), collapse = "; ")
          ),
          "."
        )),
        tags$div(note, " Not affected by the sidebar filters."),
        if (!is.null(extra_name)) tags$div(source_note(ctx$meta, extra_name))
      )
    })
  })
}
