# Calibration skeleton for the calibrate-epinow2 skill.
#
# Copy to run_epinow.R, fill in the CONFIG block and read_cases() from the
# choices resolved in step 3 of SKILL.md, then run with Rscript. Everything
# below the two marked blocks is generic: daily aggregation, the epinow()
# call, MCMC diagnostics and metadata.json.
#
# Written against EpiNow2 1.9.0. Check packageVersion("EpiNow2") and the help
# pages first (step 1) and adapt any call whose signature has changed.

suppressPackageStartupMessages({
  library(EpiNow2)
  library(data.table)
})

# ---- CONFIG (edit) ---------------------------------------------------------
config <- list(
  input_path = "<path to cleaned line list>",
  fit_id = "main",
  out_root = "outputs/epinow2",
  date_column = "<event date column>",
  case_filter = "<plain-language description of the filter applied>",
  suitability_check = "<result of the import and suitability check in step 2>",
  data_end = NULL, # as.Date(); last day the data cover (the extract date)
  window_start = NULL, # as.Date(); NULL keeps the full series
  window_rationale = "<why this window>",
  region_column = NULL, # set for regional_epinow()
  breakpoint_dates = NULL, # as.Date() vector; NULL for none
  horizon = 14L,
  future_rt = "latest", # rt_opts(future = ...)
  pop = NULL, # population size; NULL leaves susceptible depletion off
  seed = 1234L,
  backend = NULL, # "rstan" or "cmdstanr"; NULL uses cmdstanr when configured
  cores = min(4L, parallel::detectCores()),
  # "infection" when delays include the incubation period, "onset" when not
  rt_reference = "<infection|onset>",
  generation_time_source = "<outputs/delays/..., user, or citation>",
  assumptions = list(), # defaults taken in step 3, in plain language
  limitations = list() # each item under Limits in SKILL.md that applies
)

# Each of these is an uncertain <dist_spec>, usually read from
# outputs/delays/<delay_name>/dist_spec.rds. The generation time is required:
# a missing one stops the run instead of falling back to Fixed(1).
generation_time <- NULL
delays <- NULL # infection to the chosen event date only
truncation <- NULL # delay from the chosen event date to becoming countable

# Return one row per included case with a Date column named `date` (the chosen
# event date) and, when stratified, a `region` column. Apply the case filter
# here, drop records missing the date and attach how many were dropped as
# attr(x, "n_dropped").
read_cases <- function(config) {
  stop("read_cases() has not been written for this dataset")
}
# ---- end of the blocks to edit ---------------------------------------------

if (is.null(generation_time)) {
  stop("No generation time supplied; see step 3 of SKILL.md")
}

`%||%` <- function(x, y) if (is.null(x)) y else x

cases <- read_cases(config)
n_dropped <- attr(cases, "n_dropped")
cases <- as.data.table(cases)
stratified <- !is.null(config$region_column)
by_cols <- if (stratified) "region" else NULL

full_range <- range(cases$date)
counts <- cases[, .(confirm = .N), by = c(by_cols, "date")]
# The series runs to the last day the data cover. Ending it at the last case
# date would drop trailing days without cases and misplace the truncation.
if (is.null(config$data_end)) {
  stop("Set config$data_end to the last day the data cover")
}
if (any(counts$date > config$data_end)) {
  stop("Some cases are dated after config$data_end")
}
end_rows <- if (stratified) {
  counts[, .(date = config$data_end, confirm = 0L), by = "region"]
} else {
  data.table(date = config$data_end, confirm = 0L)
}
counts <- rbind(
  counts, end_rows[!counts, on = c(by_cols, "date")],
  use.names = TRUE
)
if (!is.null(config$window_start)) {
  counts <- counts[date >= config$window_start]
}
setorderv(counts, c(by_cols, "date"))
counts <- fill_missing(counts, missing_dates = "zero", by = by_cols)
if (stratified) {
  # regional_epinow() cannot build its summary with this column present, and
  # with zero-filled dates it is FALSE throughout.
  counts[, accumulate := NULL]
}
if (!is.null(config$breakpoint_dates)) {
  counts <- add_breakpoints(counts, dates = config$breakpoint_dates)
}

backend <- config$backend %||% if (
  requireNamespace("cmdstanr", quietly = TRUE) &&
    !is.null(tryCatch(cmdstanr::cmdstan_version(), error = function(e) NULL))
) {
  "cmdstanr"
} else {
  "rstan"
}

run_fit <- function(stan) {
  args <- list(
    data = counts,
    generation_time = gt_opts(generation_time),
    delays = if (is.null(delays)) delay_opts() else delay_opts(delays),
    truncation = if (is.null(truncation)) {
      trunc_opts()
    } else {
      trunc_opts(truncation)
    },
    rt = rt_opts(
      future = config$future_rt,
      use_breakpoints = !is.null(config$breakpoint_dates),
      pop = if (is.null(config$pop)) Fixed(0) else Fixed(config$pop)
    ),
    forecast = forecast_opts(horizon = config$horizon),
    stan = stan
  )
  if (stratified) do.call(regional_epinow, args) else do.call(epinow, args)
}

