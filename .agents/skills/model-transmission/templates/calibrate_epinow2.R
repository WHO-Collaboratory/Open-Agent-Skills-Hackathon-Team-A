#!/usr/bin/env Rscript
# calibrate_epinow2.R — skeleton calibration script for model-transmission.
#
# Fill in every value in the CONFIGURATION block, check each ADAPT comment
# against the installed EpiNow2 version (`?epinow`, `?gt_opts`, `?delay_opts`,
# `?trunc_opts`, `?rt_opts`, `?forecast_opts`, `?stan_opts`), and KEEP the
# validation checks exactly as written: they encode the skill's rails
# (never Fixed(1), never an unconverged fit downstream, single retry).
# Save the filled-in copy as run_epinow.R inside the fit's cache directory.

suppressPackageStartupMessages({
  library(EpiNow2)
  library(readr)
  library(dplyr)
  library(jsonlite)
  library(digest)
})

# ===========================================================================
# CONFIGURATION — the only block to edit
# ===========================================================================
cfg <- list(
  fit_id            = "main",              # neutral id: "main", "breakpoint-<YYYY-MM-DD>", "horizon-<days>"
  incidence_csv     = "outputs/descriptive/<daily_series>.csv",  # C5 series from descriptive-aggregates
  date_col          = "date",              # date column in the C5 series
  count_col         = "count",             # daily count column in the C5 series
  case_filter       = "confirmed",         # label of the series used (documentation only)
  region_col        = NULL,                # e.g. "region" for regional_epinow(); NULL = overall
  window_start      = NULL,                # NULL = default window (most recent 8-12 generation times)
  window_end        = NULL,                # NULL = last date in the series
  horizon_days      = 14,                  # forecast horizon
  future_rt_setting = "latest",            # rt_opts(future = ...); record even when default
  pop               = NULL,                # population for susceptible depletion; NULL = off
  breakpoints       = NULL,                # as.Date vector of intervention dates, or NULL
  seed              = 42L,                 # explicit integer seed
  cores             = 4L,
  # Delays: paths into the C6 delay cache written by estimate-delays.
  # Set an entry to NULL when that delay is not used (and say so in metadata).
  gt_rds            = "outputs/modelling/cache/delays/<generation_or_serial_id>/dist_spec.rds",
  gt_source         = "<cache delay_id | user | recommended_priors.csv row>",
  incubation_rds    = "outputs/modelling/cache/delays/<incubation_id>/dist_spec.rds",  # NULL if unavailable
  reporting_rds     = NULL,                # onset-to-report dist_spec.rds when the event date is later than onset
  truncation_rds    = "outputs/modelling/cache/delays/<truncation_id>/dist_spec.rds",  # NULL if counts are not right-truncated
  out_root          = "outputs/modelling/cache/epinow2"
)

out_dir <- file.path(cfg$out_root, cfg$fit_id)
dir.create(out_dir, recursive = TRUE, showWarnings = FALSE)

# ===========================================================================
# 1. Incidence series (C5) — fingerprint, window, explicit zeros
# ===========================================================================
stopifnot(file.exists(cfg$incidence_csv))
input_sha256 <- digest(file = cfg$incidence_csv, algo = "sha256")
inc <- read_csv(cfg$incidence_csv, show_col_types = FALSE)
stopifnot(cfg$date_col %in% names(inc), cfg$count_col %in% names(inc))

cases <- inc |>
  transmute(date = as.Date(.data[[cfg$date_col]]),
            confirm = as.integer(.data[[cfg$count_col]]))
if (!is.null(cfg$region_col)) cases$region <- inc[[cfg$region_col]]

window_end   <- if (is.null(cfg$window_end)) max(cases$date) else as.Date(cfg$window_end)
window_start <- if (is.null(cfg$window_start)) min(cases$date) else as.Date(cfg$window_start)
cases <- filter(cases, date >= window_start, date <= window_end)

# The C5 series is zero-filled upstream; verify rather than assume.
full_days <- seq(window_start, window_end, by = "day")
if (!all(full_days %in% cases$date)) {
  # ADAPT: fill_missing() signature differs across EpiNow2 versions.
  cases <- fill_missing(cases, missing_dates = "zero")
}
stopifnot(nrow(cases) > 0, !any(is.na(cases$confirm)), all(cases$confirm >= 0))

