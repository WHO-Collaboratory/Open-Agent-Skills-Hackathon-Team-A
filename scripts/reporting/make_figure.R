# make_figure.R — parameterised figure generation for the outbreak figure
# library (contract C8).
#
# Copy to scripts/reporting/make_figure.R and adapt ONLY the CONFIGURATION
# block and the TODO markers. Figures are rendered from the descriptive (C5)
# and modelling-summary (C7) tables ONLY — never from the line list.
#
# Run from the project root:
#   Rscript scripts/reporting/make_figure.R
# (or source it and call make_figure() per spec from another script).
#
# Writes: outputs/reporting/figures/<id>.png (and .html for interactive)
#         outputs/reporting/figures/figures_manifest.json

suppressPackageStartupMessages({
  library(ggplot2)
  library(dplyr)
  library(readr)
  library(jsonlite)
  library(tidyr)
  library(lubridate)
  library(sf)
})

# ---- CONFIGURATION -----------------------------------------------------------
fig_dir       <- "outputs/reporting/figures"
manifest_path <- file.path(fig_dir, "figures_manifest.json")

# Branding: neutral by default (see references/style-guide.md). Only set these
# when the user opts in to organisation branding.
branding <- list(
  organisation = NULL,  # e.g. "Ministry of Health"; NULL = neutral
  primary      = NULL,  # hex override for pal$primary
  font         = NULL   # font override; NULL = default sans stack
)

# Figure specs to render in this run. One list per figure:
#   id        unique, stable id (reused across runs -> enables incremental
#             re-render), snake_case
#   type      one of: epicurve, map_point, map_choropleth, map_attack_rate,
#             pyramid, indicator_time, matrix, rt_ribbon, forecast_fan,
#             severity_time
#   source    path to the C5/C7 table (CSV) the figure is drawn from
#   geo       path to the GeoJSON (map types only)
#   params    the figure parameters (see per-type functions below):
#             date_var, group_var, interval, indicator, value_var, ...
#   caption   data source + extract date, shown under the figure
#   title     takeaway title (what the figure shows, not the chart type)
#   target    "page" | "page_half" | "slide" | "dashboard" (sizing)
#   interactive  TRUE -> also write an HTML widget variant
EXTRACT <- "2027-01-08"
CAP <- function(src) sprintf("Source: %s. Kentrovirus outbreak, Ante District. Data to %s.", src, EXTRACT)
INTERVENTION <- as.Date("2026-12-02")   # contact tracing started
# p95 of the fitted onset-to-report delay (C6 cache): the window in which
# counts by onset are still filling in.
INCOMPLETE_DAYS <- 29

