#!/usr/bin/env Rscript
# model-transmission Module A — EpiNow2 calibration for the kentrovirus run.
# Filled in from .agents/skills/model-transmission/templates/calibrate_epinow2.R.
# Run from the project root: Rscript scripts/modelling/calibrate_epinow2.R
suppressPackageStartupMessages({
  library(EpiNow2); library(readr); library(dplyr); library(jsonlite); library(digest)
})

cfg <- list(
  fit_id            = "main",
  incidence_csv     = "outputs/descriptive/time/temporal_series_overall.csv",
  date_col          = "date",
  count_col         = "count",
  case_filter       = "confirmed + suspected (not ruled out), by onset date",
  region_col        = NULL,
  window_start      = NULL,            # full series: needed for the 2026-12-02 intervention comparison
  window_end        = NULL,
  horizon_days      = 14,
  future_rt_setting = "latest",
  pop               = 350000,
  breakpoints       = NULL,
  seed              = 20261211L,
  cores             = 4L,
  gt_rds            = "outputs/modelling/cache/delays/serial_interval/dist_spec.rds",
  gt_source         = "serial interval",
  incubation_rds    = "outputs/modelling/cache/delays/incubation/dist_spec.rds",
  reporting_rds     = NULL,            # series is by onset, so no onset-to-event delay
  truncation_rds    = "outputs/modelling/cache/delays/onset_to_report/dist_spec.rds",
  out_root          = "outputs/modelling/cache/epinow2"
)

out_dir <- file.path(cfg$out_root, cfg$fit_id)
dir.create(out_dir, recursive = TRUE, showWarnings = FALSE)

# 1. Incidence series (C5)
stopifnot(file.exists(cfg$incidence_csv))
input_sha256 <- digest(file = cfg$incidence_csv, algo = "sha256")
inc <- read_csv(cfg$incidence_csv, show_col_types = FALSE)
stopifnot(cfg$date_col %in% names(inc), cfg$count_col %in% names(inc))

cases <- inc |> transmute(date = as.Date(.data[[cfg$date_col]]),
                          confirm = as.integer(.data[[cfg$count_col]]))
window_end   <- if (is.null(cfg$window_end)) max(cases$date) else as.Date(cfg$window_end)
window_start <- if (is.null(cfg$window_start)) min(cases$date) else as.Date(cfg$window_start)
cases <- filter(cases, date >= window_start, date <= window_end)
full_days <- seq(window_start, window_end, by = "day")
if (!all(full_days %in% cases$date)) cases <- fill_missing(cases, missing_dates = "zero")
stopifnot(nrow(cases) > 0, !any(is.na(cases$confirm)), all(cases$confirm >= 0))

# 2. Distributions from the C6 delay cache — NEVER Fixed(1)
read_dist <- function(path) if (is.null(path)) NULL else readRDS(path)
gt_dist <- read_dist(cfg$gt_rds)
if (is.null(gt_dist)) stop("No generation time resolved. Never use Fixed(1).")
delay_dists <- Filter(Negate(is.null),
                      list(incubation = read_dist(cfg$incubation_rds),
                           reporting  = read_dist(cfg$reporting_rds)))
rt_reference <- if ("incubation" %in% names(delay_dists)) "infection" else "onset"
trunc_dist <- read_dist(cfg$truncation_rds)

# 3. Assemble and run epinow()
set.seed(cfg$seed)
backend <- if (!is.null(tryCatch(cmdstanr::cmdstan_version(), error = function(e) NULL))) "cmdstanr" else "rstan"

rt_args <- list(future = cfg$future_rt_setting)
if (!is.null(cfg$pop)) rt_args$pop <- Fixed(cfg$pop)

combine_delays <- function(dl) Reduce(`+`, unname(dl))