# ===========================================================================
# 2. Distributions from the C6 delay cache — NEVER Fixed(1)
# ===========================================================================
read_dist <- function(path) if (is.null(path)) NULL else readRDS(path)

gt_dist <- read_dist(cfg$gt_rds)
if (is.null(gt_dist)) {
  stop("No generation time resolved. Resolution order: user-supplied > ",
       "serial interval via estimate-delays > recommended_priors.csv ",
       "(outbreak-priors) > run outbreak-priors. Never use Fixed(1).")
}

delay_dists <- Filter(Negate(is.null),
                      list(incubation = read_dist(cfg$incubation_rds),
                           reporting  = read_dist(cfg$reporting_rds)))
# rt_reference is ALWAYS written: "infection" when an incubation delay is
# part of delay_opts, "onset" otherwise. intervention-impact reads it
# unconditionally.
rt_reference <- if ("incubation" %in% names(delay_dists)) "infection" else "onset"
trunc_dist <- read_dist(cfg$truncation_rds)

# ===========================================================================
# 3. Assemble and run epinow() — package defaults unless overridden
# ===========================================================================
set.seed(cfg$seed)
backend <- if (!is.null(tryCatch(cmdstanr::cmdstan_version(),
                                 error = function(e) NULL))) "cmdstanr" else "rstan"
# Rail: never install CmdStan silently — use rstan when CmdStan is absent.

rt_args <- list(future = cfg$future_rt_setting)
if (!is.null(cfg$pop)) rt_args$pop <- cfg$pop
if (!is.null(cfg$breakpoints)) {
  cases <- add_breakpoints(cases, as.Date(cfg$breakpoints))  # ADAPT: applied once, before any fit
  rt_args$use_breakpoints <- TRUE
}

run_fit <- function(adapt_delta = NULL, iter_mult = 1) {
  # ADAPT: *_opts() signatures to the installed version; keep defaults
  # unless the retry sets adapt_delta / iterations.
  stan_args <- list(backend = backend, cores = cfg$cores, seed = cfg$seed)
  if (!is.null(adapt_delta)) stan_args$control <- list(adapt_delta = adapt_delta)
  # iter_mult > 1: raise iterations per the installed stan_opts() interface.

  epinow(
    data            = cases,
    generation_time = gt_opts(gt_dist),
    delays          = if (length(delay_dists)) do.call(delay_opts, unname(delay_dists)) else delay_opts(),
    truncation      = if (!is.null(trunc_dist)) trunc_opts(trunc_dist) else trunc_opts(),
    rt              = do.call(rt_opts, rt_args),
    forecast        = forecast_opts(horizon = cfg$horizon_days),  # ADAPT: may be horizon arg of epinow()
    stan            = do.call(stan_opts, stan_args)
  )
}

fit <- run_fit()

# ===========================================================================
# 4. Diagnostics — fail thresholds with a SINGLE retry
# ===========================================================================
get_diagnostics <- function(fit) {
  # ADAPT: extraction path differs by backend/version; target fit$estimates$fit
  # (or per-region fits for regional_epinow). Must return real values, never
  # placeholders.
  sf <- fit$estimates$fit
  summ <- if (backend == "cmdstanr") posterior::summarise_draws(sf$draws()) else {
    as.data.frame(rstan::summary(sf)$summary) |>
      tibble::rownames_to_column("variable") |>
      rename(rhat = Rhat, ess_bulk = n_eff) |> mutate(ess_tail = ess_bulk)
  }
  ndiv <- tryCatch(
    if (backend == "cmdstanr") sum(sf$diagnostic_summary()$num_divergent)
    else rstan::get_num_divergent(sf),
    error = function(e) NA_integer_)
  ndraws <- tryCatch(
    if (backend == "cmdstanr") sum(sf$metadata()$iter_sampling) * length(sf$metadata()$id)
    else (dim(as.array(sf))[1]) * (dim(as.array(sf))[2]),
    error = function(e) NA_integer_)
  list(max_rhat     = max(summ$rhat, na.rm = TRUE),
       min_ess_bulk = min(summ$ess_bulk, na.rm = TRUE),
       min_ess_tail = min(summ$ess_tail, na.rm = TRUE),
       divergences  = ndiv,
       divergence_share = if (is.na(ndiv) || is.na(ndraws)) NA_real_ else ndiv / ndraws)
}

