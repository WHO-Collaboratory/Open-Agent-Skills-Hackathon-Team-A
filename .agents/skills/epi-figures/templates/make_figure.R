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
  # library(sf)       # maps only
  # library(ggiraph)  # interactive variant only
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
figure_specs <- list(
  list(
    id      = "epicurve_overall",
    type    = "epicurve",
    source  = "outputs/descriptive/time/cases_daily_by_classification.csv",  # TODO
    params  = list(date_var = "date", group_var = "classification",
                   count_var = "n", interval = "day"),
    title   = "TODO takeaway title",
    caption = "Source: descriptive-aggregates time series. Data to <extract date>.",
    target  = "page",
    interactive = FALSE
  )
  # , list(...)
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

theme_epi <- function(base_size = 8.5, base_family = branding$font %||% "") {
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
`%||%` <- function(a, b) if (is.null(a)) b else a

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

is_current <- function(entry, fp) {
  !is.null(entry) &&
    identical(entry$parameters, fp$params) &&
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
  g +
    scale_x_date(date_breaks = "1 week", date_labels = "%d %b") +
    labs(x = paste0("Date of ", p$date_label %||% "symptom onset"),
         y = "Number of cases") +
    # TODO: shade the incomplete recent period (annotate("rect", ...)) using
    # the onset-to-report delay from outputs/modelling/delays/ when available,
    # labelled "Data may be incomplete".
    theme_epi()
}

fig_map_choropleth <- function(data, p) {
  # p$geo_sf: sf object already joined to `data` on p$area_var;
  # p$value_var: the count/indicator column; use pal_red for deaths/severity.
  ggplot(p$geo_sf) +
    geom_sf(aes(fill = .data[[p$value_var]]), colour = "white", linewidth = 0.2) +
    scale_fill_stepsn(colours = p$palette %||% pal_seq, na.value = pal$na) +
    labs(fill = p$legend_title %||% p$value_var) +
    theme_epi() + theme(axis.text = element_blank(), panel.grid = element_blank())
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
    scale_fill_manual(values = c(pal$primary, pal_cat[2])) +
    scale_x_continuous(limits = c(-lim, lim), labels = \(x) abs(x)) +
    labs(x = "Number of cases", y = "Age group (years)") +
    theme_epi()
}

fig_indicator_time <- function(data, p) {
  # Stacked "done / not done" bars + percentage, or a simple indicator line.
  # Done part = pal$primary at the bottom, remainder = pal$light on top.
  stop("fig_indicator_time: TODO stacked-bar skeleton per the style guide")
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
  ggplot(data, aes(x = .data[[p$date_var]])) +
    geom_ribbon(aes(ymin = .data[[p$lower_var]], ymax = .data[[p$upper_var]]),
                fill = pal$light, alpha = 0.6) +
    geom_line(aes(y = .data[[p$median_var]]), colour = pal$primary) +
    geom_hline(yintercept = 1, linetype = "dashed", colour = pal$text_weak) +
    labs(y = "Reproduction number (Rt)", x = "Date of infection") +
    theme_epi()
}

fig_forecast_fan <- function(data, p) {
  # Forecast from outputs/modelling/incidence/: observed bars + fan of
  # widening intervals (e.g. 90/50) past the forecast start. NEVER a line alone.
  stop("fig_forecast_fan: TODO ribbon layers per interval + observed geom_col")
}

fig_severity_time <- function(data, p) {
  # Severity estimate over time from outputs/modelling/severity/ with its CI
  # ribbon (pal_red family). Label WHICH estimator the table says it is.
  stop("fig_severity_time: TODO ribbon + line in pal_red, estimator in subtitle")
}

figure_fns <- list(
  epicurve        = fig_epicurve,
  map_point       = fig_map_point,
  map_choropleth  = fig_map_choropleth,
  map_attack_rate = fig_map_attack_rate,
  pyramid         = fig_pyramid,
  indicator_time  = fig_indicator_time,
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
    spec$params$geo_sf <- sf::read_sf(spec$geo) |>
      dplyr::left_join(data, by = spec$params$join_by)
  }
  size <- sizes[[spec$target %||% "page"]]
  g <- fn(data, spec$params) +
    labs(title = spec$title, caption = spec$caption) +
    theme_epi(base_size = size$base)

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
