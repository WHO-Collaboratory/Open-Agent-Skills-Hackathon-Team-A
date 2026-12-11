# Severity tab: saved CFR estimates (severity-cfr skill) and the serosurvey
# ascertainment / IFR estimates (infection-severity-serosurvey skill).
# All values are precomputed on the full confirmed-case linelist: the tab is
# NOT affected by the sidebar filters. Estimates are PROVISIONAL (see footers).

severity_ui <- function(id, title = "Severity (CFR and IFR)") {
  ns <- NS(id)
  pct <- function(x) sprintf("%.2f%%", 100 * x)
  bslib::layout_columns(
    col_widths = c(7, 5, 12),
    row_heights = c("auto", "auto"),
    bslib::card(
      bslib::card_header(
        class = "d-flex justify-content-between align-items-center",
        "Case fatality ratio (confirmed cases)",
        tags$span(class = "badge text-bg-warning", "PROVISIONAL")
      ),
      tableOutput(ns("cfr_table")),
      bslib::card_footer(uiOutput(ns("cfr_note")))
    ),
    bslib::card(
      bslib::card_header(
        class = "d-flex justify-content-between align-items-center",
        "Infections, ascertainment and IFR (serosurvey)",
        tags$span(class = "badge text-bg-warning", "PROVISIONAL")
      ),
      tableOutput(ns("ifr_table")),
      bslib::card_footer(uiOutput(ns("ifr_note")))
    ),
    bslib::card(
      full_screen = TRUE,
      bslib::card_header("Delay-adjusted CFR by age group and health zone (confirmed cases)"),
      plotOutput(ns("age_plot"), height = "320px"),
      bslib::card_footer(uiOutput(ns("age_note")))
    )
  )
}

severity_server <- function(id, ctx, cfr_summary_file, cfr_stratum_file, ifr_file,
                            extra_names = c("cfr_summary", "cfr_by_stratum", "ascertainment_ifr")) {
  sm <- utils::read.csv(cfr_summary_file, stringsAsFactors = FALSE)
  st <- utils::read.csv(cfr_stratum_file, stringsAsFactors = FALSE)
  ifr <- utils::read.csv(ifr_file, stringsAsFactors = FALSE)

  pr <- sm[sm$analysis == "Primary: confirmed", , drop = FALSE][1, ]
  fmt <- function(est, lo, hi) sprintf("%.2f%% (%.2f to %.2f)", 100 * est, 100 * lo, 100 * hi)

  moduleServer(id, function(input, output, session) {
    output$cfr_table <- renderTable({
      data.frame(
        Estimator = c("Naive (deaths / all cases)",
                      "Resolved (deaths / deaths + recoveries)",
                      "Delay-adjusted (Nishiura)",
                      "Competing-outcomes (headline)"),
        `CFR (95% CI)` = c(
          fmt(pr$naive_cfr, pr$naive_lo, pr$naive_hi),
          fmt(pr$resolved_cfr, pr$resolved_lo, pr$resolved_hi),
          fmt(pr$adjusted_cfr, pr$adjusted_lo, pr$adjusted_hi),
          fmt(pr$co_cfr, pr$co_lo, pr$co_hi)
        ),
        Note = c("Biased low while outcomes are pending",
                 sprintf("%d of %d cases still pending", pr$pending, pr$cases),
                 "Corrects for the onset-to-death delay",
                 "Accounts for deaths and recoveries still to come"),
        check.names = FALSE
      )
    }, striped = TRUE, width = "100%", align = "lll")

    output$cfr_note <- renderUI({
      tags$small(
        class = "text-muted",
        tags$div(sprintf(
          paste("Confirmed cases to 28 Apr 2026: %s cases, %s deaths, %s recovered, %s pending.",
                "PROVISIONAL: only ~45%% of cases have a resolved outcome, and %s records have an",
                "outcome date but no outcome; if those were all deaths the headline CFR would be",
                "%.1f%% instead of %.1f%% (sensitivity range %.1f%% to %.1f%%)."),
          format(pr$cases, big.mark = ","), pr$deaths, format(pr$recovered, big.mark = ","),
          format(pr$pending, big.mark = ","), pr$co_untyped_dated,
          100 * pr$range_hi, 100 * pr$co_cfr, 100 * pr$range_lo, 100 * pr$range_hi
        )),
        tags$div("Not affected by the sidebar filters."),
        tags$div(source_note(ctx$meta, extra_names[1]))
      )
    })

    output$ifr_table <- renderTable({
      main <- ifr[grepl("^Main", ifr$analysis), , drop = FALSE][1, ]
      data.frame(
        Quantity = c("Ascertainment (cases detected / infections)",
                     "Infection fatality ratio (IFR = CFR x ascertainment)"),
        `Estimate (95% CI)` = c(
          sprintf("%.0f%% (%.0f to %.0f)", 100 * main$ascertainment, 100 * main$asc_lo, 100 * main$asc_hi),
          sprintf("%.2f%% (%.2f to %.2f)", 100 * main$ifr, 100 * main$ifr_lo, 100 * main$ifr_hi)
        ),
        check.names = FALSE
      )
    }, striped = TRUE, width = "100%", align = "ll")

    output$ifr_note <- renderUI({
      tags$small(
        class = "text-muted",
        tags$div(paste(
          "From 542 serosurvey participants; corrected for assay sensitivity and specificity,",
          "cluster bootstrap CIs. Confirmed cases are counted as infected (they are often bled",
          "before seroconversion); undetected infections come from participants sampled >= 18",
          "days after exposure. Roughly 2 in 3 infections were never detected as cases, so the",
          "IFR is about one third of the CFR. PROVISIONAL: it inherits the provisional CFR.",
          "Not affected by the sidebar filters."
        )),
        tags$div(source_note(ctx$meta, extra_names[3]))
      )
    })

    output$age_plot <- renderPlot({
      d <- st[st$stratum %in% c("age_group", "area"), , drop = FALSE]
      d$panel <- ifelse(d$stratum == "age_group", "Age group", "Health zone")
      lev <- c("0-4", "5-14", "15-64", "65+",
               sort(unique(d$level[d$stratum == "area"])))
      d$level <- factor(d$level, levels = lev)
      ggplot2::ggplot(d, ggplot2::aes(x = level, y = 100 * adjusted_cfr)) +
        ggplot2::geom_pointrange(ggplot2::aes(ymin = 100 * adjusted_lo, ymax = 100 * adjusted_hi),
                                 colour = "#1F3A5F") +
        ggplot2::facet_wrap(~panel, scales = "free_x") +
        ggplot2::labs(x = NULL, y = "Delay-adjusted CFR (%)",
                      subtitle = "Points: delay-adjusted (Nishiura) CFR; bars: 95% CI") +
        ggplot2::expand_limits(y = 0) +
        ggplot2::theme_minimal(base_size = 13)
    })

    output$age_note <- renderUI({
      tags$small(
        class = "text-muted",
        tags$div(paste(
          "Severity is highest at the extremes of age (0-4 and 65+ years).",
          "Strata are computed on the full confirmed-case linelist and are not affected by the",
          "sidebar filters; all strata share the provisional-data caveat above."
        )),
        tags$div(source_note(ctx$meta, extra_names[2]))
      )
    })
  })
}
