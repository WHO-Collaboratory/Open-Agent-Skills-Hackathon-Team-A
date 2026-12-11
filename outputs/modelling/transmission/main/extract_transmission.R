# estimate-transmission skill — extract Rt, growth rate, doubling/halving
# time, probability of growth and estimated infections from the calibrated
# EpiNow2 fit `main` (scenario B).
#
# PATH OVERRIDES (project layout): calibration fit read from
# outputs/modelling/cache/epinow2/<fit_id>/ (instead of
# outputs/epinow2/<fit_id>/); outputs written to
# outputs/modelling/transmission/<fit_id>/ (instead of
# outputs/transmission/<fit_id>/).
#
# Run from the repository root with Rscript. Written against the installed
# EpiNow2 1.9.0.9000 API: summary.estimate_infections(type = "parameters"),
# get_samples(), map_prob_change() — no deprecated calls.

suppressPackageStartupMessages({
  library(EpiNow2)
  library(data.table)
})

fit_id <- "main"
calibration_dir <- file.path("outputs/modelling/cache/epinow2", fit_id)
out_dir <- file.path("outputs/modelling/transmission", fit_id)
dir.create(out_dir, recursive = TRUE, showWarnings = FALSE)

calib_meta <- jsonlite::read_json(file.path(calibration_dir, "metadata.json"))
stopifnot(isTRUE(calib_meta$converged))
fit <- readRDS(file.path(calibration_dir, "epinow_fit.rds"))

CrIs <- c(0.2, 0.5, 0.9)
cri_cols <- c(
  "lower_90", "lower_50", "lower_20", "upper_20", "upper_50", "upper_90"
)

# Daily summarised trajectories by date of infection (rt_reference =
# "infection": delays include the incubation period). In EpiNow2 1.9.0
# fit$estimates is defunct: summary() and get_samples() apply to the epinow
# object directly, and the input data sit in fit[["observations"]].
summarised <- summary(fit, type = "parameters", CrIs = CrIs)
summarised <- as.data.table(summarised)
summarised[, strat := NULL]

observed <- as.data.table(fit[["observations"]])[, .(
  date, observed_confirm = confirm
)]

target_date <- max(observed$date) # latest observation date

# ---- doubling/halving time from the growth rate ----------------------------
# ln(2) / r; inverting r swaps CrI bounds. Whenever a CrI of r crosses zero
# the corresponding doubling-time bounds are NA (flagged in notes). mean and
# sd are left NA: they do not transform through a nonlinear map.
growth <- summarised[variable == "growth_rate"]
doubling <- copy(growth)
doubling[, variable := "doubling_time"]
doubling[, median := fifelse(median == 0, NA_real_, log(2) / median)]
doubling[, c("mean", "sd") := NA_real_]
for (lev in c("20", "50", "90")) {
  lo <- paste0("lower_", lev)
  hi <- paste0("upper_", lev)
  r_lo <- growth[[lo]]
  r_hi <- growth[[hi]]
  spans_zero <- r_lo <= 0 & r_hi >= 0
  new_lo <- fifelse(spans_zero, NA_real_, log(2) / r_hi)
  new_hi <- fifelse(spans_zero, NA_real_, log(2) / r_lo)
  doubling[, (lo) := new_lo]
  doubling[, (hi) := new_hi]
}

# ---- timeseries.csv ---------------------------------------------------------
keep_vars <- c("R", "growth_rate", "infections", "reported_cases")
timeseries <- rbind(
  summarised[variable %in% keep_vars],
  doubling,
  fill = TRUE
)
timeseries <- merge(timeseries, observed, by = "date", all.x = TRUE)
timeseries[, region := "overall"]
setcolorder(timeseries, c(
  "region", "date", "variable", "type", "mean", "sd", "median", cri_cols,
  "observed_confirm"
))
timeseries <- timeseries[, .SD, .SDcols = c(
  "region", "date", "variable", "type", "mean", "sd", "median", cri_cols,
  "observed_confirm"
)]
setorder(timeseries, variable, date)
fwrite(timeseries, file.path(out_dir, "timeseries.csv"))

# ---- summary.csv: snapshot at the target date -------------------------------
samples <- get_samples(fit)
r_samples <- samples[variable == "R" & date == target_date, value]
stopifnot(length(r_samples) > 0)
prob_growing <- mean(r_samples > 1)
prob_control <- mean(r_samples <= 1)
expected_change <- as.character(EpiNow2::map_prob_change(prob_control))

snap_note <- paste(
  "target date is the latest observation date; estimate based on partial",
  "data (right-truncation adjusted)"
)

snapshot_row <- function(measure, row, unit, notes = snap_note) {
  out <- data.table(
    region = "overall", target_date = as.character(target_date),
    measure = measure,
    estimate_formatted = sprintf(
      "%.2f (90%% CrI %.2f to %.2f)", row$median, row$lower_90, row$upper_90
    ),
    median = row$median, mean = row$mean, sd = row$sd
  )
  for (col in cri_cols) out[, (col) := row[[col]]]
  out[, unit := unit]
  out[, notes := notes]
  out
}

