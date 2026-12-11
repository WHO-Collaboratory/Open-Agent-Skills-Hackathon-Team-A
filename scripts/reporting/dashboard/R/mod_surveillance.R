# Surveillance performance tab: headline timeliness, completeness, testing and
# contact-tracing indicators from the indicators skill (indicators.csv).
# Precomputed on the full dataset: NOT affected by the sidebar filters.

surveillance_ui <- function(id, title = "Surveillance performance") {
  ns <- NS(id)
  bslib::card(
    full_screen = TRUE,
    bslib::card_header(title),
    tableOutput(ns("table")),
    bslib::card_footer(uiOutput(ns("note")))
  )
}

surveillance_server <- function(id, ctx, file, extra_name = "indicators") {
  ind <- utils::read.csv(file, stringsAsFactors = FALSE)
  ind <- ind[ind$level == "overall", , drop = FALSE]

  # Curated headline rows, in display order: indicator name = section label.
  wanted <- c(
    "Onset to reporting"                                        = "Timeliness",
    "Onset to test"                                             = "Timeliness",
    "Onset to admission"                                        = "Timeliness",
    "Alerts investigated"                                       = "Alert management",
    "Investigated alerts validated"                             = "Alert management",
    "Validated alerts tested"                                   = "Testing coverage",
    "Test positivity (confirmed / tested validated alerts)"     = "Testing coverage",
    "Missing: date_onset"                                       = "Completeness",
    "Missing: sex"                                              = "Completeness",
    "Missing: age"                                              = "Completeness",
    "Missing: outcome among notified cases reported >=14 d before extract" = "Completeness",
    "Contacts listed per notified case (confirmed+suspected)"   = "Contact tracing",
    "Notified cases with >=1 listed contact"                    = "Contact tracing",
    "Confirmed cases listed as contact on/before own onset"     = "Contact tracing",
    "Listed contacts who became cases (was_case)"               = "Contact tracing"
  )

  moduleServer(id, function(input, output, session) {
    output$table <- renderTable({
      d <- ind[match(names(wanted), ind$indicator), , drop = FALSE]
      d <- d[!is.na(d$indicator), , drop = FALSE]
      fmt_val <- function(v, unit, lo, hi) {
        ci <- ifelse(is.na(lo) | lo == "NA", "",
                     sprintf(" (%s to %s)", lo, hi))
        unit_lab <- ifelse(grepl("days", unit), " days (median; IQR)",
                    ifelse(unit == "%", "%",
                    ifelse(unit == "ratio", " per case", unit)))
        paste0(v, unit_lab, ci)
      }
      data.frame(
        Area = unname(wanted[d$indicator]),
        Indicator = sub("Missing: outcome among notified cases reported >=14 d before extract",
                        "Outcome missing among cases reported >=14 d before the extract",
                        sub("^Missing: ", "Missing ", d$indicator)),
        Value = fmt_val(d$value, d$unit, d$ci_lower, d$ci_upper),
        `Numerator / denominator` = ifelse(is.na(d$numerator),
          format(d$denominator, big.mark = ","),
          sprintf("%s / %s", format(d$numerator, big.mark = ","),
                  format(d$denominator, big.mark = ","))),
        check.names = FALSE
      )
    }, striped = TRUE, width = "100%", align = "llll")

    output$note <- renderUI({
      tags$small(
        class = "text-muted",
        tags$div(paste(
          "Whole surveillance dataset, 2 Mar to 28 Apr 2026 (alerts, linelist, contacts).",
          "Timeliness rows are medians with interquartile ranges; percentages carry 95% CIs.",
          "Reading: alerts are investigated and tested at high coverage, but contact tracing",
          "is weak - fewer than 1 contact is listed per notified case, under 40% of cases have",
          "any contact listed, and only ~6% of confirmed cases were already known as contacts",
          "when they fell ill. Not affected by the sidebar filters."
        )),
        tags$div(source_note(ctx$meta, extra_name))
      )
    })
  })
}
