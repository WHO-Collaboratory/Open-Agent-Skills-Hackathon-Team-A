# estimate-delays skill: incubation (exposure window
# [date_first_contact, date_last_contact + 1) -> date_onset)
# Scenario B, extract 2026-04-29 (data complete through 2026-04-28).
# Output dir override: outputs/modelling/cache/delays/incubation/
# (shared cache for downstream EpiNow2 skills) instead of the skill default
# outputs/delays/incubation/.
suppressMessages({
  library(EpiNow2); library(readxl); library(dplyr)
  library(jsonlite); library(digest); library(posterior)
})

delay_name <- "incubation"
root <- "/Users/hugzsoubrier/GitHub/Open-Agent-Skills-Hackathon-Team-A"
input_path <- file.path(root, "data-scenario-B/processed/outbreak_data_2026-04-29_clean_anon.xlsx")
out_dir <- file.path(root, "outputs/modelling/cache/delays", delay_name)
dir.create(out_dir, recursive = TRUE, showWarnings = FALSE)

seed <- 20260429L
obs_date <- as.Date("2026-04-29")
case_filter <- c("Confirmed case", "Suspected case")
dist <- "lognormal"
input_hash <- digest::digest(file = input_path, algo = "sha256")

## ---- Prepare paired dates ----
ll <- read_excel(input_path, sheet = "linelist")
cases <- ll %>% filter(case_type %in% case_filter)
n_cases <- nrow(cases)
dat <- cases %>%
  transmute(fc = as.Date(date_first_contact), lc = as.Date(date_last_contact),
            onset = as.Date(date_onset))
n_missing <- sum(is.na(dat$fc) | is.na(dat$lc) | is.na(dat$onset))
dat <- dat %>% filter(!is.na(fc), !is.na(lc), !is.na(onset)) %>%
  mutate(bad_window = lc < fc,
         delay_max = as.numeric(onset - fc))  # upper bound of incubation
n_bad_window <- sum(dat$bad_window)
n_negative <- sum(!dat$bad_window & dat$delay_max < 0)  # onset before any exposure
n_extreme <- sum(!dat$bad_window & dat$delay_max > 60)
dat <- dat %>% filter(!bad_window, delay_max >= 0, delay_max <= 60)
n_valid <- nrow(dat)
# NOTE: in n rows onset falls inside the exposure window (onset < last
# contact); kept, as the interval-censored likelihood only needs
# onset >= first contact (delay_lwr >= 0).
n_onset_in_window <- sum(dat$onset < dat$lc)
emp <- list(mean = mean(as.numeric(dat$onset - (as.numeric(dat$fc) + as.numeric(dat$lc)) / 2)),
            sd = sd(dat$delay_max),
            median = median(dat$delay_max), q95 = unname(quantile(dat$delay_max, .95)),
            note = "empirical mean from window midpoint; sd/median/q95 of delay from first contact (upper bound)")
# time-variation check: mean max-delay by onset fortnight
tv <- dat %>%
  mutate(period = cut(onset, "2 weeks")) %>%
  group_by(period) %>% summarise(n = n(), mean_delay = mean(delay_max), .groups = "drop")
interval_tbl <- dat %>%
  transmute(pdate_lwr = fc, pdate_upr = lc + 1,
            sdate_lwr = onset, sdate_upr = onset + 1,
            obs_date = obs_date)

## ---- Cache reuse ----
meta_path <- file.path(out_dir, "metadata.json")
reuse <- FALSE
if (file.exists(meta_path) &&
    file.exists(file.path(out_dir, "dist_spec.rds")) &&
    file.exists(file.path(out_dir, "dist_fit.rds"))) {
  old <- tryCatch(fromJSON(meta_path), error = function(e) NULL)
  if (!is.null(old) &&
      identical(old$input_sha256, input_hash) &&
      identical(old$obs_date, as.character(obs_date)) &&
      identical(sort(unlist(old$case_filter)), sort(case_filter)) &&
      identical(old$options$dist, dist) &&
      isTRUE(old$converged)) {
    reuse <- TRUE
  }
}

