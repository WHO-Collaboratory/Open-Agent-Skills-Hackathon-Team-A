# Weekly forecast summary table, read from the saved forecast_summary.csv of
# the forecast-cases skill. Precomputed: not affected by the sidebar filters.

forecast_table_ui <- function(id, title = "Weekly forecast summary") {
  ns <- NS(id)
  bslib::card(
    bslib::card_header(title),
    tableOutput(ns("table")),
    bslib::card_footer(uiOutput(ns("note")))
  )
}

forecast_table_server <- function(id, ctx, file, extra_name = NULL) {
  sm <- utils::read.csv(file, stringsAsFactors = FALSE)
  moduleServer(id, function(input, output, session) {
    output$table <- renderTable({
      rc <- sm[sm$variable == "reported_cases", , drop = FALSE]
      pi <- sm[sm$variable == "prob_increasing", , drop = FALSE]
      lab <- c(week_1 = "Week 1", week_2 = "Week 2", total_horizon = "Total (14 days)")
      out <- data.frame(
        Period = lab[rc$period],
        Dates = sprintf("%s to %s", format(as.Date(rc$period_start), "%d %b"),
                        format(as.Date(rc$period_end), "%d %b %Y")),
        `Reported cases, median (90% CrI)` = sprintf(
          "%s (%s to %s)", format(round(rc$median), big.mark = ","),
          format(round(rc$lower_90), big.mark = ","), format(round(rc$upper_90), big.mark = ",")),
        `P(above latest week)` = vapply(rc$period, function(p) {
          v <- pi$median[pi$period == p]
          if (length(v)) sprintf("%.0f%%", 100 * v) else "-"
        }, character(1)),
        check.names = FALSE
      )
      out[match(c("week_1", "week_2", "total_horizon"), rc$period), , drop = FALSE]
    }, striped = TRUE, width = "100%", align = "llrr")

    output$note <- renderUI({
      tags$small(
        class = "text-muted",
        tags$div(paste(
          "Aggregated from posterior predictive draws; future Rt held at its latest estimate;",
          "no susceptible depletion. Both weeks are flagged LOW RELIABILITY by the forecast",
          "metadata: the horizon (14 days, ~5 generation times) is beyond the ~2 generation",
          "times within which forecasts are most reliable.",
          "P(above latest week) compares each forecast week with the truncation-adjusted",
          "posterior for 22-28 Apr 2026. Not affected by the sidebar filters."
        )),
        if (!is.null(extra_name)) tags$div(source_note(ctx$meta, extra_name))
      )
    })
  })
}