figure_specs <- list(
  list(
    id      = "epicurve_overall",
    type    = "epicurve",
    source  = "outputs/descriptive/time/temporal_series_by_classification.csv",
    params  = list(date_var = "date", group_var = "classification",
                   count_var = "count", interval = "day",
                   date_label = "symptom onset",
                   incomplete_days = INCOMPLETE_DAYS,
                   vline = as.character(INTERVENTION),
                   vline_label = "Contact tracing started"),
    title   = "Cases rose through December; the recent dip is reporting lag, not control",
    caption = CAP("descriptive-aggregates time series (C5)"),
    target  = "page", interactive = FALSE
  ),
  list(
    id      = "map_attack_rate",
    type    = "map_attack_rate",
    source  = "outputs/descriptive/place/linelist_counts_by_sub_county.csv",
    geo     = "outputs/descriptive/place/spatial_counts_by_sub_county.geojson",
    params  = list(area_var = "sub_county", value_var = "confirmed_rate_per_10k",
                   join_by = "sub_county", legend_title = "Confirmed cases\nper 10,000",
                   label_var = "sub_county"),
    title   = "Confirmed cases per 10,000",
    caption = "C5 place tables, to 8 Jan 2027",
    target  = "page_half", interactive = FALSE
  ),
  list(
    id      = "map_cases",
    type    = "map_choropleth",
    source  = "outputs/descriptive/place/linelist_counts_by_sub_county.csv",
    geo     = "outputs/descriptive/place/spatial_counts_by_sub_county.geojson",
    params  = list(area_var = "sub_county", value_var = "confirmed",
                   join_by = "sub_county", legend_title = "Confirmed cases",
                   label_var = "sub_county"),
    title   = "Confirmed cases",
    caption = "C5 place tables, to 8 Jan 2027",
    target  = "page_half", interactive = FALSE
  ),
  list(
    id      = "map_deaths",
    type    = "map_choropleth",
    source  = "outputs/descriptive/place/linelist_counts_by_sub_county.csv",
    geo     = "outputs/descriptive/place/spatial_counts_by_sub_county.geojson",
    params  = list(area_var = "sub_county", value_var = "deaths_confirmed",
                   join_by = "sub_county", legend_title = "Deaths",
                   label_var = "sub_county",
                   palette = c("#F5DBD9", "#F8908B", "#DA484A", "#A00016")),
    title   = "Deaths among confirmed cases",
    caption = "C5 place tables, to 8 Jan 2027",
    target  = "page_half", interactive = FALSE
  ),
  list(
    id      = "epicurve_by_area",
    type    = "epicurve_facets",
    source  = "outputs/descriptive/time/temporal_series_by_sub_county.csv",
    params  = list(date_var = "date", count_var = "count",
                   facet_var = "sub_county", ncol = 3,
                   date_label = "symptom onset"),
    title   = "Surte drives the district curve; the other sub-counties are flatter",
    caption = CAP("descriptive-aggregates time series (C5)"),
    target  = "page", interactive = FALSE
  ),
  list(
    id      = "alerts_validation",
    type    = "stacked_time",
    source  = "outputs/descriptive/time/alerts_daily.csv",
    params  = list(date_var = "date", bottom_var = "validated",
                   top_var = "not_validated", bottom_label = "Validated",
                   top_label = "Not validated", interval = "week",
                   count_lab = "Alerts raised", pct_lab = "% validated",
                   x_lab = "Week of alert (shaded: partial week to 8 Jan)"),
    title   = "Alert volume has doubled since tracing began; nearly half now validate",
    caption = CAP("descriptive-aggregates alerts daily series (C5)"),
    target  = "page", interactive = FALSE
  ),
  list(
    id      = "test_positivity",
    type    = "stacked_time",
    source  = "outputs/descriptive/time/testing_daily.csv",
    params  = list(date_var = "date", bottom_var = "positive",
                   top_var = "negative", bottom_label = "Positive",
                   top_label = "Negative", interval = "week",
                   top_colour = "#CCCCCC",
                   count_lab = "Samples tested", pct_lab = "% positive",
                   x_lab = "Week of sample (shaded: partial week to 8 Jan)"),
    title   = "Test positivity has climbed above 70%: testing is not keeping up",
    caption = CAP("descriptive-aggregates testing daily series (C5)"),
    target  = "page", interactive = FALSE
  ),
  list(
    id      = "pyramid_age_sex",
    type    = "pyramid",
    source  = "outputs/descriptive/person/person_age_sex.csv",
    params  = list(age_var = "age_group", sex_var = "sex", count_var = "count",
                   left_level = "female"),
    title   = "Cases concentrate in working-age adults",
    caption = "C5 person tables, to 8 Jan 2027",
    target  = "page_half", interactive = FALSE
  ),
  list(
    id      = "indicator_timeliness",
    type    = "indicator_time",
    source  = "outputs/descriptive/indicators/timeliness.csv",
    params  = list(indicator = "onset_to_notification_days", strata_var = "strata",
                   value_var = "estimate", lower_var = "ci_low", upper_var = "ci_high",
                   y_lab = "Days from onset to notification (median, IQR)"),
    title   = "Notification slowed to 7 days, then improved",
    caption = "C5 timeliness table, to 8 Jan 2027",
    target  = "page_half", interactive = FALSE
  ),
  list(
    id      = "rt_ribbon",
    type    = "rt_ribbon",
    source  = "outputs/modelling/transmission/main/timeseries.csv",
    params  = list(date_var = "date", median_var = "median",
                   lower_var = "lower_90", upper_var = "upper_90",
                   variable_filter = "R", vline = as.character(INTERVENTION),
                   vline_label = "Contact tracing started"),
    title   = "Rt has stayed near 1.4 since October: transmission is not controlled",
    caption = CAP("model-transmission fit 'main' (C7)"),
    target  = "page", interactive = FALSE
  ),
  list(
    id      = "forecast_fan",
    type    = "forecast_fan",
    source  = "outputs/modelling/transmission/main/timeseries.csv",
    params  = list(date_var = "date", variable_filter = "reported_cases",
                   median_var = "median", type_var = "type",
                   obs_var = "observed_confirm",
                   lower_90 = "lower_90", upper_90 = "upper_90",
                   lower_50 = "lower_50", upper_50 = "upper_50",
                   from_date = "2026-11-01"),
    title   = "Around 486 more reported cases expected over the next fortnight",
    caption = CAP("project-incidence nowcast and forecast, fit 'main' (C7)"),
    target  = "page", interactive = FALSE
  ),
  list(
    id      = "severity_time",
    type    = "severity_time",
    source  = "outputs/modelling/severity/cfr_by_period.csv",
    params  = list(date_var = "period", median_var = "co_cfr",
                   lower_var = "co_lo", upper_var = "co_hi",
                   reliable_var = "reliable",
                   estimator = "Competing-outcomes CFR, by month of onset"),
    title   = "Case fatality has held near 60%",
    caption = "C7 severity by period, to 8 Jan 2027",
    target  = "page_half", interactive = FALSE
  ),
  list(
    id      = "hospital_occupancy",
    type    = "occupancy",
    source  = "outputs/modelling/hospital/occupancy_daily.csv",
    params  = list(date_var = "date", scenario_var = "scenario",
                   value_var = "Total", beds = 70,
                   incomplete_days = 16,
                   main_scenario = "main", lower_scenario = "lower",
                   upper_scenario = "upper"),
    title   = "District bed capacity has been exceeded since mid-December",
    caption = CAP("hospital-burden daily occupancy, main scenario (C7)"),
    target  = "page", interactive = FALSE
  )
)

