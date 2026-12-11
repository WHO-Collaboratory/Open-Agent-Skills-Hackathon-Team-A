# forecast-cases skill — project daily and weekly infections and reported
# cases over the 14-day horizon (2026-04-29 to 2026-05-12) from the
# calibrated EpiNow2 fit `main` (scenario B), reused from the cache without
# refitting Stan (the fit already covers the horizon with future_rt =
# "latest" and pop = 0).
#
# PATH OVERRIDES (project layout): calibration fit read from
# outputs/modelling/cache/epinow2/<fit_id>/ (instead of
# outputs/epinow2/<fit_id>/); outputs written to outputs/modelling/forecast/
# (instead of outputs/forecast/).
#
# Weekly and cumulative totals are aggregated from posterior predictive
# draws (get_samples()), never by summing daily quantiles. Run from the
# repository root with Rscript. Written against the installed EpiNow2
# 1.9.0.9000 API: summary.epinow(type = "parameters") and get_samples() —
# fit$estimates is defunct.

suppressPackageStartupMessages({
  library(EpiNow2)
  library(data.table)
})

fit_id <- "main"
calibration_dir <- file.path("outputs/modelling/cache/epinow2", fit_id)
out_dir <- "outputs/modelling/forecast"
dir.create(out_dir, recursive = TRUE, showWarnings = FALSE)

calib_meta <- jsonlite::read_json(file.path(calibration_dir, "metadata.json"))
stopifnot(isTRUE(calib_meta$converged))
fit <- readRDS(file.path(calibration_dir, "epinow_fit.rds"))

CrIs <- c(0.2, 0.5, 0.9)
cri_cols <- c(
  "lower_90", "lower_50", "lower_20", "upper_20", "upper_50", "upper_90"
)

# ---- horizon in generation times --------------------------------------------
# Generation time (serial-interval stand-in): lognormal meanlog 0.91,
# sdlog 0.49 (see calibration metadata) -> mean exp(0.91 + 0.49^2/2).
gt_meanlog <- 0.91
gt_sdlog <- 0.49
mean_gt_days <- exp(gt_meanlog + gt_sdlog^2 / 2)
horizon_days <- 14L
horizon_gt <- horizon_days / mean_gt_days
reliable_limit_days <- 2 * mean_gt_days # ~5.6 days

# ---- daily trajectories ------------------------------------------------------
summarised <- as.data.table(summary(fit, type = "parameters", CrIs = CrIs))
summarised[, strat := NULL]

observed <- as.data.table(fit[["observations"]])[, .(
  date, observed_confirm = confirm
)]

forecast_origin <- max(observed$date) # 2026-04-28, last data date
forecast_dates <- seq(forecast_origin + 1, by = "1 day",
                      length.out = horizon_days)
stopifnot(
  max(summarised[variable == "reported_cases", date]) == max(forecast_dates),
  max(summarised[variable == "infections", date]) == max(forecast_dates)
)

timeseries <- summarised[variable %in% c("reported_cases", "infections")]
timeseries <- merge(timeseries, observed, by = "date", all.x = TRUE)
timeseries[, region := "overall"]
timeseries[, scenario := "baseline"]
timeseries <- timeseries[, .SD, .SDcols = c(
  "region", "scenario", "date", "variable", "type", "mean", "sd", "median",
  cri_cols, "observed_confirm"
)]
setorder(timeseries, variable, date)
fwrite(timeseries, file.path(out_dir, "forecast_timeseries.csv"))

# ---- draw-level aggregation to weeks and the whole horizon -------------------
samples <- as.data.table(get_samples(fit))
samples <- samples[variable %in% c("reported_cases", "infections")]
# one value per (variable, date, sample)
stopifnot(anyDuplicated(samples, by = c("variable", "date", "sample")) == 0)

periods <- data.table(
  period = c("week_1", "week_2", "total_horizon"),
  period_start = c(forecast_origin + 1, forecast_origin + 8,
                   forecast_origin + 1),
  period_end = c(forecast_origin + 7, forecast_origin + 14,
                 forecast_origin + 14)
)

# Latest (nowcasted) week before the forecast: the truncation-adjusted
# posterior of reported cases over the last 7 observed days, per draw, so
# the comparison does not mistake incomplete recent counts for a decline.
base_start <- forecast_origin - 6
base_week <- samples[
  variable == "reported_cases" & date >= base_start & date <= forecast_origin,
  .(total = sum(value)), by = sample
]
stopifnot(nrow(base_week) > 0)
observed_base_week <- observed[
  date >= base_start & date <= forecast_origin, sum(observed_confirm)
]

reliability_note <- function(end) {
  days_out <- as.integer(end - forecast_origin)
  if (days_out > reliable_limit_days) {
    sprintf(
      paste0(
        "low reliability: period ends %d days (%.1f generation times) ",
        "after the forecast origin, beyond two mean generation times ",
        "(%.1f days); future Rt held at its latest estimate"
      ),
      days_out, days_out / mean_gt_days, reliable_limit_days
    )
  } else {
    "within two mean generation times of the forecast origin"
  }
}

