# run_nowcast.R -- nowcast-cases skill, scenario B (influenza A(H5N12), Kirmi City)
# Engine: EpiNow2::estimate_truncation() (EpiNow2 1.9.0.9000, cmdstanr backend)
# Nowcast id: main
# PATH OVERRIDE (project layout): skill default outputs/nowcast/ -> outputs/modelling/nowcast/
#   Cached onset-to-report delay (estimate-delays) lives at
#   outputs/modelling/cache/delays/onset_to_report/ (not outputs/delays/onset_to_report/).
# Reproduce with: Rscript outputs/modelling/nowcast/main/run_nowcast.R
# (run from the project root)

suppressMessages({
  library(EpiNow2)
  library(dplyr)
  library(tidyr)
  library(readxl)
  library(jsonlite)
  library(digest)
})

seed <- 20260429L
set.seed(seed)

proj <- "."
input_path <- file.path(proj, "data-scenario-B/processed/outbreak_data_2026-04-29_clean_anon.xlsx")
out_dir <- file.path(proj, "outputs/modelling/nowcast/main")
dir.create(out_dir, recursive = TRUE, showWarnings = FALSE)

target_date <- as.Date("2026-04-28")  # data complete through this date (extract morning 2026-04-29)

## ---- 1. Ingest -------------------------------------------------------------
input_sha256 <- digest(file = input_path, algo = "sha256")

ll <- read_excel(input_path, sheet = "linelist")

case_filter <- "Confirmed case"
cc <- ll %>%
  filter(case_type == case_filter) %>%
  mutate(
    date_onset     = as.Date(date_onset),
    date_reporting = as.Date(date_reporting)
  )

n_confirmed      <- nrow(cc)
n_missing_onset  <- sum(is.na(cc$date_onset))
cc <- cc %>% filter(!is.na(date_onset))
n_missing_report <- sum(is.na(cc$date_reporting))

## Full reported series (confirmed by onset, all with an onset date) --
## matches outputs/descriptive/temporal/temporal_series_overall.csv (verified).
first_onset <- min(cc$date_onset)
all_dates   <- seq(first_onset, target_date, by = "day")
full_series <- cc %>%
  count(date_onset, name = "confirm_full") %>%
  complete(date_onset = all_dates, fill = list(confirm_full = 0L))

## Complete pairs (onset + report date) used for snapshot reconstruction
cp <- cc %>% filter(!is.na(date_reporting))
cp <- cp %>% mutate(delay = as.numeric(date_reporting - date_onset))
n_negative_delay <- sum(cp$delay < 0)
stopifnot(n_negative_delay == 0)

## ---- 2. Right-truncation and delay-stationarity checks ---------------------
emp_delay <- c(
  mean = mean(cp$delay), sd = sd(cp$delay),
  median = median(cp$delay), q95 = unname(quantile(cp$delay, 0.95)),
  max = max(cp$delay)
)

## truncation exists if recent counts collapse relative to the pre-truncation level
recent_mean <- full_series %>%
  filter(date_onset >= target_date - 3) %>% pull(confirm_full) %>% mean()
plateau_mean <- full_series %>%
  filter(date_onset >= target_date - 13, date_onset <= target_date - 10) %>%
  pull(confirm_full) %>% mean()
truncation_present <- recent_mean < 0.8 * plateau_mean
if (!truncation_present) {
  stop("No evidence of right truncation in recent counts; nowcasting unnecessary.")
}

## delay stationarity by REPORT week (report-date cohorts are not right-truncated)
stationarity <- cp %>%
  mutate(report_week = as.Date(cut(date_reporting, "week"))) %>%
  group_by(report_week) %>%
  summarise(n = n(), mean_delay = mean(delay), median_delay = median(delay),
            .groups = "drop")
recent_weeks <- stationarity %>% filter(n >= 50)
delay_drift <- diff(range(recent_weeks$mean_delay))
delays_time_varying <- delay_drift > 1  # flag if weekly mean delays span > 1 day