# ---- Style (from references/style-guide.md; keep in sync with it) ------------
pal <- list(
  primary   = "#0072B2", dark = "#1A2E4A", light = "#9BCDEE",
  text      = "#000000", text_weak = "#595959", grid = "#CCCCCC",
  bg_card   = "#F7F7F7", na = "#B2B2B2", accent = "#E6A817"
)
if (!is.null(branding$primary)) pal$primary <- branding$primary
pal_cat <- c("#0072B2", "#E69F00", "#6363C0", "#D55E00", "#009E73", "#CC79A7")
pal_seq <- c("#D7E6F3", "#75B6D6", "#0582BB", "#1A2E4A")
pal_red <- c("#F5DBD9", "#F8908B", "#DA484A", "#A00016")
pal_div <- c("#A00016", "#D9777D", "#D6DAE5", "#53ABD0", "#1A2E4A")

`%||%` <- function(a, b) if (is.null(a)) b else a

# Document font: the style guide's stack, first one installed wins; a branding
# font override wins over all of them.
font_stack <- c("Source Sans 3", "Noto Sans", "Arial", "Helvetica")
doc_font <- branding$font %||% {
  installed <- tryCatch(unique(systemfonts::system_fonts()$family),
                        error = function(e) character())
  c(intersect(font_stack, installed), "")[1]
}

theme_epi <- function(base_size = 8.5, base_family = doc_font) {
  theme_minimal(base_size = base_size, base_family = base_family) +
    theme(
      plot.title.position = "plot",
      plot.title    = element_text(size = rel(1.1), face = "bold", colour = pal$text),
      plot.subtitle = element_text(colour = pal$text_weak),
      axis.title    = element_text(size = rel(0.95), colour = pal$text_weak),
      axis.text     = element_text(colour = pal$text_weak),
      panel.grid.major.x = element_blank(),
      panel.grid.minor   = element_blank(),
      panel.grid.major.y = element_line(colour = pal$grid, linewidth = 0.25),
      strip.text    = element_text(face = "bold", hjust = 0),
      legend.position = "top", legend.justification = "left",
      legend.title  = element_blank(),
      plot.caption  = element_text(colour = pal$text_weak, hjust = 0, size = rel(0.85)),
      plot.margin   = margin(2, 4, 2, 2)
    )
}

# Sizing per target (see the style guide's sizing table)
sizes <- list(
  page      = list(w = 7.0, h = 3.2, dpi = 300, base = 8.5),
  page_half = list(w = 3.4, h = 2.8, dpi = 300, base = 8.5),
  slide     = list(w = 9.0, h = 4.5, dpi = 300, base = 14),
  dashboard = list(w = 8.0, h = 5.0, dpi = 150, base = 11)
)

