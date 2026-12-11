# Calibration script for the calibrate-epinow2 skill — scenario B fit `main`.
#
# Built from .agents/skills/calibrate-epinow2/scripts/run_epinow_template.R
# (written against EpiNow2 1.9.0; installed version 1.9.0.9000 checked — the
# called signatures match). Run from the repository root with Rscript.
#
# PATH OVERRIDES (project layout): fits cache lives at
# outputs/modelling/cache/epinow2/<fit_id>/ (not outputs/epinow2/<fit_id>/);
# delay caches at outputs/modelling/cache/delays/<name>/ (not
# outputs/delays/<name>/).

suppressPackageStartupMessages({
  library(EpiNow2)
  library(data.table)
})

# ---- CONFIG (edit) ---------------------------------------------------------
config <- list(
  input_path = "data-scenario-B/processed/outbreak_data_2026-04-29_clean_anon.xlsx",
  fit_id = "main",
  out_root = "outputs/modelling/cache/epinow2",
  date_column = "date_onset",
  case_filter = paste(
    "Confirmed cases only (case_type == 'Confirmed case'); 'Not a case'",
    "excluded as ruled out; suspected cases treated as not yet reported,",
    "handled by right truncation on the onset-to-report delay"
  ),
  suitability_check = paste(
    "Suitable: sustained local transmission of influenza A(H5N12) in a closed",
    "city population (Kirmi City, ~858,000), no indication of import",
    "dominance; continuous daily onset series 2026-03-06 to 2026-04-28 with",
    "8,322 dated confirmed cases and no gaps"
  ),
  data_end = as.Date("2026-04-28"), # extract 2026-04-29, complete through 28th
  window_start = NULL, # full series from first onset 2026-03-06
  window_rationale = paste(
    "Full series from first onset (2026-03-06): a full-outbreak trajectory is",
    "wanted and the intervention of 2026-03-24 falls early in the series, so",
    "the default 8-12 generation-time window would cut it off"
  ),
  region_column = NULL,
  breakpoint_dates = NULL,
  horizon = 14L,
  future_rt = "latest",
  pop = NULL, # susceptible depletion off (flagged under limitations)
  seed = 20260429L,
  backend = "cmdstanr", # CmdStan 2.40.0 configured and working
  cores = min(4L, parallel::detectCores()),
  rt_reference = "infection", # delays include the incubation period
  generation_time_source = paste(
    "serial interval estimated from linked pairs in this line list by",
    "estimate-delays (outputs/modelling/cache/delays/serial_interval/),",
    "used as a stand-in for the generation time"
  ),
  assumptions = list(
    "Case inclusion: confirmed cases only; 'Not a case' excluded; suspected cases treated as confirmed-but-not-yet-reported, handled by right truncation (skill default when a test/confirmation date exists).",
    "Event date: date_onset (closest to infection); 5.3% of confirmed cases missing it (468/8,790), under the 20% fallback bar, dropped and counted.",
    "Right truncation: onset-to-report gamma delay (mean ~6.0 d) from estimate-delays applied via trunc_opts(); raw observed counts fitted, not nowcasted estimates.",
    "Generation time: serial interval (lognormal, mean ~2.8 d) from estimate-delays used as the generation time (generation_time_source = 'serial interval').",
    "Delays: incubation period only (lognormal, mean ~2.9 d) in delay_opts(), covering infection to onset; no delay counted twice; rt_reference = 'infection'.",
    "Fitting window: full series from first onset 2026-03-06 to data_end 2026-04-28 (full-outbreak trajectory wanted; intervention on 2026-03-24 falls early).",
    "Forecast horizon: 14 days; future Rt = 'latest' (default).",
    "No population adjustment (pop = 0): susceptible depletion not modelled.",
    "Smooth Rt via the default Gaussian process; no breakpoints; overall (unstratified) fit; EpiNow2 defaults for all other options; seed 20260429, cmdstanr backend, 4 cores."
  ),
  limitations = list(
    "One well-mixed, closed population: no interaction between age groups, wards or health zones is modelled, and no importations.",
    "Delays (incubation, onset-to-report truncation) are assumed constant over time and the same for every case.",
    "The generation time is assumed constant over time and comes from the serial interval, which is a stand-in for the true generation time.",
    "Ascertainment is assumed constant: a change in testing, alert investigation or case definition appears as a change in Rt.",
    "Rt changes smoothly (Gaussian process), so an abrupt change - including any effect of the 2026-03-24 vaccination campaign - is smoothed out; no breakpoint is modelled.",
    "The most recent estimates rest on partial data and on the truncation adjustment.",
    "Records outside the case filter (suspected, not-a-case) or missing date_onset are left out.",
    "Susceptible depletion is not modelled (pop = 0) although cumulative infections may be a non-trivial share of the ~858,000 population; late-series Rt may be slightly overstated as a transmission-potential measure."
  )
)

# Each of these is an uncertain <dist_spec> from estimate-delays, cached under
# outputs/modelling/cache/delays/<delay_name>/dist_spec.rds (path override).
generation_time <- readRDS(
  "outputs/modelling/cache/delays/serial_interval/dist_spec.rds"
)
delays <- readRDS(
  "outputs/modelling/cache/delays/incubation/dist_spec.rds"
)
truncation <- readRDS(
  "outputs/modelling/cache/delays/onset_to_report/dist_spec.rds"
)

# Return one row per included case with a Date column named `date`.
read_cases <- function(config) {
  ll <- readxl::read_excel(
    config$input_path, sheet = "linelist", guess_max = 60000
  )
  ll <- as.data.table(ll)
  conf <- ll[case_type == "Confirmed case"]
  n_missing <- sum(is.na(conf$date_onset))
  conf <- conf[!is.na(date_onset)]
  out <- data.table(date = as.Date(conf$date_onset))
  attr(out, "n_dropped") <- n_missing
  out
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
  delays_source = "incubation period from estimate-delays (outputs/modelling/cache/delays/incubation/)",
  truncation = dist_text(truncation),
  truncation_source = "onset-to-report delay from estimate-delays (outputs/modelling/cache/delays/onset_to_report/)",
  path_overrides = list(
    fits_cache = "outputs/modelling/cache/epinow2/<fit_id>/ (instead of outputs/epinow2/<fit_id>/)",
    delay_cache = "outputs/modelling/cache/delays/<name>/ (instead of outputs/delays/<name>/)"
  ),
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