if (reuse) {
  message("Valid cached fit found for ", delay_name, " - reusing, Stan not re-run.")
} else {

## ---- Fit (package defaults, cmdstanr backend, 4 cores) ----
fit_once <- function(stan) {
  estimate_dist(data = as.data.frame(interval_tbl), dist = dist, stan = stan)
}
get_diags <- function(fit, stan_cfg) {
  f <- fit$fit
  if (inherits(f, "CmdStanMCMC")) {
    sm <- f$summary()
    dg <- f$diagnostic_summary()
    dr <- f$draws()
    n_draws <- ndraws(as_draws(dr))
    list(max_rhat = max(sm$rhat, na.rm = TRUE),
         min_ess_bulk = min(sm$ess_bulk, na.rm = TRUE),
         min_ess_tail = min(sm$ess_tail, na.rm = TRUE),
         divergences = sum(dg$num_divergent),
         max_treedepth_hits = sum(dg$num_max_treedepth),
         post_warmup_draws = n_draws)
  } else {
    sm <- rstan::summary(f)$summary
    sp <- rstan::get_sampler_params(f, inc_warmup = FALSE)
    list(max_rhat = max(sm[, "Rhat"], na.rm = TRUE),
         min_ess_bulk = min(sm[, "n_eff"], na.rm = TRUE),
         min_ess_tail = NA_real_,
         divergences = sum(sapply(sp, function(x) sum(x[, "divergent__"]))),
         max_treedepth_hits = NA_integer_,
         post_warmup_draws = sum(sapply(sp, nrow)))
  }
}
assess <- function(d) {
  div_frac <- d$divergences / d$post_warmup_draws
  fail_rhat <- is.na(d$max_rhat) || d$max_rhat > 1.05
  fail_ess <- (d$min_ess_bulk < 400) ||
    (!is.na(d$min_ess_tail) && d$min_ess_tail < 400)
  fail_div <- div_frac > 0.01
  list(converged = !(fail_rhat || fail_ess || fail_div),
       fail_rhat = fail_rhat, fail_ess = fail_ess, fail_div = fail_div,
       div_frac = div_frac)
}

non_default <- list()
stan_cfg <- stan_opts(backend = "cmdstanr", cores = 4, seed = seed)
t0 <- Sys.time()
fit <- fit_once(stan_cfg)
diags <- get_diags(fit, stan_cfg)
chk <- assess(diags)
if (!chk$converged) {
  if (chk$fail_div) {
    non_default$control <- list(adapt_delta = 0.99)
    stan_cfg <- stan_opts(backend = "cmdstanr", cores = 4, seed = seed,
                          control = list(adapt_delta = 0.99))
  } else {
    non_default$samples <- 4000
    stan_cfg <- stan_opts(backend = "cmdstanr", cores = 4, seed = seed,
                          samples = 4000)
  }
  message("Retrying once with non-default options: ",
          paste(names(non_default), collapse = ", "))
  fit <- fit_once(stan_cfg)
  diags <- get_diags(fit, stan_cfg)
  chk <- assess(diags)
}
runtime_s <- as.numeric(difftime(Sys.time(), t0, units = "secs"))

## ---- Extract uncertain <dist_spec> (never fix_parameters) ----
dist_spec <- get_parameters(fit)[["delay"]]

## ---- Natural-scale posterior summaries (lognormal) ----
dr <- as_draws_df(fit$fit$draws("params"))
mu <- dr$`params[1]`; sig <- dr$`params[2]`
nat <- data.frame(
  mean = exp(mu + sig^2 / 2),
  sd = exp(mu + sig^2 / 2) * sqrt(exp(sig^2) - 1),
  median = exp(mu),
  q50 = exp(mu),
  q90 = qlnorm(0.90, mu, sig),
  q95 = qlnorm(0.95, mu, sig)
)
qs <- function(x) c(est = median(x), lwr = unname(quantile(x, .025)),
                    upr = unname(quantile(x, .975)))
summ <- rbind(
  data.frame(quantity = "meanlog", t(qs(mu))),
  data.frame(quantity = "sdlog", t(qs(sig))),
  do.call(rbind, lapply(names(nat), function(q)
    data.frame(quantity = paste0("natural_", q), t(qs(nat[[q]])))))
)
summ$family <- dist
summ$n_valid <- n_valid
summ$n_dropped <- n_missing + n_negative + n_extreme
write.csv(summ, file.path(out_dir, "summary.csv"), row.names = FALSE)

saveRDS(dist_spec, file.path(out_dir, "dist_spec.rds"))
saveRDS(fit, file.path(out_dir, "dist_fit.rds"))

meta <- list(
  delay_name = delay_name,
  input_path = input_path,
  input_sha256 = input_hash,
  output_dir_override = paste0(
    "outputs/modelling/cache/delays/", delay_name,
    "/ used instead of skill default outputs/delays/", delay_name,
    "/ (shared cache for downstream EpiNow2 skills)"),
  columns = list(primary = "exposure window: date_first_contact (pdate_lwr) to date_last_contact + 1 (pdate_upr)",
                 secondary = "date_onset"),
  obs_date = as.character(obs_date),
  case_filter = case_filter,
  counts = list(cases_after_filter = n_cases, valid_pairs = n_valid,
                missing = n_missing, negative_dropped = n_negative,
                extreme_dropped = n_extreme, bad_window_dropped = n_bad_window,
                onset_within_exposure_window_kept = n_onset_in_window),
  empirical = emp,
  time_variation_by_fortnight = tv,
  options = list(dist = dist, primary = "uniform",
                 censoring = "daily (double interval)",
                 right_truncation = TRUE,
                 backend = "cmdstanr", cores = 4, chains = 4,
                 non_default = non_default),
  seed = seed,
  reused_cached_fit = FALSE,
  packages = list(EpiNow2 = as.character(packageVersion("EpiNow2")),
                  cmdstanr = as.character(packageVersion("cmdstanr")),
                  cmdstan = as.character(cmdstanr::cmdstan_version()),
                  R = R.version.string),
  diagnostics = diags,
  runtime_seconds = runtime_s,
  converged = chk$converged,
  citations = c(
    "Abbott S et al. EpiNow2: Estimate real-time case counts and time-varying epidemiological parameters.",
    "Brand SPC, Park SW, Charniga K et al. primarycensored: Primary event censored distributions.",
    "Park SW et al. (2024) doi:10.1101/2024.01.12.24301247",
    "Charniga K et al. (2024) PLoS Comput Biol 20(10): e1012520")
)
write_json(meta, meta_path, pretty = TRUE, auto_unbox = TRUE, digits = 6)

if (!chk$converged) {
  stop(sprintf(
    "FIT FAILED for %s: max_rhat=%.4f min_ess_bulk=%.0f min_ess_tail=%.0f divergences=%d (%.2f%% of draws)",
    delay_name, diags$max_rhat, diags$min_ess_bulk, diags$min_ess_tail,
    diags$divergences, 100 * chk$div_frac))
}
message("DONE ", delay_name, " converged=", chk$converged)
}