# ---- Manifest and incremental re-render --------------------------------------
# A figure is reused (not re-rendered) when an entry with the same id exists,
# its parameters are identical, and the SHA-256 of its source table(s) is
# unchanged. Anything else -> re-render and replace the entry.

sha256_file <- function(path) {
  # digest is a light, common dependency; cli fallback keeps the script running
  if (requireNamespace("digest", quietly = TRUE)) {
    digest::digest(file = path, algo = "sha256")
  } else {
    sub(" .*", "", system2("shasum", c("-a", "256", shQuote(path)), stdout = TRUE))
  }
}

read_manifest <- function() {
  if (file.exists(manifest_path)) {
    jsonlite::fromJSON(manifest_path, simplifyVector = FALSE)
  } else list()
}

write_manifest <- function(manifest) {
  jsonlite::write_json(manifest, manifest_path, auto_unbox = TRUE, pretty = TRUE)
}

spec_fingerprint <- function(spec) {
  srcs <- c(spec$source, spec$geo)
  list(
    params        = spec$params,
    source        = srcs,
    source_sha256 = vapply(srcs, sha256_file, character(1))
  )
}

# Parameters come back from JSON as lists, so compare their JSON form rather
# than the R objects (a character vector and a list of strings are the same
# specification but are not `identical`).
norm_params <- function(x) as.character(jsonlite::toJSON(x, auto_unbox = TRUE, digits = NA))

is_current <- function(entry, fp) {
  !is.null(entry) &&
    identical(norm_params(entry$parameters), norm_params(fp$params)) &&
    identical(unlist(entry$source_sha256), unname(fp$source_sha256)) &&
    all(file.exists(unlist(entry$file)))
}

# ---- Figure functions (type -> function dispatch) ----------------------------
# Each takes (data, params) and returns a ggplot. Shared parameter names:
#   date_var, group_var, count_var, interval, indicator, value_var,
#   area_var, age_var, sex_var, lower/upper interval columns.

fig_epicurve <- function(data, p) {
  # Worked example: stacked bars per interval, semantic category colours.
  stopifnot(all(c(p$date_var, p$count_var) %in% names(data)))
  g <- ggplot(data, aes(x = .data[[p$date_var]], y = .data[[p$count_var]]))
  g <- if (!is.null(p$group_var)) {
    g + geom_col(aes(fill = .data[[p$group_var]]), width = 1) +
      scale_fill_manual(values = pal_cat, na.value = pal$na)
  } else {
    g + geom_col(fill = pal$primary, width = 1)
  }
  dmax <- max(data[[p$date_var]], na.rm = TRUE)
  ymax <- max(tapply(data[[p$count_var]], data[[p$date_var]], sum), na.rm = TRUE)
  if (!is.null(p$incomplete_days)) {
    g <- g +
      annotate("rect", xmin = dmax - p$incomplete_days, xmax = dmax + 0.5,
               ymin = 0, ymax = ymax * 1.08, fill = pal$grid, alpha = 0.35) +
      annotate("text", x = dmax - p$incomplete_days / 2, y = ymax * 1.04,
               label = "Data may be incomplete", size = 2.4, colour = pal$text_weak)
  }
  if (!is.null(p$vline)) {
    g <- g +
      geom_vline(xintercept = as.Date(p$vline), linetype = "dotted",
                 colour = pal$dark, linewidth = 0.4) +
      annotate("text", x = as.Date(p$vline), y = ymax * 1.08,
               label = p$vline_label %||% "", hjust = 1.03, vjust = 1,
               size = 2.4, colour = pal$dark)
  }
  g +
    scale_x_date(date_breaks = "2 weeks", date_labels = "%d %b") +
    scale_y_continuous(expand = expansion(mult = c(0, 0.1))) +
    labs(x = paste0("Date of ", p$date_label %||% "symptom onset"),
         y = "Number of cases") +
    theme_epi()
}

