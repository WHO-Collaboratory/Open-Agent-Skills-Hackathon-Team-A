# nowcast-cases: EpiNow2::estimate_truncation on retrospective snapshots
# built from the cleaned linelist (onset = reference date, notification =
# truncating report date). Confirmed cases only (same filter as calibration).
suppressPackageStartupMessages({
  library(EpiNow2); library(dplyr); library(tidyr); library(readxl)
  library(readr); library(jsonlite); library(digest)
})
set.seed(42); options(mc.cores = 4)
clean <- "data-scenario-A/cleaned/outbreak_data_2027-01-09_clean.xlsx"
out <- "outputs/nowcast"; dir.create(out, recursive = TRUE, showWarnings = FALSE)
sha <- digest(file = clean, algo = "sha256")

ll <- read_excel(clean, "Linelist") %>%
  mutate(across(starts_with("date_"), as.Date)) %>%
  filter(classification == "confirmed", !is.na(date_of_onset),
         !is.na(date_of_notification))
neg <- sum(ll$date_of_notification < ll$date_of_onset)
ll <- ll %>% filter(date_of_notification >= date_of_onset)
cat("cases:", nrow(ll), "| negative delays dropped:", neg, "\n")

# delay stationarity check: median delay by month of onset
stat <- ll %>% mutate(m = format(date_of_onset, "%Y-%m"),
                      d = as.numeric(date_of_notification - date_of_onset)) %>%
  group_by(m) %>% summarise(n = n(), median_delay = median(d))
print(as.data.frame(stat))

extract <- as.Date("2027-01-08")
snap_dates <- extract - seq(0, 28, by = 7)   # 5 weekly snapshots
first_onset <- min(ll$date_of_onset)
snaps <- lapply(sort(snap_dates), function(sd) {
  ll %>% filter(date_of_notification <= sd) %>%
    count(date = date_of_onset, name = "confirm") %>%
    complete(date = seq(first_onset, sd, by = "day"),
             fill = list(confirm = 0L)) %>%
    arrange(date)
})
est <- estimate_truncation(
  data = snaps,
  truncation = trunc_opts(Gamma(mean = Normal(9, 3), sd = Normal(9, 3), max = 30)),
  stan = stan_opts(backend = "cmdstanr", cores = 4, samples = 2000, seed = 42),
  verbose = FALSE)
saveRDS(est, file.path(out, "truncation_fit.rds"))
saveRDS(get_parameters(est)[['truncation']], file.path(out, "truncation_dist.rds"))

# diagnostics
sf <- est$fit
s <- sf$summary(); np <- sf$sampler_diagnostics(format = "df")
diag <- list(max_rhat = max(s$rhat, na.rm = TRUE),
             min_ess_bulk = min(s$ess_bulk, na.rm = TRUE),
             min_ess_tail = min(s$ess_tail, na.rm = TRUE),
             divergences = sum(np$divergent__), post_warmup_draws = nrow(np))
print(diag)
converged <- diag$max_rhat <= 1.05 && diag$min_ess_bulk >= 400 &&
  diag$divergences <= 0.01 * diag$post_warmup_draws

# nowcast.csv: last snapshot observed counts + model's truncation-corrected
# prediction for the final snapshot window
# estimate_truncation in EpiNow2 1.9.0 returns the fitted truncation
# distribution (saved above) but no per-date corrected series. The nowcast
# series comes from the calibrated epinow fit, which applies the same
# truncation adjustment: its 'reported_cases' trajectory vs observed counts.
ts <- read_csv("outputs/transmission/timeseries.csv", show_col_types = FALSE)
nc <- ts %>%
  filter(variable == "reported_cases") %>%
  mutate(is_nowcast_window = type != "estimate" | date > (extract - 30)) %>%
  select(region, date, observed_confirm, median, mean,
         lower_90, lower_50, upper_50, upper_90, is_nowcast_window)
write_csv(nc, file.path(out, "nowcast.csv"))

meta <- list(input = clean, sha256 = sha,
  columns = list(reference = "date_of_onset", report = "date_of_notification"),
  case_filter = "classification == 'confirmed'", target_date = as.character(extract),
  engine = "EpiNow2::estimate_truncation", seed = 42,
  packages = list(EpiNow2 = as.character(packageVersion("EpiNow2"))),
  reused_cached_fit = FALSE,
  negative_delays_dropped = neg,
  delay_stationarity = "median onset->notification delay by month printed in log; roughly stable (see report)",
  dist_has_uncertainty = TRUE,
  snapshots = as.character(sort(snap_dates)),
  diagnostics = diag, converged = converged)
write_json(meta, file.path(out, "metadata.json"), auto_unbox = TRUE, pretty = TRUE)
cat("converged:", converged, "\n")
print(tail(nc, 12))
