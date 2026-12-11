# Example for the calibrate-epinow2 skill, written against EpiNow2 1.9.0.
#
# It runs as it stands on the package's example data and shows the two parts
# the package documentation does not cover: MCMC diagnostics that work for
# both backends, and the metadata.json that downstream skills read. Replace
# the data, distributions and choices with those resolved in step 2 of
# SKILL.md, and check each call against the installed version first.

suppressPackageStartupMessages({
  library(EpiNow2)
  library(data.table)
})

fit_id <- "example"
out_dir <- file.path("outputs", "epinow2", fit_id)
seed <- 1234L
backend <- "rstan" # "cmdstanr" when CmdStan is already configured

counts <- as.data.table(example_confirmed)[1:60]
# Daily counts run to the last day the data cover, with explicit zeros.
counts <- fill_missing(counts, missing_dates = "zero", initial_accumulate = 1)

rt <- rt_opts()
started <- Sys.time()
fit <- epinow(
  data = counts,
  generation_time = gt_opts(example_generation_time),
  delays = delay_opts(example_incubation_period),
  truncation = trunc_opts(),
  rt = rt,
  forecast = forecast_opts(horizon = 14),
  stan = stan_opts(backend = backend, cores = 4, seed = seed)
)
runtime_mins <- as.numeric(difftime(Sys.time(), started, units = "mins"))
dir.create(out_dir, recursive = TRUE, showWarnings = FALSE)
saveRDS(fit, file.path(out_dir, "epinow_fit.rds"))

# Diagnostics for one epinow object: the overall fit, or one element of
# regional_epinow()$regional.
fit_diagnostics <- function(fit, rt_prior) {
  stanfit <- fit$fit
  if (inherits(stanfit, "stanfit")) {
    draws <- posterior::as_draws_array(as.array(stanfit))
    sampler <- rstan::get_sampler_params(stanfit, inc_warmup = FALSE)
    divergences <- sum(vapply(
      sampler, function(x) sum(x[, "divergent__"]), numeric(1)
    ))
    max_depth <- stanfit@stan_args[[1]]$control$max_treedepth
    if (is.null(max_depth)) max_depth <- 10
    treedepth_hits <- sum(vapply(
      sampler, function(x) sum(x[, "treedepth__"] >= max_depth), numeric(1)
    ))
  } else {
    draws <- stanfit$draws()
    sampler <- stanfit$diagnostic_summary(quiet = TRUE)
    divergences <- sum(sampler$num_divergent)
    treedepth_hits <- sum(sampler$num_max_treedepth)
  }
  summ <- posterior::summarise_draws(draws, "rhat", "ess_bulk", "ess_tail")
  summ <- summ[summ$variable != "lp__" & is.finite(summ$rhat), ]
  n_draws <- posterior::ndraws(draws)
  n_chains <- posterior::nchains(draws)
  # ESS is undefined for a parameter whose draws barely vary.
  min_ess <- min(summ$ess_bulk, summ$ess_tail, na.rm = TRUE)

  # How far the data informed Rt. The rt_opts() prior describes initial Rt
  # only, so the posterior is compared with it on the first day.
  r <- as.data.table(summary(fit, type = "parameters"))
  r <- r[variable == "R" & type == "estimate"][order(date)]
  prior <- do.call(qlnorm, c(list(c(0.05, 0.95)), rt_prior$parameters))

  list(
    max_rhat = max(summ$rhat),
    min_ess_bulk = min(summ$ess_bulk, na.rm = TRUE),
    min_ess_tail = min(summ$ess_tail, na.rm = TRUE),
    divergences = divergences,
    divergence_fraction = divergences / n_draws,
    max_treedepth_hits = treedepth_hits,
    converged = max(summ$rhat) <= 1.05 && min_ess >= 400 &&
      min_ess / n_chains >= 100 && divergences / n_draws <= 0.01,
    rt_prior_cri90 = prior,
    initial_r_cri90 = c(r$lower_90[1], r$upper_90[1]),
    latest_estimate_r_date = format(r$date[nrow(r)]),
    latest_estimate_r_cri90 = c(r$lower_90[nrow(r)], r$upper_90[nrow(r)])
  )
}
stopifnot(identical(rt$prior$distribution, "lognormal"))
diagnostics <- list(overall = fit_diagnostics(fit, rt$prior))

dist_text <- function(x) paste(capture.output(print(x)), collapse = "\n")
metadata <- list(
  fit_id = fit_id,
  input_path = "EpiNow2::example_confirmed",
  input_sha256 = NULL, # SHA-256 of the input file, from the digest package
  input_type = "aggregated_counts",
  case_filter = "pre-aggregated",
  date_column = "date",
  suitability_check = "<result of step 1>",
  n_cases_fitted = sum(counts$confirm, na.rm = TRUE),
  n_dropped_missing_date = NULL,
  full_date_range = format(range(example_confirmed$date)),
  fitting_date_range = format(range(counts$date)),
  data_end = format(max(counts$date)),
  window_rationale = "<why this window>",
  missing_dates = "zero",
  # For a regional fit these are lists of region names; each entry of
  # excluded_regions names the region with its case count and the reason.
  stratified = FALSE,
  included_regions = NULL,
  fitted_regions = NULL,
  failed_regions = NULL,
  excluded_regions = list(),
  generation_time = dist_text(example_generation_time),
  generation_time_source = "EpiNow2 example data",
  delays = dist_text(example_incubation_period),
  truncation = NULL,
  rt_reference = "infection",
  breakpoint_dates = NULL,
  forecast_horizon = 14L,
  future_rt_setting = "latest",
  pop = 0,
  non_default_options = list(),
  seed = seed,
  backend = backend,
  versions = list(
    R = R.version.string,
    EpiNow2 = as.character(packageVersion("EpiNow2"))
  ),
  runtime_mins = runtime_mins,
  diagnostics = diagnostics,
  converged = isTRUE(diagnostics$overall$converged),
  assumptions = list(),
  limitations = list()
)
jsonlite::write_json(
  metadata, file.path(out_dir, "metadata.json"),
  auto_unbox = TRUE, pretty = TRUE, null = "null", digits = NA
)
if (!metadata$converged) {
  stop("Fit did not converge; see diagnostics in metadata.json")
}
