#!/usr/bin/env Rscript
# project-incidence — Module A (nowcast) and Module B (forecast).
# Reuses the validated C6 fit; no model is refitted here.
# Run from the project root: Rscript scripts/modelling/run_nowcast_forecast.R
suppressPackageStartupMessages({
  library(EpiNow2); library(dplyr); library(readr); library(jsonlite); library(data.table)
})

FIT_ID <- "main"
cache_dir <- file.path("outputs/modelling/cache/epinow2", FIT_ID)
delay_dir <- "outputs/modelling/cache/delays/onset_to_report"
out_dir   <- file.path("outputs/modelling/incidence", FIT_ID)
dir.create(out_dir, recursive = TRUE, showWarnings = FALSE)

meta <- fromJSON(file.path(cache_dir, "metadata.json"))
stopifnot(isTRUE(meta$converged))
dmeta <- fromJSON(file.path(delay_dir, "metadata.json"))
dpar  <- fromJSON(file.path(delay_dir, "delay_params.json"))
# Cache rule: the truncation artefact is the one the calibration already used.
stopifnot(identical(meta$distributions$truncation$path,
                    file.path(delay_dir, "dist_spec.rds")))

fit <- readRDS(file.path(cache_dir, "epinow_fit.rds"))
CRIS <- c(0.2, 0.5, 0.9)
last_data_date <- as.Date(meta$date_range_fitted[2])
gt_mean <- 11.8                       # C6 serial_interval, the fit's generation time
p95_report <- dpar$p95                # 28.7 d: how far back truncation still bites

pars <- as.data.table(summary(fit, type = "parameters", CrIs = CRIS))
obs  <- as.data.table(fit$observations)[, .(date, observed_confirm = confirm)]

# ---------------------------------------------------------------- Module A
# The calibrated fit already corrects right truncation with the cached
# onset_to_report delay, so its reported_cases posterior IS the nowcast.
# Confirm truncation exists before reporting one.
rc <- pars[variable == "reported_cases"][obs, on = "date"]
rc <- rc[!is.na(median) & date <= last_data_date]
nowcast_start <- last_data_date - ceiling(p95_report)
rc[, is_nowcast_window := date > nowcast_start]
win <- rc[is_nowcast_window == TRUE]
uplift <- sum(win$median, na.rm = TRUE) - sum(win$observed_confirm, na.rm = TRUE)
if (uplift <= 0) stop("No right-truncation detected in the nowcast window: nowcasting is unnecessary.")

nowcast <- rc[, .(region = "Ante District", date, observed_confirm,
                  median, mean, lower_90, lower_50, upper_50, upper_90,
                  is_nowcast_window)]
write_csv(as_tibble(nowcast), file.path(out_dir, "nowcast.csv"))
file.copy("scripts/modelling/run_nowcast_forecast.R", file.path(out_dir, "run_nowcast.R"), overwrite = TRUE)

# ---------------------------------------------------------------- Module B
fc <- pars[variable %in% c("reported_cases", "infections")]
fc[, region := "Ante District"][, scenario := "central"]
fc <- merge(fc, obs, by = "date", all.x = TRUE)
write_csv(as_tibble(fc), file.path(out_dir, "forecast_timeseries.csv"))

# Weekly and cumulative totals FROM POSTERIOR DRAWS, never summed quantiles.
draws <- as.data.table(get_samples(fit, format = "data.table"))
fdr <- draws[variable %in% c("reported_cases", "infections") & date > last_data_date]
horizon_end <- last_data_date + meta$horizon_days
fdr <- fdr[date <= horizon_end]
fdr[, week := paste0("week_", ceiling(as.numeric(date - last_data_date) / 7))]

q <- function(x) as.list(setNames(quantile(x, c(.05, .25, .5, .75, .95), names = FALSE),
                                  c("lower_90", "lower_50", "median", "upper_50", "upper_90")))
weekly <- fdr[, .(total = sum(value)), by = .(variable, week, sample)][
  , c(list(mean = mean(total)), q(total)), by = .(variable, week)]
cumulative <- fdr[, .(total = sum(value)), by = .(variable, sample)][
  , c(list(week = "cumulative_14d", mean = mean(total)), q(total)), by = .(variable)]

# P(projected week 2 cases exceed the latest nowcast week)
last_week_now <- sum(tail(nowcast[is_nowcast_window == TRUE]$median, 7), na.rm = TRUE)
w2 <- fdr[variable == "reported_cases" & week == "week_2", .(total = sum(value)), by = sample]
p_increase <- mean(w2$total > last_week_now)

forecast_summary <- rbindlist(list(weekly, cumulative), fill = TRUE)
forecast_summary[, `:=`(region = "Ante District", scenario = "central",
  notes = fifelse(week == "week_2" | week == "cumulative_14d",
    sprintf("horizon %.1f generation times; reliable", meta$horizon_days / gt_mean), ""))]
forecast_summary <- rbind(forecast_summary,
  data.table(variable = "reported_cases", week = "P(week2 > latest nowcast week)",
             mean = p_increase, lower_90 = NA, lower_50 = NA, median = p_increase,
             upper_50 = NA, upper_90 = NA, region = "Ante District", scenario = "central",
             notes = sprintf("latest nowcast week total %.0f", last_week_now)), fill = TRUE)
write_csv(as_tibble(forecast_summary), file.path(out_dir, "forecast_summary.csv"))
file.copy("scripts/modelling/run_nowcast_forecast.R", file.path(out_dir, "extract_forecast.R"), overwrite = TRUE)

write_json(list(
  calibration_dir = cache_dir, fit_id = FIT_ID,
  truncation_delay_id = "onset_to_report",
  truncation_delay_source = "C6 cache, the same artefact the calibration consumed (reuse rule 2); not refitted here",
  nowcast_engine = "calibrated EpiNow2 fit's truncation-adjusted reported_cases posterior",
  dist_has_uncertainty = TRUE,
  target_date = as.character(last_data_date),
  nowcast_window = c(as.character(nowcast_start + 1), as.character(last_data_date)),
  nowcast_window_rationale = sprintf("p95 of the onset_to_report delay (%.1f d)", p95_report),
  horizon_days = meta$horizon_days,
  horizon_generation_times = round(meta$horizon_days / gt_mean, 2),
  horizon_rationale = paste("The user asked for a short forecast and the cached fit carries a",
    "14-day horizon (1.19 generation times), below the 2-generation-time default.",
    "Kept deliberately: it stays inside the reliability limit and lets the whole",
    "pipeline run off one fit rather than a second calibration."),
  scenarios = "central (future Rt = latest, from the calibration)",
  pop = meta$pop, future_rt_setting = meta$future_rt_setting,
  reused_cached_fit = TRUE, converged = meta$converged,
  diagnostics = meta$diagnostics,
  assumptions = meta$assumptions, limitations = meta$limitations),
  file.path(out_dir, "metadata.json"), auto_unbox = TRUE, pretty = TRUE)

cat(sprintf("Nowcast window %s..%s: observed %d, nowcast median %d (+%d still to be reported)\n",
            as.character(nowcast_start + 1), as.character(last_data_date),
            round(sum(win$observed_confirm, na.rm = TRUE)), round(sum(win$median, na.rm = TRUE)), round(uplift)))
print(forecast_summary[, .(variable, week, median, lower_90, upper_90)])
cat("Written to", out_dir, "\n")