fig_stacked_time <- function(data, p) {
  # Stacked activity bars (never dodged) with the completion/positivity
  # percentage as a thin line in a panel underneath (sitrep-spec.md).
  d <- data
  d[[p$date_var]] <- as.Date(d[[p$date_var]])
  d$.date <- if (identical(p$interval, "week"))
    lubridate::floor_date(d[[p$date_var]], "week", week_start = 1) else d[[p$date_var]]
  if (!is.null(p$from_date)) d <- d[d$.date >= as.Date(p$from_date), ]
  agg <- d |> group_by(.date) |>
    summarise(bottom = sum(.data[[p$bottom_var]], na.rm = TRUE),
              top    = sum(.data[[p$top_var]],    na.rm = TRUE), .groups = "drop") |>
    mutate(total = bottom + top,
           pct   = ifelse(total > 0, 100 * bottom / total, NA_real_))
  # the final calendar week is usually partial at the extract date: shade it
  last_obs   <- max(d[[p$date_var]], na.rm = TRUE)
  last_start <- max(agg$.date, na.rm = TRUE)
  partial    <- identical(p$interval, "week") &&
    as.integer(last_obs - last_start) < 6
  bars <- agg |> select(.date, bottom, top) |>
    tidyr::pivot_longer(c(bottom, top), names_to = "part", values_to = "n") |>
    mutate(part  = factor(ifelse(part == "bottom", p$bottom_label, p$top_label),
                          levels = c(p$top_label, p$bottom_label)),
           panel = factor(p$count_lab, levels = c(p$count_lab, p$pct_lab)))
  line <- agg |> mutate(panel = factor(p$pct_lab, levels = c(p$count_lab, p$pct_lab)))
  g <- ggplot()
  if (partial) g <- g +
    annotate("rect", xmin = last_start - 3.5, xmax = last_start + 3.5,
             ymin = -Inf, ymax = Inf, fill = pal$grid, alpha = 0.35)
  g +
    geom_col(data = bars, aes(.data$.date, .data$n, fill = .data$part),
             width = if (identical(p$interval, "week")) 6 else 1) +
    geom_line(data = line, aes(.data$.date, .data$pct), colour = pal$dark,
              linewidth = 0.4, na.rm = TRUE) +
    scale_fill_manual(values = setNames(c(pal$primary, p$top_colour %||% pal$light),
                                        c(p$bottom_label, p$top_label)),
                      breaks = c(p$bottom_label, p$top_label)) +
    facet_grid(rows = vars(.data$panel), scales = "free_y", switch = "y") +
    scale_x_date(date_breaks = "1 month", date_labels = "%b %y") +
    scale_y_continuous(expand = expansion(mult = c(0, 0.08))) +
    labs(x = p$x_lab %||% "Date", y = NULL) +
    theme_epi() +
    theme(strip.placement = "outside", strip.text.y.left = element_text(angle = 90))
}

fig_epicurve_facets <- function(data, p) {
  # Per-area epicurve with the district curve behind in light grey.
  d <- data
  d[[p$date_var]] <- as.Date(d[[p$date_var]])
  if (!is.null(p$from_date)) d <- d[d[[p$date_var]] >= as.Date(p$from_date), ]
  overall <- d |> group_by(.date = .data[[p$date_var]]) |>
    summarise(count = sum(.data[[p$count_var]], na.rm = TRUE), .groups = "drop")
  back <- tidyr::crossing(overall, facet = sort(unique(d[[p$facet_var]])))
  names(back)[names(back) == "facet"] <- p$facet_var
  ggplot() +
    geom_col(data = back, aes(.data$.date, .data$count), fill = pal$grid,
             width = 1, alpha = 0.7) +
    geom_col(data = d, aes(.data[[p$date_var]], .data[[p$count_var]]),
             fill = pal$primary, width = 1) +
    facet_wrap(vars(.data[[p$facet_var]]), ncol = p$ncol %||% 3) +
    scale_x_date(date_breaks = "2 months", date_labels = "%b %y") +
    scale_y_continuous(expand = expansion(mult = c(0, 0.08))) +
    labs(x = paste0("Date of ", p$date_label %||% "symptom onset"),
         y = "Number of cases") +
    theme_epi()
}

fig_map_choropleth <- function(data, p) {
  # p$geo_sf: sf object already joined to `data` on p$area_var;
  # p$value_var: the count/indicator column; use pal_red for deaths/severity.
  g <- ggplot(p$geo_sf) +
    geom_sf(aes(fill = .data[[p$value_var]]), colour = "white", linewidth = 0.2) +
    scale_fill_stepsn(colours = p$palette %||% pal_seq, na.value = pal$na) +
    labs(fill = p$legend_title %||% p$value_var)
  if (!is.null(p$label_var)) {
    g <- g + geom_sf_text(aes(label = .data[[p$label_var]]), size = 2.2,
                          colour = pal$text, fontface = "bold")
  }
  g + theme_epi() + theme(axis.text = element_blank(), panel.grid = element_blank())
}