q_row <- function(totals, variable, p) {
  qs <- quantile(
    totals,
    probs = c(0.05, 0.25, 0.40, 0.60, 0.75, 0.95),
    names = FALSE, type = 7
  )
  data.table(
    region = "overall", scenario = "baseline",
    forecast_origin_date = as.character(forecast_origin),
    period = p$period,
    period_start = as.character(p$period_start),
    period_end = as.character(p$period_end),
    variable = variable,
    median = median(totals), mean = mean(totals), sd = sd(totals),
    lower_90 = qs[1], lower_50 = qs[2], lower_20 = qs[3],
    upper_20 = qs[4], upper_50 = qs[5], upper_90 = qs[6],
    notes = paste0(
      "aggregated from posterior predictive draws; ",
      reliability_note(p$period_end)
    )
  )
}

summary_rows <- list()
for (i in seq_len(nrow(periods))) {
  p <- periods[i]
  for (var in c("reported_cases", "infections")) {
    totals_dt <- samples[
      variable == var & date >= p$period_start & date <= p$period_end,
      .(total = sum(value)), by = sample
    ]
    stopifnot(nrow(totals_dt) > 0)
    summary_rows[[length(summary_rows) + 1]] <-
      q_row(totals_dt$total, var, p)
  }
  # probability that projected weekly reported cases exceed the latest
  # nowcasted week (paired draws); weekly periods only
  if (p$period != "total_horizon") {
    wk <- samples[
      variable == "reported_cases" &
        date >= p$period_start & date <= p$period_end,
      .(total = sum(value)), by = sample
    ]
    paired <- merge(wk, base_week, by = "sample",
                    suffixes = c("_fc", "_base"))
    stopifnot(nrow(paired) == nrow(base_week))
    prob_inc <- mean(paired$total_fc > paired$total_base)
    summary_rows[[length(summary_rows) + 1]] <- data.table(
      region = "overall", scenario = "baseline",
      forecast_origin_date = as.character(forecast_origin),
      period = p$period,
      period_start = as.character(p$period_start),
      period_end = as.character(p$period_end),
      variable = "prob_increasing",
      median = prob_inc, mean = prob_inc, sd = NA_real_,
      lower_90 = NA_real_, lower_50 = NA_real_, lower_20 = NA_real_,
      upper_20 = NA_real_, upper_50 = NA_real_, upper_90 = NA_real_,
      notes = paste0(
        "P(projected weekly reported cases > latest nowcasted week ",
        base_start, " to ", forecast_origin,
        ", truncation-adjusted posterior, paired draws); raw observed ",
        "count that week was ", observed_base_week,
        " (incomplete, right-truncated); ",
        reliability_note(p$period_end)
      )
    )
  }
}
forecast_summary <- rbindlist(summary_rows)
fwrite(forecast_summary, file.path(out_dir, "forecast_summary.csv"))

# ---- metadata.json ----------------------------------------------------------
metadata <- list(
  fit_id = fit_id,
  calibration_dir = calibration_dir,
  calibration_metadata = file.path(calibration_dir, "metadata.json"),
  forecast_origin_date = as.character(forecast_origin),
  horizon_days = horizon_days,
  horizon_generation_times = round(horizon_gt, 2),
  mean_generation_time_days = round(mean_gt_days, 2),
  horizon_rationale = paste(
    "14-day horizon requested and already covered by the cached fit;",
    "this is ~5.0 mean generation times, beyond the ~2 generation times",
    "(~5.6 days) within which forecasts are most reliable, so both",
    "forecast weeks are flagged low reliability"
  ),
  future_rt_setting = "latest",
  pop_adjustment = list(
    pop = 0,
    note = "susceptible depletion not modelled (no population supplied)"
  ),
  scenarios = list("baseline"),
  reused_cached_fit = TRUE,
  cache_note = paste(
    "Converged cached fit 'main' reused without refitting Stan: it already",
    "covers the 14-day horizon with future = 'latest' and pop = 0"
  ),
  baseline_week = list(
    start = as.character(base_start),
    end = as.character(forecast_origin),
    comparison = paste(
      "prob_increasing compares each forecast week with the",
      "truncation-adjusted posterior of reported cases over the latest",
      "observed week, draw by draw"
    ),
    observed_raw_count = observed_base_week
  ),
  path_overrides = list(
    calibration = "outputs/modelling/cache/epinow2/<fit_id>/ (instead of outputs/epinow2/<fit_id>/)",
    delay_cache = "outputs/modelling/cache/delays/<name>/ (instead of outputs/delays/<name>/)",
    outputs = "outputs/modelling/forecast/ (instead of outputs/forecast/)"
  ),
  assumptions = calib_meta$assumptions,
  limitations = calib_meta$limitations,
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
fmt <- function(r) sprintf(
  "median %.0f (90%% CrI %.0f to %.0f)", r$median, r$lower_90, r$upper_90
)
cat("forecast origin:", as.character(forecast_origin),
    "| horizon:", horizon_days, "days =",
    sprintf("%.1f", horizon_gt), "generation times\n")
cat("latest nowcasted week (reported cases", as.character(base_start), "to",
    as.character(forecast_origin), "):",
    fmt(q_row(base_week$total, "reported_cases",
              list(period = "base", period_start = base_start,
                   period_end = forecast_origin))),
    "| raw observed:", observed_base_week, "\n")
for (i in seq_len(nrow(forecast_summary))) {
  r <- forecast_summary[i]
  if (r$variable == "prob_increasing") {
    cat(r$period, "prob_increasing:", sprintf("%.3f", r$median), "\n")
  } else {
    cat(r$period, r$variable, ":", fmt(r), "\n")
  }
}