## ---- 3. Cache check --------------------------------------------------------
## Reuse a cached nowcast if a metadata.json under outputs/modelling/nowcast/*/
## matches this run's inputs and settings and converged.
reused_cached_fit <- FALSE
trunc_prior_desc <- "LogNormal(meanlog = Normal(0,1), sdlog = Normal(1,1), max = 21)"
meta_files <- Sys.glob(file.path(proj, "outputs/modelling/nowcast/*/metadata.json"))
for (mf in meta_files) {
  m <- tryCatch(read_json(mf), error = function(e) NULL)
  if (is.null(m)) next
  same <- isTRUE(m$input_sha256 == input_sha256) &&
    identical(unlist(m$case_filter), case_filter) &&
    isTRUE(m$target_date == as.character(target_date)) &&
    isTRUE(m$engine == "EpiNow2::estimate_truncation") &&
    isTRUE(m$columns$reference == "date_onset") &&
    isTRUE(m$columns$truncating == "date_reporting") &&
    isTRUE(m$options$truncation_prior == trunc_prior_desc) &&
    isTRUE(m$seed == seed) &&
    isTRUE(m$converged)
  cached_dir <- dirname(mf)
  files_ok <- all(file.exists(file.path(
    cached_dir, c("nowcast.csv", "truncation_dist.rds", "truncation_fit.rds")
  )))
  if (same && files_ok) {
    message("Reusing cached nowcast in ", cached_dir, " (no refit).")
    reused_cached_fit <- TRUE
    quit(save = "no", status = 0)
  }
}

## ---- 4. Build retrospective snapshots --------------------------------------
## Weekly snapshots reconstructed from the final line list:
## counts of confirmed cases by onset with date_reporting <= snapshot_date,
## zero-filled over first_onset..snapshot_date (complete date vector per snapshot).
snapshot_dates <- as.Date(c("2026-03-31", "2026-04-07", "2026-04-14",
                            "2026-04-21", "2026-04-28"))
make_snapshot <- function(snap) {
  cp %>%
    filter(date_reporting <= snap, date_onset <= snap) %>%
    count(date_onset, name = "confirm") %>%
    complete(date_onset = seq(first_onset, snap, by = "day"),
             fill = list(confirm = 0L)) %>%
    transmute(date = date_onset, confirm = as.integer(confirm)) %>%
    as.data.frame()
}
snapshots <- lapply(snapshot_dates, make_snapshot)

## ---- 5. Fit ----------------------------------------------------------------
## Package defaults except:
##  * truncation max raised 10 -> 21 days (non-default): the cached onset-to-report
##    gamma fit has q95 ~ 13.7 d and the observed maximum delay is 23 d, so the
##    default 10-day window would cut off a substantial share of late reports.
##  * explicit seed and 4-core cmdstanr backend.
fit_trunc <- function(adapt_delta = NULL) {
  control <- if (is.null(adapt_delta)) list() else list(adapt_delta = adapt_delta)
  estimate_truncation(
    data = snapshots,
    truncation = trunc_opts(
      LogNormal(meanlog = Normal(0, 1), sdlog = Normal(1, 1), max = 21)
    ),
    stan = stan_opts(backend = "cmdstanr", cores = 4, chains = 4,
                     seed = seed, control = control),
    verbose = FALSE
  )
}
est <- fit_trunc()

## ---- 6. Diagnostics --------------------------------------------------------
get_diag <- function(est) {
  fit <- est$fit
  if (inherits(fit, "CmdStanMCMC")) {
    ds <- fit$diagnostic_summary(quiet = TRUE)
    sm <- fit$summary()
    sm <- sm[is.finite(sm$rhat), ]
    list(
      divergences = sum(ds$num_divergent),
      max_treedepth_hits = sum(ds$num_max_treedepth),
      max_rhat = max(sm$rhat, na.rm = TRUE),
      min_ess_bulk = min(sm$ess_bulk, na.rm = TRUE),
      min_ess_tail = min(sm$ess_tail, na.rm = TRUE),
      post_warmup_draws = posterior::ndraws(fit$draws()),
      chains = fit$num_chains()
    )
  } else {
    sm <- rstan::summary(fit)$summary
    list(
      divergences = rstan::get_num_divergent(fit),
      max_treedepth_hits = rstan::get_num_max_treedepth(fit),
      max_rhat = max(sm[, "Rhat"], na.rm = TRUE),
      min_ess_bulk = min(sm[, "n_eff"], na.rm = TRUE),
      min_ess_tail = NA,
      post_warmup_draws = sum(sapply(fit@sim$n_save, identity)) -
        sum(sapply(fit@sim$warmup2, identity)),
      chains = length(fit@sim$samples)
    )
  }
}
check_diag <- function(dg) {
  div_frac <- dg$divergences / dg$post_warmup_draws
  fails <- c(
    if (dg$max_rhat > 1.05) sprintf("max R-hat %.3f > 1.05", dg$max_rhat),
    if (dg$min_ess_bulk < 400) sprintf("min bulk ESS %.0f < 400 total", dg$min_ess_bulk),
    if (dg$min_ess_bulk / dg$chains < 100) sprintf("bulk ESS per chain %.0f < 100", dg$min_ess_bulk / dg$chains),
    if (div_frac > 0.01) sprintf("divergences %.1f%% of post-warmup draws > 1%%", 100 * div_frac)
  )
  warns <- if (dg$divergences > 0 && div_frac <= 0.01)
    sprintf("isolated divergences: %d (%.2f%% of draws), proceeding", dg$divergences, 100 * div_frac)
  list(fails = fails, warns = warns, div_frac = div_frac)
}
dg <- get_diag(est)
chk <- check_diag(dg)
non_default <- c("truncation max = 21 (default 10; onset-to-report q95 ~13.7 d, max 23 d)",
                 "seed = 20260429", "cmdstanr backend, 4 cores")