fig_map_point <- function(data, p) {
  # TODO: geom_sf(points over boundary layer), size = count, colour = pal$primary
  stop("fig_map_point: adapt the choropleth pattern with geom_sf point layers")
}

fig_map_attack_rate <- function(data, p) {
  p$palette <- p$palette %||% pal_seq
  p$legend_title <- p$legend_title %||% "Attack rate per 100,000"
  fig_map_choropleth(data, p)   # same geometry; value_var = the rate column
}

fig_pyramid <- function(data, p) {
  # Age-sex pyramid: counts negated for one sex, symmetric x-axis,
  # pal$primary / pal_cat[2] for the two sexes, x lab "Number of cases".
  d <- data |>
    mutate(n_signed = ifelse(.data[[p$sex_var]] == p$left_level,
                             -.data[[p$count_var]], .data[[p$count_var]]))
  lim <- max(abs(d$n_signed), na.rm = TRUE)
  ggplot(d, aes(x = n_signed, y = .data[[p$age_var]], fill = .data[[p$sex_var]])) +
    geom_col() +
    scale_fill_manual(values = c(female = pal$primary, male = pal_cat[2],
                                 Missing = pal$na), na.value = pal$na) +
    scale_x_continuous(limits = c(-lim, lim), labels = \(x) abs(x)) +
    labs(x = "Number of cases", y = "Age group (years)") +
    theme_epi()
}

fig_indicator_time <- function(data, p) {
  # Indicator over time with its uncertainty band. Monthly strata rows only
  # (the 'overall' row is not a time point).
  d <- data[data$indicator == p$indicator &
              grepl("^[0-9]{4}-[0-9]{2}$", data[[p$strata_var]]), ]
  stopifnot(nrow(d) > 0)
  d$period <- as.Date(paste0(d[[p$strata_var]], "-01"))
  ggplot(d, aes(x = period)) +
    geom_ribbon(aes(ymin = .data[[p$lower_var]], ymax = .data[[p$upper_var]]),
                fill = pal$light, alpha = 0.6) +
    geom_line(aes(y = .data[[p$value_var]]), colour = pal$primary, linewidth = 0.6) +
    geom_point(aes(y = .data[[p$value_var]]), colour = pal$primary, size = 1.2) +
    scale_x_date(date_breaks = "1 month", date_labels = "%b %y") +
    labs(x = "Month of symptom onset", y = p$y_lab %||% p$indicator) +
    theme_epi()
}

fig_matrix <- function(data, p) {
  # Heatmap (e.g. area x week): geom_tile + scale_fill_stepsn(pal_seq).
  ggplot(data, aes(x = .data[[p$x_var]], y = .data[[p$y_var]],
                   fill = .data[[p$value_var]])) +
    geom_tile(colour = "white", linewidth = 0.2) +
    scale_fill_stepsn(colours = pal_seq, na.value = pal$na) +
    theme_epi() + theme(panel.grid = element_blank())
}

fig_rt_ribbon <- function(data, p) {
  # Rt over time from outputs/modelling/transmission/. NEVER drop the ribbon.
  if (!is.null(p$variable_filter)) data <- data[data$variable == p$variable_filter, ]
  data <- data[data$type != "forecast", ]
  data[[p$date_var]] <- as.Date(data[[p$date_var]])
  ggplot(data, aes(x = .data[[p$date_var]])) +
    geom_ribbon(aes(ymin = .data[[p$lower_var]], ymax = .data[[p$upper_var]]),
                fill = pal$light, alpha = 0.6) +
    geom_line(aes(y = .data[[p$median_var]]), colour = pal$primary) +
    geom_hline(yintercept = 1, linetype = "dashed", colour = pal$text_weak) +
    {if (!is.null(p$vline)) geom_vline(xintercept = as.Date(p$vline), linetype = "dotted",
                                       colour = pal$dark, linewidth = 0.4)} +
    {if (!is.null(p$vline)) annotate("text", x = as.Date(p$vline), y = Inf,
                                     label = p$vline_label %||% "", hjust = 1.03,
                                     vjust = 1.6, size = 2.4, colour = pal$dark)} +
    scale_x_date(date_breaks = "1 month", date_labels = "%d %b") +
    labs(y = "Reproduction number (Rt)", x = "Date of infection") +
    theme_epi()
}

