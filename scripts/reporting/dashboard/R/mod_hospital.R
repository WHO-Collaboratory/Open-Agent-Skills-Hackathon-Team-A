# Hospital burden tab: saved daily bed occupancy per hospital against capacity,
# from the hospital-severity-burden skill. The three occupancy scenarios
# (lower / main / upper) come from the length-of-stay uncertainty.
# Precomputed: NOT affected by the sidebar filters.

hospital_ui <- function(id, title = "Hospital bed occupancy vs capacity", headline = NULL) {
  ns <- NS(id)
  bslib::layout_columns(
    col_widths = c(8, 4),
    bslib::card(
      full_screen = TRUE,
      bslib::card_header(
        class = "d-flex justify-content-between align-items-center",
        tags$span(
          title,
          selectInput(ns("unit"), NULL, choices = NULL, width = "240px")
        ),
        if (!is.null(headline)) tags$span(class = "badge text-bg-light fw-normal", headline)
      ),
      highcharter::highchartOutput(ns("chart"), height = "100%"),
      bslib::card_footer(uiOutput(ns("note")))
    ),
    bslib::card(
      bslib::card_header("Hospitals over capacity in the last 7 days"),
      tableOutput(ns("over_table")),
      bslib::card_footer(uiOutput(ns("table_note")))
    )
  )
}

hospital_server <- function(id, ctx, occupancy_file, capacity_file,
                            extra_names = c("occupancy", "capacity")) {
  occ <- utils::read.csv(occupancy_file, stringsAsFactors = FALSE, check.names = FALSE)
  occ$date <- as.Date(occ$date)
  cap <- utils::read.csv(capacity_file, stringsAsFactors = FALSE)
  cap_main <- cap[cap$scenario == "main", , drop = FALSE]

  units <- setdiff(names(occ), c("scenario", "date"))
  units <- c("Total", setdiff(units, "Total"))
  # capacity.csv carries one row per hospital plus a system "Total" row.
  hosp_rows <- cap_main[cap_main$hospital != "Total", , drop = FALSE]
  beds_for <- function(u) {
    if (u == "Total" && "Total" %in% cap_main$hospital) {
      cap_main$beds[cap_main$hospital == "Total"]
    } else if (u == "Total") {
      sum(hosp_rows$beds)
    } else {
      cap_main$beds[cap_main$hospital == u]
    }
  }
  last_date <- max(occ$date)
  current_total <- occ$Total[occ$scenario == "main" & occ$date == last_date]
  system_pct <- round(100 * current_total / beds_for("Total"))

  moduleServer(id, function(input, output, session) {
    updateSelectInput(session, "unit", choices = units, selected = "Total")

    output$chart <- highcharter::renderHighchart({
      req(input$unit)
      u <- input$unit
      w <- function(s) {
        d <- occ[occ$scenario == s, c("date", u)]
        d <- d[order(d$date), ]
        names(d) <- c("date", "y")
        d$x <- highcharter::datetime_to_timestamp(d$date)
        d
      }
      lo <- w("lower"); mi <- w("main"); hi <- w("upper")
      band <- data.frame(x = lo$x, low = lo$y, high = hi$y)
      beds <- beds_for(u)
      highcharter::highchart() |>
        highcharter::hc_xAxis(type = "datetime") |>
        highcharter::hc_yAxis(
          title = list(text = "Occupied beds"), min = 0,
          plotLines = list(list(
            value = beds, color = "#C0392B", dashStyle = "Dash", width = 1.5, zIndex = 5,
            label = list(text = sprintf("Capacity: %s beds", format(beds, big.mark = ",")),
                         style = list(color = "#C0392B", fontSize = "10px"))
          ))
        ) |>
        highcharter::hc_tooltip(shared = TRUE, valueDecimals = 0, xDateFormat = "%d %b %Y") |>
        highcharter::hc_add_series(band, "arearange",
          highcharter::hcaes(x = x, low = low, high = high),
          name = "Lower to upper scenario", color = "#4C78A8", fillOpacity = 0.2, lineWidth = 0) |>
        highcharter::hc_add_series(mi, "line", highcharter::hcaes(x = x, y = y),
          name = "Main scenario", color = "#1F3A5F", marker = list(enabled = FALSE))
    })

    output$note <- renderUI({
      tags$small(
        class = "text-muted",
        tags$div(paste(
          "Occupancy is reconstructed from admission dates and estimated length of stay;",
          "the band spans the lower and upper length-of-stay scenarios.",
          "Recent days are incomplete: admissions not yet reported are missing, so current",
          "occupancy is, if anything, understated. Not affected by the sidebar filters."
        )),
        tags$div(source_note(ctx$meta, extra_names[1]))
      )
    })

    output$over_table <- renderTable({
      d <- hosp_rows[hosp_rows$over_in_last_7_days > 0, , drop = FALSE]
      d <- d[order(-d$over_in_last_7_days), ]
      validate(need(nrow(d) > 0, "No hospital exceeded capacity in the last 7 days (main scenario)."))
      data.frame(
        Hospital = d$hospital,
        Beds = d$beds,
        `Current occupied` = d$current,
        `Peak (date)` = sprintf("%d (%s)", d$peak, format(as.Date(d$peak_date), "%d %b")),
        `Days over (last 7 d)` = d$over_in_last_7_days,
        check.names = FALSE
      )
    }, striped = TRUE, width = "100%", align = "lrrrr")

    output$table_note <- renderUI({
      tags$small(
        class = "text-muted",
        tags$div(sprintf(
          paste("Main scenario, data to %s. System-wide occupancy is %d%% of the %s outbreak",
                "beds across all %d hospitals. Not affected by the sidebar filters."),
          format(last_date, "%d %b %Y"), system_pct,
          format(beds_for("Total"), big.mark = ","), nrow(hosp_rows)
        )),
        tags$div(source_note(ctx$meta, extra_names[2]))
      )
    })
  })
}