check <- function(d) {
  fail <- character()
  if (is.na(d$max_rhat) || d$max_rhat > 1.05) fail <- c(fail, sprintf("max_rhat=%.3f > 1.05", d$max_rhat))
  if (is.na(d$min_ess_bulk) || d$min_ess_bulk < 400) fail <- c(fail, sprintf("min_ess_bulk=%.0f < 400", d$min_ess_bulk))
  if (!is.na(d$divergence_share) && d$divergence_share > 0.01) fail <- c(fail, sprintf("divergences=%.1f%% > 1%%", 100 * d$divergence_share))
  fail
}

diag <- get_diagnostics(fit)
failures <- check(diag)
retried <- FALSE
if (length(failures)) {
  message("Diagnostics failed: ", paste(failures, collapse = "; "), " — retrying once.")
  retried <- TRUE
  fit <- if (!is.na(diag$divergence_share) && diag$divergence_share > 0.01) {
    run_fit(adapt_delta = 0.99)           # divergences -> higher adapt_delta
  } else {
    run_fit(iter_mult = 2)                # ESS / R-hat only -> more iterations
  }
  diag <- get_diagnostics(fit)
  failures <- check(diag)
}

converged <- length(failures) == 0
warn_isolated <- converged && !is.na(diag$divergence_share) && diag$divergence_share > 0

# ===========================================================================
# 5. Write cache — metadata contract (see references/calibration.md)
# ===========================================================================
saveRDS(fit, file.path(out_dir, "epinow_fit.rds"))

metadata <- list(
  fit_id                 = cfg$fit_id,
  input_path             = cfg$incidence_csv,
  input_sha256           = input_sha256,
  case_filter            = cfg$case_filter,
  date_column            = cfg$date_col,
  date_range_full        = c(as.character(min(inc[[cfg$date_col]])), as.character(max(inc[[cfg$date_col]]))),
  date_range_fitted      = c(as.character(window_start), as.character(window_end)),
  window_rationale       = "<state why: default 8-12 generation times / full series / user request>",
  counts                 = list(days = nrow(cases), total_cases = sum(cases$confirm)),
  suitability_check      = "<sustained local transmission verdict and evidence>",
  packages               = list(EpiNow2 = as.character(packageVersion("EpiNow2")), R = R.version.string),
  backend                = backend,
  seed                   = cfg$seed,
  stratified             = !is.null(cfg$region_col),
  distributions          = list(
    generation_time = list(path = cfg$gt_rds, source = cfg$gt_source),
    incubation      = if (is.null(cfg$incubation_rds)) NULL else list(path = cfg$incubation_rds),
    reporting       = if (is.null(cfg$reporting_rds)) NULL else list(path = cfg$reporting_rds),
    truncation      = if (is.null(cfg$truncation_rds)) NULL else list(path = cfg$truncation_rds)
  ),
  generation_time_source = cfg$gt_source,
  rt_reference           = rt_reference,        # ALWAYS written
  future_rt_setting      = cfg$future_rt_setting,
  pop                    = cfg$pop,             # null when depletion is off
  horizon_days           = cfg$horizon_days,
  non_default_options    = list(retried = retried),
  assumptions            = list("<each default taken, in plain language>"),
  limitations            = list("<each applicable limit from SKILL.md>"),
  diagnostics            = diag,
  converged              = converged
)
write_json(metadata, file.path(out_dir, "metadata.json"),
           auto_unbox = TRUE, pretty = TRUE, null = "null", digits = 6)

if (!converged) {
  stop("Fit FAILED diagnostics after one retry: ", paste(failures, collapse = "; "),
       ". metadata.json records converged: false. ",
       "NEVER pass this fit downstream — report the exact values and stop.")
}
if (warn_isolated) {
  message(sprintf("Warn and proceed: isolated divergences (%.2f%% of draws) with acceptable R-hat/ESS.",
                  100 * diag$divergence_share))
}
message("Calibrated fit cached in ", out_dir)