fig_forecast_fan <- function(data, p) {
  # Observed bars + nested 50%/90% ribbons; forecast segment separated by a
  # dotted rule. NEVER a central line alone.
  d <- data[data$variable == p$variable_filter, ]
  d[[p$date_var]] <- as.Date(d[[p$date_var]])
  if (!is.null(p$from_date)) d <- d[d[[p$date_var]] >= as.Date(p$from_date), ]
  fstart <- min(d[[p$date_var]][d[[p$type_var]] == "forecast"], na.rm = TRUE)
  ggplot(d, aes(x = .data[[p$date_var]])) +
    geom_col(aes(y = .data[[p$obs_var]]), fill = pal$grid, width = 1, na.rm = TRUE) +
    geom_ribbon(aes(ymin = .data[[p$lower_90]], ymax = .data[[p$upper_90]]),
                fill = pal$light, alpha = 0.45) +
    geom_ribbon(aes(ymin = .data[[p$lower_50]], ymax = .data[[p$upper_50]]),
                fill = pal$light, alpha = 0.8) +
    geom_line(aes(y = .data[[p$median_var]]), colour = pal$primary, linewidth = 0.6) +
    geom_vline(xintercept = fstart, linetype = "dotted", colour = pal$dark,
               linewidth = 0.4) +
    annotate("text", x = fstart, y = Inf, label = "Forecast", hjust = -0.08,
             vjust = 1.6, size = 2.4, colour = pal$dark) +
    scale_x_date(date_breaks = "2 weeks", date_labels = "%d %b") +
    labs(x = "Date of symptom onset",
         y = "Reported cases per day") +
    theme_epi()
}

fig_severity_time <- function(data, p) {
  # Severity over time with its CI ribbon, in the red family. Unreliable
  # periods (small denominators) are drawn hollow, never silently dropped.
  d <- data
  d$period <- as.Date(paste0(d[[p$date_var]], "-01"))
  d$rel <- as.logical(d[[p$reliable_var]])
  ggplot(d, aes(x = period)) +
    geom_ribbon(aes(ymin = .data[[p$lower_var]], ymax = .data[[p$upper_var]]),
                fill = pal_red[2], alpha = 0.35) +
    geom_line(aes(y = .data[[p$median_var]]), colour = pal_red[4], linewidth = 0.6) +
    geom_point(aes(y = .data[[p$median_var]], shape = rel), colour = pal_red[4],
               fill = "white", size = 1.6) +
    scale_shape_manual(values = c(`TRUE` = 16, `FALSE` = 21),
                       labels = c(`TRUE` = "Reliable", `FALSE` = "Small denominator")) +
    scale_y_continuous(labels = function(x) paste0(round(100 * x), "%")) +
    scale_x_date(date_breaks = "1 month", date_labels = "%b %y") +
    labs(x = "Month of symptom onset", y = "Case fatality ratio",
         subtitle = p$estimator) +
    theme_epi()
}

fig_occupancy <- function(data, p) {
  # Daily bed occupancy: main scenario line, lower-upper band, capacity rule,
  # incomplete recent reporting window shaded.
  d <- data
  d[[p$date_var]] <- as.Date(d[[p$date_var]])
  w <- tidyr::pivot_wider(d[, c(p$date_var, p$scenario_var, p$value_var)],
                          names_from = dplyr::all_of(p$scenario_var),
                          values_from = dplyr::all_of(p$value_var))
  names(w)[1] <- "date"
  dmax <- max(w$date, na.rm = TRUE)
  ymax <- max(c(w[[p$upper_scenario]], p$beds), na.rm = TRUE)
  ggplot(w, aes(x = date)) +
    annotate("rect", xmin = dmax - p$incomplete_days, xmax = dmax,
             ymin = 0, ymax = ymax * 1.08, fill = pal$grid, alpha = 0.35) +
    annotate("text", x = dmax - p$incomplete_days / 2, y = ymax * 1.04,
             label = "Reporting incomplete", size = 2.4, colour = pal$text_weak) +
    geom_ribbon(aes(ymin = .data[[p$lower_scenario]], ymax = .data[[p$upper_scenario]]),
                fill = pal$light, alpha = 0.6) +
    geom_line(aes(y = .data[[p$main_scenario]]), colour = pal$primary, linewidth = 0.6) +
    geom_hline(yintercept = p$beds, colour = pal_red[4], linetype = "dashed",
               linewidth = 0.4) +
    annotate("text", x = min(w$date), y = p$beds, label = paste0(p$beds, " beds"),
             hjust = -0.05, vjust = -0.5, size = 2.4, colour = pal_red[4]) +
    scale_x_date(date_breaks = "1 month", date_labels = "%d %b") +
    scale_y_continuous(expand = expansion(mult = c(0, 0.1))) +
    labs(x = "Date", y = "Patients in hospital") +
    theme_epi()
}

