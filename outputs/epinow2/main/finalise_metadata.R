# Diagnostics + metadata for the saved main fit (EpiNow2 1.9.0 API).
suppressPackageStartupMessages({
  library(EpiNow2); library(jsonlite); library(digest)
})
fit <- readRDS("outputs/epinow2/main/epinow_fit.rds")
sf <- fit$fit
s <- sf$summary()
np <- sf$sampler_diagnostics(format = "df")
diag <- list(max_rhat = max(s$rhat, na.rm = TRUE),
             min_ess_bulk = min(s$ess_bulk, na.rm = TRUE),
             min_ess_tail = min(s$ess_tail, na.rm = TRUE),
             divergences = sum(np$divergent__),
             post_warmup_draws = nrow(np),
             max_treedepth_hits = sum(np$treedepth__ >= 12))
print(diag)
converged <- diag$max_rhat <= 1.05 && diag$min_ess_bulk >= 400 &&
  diag$divergences <= 0.01 * diag$post_warmup_draws

clean <- "data-scenario-A/cleaned/outbreak_data_2027-01-09_clean.xlsx"
obs <- fit$observations
meta <- list(
  fit_id = "main", horizon = 14, input = clean,
  sha256 = digest(file = clean, algo = "sha256"),
  case_filter = "classification == 'confirmed'",
  date_column = "date_of_onset",
  n_obs_days = nrow(obs),
  full_range = as.character(range(obs$date)),
  fitting_window = "full series (~186 d, < 12 generation times of ~11.4 d); logged",
  suitability = "sustained local transmission in a closed 5-sub-county area; no imports recorded",
  backend = "cmdstanr", seed = 42, stratified = FALSE,
  packages = list(EpiNow2 = as.character(packageVersion("EpiNow2"))),
  generation_time_source = "serial interval from 216 linked case-contact onset pairs (gamma MLE + bootstrap uncertainty, mean ~11.4 sd ~5.1); stand-in for generation time",
  delays = list(
    incubation = "lognormal fitted on exposure-window midpoints, n=217 (fitdistrplus MLE + bootstrap uncertainty)",
    truncation = "gamma mean 8.66 sd 9.97 from outputs/delays/onset_to_notification.json (right-truncation-corrected fit)"),
  non_default_options = list(samples = 2000, horizon = 14),
  assumptions = c(
    "confirmed cases only; suspected handled as not yet confirmed",
    "onset date used; 66 confirmed without onset excluded",
    "serial interval stands in for generation time",
    "delays constant over time; ascertainment constant",
    "Rt smooth (GP), no breakpoints in main fit"),
  limitations = c(
    "single well-mixed population; no between-area structure despite mixing matrix",
    "recent estimates rest on the truncation adjustment",
    "incubation from exposure midpoints, not full-window censoring",
    "1.0% divergent transitions (19/2000): at the warn-and-proceed threshold"),
  diagnostics = diag, converged = converged)
write_json(meta, "outputs/epinow2/main/metadata.json", auto_unbox = TRUE, pretty = TRUE)
cat("converged:", converged, "\n")