snap <- function(var) summarised[variable == var & date == target_date]
dbl_row <- doubling[date == target_date]
r_row <- snap("R")
g_row <- snap("growth_rate")
inf_row <- snap("infections")
rep_row <- snap("reported_cases")

dbl_note <- if (g_row$lower_90 <= 0 && g_row$upper_90 >= 0) {
  paste(
    "growth rate CrI spans zero: doubling/halving time unstable near r = 0;",
    "CrI bounds spanning zero set to NA.", snap_note
  )
} else {
  paste(
    "positive = doubling, negative = halving; CrI bounds swapped when",
    "inverting r; mean/sd not defined under the nonlinear transform.",
    snap_note
  )
}

prob_row <- function(measure, p, notes) data.table(
  region = "overall", target_date = as.character(target_date),
  measure = measure,
  estimate_formatted = sprintf("%.1f%%", 100 * p),
  median = p, mean = p, sd = NA_real_,
  lower_90 = NA_real_, lower_50 = NA_real_, lower_20 = NA_real_,
  upper_20 = NA_real_, upper_50 = NA_real_, upper_90 = NA_real_,
  unit = "probability", notes = notes
)

summary_dt <- rbind(
  snapshot_row("R", r_row, "ratio"),
  snapshot_row("growth_rate", g_row, "per day"),
  {
    x <- snapshot_row("doubling_time", dbl_row, "days", notes = dbl_note)
    x[, estimate_formatted := if (is.na(dbl_row$lower_90)) {
      sprintf("%.1f days (90%% CrI undefined: r spans 0)", dbl_row$median)
    } else {
      sprintf(
        "%.1f days (90%% CrI %.1f to %.1f)",
        dbl_row$median, dbl_row$lower_90, dbl_row$upper_90
      )
    }]
    x
  },
  prob_row(
    "prob_growing", prob_growing,
    paste("P(Rt > 1) from posterior Rt samples on the target date.",
          snap_note)
  ),
  prob_row(
    "prob_control", prob_control,
    paste("P(Rt <= 1) from posterior Rt samples on the target date.",
          snap_note)
  ),
  data.table(
    region = "overall", target_date = as.character(target_date),
    measure = "expected_change", estimate_formatted = expected_change,
    median = NA_real_, mean = NA_real_, sd = NA_real_,
    lower_90 = NA_real_, lower_50 = NA_real_, lower_20 = NA_real_,
    upper_20 = NA_real_, upper_50 = NA_real_, upper_90 = NA_real_,
    unit = "category",
    notes = "EpiNow2::map_prob_change(P(Rt <= 1))"
  ),
  snapshot_row("infections", inf_row, "cases per day"),
  snapshot_row("reported_cases", rep_row, "cases per day")
)
fwrite(summary_dt, file.path(out_dir, "summary.csv"))

# ---- metadata.json ----------------------------------------------------------
metadata <- list(
  fit_id = fit_id,
  calibration_dir = calibration_dir,
  calibration_metadata = file.path(calibration_dir, "metadata.json"),
  target_date = as.character(target_date),
  CrIs = CrIs,
  reused_cached_fit = TRUE,
  cache_note = paste(
    "Fit calibrated by calibrate-epinow2 in this session and reused here",
    "without refitting"
  ),
  rt_reference = calib_meta$rt_reference,
  intervention_dates = list(list(
    date = "2026-03-24",
    label = "Vaccination campaign start",
    modelled_as_breakpoint = FALSE
  )),
  path_overrides = list(
    calibration = "outputs/modelling/cache/epinow2/<fit_id>/ (instead of outputs/epinow2/<fit_id>/)",
    outputs = "outputs/modelling/transmission/<fit_id>/ (instead of outputs/transmission/<fit_id>/)"
  ),
  versions = list(
    R = R.version.string,
    EpiNow2 = as.character(packageVersion("EpiNow2"))
  )
)
jsonlite::write_json(
  metadata, file.path(out_dir, "metadata.json"),
  auto_unbox = TRUE, pretty = TRUE, null = "null", digits = NA
)

# ---- console summary --------------------------------------------------------
fmt <- function(row) sprintf(
  "%.3g (90%% CrI %.3g to %.3g)", row$median, row$lower_90, row$upper_90
)
cat("target_date:", as.character(target_date), "\n")
cat("Rt:", fmt(r_row), "\n")
cat("growth_rate (/day):", fmt(g_row), "\n")
cat("doubling_time (days): median", sprintf("%.3g", dbl_row$median),
    "CrI", dbl_row$lower_90, "to", dbl_row$upper_90, "\n")
cat("P(growing):", sprintf("%.3f", prob_growing),
    "P(control):", sprintf("%.3f", prob_control),
    "expected_change:", expected_change, "\n")
cat("infections:", fmt(inf_row), "\n")
cat("reported_cases:", fmt(rep_row), "\n")
obs_last <- observed[date == target_date, observed_confirm]
cat("observed confirm on target date:", obs_last, "\n")
# Rt around the vaccination start for the report
for (d in as.character(seq(as.Date("2026-03-22"), as.Date("2026-03-26"), 1))) {
  row <- summarised[variable == "R" & date == as.Date(d)]
  if (nrow(row)) cat("Rt", d, ":", fmt(row), "\n")
}