# Diagnostics for one fitted Stan object, on either backend.
fit_diagnostics <- function(stanfit) {
  if (inherits(stanfit, "stanfit")) {
    draws <- posterior::as_draws_array(as.array(stanfit))
    sampler <- rstan::get_sampler_params(stanfit, inc_warmup = FALSE)
    divergences <- sum(vapply(
      sampler, function(x) sum(x[, "divergent__"]), numeric(1)
    ))
    max_depth <- stanfit@stan_args[[1]]$control$max_treedepth %||% 10
    treedepth_hits <- sum(vapply(
      sampler, function(x) sum(x[, "treedepth__"] >= max_depth), numeric(1)
    ))
  } else {
    draws <- stanfit$draws()
    sampler <- stanfit$diagnostic_summary(quiet = TRUE)
    divergences <- sum(sampler$num_divergent)
    treedepth_hits <- sum(sampler$num_max_treedepth)
  }
  summ <- posterior::summarise_draws(
    draws, "rhat", "ess_bulk", "ess_tail"
  )
  summ <- summ[summ$variable != "lp__" & is.finite(summ$rhat), ]
  n_draws <- posterior::ndraws(draws)
  n_chains <- posterior::nchains(draws)
  out <- list(
    max_rhat = max(summ$rhat),
    min_ess_bulk = min(summ$ess_bulk),
    min_ess_tail = min(summ$ess_tail),
    divergences = divergences,
    divergence_fraction = divergences / n_draws,
    max_treedepth_hits = treedepth_hits,
    post_warmup_draws = n_draws,
    chains = n_chains
  )
  min_ess <- min(out$min_ess_bulk, out$min_ess_tail)
  out$converged <- out$max_rhat <= 1.05 &&
    min_ess >= 400 && min_ess / n_chains >= 100 &&
    out$divergence_fraction <= 0.01
  out
}

stanfits <- function(fit) {
  if (stratified) {
    lapply(fit$regional, function(x) x$fit)
  } else {
    list(overall = fit$fit)
  }
}

set.seed(config$seed)
stan <- stan_opts(
  backend = backend, cores = config$cores, seed = config$seed
)
started <- Sys.time()
fit <- run_fit(stan)
if (stratified && is.null(fit$summary)) {
  stop("regional_epinow() returned no summary; check its log for the cause")
}
diagnostics <- lapply(stanfits(fit), fit_diagnostics)
non_default_options <- list()

# One retry: a higher adapt_delta for divergences, otherwise more samples.
failed <- !vapply(diagnostics, function(d) d$converged, logical(1))
if (any(failed)) {
  too_divergent <- any(vapply(
    diagnostics, function(d) d$divergence_fraction > 0.01, logical(1)
  ))
  retry <- if (too_divergent) {
    list(control = list(adapt_delta = 0.99))
  } else {
    list(samples = 4000)
  }
  non_default_options <- c(non_default_options, list(stan_retry = retry))
  stan <- do.call(stan_opts, c(
    list(backend = backend, cores = config$cores, seed = config$seed), retry
  ))
  fit <- run_fit(stan)
  diagnostics <- lapply(stanfits(fit), fit_diagnostics)
}
runtime_mins <- as.numeric(difftime(Sys.time(), started, units = "mins"))
converged <- all(vapply(diagnostics, function(d) d$converged, logical(1)))

out_dir <- file.path(config$out_root, config$fit_id)
dir.create(out_dir, recursive = TRUE, showWarnings = FALSE)
saveRDS(fit, file.path(out_dir, "epinow_fit.rds"))

dist_text <- function(x) {
  if (is.null(x)) NULL else paste(capture.output(print(x)), collapse = "\n")
}
metadata <- list(
  fit_id = config$fit_id,
  input_path = config$input_path,
  input_sha256 = digest::digest(file = config$input_path, algo = "sha256"),
  case_filter = config$case_filter,
  suitability_check = config$suitability_check,
  date_column = config$date_column,
  full_date_range = format(full_range),
  data_end = format(config$data_end),
  fitting_date_range = format(range(counts$date)),
  window_rationale = config$window_rationale,
  n_cases_fitted = sum(counts$confirm, na.rm = TRUE),
  n_dropped_missing_date = n_dropped,
  stratified = stratified,
  breakpoint_dates = if (is.null(config$breakpoint_dates)) {
    NULL
  } else {
    format(config$breakpoint_dates)
  },
  forecast_horizon = config$horizon,
  future_rt_setting = config$future_rt,
  pop = config$pop %||% 0,
  rt_reference = config$rt_reference,
  generation_time = dist_text(generation_time),
  generation_time_source = config$generation_time_source,
  delays = dist_text(delays),
  truncation = dist_text(truncation),
  non_default_options = non_default_options,
  assumptions = config$assumptions,
  limitations = config$limitations,
  seed = config$seed,
  backend = backend,
  versions = list(
    R = R.version.string,
    EpiNow2 = as.character(packageVersion("EpiNow2")),
    stan = if (backend == "cmdstanr") {
      as.character(cmdstanr::cmdstan_version())
    } else {
      as.character(packageVersion("rstan"))
    }
  ),
  runtime_mins = runtime_mins,
  diagnostics = diagnostics,
  converged = converged
)
jsonlite::write_json(
  metadata, file.path(out_dir, "metadata.json"),
  auto_unbox = TRUE, pretty = TRUE, null = "null", digits = NA
)

if (!converged) {
  stop(
    "Fit did not converge after one retry; see diagnostics in ",
    file.path(out_dir, "metadata.json"), ". Do not use it downstream."
  )
}