run_fit <- function(adapt_delta = NULL, samples = 2000) {
  stan_args <- list(backend = backend, cores = cfg$cores, seed = cfg$seed, samples = samples)
  if (!is.null(adapt_delta)) stan_args$control <- list(adapt_delta = adapt_delta)
  epinow(
    data            = cases,
    generation_time = gt_opts(gt_dist),
    delays          = if (length(delay_dists)) delay_opts(combine_delays(delay_dists)) else delay_opts(),
    truncation      = if (!is.null(trunc_dist)) trunc_opts(trunc_dist) else trunc_opts(),
    rt              = do.call(rt_opts, rt_args),
    forecast        = forecast_opts(horizon = cfg$horizon_days),
    stan            = do.call(stan_opts, stan_args)
  )
}

t0 <- Sys.time()
fit <- run_fit()

# 4. Diagnostics — fail thresholds with a SINGLE retry
get_diagnostics <- function(fit) {
  # EpiNow2 >= 1.9.0: the epinow object inherits from estimate_infections;
  # the raw Stan fit is fit$fit (CmdStanMCMC with cmdstanr, stanfit with rstan).
  sf <- fit$fit
  if (is.null(sf)) stop("Cannot locate the Stan fit on the epinow object.")
  if (inherits(sf, "CmdStanMCMC")) {
    summ <- posterior::summarise_draws(sf$draws(), "rhat", "ess_bulk", "ess_tail")
    ndiv <- tryCatch(sum(sf$diagnostic_summary(quiet = TRUE)$num_divergent), error = function(e) NA_integer_)
    md <- sf$metadata()
    ndraws <- tryCatch(md$iter_sampling * length(md$id), error = function(e) NA_integer_)
  } else {
    s <- as.data.frame(rstan::summary(sf)$summary)
    summ <- data.frame(rhat = s$Rhat, ess_bulk = s$n_eff, ess_tail = s$n_eff)
    ndiv <- tryCatch(rstan::get_num_divergent(sf), error = function(e) NA_integer_)
    ndraws <- tryCatch((dim(as.array(sf))[1]) * (dim(as.array(sf))[2]), error = function(e) NA_integer_)
  }
  list(max_rhat = max(summ$rhat, na.rm = TRUE),
       min_ess_bulk = min(summ$ess_bulk, na.rm = TRUE),
       min_ess_tail = min(summ$ess_tail, na.rm = TRUE),
       divergences = ndiv,
       divergence_share = if (is.na(ndiv) || is.na(ndraws)) NA_real_ else ndiv / ndraws)
}
check <- function(d) {
  fail <- character()
  if (is.na(d$max_rhat) || d$max_rhat > 1.05) fail <- c(fail, sprintf("max_rhat=%.3f > 1.05", d$max_rhat))
  if (is.na(d$min_ess_bulk) || d$min_ess_bulk < 400) fail <- c(fail, sprintf("min_ess_bulk=%.0f < 400", d$min_ess_bulk))
  if (!is.na(d$divergence_share) && d$divergence_share > 0.01) fail <- c(fail, sprintf("divergences=%.1f%% > 1%%", 100 * d$divergence_share))
  fail
}
diag <- get_diagnostics(fit); failures <- check(diag); retried <- FALSE
if (length(failures)) {
  message("Diagnostics failed: ", paste(failures, collapse = "; "), " — retrying once.")
  retried <- TRUE
  fit <- if (!is.na(diag$divergence_share) && diag$divergence_share > 0.01) run_fit(adapt_delta = 0.99)
         else run_fit(samples = 4000)
  diag <- get_diagnostics(fit); failures <- check(diag)
}
converged <- length(failures) == 0
warn_isolated <- converged && !is.na(diag$divergence_share) && diag$divergence_share > 0
diag$runtime_min <- round(as.numeric(difftime(Sys.time(), t0, units = "mins")), 1)

