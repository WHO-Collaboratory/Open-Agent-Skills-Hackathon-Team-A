# Helpers for extra dashboard modules. Copy to dashboard/R/helpers.R:
# Shiny loads every .R file in the app's R/ folder automatically.

# Apply the epicurve (bar) and map clicks to the filtered linelist.
# ctx$df() already holds the sidebar filters; clicks are applied by each module.
#   time_filter:  NULL or list(date_var, from, to)
#   place_filter: NULL or list(geo_col, region_select)
apply_click_filters <- function(df, time_filter = NULL, place_filter = NULL) {
  if (is.null(df)) return(df)
  if (length(place_filter)) {
    v <- df[[place_filter$geo_col]]
    df <- df[!is.na(v) & v == place_filter$region_select, , drop = FALSE]
  }
  if (length(time_filter)) {
    d <- as.Date(df[[time_filter$date_var]])
    df <- df[!is.na(d) & d >= as.Date(time_filter$from) & d <= as.Date(time_filter$to), , drop = FALSE]
  }
  df
}

# Plain-text description of every active filter, for a card footer.
filter_note <- function(filter_info = NULL, time_filter = NULL, place_filter = NULL) {
  parts <- character(0)
  if (length(filter_info) && nzchar(filter_info)) {
    fi <- gsub("<b>Filters applied</b>(</br>)?", "", filter_info)
    parts <- c(parts, strsplit(fi, "</br>", fixed = TRUE)[[1]])
  }
  if (length(place_filter)) parts <- c(parts, paste0("Map: ", place_filter$region_select))
  if (length(time_filter)) {
    parts <- c(parts, sprintf("Epicurve: %s to %s",
      format(as.Date(time_filter$from), "%d %b %Y"), format(as.Date(time_filter$to), "%d %b %Y")))
  }
  parts <- parts[nzchar(parts)]
  if (!length(parts)) "No filters applied: all cases shown." else paste0("Filters applied: ", paste(parts, collapse = "; "), ".")
}

# Where a copied analysis output came from, from meta$extra (see prepare_data.R).
source_note <- function(meta, name) {
  e <- meta$extra[[name]]
  if (is.null(e)) return(NULL)
  sprintf("Source: %s (file dated %s). Dashboard data extract: %s.",
    e$source, format(e$modified, "%d %b %Y"), format(meta$extract_date, "%d %b %Y"))
}

# Wilson score 95% interval for a proportion x / n. Returns c(est, lo, hi).
wilson_ci <- function(x, n, z = 1.96) {
  if (is.na(n) || n == 0) return(c(NA_real_, NA_real_, NA_real_))
  p <- x / n
  centre <- (p + z^2 / (2 * n)) / (1 + z^2 / n)
  half <- z * sqrt(p * (1 - p) / n + z^2 / (4 * n^2)) / (1 + z^2 / n)
  c(p, max(0, centre - half), min(1, centre + half))
}