figure_fns <- list(
  epicurve        = fig_epicurve,
  occupancy       = fig_occupancy,
  map_point       = fig_map_point,
  map_choropleth  = fig_map_choropleth,
  map_attack_rate = fig_map_attack_rate,
  pyramid         = fig_pyramid,
  indicator_time  = fig_indicator_time,
  stacked_time    = fig_stacked_time,
  epicurve_facets = fig_epicurve_facets,
  matrix          = fig_matrix,
  rt_ribbon       = fig_rt_ribbon,
  forecast_fan    = fig_forecast_fan,
  severity_time   = fig_severity_time
)

# ---- Render loop -------------------------------------------------------------
make_figure <- function(spec, manifest) {
  fp    <- spec_fingerprint(spec)
  entry <- manifest[[spec$id]]
  if (is_current(entry, fp)) {
    message(sprintf("[reuse ] %s (source and parameters unchanged)", spec$id))
    return(manifest)
  }
  fn <- figure_fns[[spec$type]]
  if (is.null(fn)) stop("Unknown figure type: ", spec$type)

  data <- readr::read_csv(spec$source, show_col_types = FALSE)
  if (!is.null(spec$geo)) {
    geo_sf <- sf::read_sf(spec$geo)
    # The C5 GeoJSON already carries the joined counts; keep the geometry's
    # own columns and add only what the CSV uniquely contributes, so the
    # join never produces .x/.y duplicates of the value column.
    jb <- spec$params$join_by
    extra <- setdiff(names(data), setdiff(names(geo_sf), jb))
    spec$params$geo_sf <- dplyr::left_join(geo_sf, data[, extra, drop = FALSE], by = jb)
  }
  size <- sizes[[spec$target %||% "page"]]
  g <- fn(data, spec$params) +
    labs(title = spec$title, caption = spec$caption) +
    theme_epi(base_size = size$base)
  # theme_epi() is applied last so every figure shares one look; the few types
  # that must switch parts of it off re-apply those settings here.
  if (spec$type %in% c("map_point", "map_choropleth", "map_attack_rate")) {
    g <- g + theme(axis.text = element_blank(), axis.title = element_blank(),
                   axis.ticks = element_blank(), panel.grid = element_blank())
  } else if (identical(spec$type, "matrix")) {
    g <- g + theme(panel.grid = element_blank())
  }

  png_file <- file.path(fig_dir, paste0(spec$id, ".png"))
  ggsave(png_file, g, width = size$w, height = size$h, dpi = size$dpi,
         device = if (requireNamespace("ragg", quietly = TRUE)) ragg::agg_png else "png")
  files <- png_file
  if (isTRUE(spec$interactive)) {
    html_file <- file.path(fig_dir, paste0(spec$id, ".html"))
    htmlwidgets::saveWidget(ggiraph::girafe(ggobj = g), html_file,
                            selfcontained = TRUE)
    files <- c(files, html_file)
  }

  manifest[[spec$id]] <- list(
    id            = spec$id,
    type          = spec$type,
    parameters    = fp$params,
    source        = fp$source,
    source_sha256 = unname(fp$source_sha256),
    caption       = spec$caption,
    file          = files,
    created       = format(Sys.time(), "%Y-%m-%dT%H:%M:%S%z")
  )
  message(sprintf("[render] %s -> %s", spec$id, png_file))
  manifest
}

dir.create(fig_dir, showWarnings = FALSE, recursive = TRUE)
manifest <- read_manifest()
for (spec in figure_specs) manifest <- make_figure(spec, manifest)
write_manifest(manifest)
message(sprintf("Manifest: %d figure(s) at %s", length(manifest), manifest_path))
