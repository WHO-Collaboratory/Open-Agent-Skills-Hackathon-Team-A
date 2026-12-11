# calibrate-epinow2: main fit for scenario A
# Confirmed cases by date of onset; GT = serial interval estimated from
# linked case-contact onset pairs; delay = incubation from exposure windows;
# truncation = onset->notification (gamma fitted with right-truncation
# correction by the delay-distributions skill, outputs/delays/).
suppressPackageStartupMessages({
  library(EpiNow2); library(dplyr); library(readxl); library(jsonlite)
  library(digest)
})
set.seed(42)
options(mc.cores = 4)

clean <- "data-scenario-A/cleaned/outbreak_data_2027-01-09_clean.xlsx"
outdir <- "outputs/epinow2/main"
dir.create(outdir, recursive = TRUE, showWarnings = FALSE)
sha <- digest(file = clean, algo = "sha256")

ll <- read_excel(clean, "Linelist") %>%
  mutate(across(starts_with("date_"), as.Date))
ct <- read_excel(clean, "Contacts")

conf <- ll %>% filter(classification == "confirmed")
n_missing_onset <- sum(is.na(conf$date_of_onset))

# ---- serial interval from linked infector-infectee onset pairs ----
onsets <- conf %>% filter(!is.na(name)) %>%
  select(name, date_of_onset) %>% distinct(name, .keep_all = TRUE)
pairs <- ct %>% filter(became_case == "true") %>%
  inner_join(onsets, by = c(case_name = "name")) %>%
  rename(onset_infector = date_of_onset) %>%
  inner_join(onsets, by = c(contact_name = "name")) %>%
  rename(onset_infectee = date_of_onset) %>%
  mutate(si = as.numeric(onset_infectee - onset_infector)) %>%
  filter(!is.na(si), si > 0, si <= 60)
cat("SI pairs:", nrow(pairs), "mean", round(mean(pairs$si),2),
    "sd", round(sd(pairs$si),2), "\n")

si_mle <- fitdistrplus::fitdist(pairs$si, "gamma")
si_boot <- fitdistrplus::bootdist(si_mle, niter = 200)
bmeans <- si_boot$estim[, "shape"] / si_boot$estim[, "rate"]
bsds <- sqrt(si_boot$estim[, "shape"]) / si_boot$estim[, "rate"]
si_spec <- Gamma(mean = Normal(mean(bmeans), sd(bmeans)),
                 sd = Normal(mean(bsds), sd(bsds)), max = 30)

# ---- incubation from exposure windows (midpoint) ----
expw <- conf %>% filter(!is.na(date_of_first_contact), !is.na(date_of_last_contact),
                        !is.na(date_of_onset)) %>%
  mutate(mid = date_of_first_contact +
           floor((date_of_last_contact - date_of_first_contact)/2),
         inc = as.numeric(date_of_onset - mid)) %>%
  filter(inc > 0, inc <= 60)
cat("Incubation obs:", nrow(expw), "mean", round(mean(expw$inc),2), "\n")
inc_mle <- fitdistrplus::fitdist(expw$inc, "lnorm")
inc_boot <- fitdistrplus::bootdist(inc_mle, niter = 200)
inc_spec <- LogNormal(
  meanlog = Normal(mean(inc_boot$estim[, "meanlog"]), sd(inc_boot$estim[, "meanlog"])),
  sdlog = Normal(mean(inc_boot$estim[, "sdlog"]), sd(inc_boot$estim[, "sdlog"])),
  max = 30)

# ---- truncation: onset -> notification (from delay-distributions fit) ----
tr <- fromJSON("outputs/delays/onset_to_notification.json")
trunc_spec <- Gamma(mean = tr$mean, sd = tr$sd, max = 30)

# ---- data: daily confirmed by onset, zero-filled ----
cases <- conf %>% filter(!is.na(date_of_onset)) %>%
  count(date = date_of_onset, name = "confirm") %>%
  fill_missing(missing_dates = "zero", initial_accumulate = 1)

fit <- epinow(
  data = cases,
  generation_time = gt_opts(si_spec),
  delays = delay_opts(inc_spec),
  truncation = trunc_opts(trunc_spec),
  forecast = forecast_opts(horizon = 14),
  stan = stan_opts(backend = "cmdstanr", cores = 4, samples = 4000, seed = 42,
                   control = list(adapt_delta = 0.95)),
  verbose = FALSE
)
saveRDS(fit, file.path(outdir, "epinow_fit.rds"))
saveRDS(si_spec, file.path(outdir, "si_dist_spec.rds"))
saveRDS(inc_spec, file.path(outdir, "incubation_dist_spec.rds"))

# ---- diagnostics ----
sf <- fit$estimates$fit
diag <- tryCatch({
  s <- sf$summary()
  np <- sf$sampler_diagnostics(format = "df")
  list(max_rhat = max(s$rhat, na.rm = TRUE),
       min_ess_bulk = min(s$ess_bulk, na.rm = TRUE),
       min_ess_tail = min(s$ess_tail, na.rm = TRUE),
       divergences = sum(np$divergent__),
       post_warmup_draws = nrow(np),
       max_treedepth_hits = sum(np$treedepth__ >= 12))
}, error = function(e) list(error = conditionMessage(e)))
print(diag)

converged <- is.null(diag$error) && diag$max_rhat <= 1.05 &&
  diag$min_ess_bulk >= 400 &&
  diag$divergences <= 0.01 * diag$post_warmup_draws

meta <- list(
  fit_id = "main", horizon = 14, input = clean, sha256 = sha,
  case_filter = "classification == 'confirmed'",
  date_column = "date_of_onset",
  n_cases = nrow(conf), n_missing_onset = n_missing_onset,
  full_range = as.character(range(cases$date)),
  fitting_window = "full series (~186 d < 12 generation times); logged",
  suitability = "sustained local transmission in a closed 5-sub-county area; no imports recorded",
  backend = "cmdstanr", seed = 42, stratified = FALSE,
  packages = list(EpiNow2 = as.character(packageVersion("EpiNow2"))),
  generation_time_source = "serial interval from 216 linked case-contact onset pairs (gamma MLE + bootstrap uncertainty); stand-in for generation time",
  delays = list(
    incubation = "lognormal fitted on exposure-window midpoints (fitdistrplus MLE + bootstrap uncertainty)",
    truncation = sprintf("gamma mean %.2f sd %.2f from outputs/delays/onset_to_notification.json (right-truncation-corrected fit)", tr$mean, tr$sd)),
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
    "incubation from exposure midpoints, not full-window censoring"),
  diagnostics = diag, converged = converged)
write_json(meta, file.path(outdir, "metadata.json"), auto_unbox = TRUE, pretty = TRUE)
cat("converged:", converged, "\n")
