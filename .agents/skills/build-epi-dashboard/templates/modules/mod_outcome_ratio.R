# Filter-aware outcome ratio by group, computed live from the filtered linelist:
# by default the crude CFR = deaths / (deaths + recoveries), with Wilson 95% CIs.
# Follows the sidebar filters and the map and epicurve clicks.
#
# Change numer / denom for another ratio, e.g. an admission ratio from a
# derived "admitted" column (numer = "Yes", denom = c("Yes", "No")).
# Copy to dashboard/R/mod_outcome_ratio.R and register it in app.R, e.g.:
#   list(id = "cfr", title = "Severity", icon = "heart-pulse", placement = "tab",
#        ui = function(id) outcome_ratio_ui(id, "Crude CFR by group", group_vars),
#        server = function(id, ctx) outcome_ratio_server(id, ctx))

outcome_ratio_ui <- function(id, title, group_vars) {
  ns <- NS(id)
  choices <- group_vars[group_vars != "outcome"]
  bslib::card(
    full_screen = TRUE,
    bslib::card_header(
      class = "d-flex justify-content-between align-items-center",
      title,
      selectInput(ns("group"), NULL, choices = choices, width = "220px")
    ),
    tableOutput(ns("table")),
    bslib::card_footer(uiOutput(ns("note")))
  )
}

outcome_ratio_server <- function(id, ctx, ratio_var = "outcome",
                                 numer = ctx$meta$death_level,
                                 denom = c(ctx$meta$death_level, ctx$meta$recovered_level),
                                 ratio_label = "CFR", min_denom = 10) {
  moduleServer(id, function(input, output, session) {
    dat <- reactive({
      req(ctx$df())
      apply_click_filters(ctx$df(), ctx$time_filter(), ctx$place_filter())
    })

    summarise_rows <- function(d, label) {
      x <- sum(d[[ratio_var]] %in% numer)
      n <- sum(d[[ratio_var]] %in% denom)
      ci <- wilson_ci(x, n)
      data.frame(
        Group = label,
        Cases = nrow(d),
        Numerator = x,
        Denominator = n,
        Ratio = if (n >= min_denom) sprintf("%.1f%% (%.1f-%.1f)", 100 * ci[1], 100 * ci[2], 100 * ci[3]) else "too few",
        check.names = FALSE
      )
    }

    output$table <- renderTable({
      d <- dat()
      validate(need(nrow(d) > 0, "No cases for the current filters."))
      g <- as.character(d[[input$group]])
      g[is.na(g)] <- "Not recorded"
      lv <- if (is.factor(d[[input$group]])) c(levels(d[[input$group]]), "Not recorded") else sort(unique(g))
      lv <- lv[lv %in% g]
      out <- do.call(rbind, c(
        lapply(lv, \(l) summarise_rows(d[g == l, , drop = FALSE], l)),
        list(summarise_rows(d, "All"))
      ))
      names(out)[3:5] <- c(paste(numer, collapse = "/"), paste(denom, collapse = " + "),
                           paste0(ratio_label, " (95% CI)"))
      out
    }, striped = TRUE, hover = TRUE, width = "100%", align = "lrrrr")

    output$note <- renderUI({
      tags$small(
        class = "text-muted",
        tags$div(sprintf(
          "%s = %s / (%s), crude, from the linelist; other or missing outcomes are left out. Shown as 'too few' when fewer than %d have a resolved outcome. While the outbreak grows, the crude ratio is biased; see the severity analysis for delay-adjusted estimates.",
          ratio_label, paste(numer, collapse = "/"), paste(denom, collapse = " + "), min_denom)),
        tags$div(filter_note(ctx$filter_info(), ctx$time_filter(), ctx$place_filter()))
      )
    })
  })
}
