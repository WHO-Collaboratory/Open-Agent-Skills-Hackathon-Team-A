# estimate-transmission: extract Rt, growth, doubling time, P(growth),
# infections and reported cases from the calibrated fit (EpiNow2 1.9.0 API).
suppressPackageStartupMessages({
  library(EpiNow2); library(dplyr); library(readr); library(jsonlite)
})
fitdir <- "outputs/epinow2/main"
out <- "outputs/transmission"; dir.create(out, recursive = TRUE, showWarnings = FALSE)
fit <- readRDS(file.path(fitdir, "epinow_fit.rds"))
obs <- fit$observations

p <- as.data.frame(summary(fit, type = "parameters"))
target_date <- max(p$date[p$type == "estimate" & p$variable == "R"], na.rm = TRUE)

# --- timeseries ---
ts <- p %>%
  filter(variable %in% c("R", "growth_rate", "infections", "reported_cases")) %>%
  left_join(obs %>% rename(observed_confirm = confirm), by = "date") %>%
  mutate(region = "overall") %>%
  select(region, date, variable, type, mean, sd, median,
         lower_90, lower_50, lower_20, upper_20, upper_50, upper_90,
         observed_confirm)
# doubling time rows from growth rate (NA CrIs when r spans zero)
dt_rows <- ts %>% filter(variable == "growth_rate") %>%
  mutate(variable = "doubling_time",
         spans0 = lower_90 < 0 & upper_90 > 0,
         across(c(mean, sd), ~ NA_real_),
         dmedian = ifelse(median != 0, log(2)/median, NA),
         l90 = ifelse(spans0, NA, log(2)/upper_90),
         u90 = ifelse(spans0, NA, log(2)/lower_90),
         l50 = ifelse(spans0, NA, log(2)/upper_50),
         u50 = ifelse(spans0, NA, log(2)/lower_50),
         l20 = ifelse(spans0, NA, log(2)/upper_20),
         u20 = ifelse(spans0, NA, log(2)/lower_20)) %>%
  mutate(median = dmedian, lower_90 = l90, upper_90 = u90, lower_50 = l50,
         upper_50 = u50, lower_20 = l20, upper_20 = u20) %>%
  select(names(ts))
write_csv(bind_rows(ts, dt_rows), file.path(out, "timeseries.csv"))

# --- snapshot summary at target date ---
samp <- EpiNow2::get_samples(fit)
r_samp <- samp %>% filter(variable == "R", date == target_date) %>% pull(value)
prob_growing <- mean(r_samp > 1)
exp_change <- as.character(EpiNow2::map_prob_change(1 - prob_growing))

snap <- function(var) p %>% filter(variable == var, date == target_date)
mk_row <- function(measure, q, unit, notes = "") tibble(
  region = "overall", target_date = as.character(target_date), measure = measure,
  estimate_formatted = sprintf("%.2f (90%% CrI %.2f to %.2f)", q$median, q$lower_90, q$upper_90),
  median = q$median, mean = q$mean, sd = q$sd,
  lower_90 = q$lower_90, lower_50 = q$lower_50, lower_20 = q$lower_20,
  upper_20 = q$upper_20, upper_50 = q$upper_50, upper_90 = q$upper_90,
  unit = unit, notes = notes)

rows <- list(
  mk_row("R", snap("R"), "ratio"),
  mk_row("growth_rate", snap("growth_rate"), "per day"))
g <- snap("growth_rate")
spans0 <- g$lower_90 < 0 & g$upper_90 > 0
rows[[3]] <- tibble(region = "overall", target_date = as.character(target_date),
  measure = "doubling_time",
  estimate_formatted = if (spans0) sprintf("%.0f days (CrI crosses zero growth)", log(2)/g$median)
                       else sprintf("%.0f (90%% CrI %.0f to %.0f)", log(2)/g$median, log(2)/g$upper_90, log(2)/g$lower_90),
  median = log(2)/g$median, mean = NA, sd = NA,
  lower_90 = ifelse(spans0, NA, log(2)/g$upper_90),
  lower_50 = ifelse(spans0, NA, log(2)/g$upper_50),
  lower_20 = ifelse(spans0, NA, log(2)/g$upper_20),
  upper_20 = ifelse(spans0, NA, log(2)/g$lower_20),
  upper_50 = ifelse(spans0, NA, log(2)/g$lower_50),
  upper_90 = ifelse(spans0, NA, log(2)/g$lower_90),
  unit = "days",
  notes = ifelse(spans0, "growth rate CrI crosses zero: doubling/halving time unstable; CrIs set to NA", ""))
rows[[4]] <- tibble(region = "overall", target_date = as.character(target_date),
  measure = "prob_growing", estimate_formatted = sprintf("%.0f%%", 100*prob_growing),
  median = prob_growing, mean = prob_growing, sd = NA,
  lower_90 = NA, lower_50 = NA, lower_20 = NA, upper_20 = NA, upper_50 = NA,
  upper_90 = NA, unit = "probability", notes = "P(Rt > 1) from posterior samples at target date")
rows[[5]] <- rows[[4]] %>% mutate(measure = "prob_control",
  estimate_formatted = sprintf("%.0f%%", 100*(1-prob_growing)),
  median = 1-prob_growing, mean = 1-prob_growing,
  notes = "P(Rt <= 1) from posterior samples at target date")
rows[[6]] <- tibble(region = "overall", target_date = as.character(target_date),
  measure = "expected_change", estimate_formatted = exp_change,
  median = NA, mean = NA, sd = NA, lower_90 = NA, lower_50 = NA, lower_20 = NA,
  upper_20 = NA, upper_50 = NA, upper_90 = NA, unit = "category",
  notes = "EpiNow2::map_prob_change on P(Rt <= 1)")
rows[[7]] <- mk_row("infections", snap("infections"), "per day",
  "estimate based on partial data near target date")
rows[[8]] <- mk_row("reported_cases", snap("reported_cases"), "per day",
  "estimate based on partial data near target date")
write_csv(bind_rows(rows), file.path(out, "summary.csv"))

write_json(list(calibration_dir = fitdir, target_date = as.character(target_date),
                CrIs = c(0.2, 0.5, 0.9), reused_cached_fit = TRUE,
                intervention_dates = list()),
           file.path(out, "metadata.json"), auto_unbox = TRUE, pretty = TRUE)
print(bind_rows(rows) %>% select(measure, estimate_formatted))
cat("expected change:", exp_change, "| P(Rt>1):", round(prob_growing,3), "\n")