retried <- FALSE
if (length(chk$fails) > 0) {
  retried <- TRUE
  message("Diagnostics failed (", paste(chk$fails, collapse = "; "), "); retrying once.")
  if (chk$div_frac > 0.01) {
    est <- fit_trunc(adapt_delta = 0.95)
    non_default <- c(non_default, "retry with adapt_delta = 0.95")
  } else {
    est <- estimate_truncation(
      data = snapshots,
      truncation = trunc_opts(
        LogNormal(meanlog = Normal(0, 1), sdlog = Normal(1, 1), max = 21)
      ),
      stan = stan_opts(backend = "cmdstanr", cores = 4, chains = 4,
                       seed = seed + 1L, samples = 4000),
      verbose = FALSE
    )
    non_default <- c(non_default, "retry with samples = 4000, seed = 20260430")
  }
  dg <- get_diag(est)
  chk <- check_diag(dg)
  if (length(chk$fails) > 0) {
    stop("Truncation model failed convergence after retry: ",
         paste(chk$fails, collapse = "; "))
  }
}
converged <- length(chk$fails) == 0
if (!is.null(chk$warns)) message(chk$warns)

## ---- 7. Extract truncation distribution and nowcast ------------------------
trunc_dist <- get_parameters(est)[["truncation"]]
saveRDS(trunc_dist, file.path(out_dir, "truncation_dist.rds"))
saveRDS(est, file.path(out_dir, "truncation_fit.rds"))

## summary of fitted delay (mean of the fitted uncertain lognormal, at posterior medians)
dist_summary <- summary(est)

## get_predictions() returns reconstructed observations for every snapshot
## (identified by report_date); keep only the latest snapshot (the nowcast).
pred <- get_predictions(est, format = "summary", CrIs = c(0.5, 0.9)) %>%
  as.data.frame() %>%
  mutate(date = as.Date(date), report_date = as.Date(report_date)) %>%
  filter(report_date == max(report_date))

draws <- get_predictions(est, format = "sample")
saveRDS(draws, file.path(out_dir, "nowcast_draws.rds"))

## ---- 8. Assemble nowcast.csv ------------------------------------------------
## observed_confirm = confirmed cases by onset WITH a report date (the series the
## model was fitted to). The full reported series (incl. the ~5.4% of confirmed
## cases missing date_reporting) is kept in metadata for comparison.
observed_cp <- snapshots[[length(snapshots)]] %>%
  rename(observed_confirm = confirm)

nowcast <- observed_cp %>%
  left_join(pred %>% select(date, mean, median,
                            lower_90, lower_50, upper_50, upper_90),
            by = "date") %>%
  mutate(
    region = "overall",
    is_nowcast_window = !is.na(median),
    median   = ifelse(is_nowcast_window, median,   observed_confirm),
    mean     = ifelse(is_nowcast_window, mean,     observed_confirm),
    lower_90 = ifelse(is_nowcast_window, lower_90, observed_confirm),
    lower_50 = ifelse(is_nowcast_window, lower_50, observed_confirm),
    upper_50 = ifelse(is_nowcast_window, upper_50, observed_confirm),
    upper_90 = ifelse(is_nowcast_window, upper_90, observed_confirm)
  ) %>%
  select(region, date, observed_confirm, median, mean,
         lower_90, lower_50, upper_50, upper_90, is_nowcast_window)

## sanity checks
stopifnot(all(is.finite(nowcast$median)),
          all(nowcast$lower_90 <= nowcast$lower_50),
          all(nowcast$lower_50 <= nowcast$upper_50),
          all(nowcast$upper_50 <= nowcast$upper_90),
          !is.unsorted(nowcast$date))
below_obs <- nowcast %>% filter(is_nowcast_window, median < observed_confirm)

write.csv(nowcast, file.path(out_dir, "nowcast.csv"), row.names = FALSE)