# 5. Write cache
saveRDS(fit, file.path(out_dir, "epinow_fit.rds"))
metadata <- list(
  fit_id = cfg$fit_id, input_path = cfg$incidence_csv, input_sha256 = input_sha256,
  case_filter = cfg$case_filter, date_column = "onset_date (C5 series date)",
  date_range_full = c(as.character(min(inc[[cfg$date_col]])), as.character(max(inc[[cfg$date_col]]))),
  date_range_fitted = c(as.character(window_start), as.character(window_end)),
  window_rationale = paste("Full series (186 days, ~16 generation times). Longer than the",
    "8-12 GT default on purpose: intervention-impact compares transmission before and after",
    "2026-12-02, which needs the pre-intervention period inside the same fit."),
  counts = list(days = nrow(cases), total_cases = sum(cases$confirm)),
  suitability_check = paste("Sustained local transmission: 742 dated cases over 186 days in one",
    "district of 350,000 with a linked contact network (3,561 contacts, 427 became cases);",
    "a single introduction (first onset 2026-07-06, Tesasa) and no evidence of repeated",
    "importation. Treated as one well-mixed closed population; the Mixing table shows",
    "cross-sub-county contact, so sub-county fits are not independent and were not run."),
  packages = list(EpiNow2 = as.character(packageVersion("EpiNow2")), R = R.version.string),
  backend = backend, seed = cfg$seed, stratified = FALSE,
  distributions = list(
    generation_time = list(path = cfg$gt_rds, source = "C6 cache delay_id serial_interval (gamma, mean 11.8 d, fitted from 272 linked infector-infectee onset pairs)"),
    incubation = list(path = cfg$incubation_rds, source = "C6 cache delay_id incubation (lognormal, mean 13.2 d, 242 exposure windows)"),
    reporting = NULL,
    truncation = list(path = cfg$truncation_rds, source = "C6 cache delay_id onset_to_report (gamma, mean 9.3 d)")),
  generation_time_source = cfg$gt_source,
  generation_time_cross_check = paste("C4 recommended_priors.csv gives generation_time gamma mean 10.5 sd 5.1",
    "(filovirus analogues); the data-fitted serial interval (11.8) is consistent with it."),
  rt_reference = rt_reference, future_rt_setting = cfg$future_rt_setting, pop = cfg$pop,
  horizon_days = cfg$horizon_days,
  non_default_options = list(retried = retried, pop_depletion = TRUE),
  assumptions = list(
    "Case filter: confirmed + suspected (suspected = untested alerts, not ruled out). Confirmed-only was not used because a negative test is what defines not-a-case here, so suspected cases are genuinely undiagnosed cases, not pending reports.",
    "Event date: onset (closest to infection; 10% of cases lack it and are excluded by the C5 series).",
    "Generation time: the data-fitted serial interval stands in for the generation time.",
    "Right truncation: onset-to-notification delay, so recent onsets are inflated back up.",
    "Susceptible depletion on, population 350,000.",
    "Forecast: 14 days, future Rt held at the latest estimate."),
  limitations = list(
    "One well-mixed closed population; no importations modelled.",
    "Delays and generation time constant over time and across cases.",
    "A serial interval used as the generation time is more variable than the true generation time, which pulls Rt toward 1 for a given growth rate.",
    "Constant ascertainment assumed: the testing-coverage gap in Surte would appear as a change in Rt.",
    "Rt changes smoothly; no breakpoint was modelled in this fit.",
    "The most recent estimates rest on partial data and the truncation adjustment.",
    "Doubling/halving time is unstable when the growth rate is near zero."),
  diagnostics = diag, converged = converged)
write_json(metadata, file.path(out_dir, "metadata.json"), auto_unbox = TRUE, pretty = TRUE, null = "null", digits = 6)
file.copy("scripts/modelling/calibrate_epinow2.R", file.path(out_dir, "run_epinow.R"), overwrite = TRUE)

if (!converged) stop("Fit FAILED diagnostics after one retry: ", paste(failures, collapse = "; "))
if (warn_isolated) message(sprintf("Warn and proceed: isolated divergences (%.2f%%).", 100 * diag$divergence_share))
message("Calibrated fit cached in ", out_dir, " in ", diag$runtime_min, " min")
