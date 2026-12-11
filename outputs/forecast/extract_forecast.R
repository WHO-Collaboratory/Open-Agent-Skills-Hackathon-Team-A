# forecast-cases: daily + weekly forecast tables from the calibrated fit.
# Totals computed from posterior predictive draws, never summed quantiles.
suppressPackageStartupMessages({
  library(EpiNow2); library(dplyr); library(tidyr); library(readr); library(jsonlite)
})
fitdir <- "outputs/epinow2/main"
out <- "outputs/forecast"; dir.create(out, recursive = TRUE, showWarnings = FALSE)
fit <- readRDS(file.path(fitdir, "epinow_fit.rds"))
obs <- fit$observations

p <- as.data.frame(summary(fit, type = "parameters"))
ts <- p %>%
  filter(variable %in% c("reported_cases", "infections")) %>%
  left_join(obs %>% rename(observed_confirm = confirm), by = "date") %>%
  mutate(region = "overall", scenario = "central") %>%
  select(region, scenario, date, variable, type, mean, sd, median,
         lower_90, lower_50, lower_20, upper_20, upper_50, upper_90,
         observed_confirm)
write_csv(ts, file.path(out, "forecast_timeseries.csv"))

origin <- min(p$date[p$type == "forecast"], na.rm = TRUE)   # first forecast day
samp <- get_samples(fit) %>%
  filter(variable %in% c("reported_cases", "infections"))

mean_gt <- 11.4
qs <- function(x) tibble(median = median(x), mean = mean(x), sd = sd(x),
  lower_90 = quantile(x, .05), lower_50 = quantile(x, .25),
  lower_20 = quantile(x, .40), upper_20 = quantile(x, .60),
  upper_50 = quantile(x, .75), upper_90 = quantile(x, .95))

fc <- samp %>% filter(date >= origin) %>%
  mutate(period = ifelse(date <= origin + 6, "week_1", "week_2"))
rows <- list()
for (v in c("reported_cases", "infections")) {
  for (pr in c("week_1", "week_2", "total_horizon")) {
    d <- fc %>% filter(variable == v)
    if (pr != "total_horizon") d <- d %>% filter(period == pr)
    tot <- d %>% group_by(sample) %>% summarise(t = sum(value), .groups = "drop")
    ps <- if (pr == "week_1") origin else if (pr == "week_2") origin + 7 else origin
    pe <- if (pr == "week_1") origin + 6 else origin + 13
    gt_end <- as.numeric(pe - origin + 1) / mean_gt
    rows[[length(rows)+1]] <- bind_cols(
      tibble(region = "overall", scenario = "central",
             forecast_origin_date = as.character(origin), period = pr,
             period_start = as.character(ps), period_end = as.character(pe),
             variable = v), qs(tot$t)) %>%
      mutate(notes = ifelse(gt_end > 2, "low reliability: beyond two mean generation times", ""))
  }
}
# probability projected week-1 reported cases exceed the latest (nowcasted) week
last_week <- samp %>% filter(variable == "reported_cases",
                             date >= origin - 7, date <= origin - 1) %>%
  group_by(sample) %>% summarise(t = sum(value), .groups = "drop")
w1 <- fc %>% filter(variable == "reported_cases", period == "week_1") %>%
  group_by(sample) %>% summarise(t = sum(value), .groups = "drop")
pinc <- mean(w1$t > last_week$t)
rows[[length(rows)+1]] <- tibble(region = "overall", scenario = "central",
  forecast_origin_date = as.character(origin), period = "week_1",
  period_start = as.character(origin), period_end = as.character(origin + 6),
  variable = "prob_increasing", median = pinc, mean = pinc, sd = NA,
  lower_90 = NA, lower_50 = NA, lower_20 = NA, upper_20 = NA, upper_50 = NA,
  upper_90 = NA, notes = "P(week-1 forecast reported cases > latest nowcasted week), paired posterior draws")
write_csv(bind_rows(rows), file.path(out, "forecast_summary.csv"))

write_json(list(calibration_dir = fitdir,
  forecast_origin_date = as.character(origin), horizon_days = 14,
  horizon_generation_times = round(14 / mean_gt, 2),
  mean_generation_time_days = mean_gt,
  future_rt_setting = "EpiNow2 default (latest Rt estimate carried forward)",
  pop_adjustment = "none (no susceptible depletion)",
  scenarios = "central only", reused_cached_fit = TRUE),
  file.path(out, "metadata.json"), auto_unbox = TRUE, pretty = TRUE)
print(bind_rows(rows) %>%
  select(period, variable, median, lower_90, upper_90) %>%
  mutate(across(where(is.numeric), ~round(.x, 2))))
