#!/usr/bin/env Rscript
# model-transmission Module B — extract Rt, growth rate, doubling time,
# P(growth) and infection/case trajectories from the validated C6 fit.
# Run from the project root: Rscript scripts/modelling/extract_transmission.R
suppressPackageStartupMessages({
  library(EpiNow2); library(dplyr); library(readr); library(jsonlite); library(data.table)
})

FIT_ID <- "main"
cache_dir <- file.path("outputs/modelling/cache/epinow2", FIT_ID)
out_dir   <- file.path("outputs/modelling/transmission", FIT_ID)
dir.create(out_dir, recursive = TRUE, showWarnings = FALSE)

meta <- fromJSON(file.path(cache_dir, "metadata.json"))
stopifnot(isTRUE(meta$converged))          # Module B never runs on an unvalidated fit
fit <- readRDS(file.path(cache_dir, "epinow_fit.rds"))

CRIS <- c(0.2, 0.5, 0.9)
target_date <- as.Date(meta$date_range_fitted[2])

# ---- daily parameter trajectories -----------------------------------------
pars <- as.data.table(summary(fit, type = "parameters", CrIs = CRIS))
keep <- c("R", "growth_rate", "infections", "reported_cases")
ts <- pars[variable %in% keep]

# doubling / halving time from the growth-rate posterior columns
gr <- ts[variable == "growth_rate"]
dt <- copy(gr)
dt[, variable := "doubling_time"]
num_cols <- intersect(c("mean", "median", "lower_90", "lower_50", "lower_20",
                        "upper_20", "upper_50", "upper_90"), names(dt))
inv <- function(x) ifelse(is.na(x) | x == 0, NA_real_, log(2) / x)
for (cc in num_cols) set(dt, j = cc, value = inv(dt[[cc]]))
# inverting reverses the ordering of bounds; swap lower/upper pairs back
for (p in c("90", "50", "20")) {
  lo <- paste0("lower_", p); up <- paste0("upper_", p)
  if (all(c(lo, up) %in% names(dt))) {
    a <- dt[[lo]]; b <- dt[[up]]
    set(dt, j = lo, value = pmin(a, b)); set(dt, j = up, value = pmax(a, b))
  }
}
dt[, sd := NA_real_]
# whenever a growth-rate CrI crosses zero, the doubling-time CrI is undefined
cross <- gr$lower_90 <= 0 & gr$upper_90 >= 0
for (p in c("90", "50", "20")) {
  lo <- paste0("lower_", p); up <- paste0("upper_", p)
  set(dt, i = which(cross), j = lo, value = NA_real_)
  set(dt, i = which(cross), j = up, value = NA_real_)
}
dt[, notes := ifelse(cross, "growth-rate CrI crosses zero: doubling time undefined", "")]

obs <- tryCatch(as.data.table(fit$observations), error = function(e) NULL)
timeseries <- rbindlist(list(ts, dt), fill = TRUE)
timeseries[, region := "Ante District"]
if (!is.null(obs) && all(c("date", "confirm") %in% names(obs))) {
  timeseries <- merge(timeseries, obs[, .(date, observed_confirm = confirm)],
                      by = "date", all.x = TRUE)
} else timeseries[, observed_confirm := NA_integer_]
setcolorder(timeseries, c("region", "date", "variable", "type"))
write_csv(as_tibble(timeseries), file.path(out_dir, "timeseries.csv"))

# ---- snapshot summary at the target date ----------------------------------
snap <- as.data.table(summary(fit, type = "snapshot", target_date = target_date, CrIs = CRIS))

row_from_ts <- function(v, unit, notes = "") {
  r <- timeseries[variable == v & date == target_date]
  if (!nrow(r)) return(NULL)
  tibble(region = "Ante District", target_date = as.character(target_date), measure = v,
         estimate_formatted = NA_character_, median = r$median, mean = r$mean, sd = r$sd,
         lower_90 = r$lower_90, lower_50 = r$lower_50, lower_20 = r$lower_20,
         upper_20 = r$upper_20, upper_50 = r$upper_50, upper_90 = r$upper_90,
         unit = unit, notes = if ("notes" %in% names(r)) paste(notes, r$notes) else notes)
}

# P(Rt > 1) from posterior draws at the target date
samples <- tryCatch(get_samples(fit, format = "data.table"), error = function(e) NULL)
prob_growing <- NA_real_
if (!is.null(samples)) {
  rs <- samples[variable == "R" & date == target_date]
  if (nrow(rs)) prob_growing <- mean(rs$value > 1)
}
expected_change <- if (is.na(prob_growing)) NA_character_ else map_prob_change(1 - prob_growing)

summary_tbl <- bind_rows(
  row_from_ts("R", "reproduction number"),
  row_from_ts("growth_rate", "per day"),
  row_from_ts("doubling_time", "days", "positive = doubling, negative = halving"),
  row_from_ts("infections", "infections/day"),
  row_from_ts("reported_cases", "cases/day"),
  tibble(region = "Ante District", target_date = as.character(target_date),
         measure = "prob_growing", estimate_formatted = sprintf("%.3f", prob_growing),
         median = prob_growing, mean = prob_growing, sd = NA_real_,
         lower_90 = NA_real_, lower_50 = NA_real_, lower_20 = NA_real_,
         upper_20 = NA_real_, upper_50 = NA_real_, upper_90 = NA_real_,
         unit = "probability", notes = "P(Rt > 1) from target-date posterior draws"),
  tibble(region = "Ante District", target_date = as.character(target_date),
         measure = "prob_control", estimate_formatted = sprintf("%.3f", 1 - prob_growing),
         median = 1 - prob_growing, mean = 1 - prob_growing, sd = NA_real_,
         lower_90 = NA_real_, lower_50 = NA_real_, lower_20 = NA_real_,
         upper_20 = NA_real_, upper_50 = NA_real_, upper_90 = NA_real_,
         unit = "probability", notes = "P(Rt <= 1)"),
  tibble(region = "Ante District", target_date = as.character(target_date),
         measure = "expected_change", estimate_formatted = expected_change,
         median = NA_real_, mean = NA_real_, sd = NA_real_,
         lower_90 = NA_real_, lower_50 = NA_real_, lower_20 = NA_real_,
         upper_20 = NA_real_, upper_50 = NA_real_, upper_90 = NA_real_,
         unit = "category", notes = "EpiNow2::map_prob_change()"))
write_csv(summary_tbl, file.path(out_dir, "summary.csv"))
write_csv(as_tibble(snap), file.path(out_dir, "snapshot_epinow2.csv"))

write_json(list(calibration_dir = cache_dir, fit_id = FIT_ID,
                target_date = as.character(target_date), CrIs = CRIS,
                reused_cached_fit = TRUE,
                rt_reference = meta$rt_reference,
                intervention_dates = list(list(date = "2026-12-02",
                  label = "Contact tracing started", modelled_as_breakpoint = FALSE))),
           file.path(out_dir, "metadata.json"), auto_unbox = TRUE, pretty = TRUE)
file.copy("scripts/modelling/extract_transmission.R",
          file.path(out_dir, "extract_transmission.R"), overwrite = TRUE)

cat("Target date:", as.character(target_date), "\n")
print(summary_tbl |> select(measure, median, lower_90, upper_90, unit))
cat("Written to", out_dir, "\n")