## ---- 9. Compare with cached estimate-delays fit -----------------------------
cache_dir <- file.path(proj, "outputs/modelling/cache/delays/onset_to_report")
cached_spec <- readRDS(file.path(cache_dir, "dist_spec.rds"))
cached_sum <- read.csv(file.path(cache_dir, "summary.csv"))
cached_mean <- cached_sum$est[cached_sum$quantity == "natural_mean"]

## mean of the truncation lognormal at posterior medians
pars <- dist_summary
trunc_mean <- tryCatch({
  ml <- pars$median[pars$variable == "meanlog"]
  sl <- pars$median[pars$variable == "sdlog"]
  exp(ml + sl^2 / 2)
}, error = function(e) NA_real_)

## ---- 10. Metadata ------------------------------------------------------------
metadata <- list(
  nowcast_id = "main",
  path_override = list(
    outputs = "outputs/modelling/nowcast/ used instead of skill default outputs/nowcast/ (project layout)",
    cached_delay = "outputs/modelling/cache/delays/onset_to_report/ used instead of outputs/delays/onset_to_report/"
  ),
  input_path = normalizePath(input_path),
  input_sha256 = input_sha256,
  columns = list(reference = "date_onset", truncating = "date_reporting"),
  case_filter = case_filter,
  target_date = as.character(target_date),
  engine = "EpiNow2::estimate_truncation",
  snapshot_dates = as.character(snapshot_dates),
  counts = list(
    confirmed = n_confirmed,
    missing_onset = n_missing_onset,
    missing_report_among_onset_dated = n_missing_report,
    complete_pairs = nrow(cp),
    negative_delays = n_negative_delay
  ),
  empirical_delay = as.list(round(emp_delay, 3)),
  time_varying_delay_check = list(
    method = "mean onset-to-report delay by report week (report-date cohorts, n >= 50)",
    weekly_means = recent_weeks %>%
      transmute(week = as.character(report_week), n,
                mean_delay = round(mean_delay, 2)),
    range_of_weekly_means_days = round(delay_drift, 2),
    delays_time_varying = delays_time_varying
  ),
  truncation_present = truncation_present,
  options = list(
    truncation_prior = trunc_prior_desc,
    obs = "obs_opts() defaults (negative binomial)",
    non_default = non_default
  ),
  seed = seed,
  reused_cached_fit = reused_cached_fit,
  retried = retried,
  dist_has_uncertainty = TRUE,
  packages = list(
    EpiNow2 = as.character(packageVersion("EpiNow2")),
    cmdstanr = as.character(packageVersion("cmdstanr")),
    cmdstan = tryCatch(cmdstanr::cmdstan_version(), error = function(e) NA),
    R = R.version.string
  ),
  diagnostics = c(dg, list(divergence_fraction = chk$div_frac,
                           warnings = chk$warns)),
  converged = converged,
  nowcast_median_below_observed_days = nrow(below_obs),
  truncation_delay_mean_days = round(trunc_mean, 2),
  cached_estimate_delays_comparison = list(
    cache_path = normalizePath(cache_dir),
    cached_gamma_mean_days = round(cached_mean, 2),
    difference_days = round(trunc_mean - cached_mean, 2),
    flag_gt_1day = abs(trunc_mean - cached_mean) > 1,
    note = paste(
      "Cached estimate-delays fit used Confirmed + Suspected cases with",
      "double-interval censoring; this truncation fit uses confirmed cases only",
      "and models the reporting CMF from snapshots, so some difference is expected."
    )
  ),
  full_reported_series_note = paste(
    "observed_confirm counts confirmed cases with both onset and report dates;",
    "the full reported series (temporal_series_overall.csv) additionally includes",
    n_missing_report, "confirmed cases without a report date (~",
    round(100 * n_missing_report / (n_confirmed - n_missing_onset), 1),
    "%, spread evenly over onset weeks)."
  )
)
write_json(metadata, file.path(out_dir, "metadata.json"),
           pretty = TRUE, auto_unbox = TRUE, digits = 6)

## console summary
cat("\n=== Fitted truncation distribution ===\n"); print(dist_summary)
cat("\n=== Diagnostics ===\n"); str(dg)
cat("converged:", converged, "\n")
cat("truncation mean (days):", round(trunc_mean, 2),
    "| cached estimate-delays gamma mean:", round(cached_mean, 2), "\n")
cat("nowcast-window days with median < observed:", nrow(below_obs), "\n")
cat("\n=== Last 10 days, nowcast vs observed ===\n")
print(tail(nowcast, 10), digits = 3)
