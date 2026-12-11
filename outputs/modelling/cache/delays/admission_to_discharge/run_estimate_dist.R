# estimate-delays, Bayesian engine: EpiNow2::estimate_dist() fits for all
# pipeline delays, written to the C6 cache outputs/modelling/cache/delays/.
# Run from the project root: Rscript scripts/modelling/run_estimate_dist.R
# Double interval censoring (daily; full exposure windows for incubation)
# and right truncation (obs_date) are handled by estimate_dist().
suppressPackageStartupMessages({
  library(EpiNow2); library(dplyr); library(readxl); library(jsonlite); library(digest)
})

C3 <- "data-scenario-A/processed/outbreak_data_2027-01-09_clean_20261211_113312.xlsx"
OBS <- as.Date("2027-01-09")  # day after the last covered date (2027-01-08)
SEED <- 20261211L
SAMPLES <- as.integer(Sys.getenv("SAMPLES", "2000"))
ONLY <- Filter(nzchar, strsplit(Sys.getenv("DELAY_IDS", ""), ",")[[1]])
CACHE <- "outputs/modelling/cache/delays"
sha <- digest(file = C3, algo = "sha256")

ll <- read_excel(C3, sheet = "Linelist") |>
  mutate(across(c(onset_date, date_notified, date_test, admission_date,
                  outcome_date, first_contact, last_contact), as.Date))
cts <- read_excel(C3, sheet = "Contacts")
cases <- ll |> filter(classification %in% c("confirmed", "suspected"))
norm <- function(x) trimws(tolower(x))

pairs1 <- function(df, p, s) df |>
  filter(!is.na(.data[[p]]), !is.na(.data[[s]])) |>
  transmute(pdate_lwr = .data[[p]], sdate_lwr = .data[[s]],
            delay = as.numeric(sdate_lwr - pdate_lwr))

# --- pair tables -----------------------------------------------------------
specs <- list()

# incubation: exposure window -> onset (window = first..last contact)
inc <- cases |> filter(!is.na(first_contact), !is.na(last_contact), !is.na(onset_date))
inc_bad <- sum(inc$last_contact > inc$onset_date)
inc <- inc |> filter(last_contact <= onset_date) |>
  transmute(pdate_lwr = first_contact, pdate_upr = last_contact + 1,
            sdate_lwr = onset_date, delay = as.numeric(onset_date - first_contact))
specs$incubation <- list(data = inc, dist = "lognormal", alt = "gamma",
  cols = "first_contact/last_contact -> onset_date",
  note = sprintf("%d pairs with exposure after onset excluded", inc_bad))

# serial interval: infector onset -> infectee onset, linked by name
ob <- cases |> filter(!is.na(name), !is.na(onset_date)) |> mutate(k = norm(name)) |>
  distinct(k, .keep_all = TRUE) |> select(k, onset_date)
si <- cts |> filter(became_case %in% TRUE) |>
  mutate(ki = norm(case_name), ke = norm(contact_name)) |>
  inner_join(ob, by = c("ki" = "k")) |> rename(o1 = onset_date) |>
  inner_join(ob, by = c("ke" = "k")) |> rename(o2 = onset_date) |>
  transmute(pdate_lwr = o1, sdate_lwr = o2, delay = as.numeric(o2 - o1))
specs$serial_interval <- list(data = si, dist = "gamma", alt = "lognormal",
  cols = "linked infector onset -> infectee onset (name linkage)",
  note = sprintf("%d of %d became-case contacts linked", nrow(si), sum(cts$became_case %in% TRUE)))

specs$onset_to_report    <- list(data = pairs1(cases, "onset_date", "date_notified"),
  dist = "gamma", alt = "lognormal", cols = "onset_date -> date_notified",
  note = "gamma chosen: lognormal truncation-corrected mean (31.6d) diverged from frequentist (8.7d); unstable tail")
specs$onset_to_death     <- list(data = pairs1(cases |> filter(outcome == "died"), "onset_date", "outcome_date"),
  dist = "gamma", cols = "onset_date -> outcome_date | outcome == died")
specs$onset_to_recovery  <- list(data = pairs1(cases |> filter(outcome == "recovered"), "onset_date", "outcome_date"),
  dist = "gamma", cols = "onset_date -> outcome_date | outcome == recovered")
specs$onset_to_admission <- list(data = pairs1(cases, "onset_date", "admission_date"),
  dist = "gamma", cols = "onset_date -> admission_date")
specs$admission_to_discharge <- list(data = pairs1(cases |> filter(outcome == "recovered"), "admission_date", "outcome_date"),
  dist = "gamma", cols = "admission_date -> outcome_date | outcome == recovered (discharge proxy)")

nat_stats <- function(fam, p1, p2) {
  if (fam == "lognormal") tibble(mean = exp(p1 + p2^2/2),
    sd = sqrt((exp(p2^2) - 1) * exp(2*p1 + p2^2)),
    median = exp(p1), q90 = qlnorm(.9, p1, p2), q95 = qlnorm(.95, p1, p2))
  else tibble(mean = p1 / p2, sd = sqrt(p1) / p2,
    median = qgamma(.5, p1, p2), q90 = qgamma(.9, p1, p2), q95 = qgamma(.95, p1, p2))
}

fit_one <- function(id, sp, dist, cache_it) {
  d <- sp$data
  neg <- sum(d$delay < 0); d <- d |> filter(delay >= 0)
  stopifnot(nrow(d) >= 15, neg / (nrow(d) + neg) <= 0.05)
  d$obs_date <- OBS
  t0 <- Sys.time()
  res <- suppressWarnings(estimate_dist(d |> select(-delay), dist = dist,
    stan = stan_opts(cores = 4, samples = SAMPLES, warmup = 500, seed = SEED)))
  rt <- as.numeric(difftime(Sys.time(), t0, units = "secs"))
  sf <- res$fit
  sm <- rstan::summary(sf)$summary
  pr <- sm[grep("^params\\[", rownames(sm)), , drop = FALSE]
  div <- rstan::get_num_divergent(sf)
  ndraw <- sum(sapply(sf@sim$n_save, identity)) - sum(sapply(sf@sim$warmup2, identity))
  diag <- list(max_rhat = round(max(sm[, "Rhat"], na.rm = TRUE), 4),
               min_ess = round(min(sm[, "n_eff"], na.rm = TRUE)),
               divergences = div, div_pct = round(100 * div / ndraw, 2),
               runtime_s = round(rt, 1))
  converged <- diag$max_rhat <= 1.05 && diag$min_ess >= 400 && diag$div_pct <= 1
  dr <- rstan::extract(sf, pars = "params")$params  # draws x 2
  ns <- nat_stats(dist, dr[, 1], dr[, 2])
  qs <- function(v) sprintf("%.2f (%.2f-%.2f)", median(v), quantile(v, .025), quantile(v, .975))
  pn <- if (dist == "lognormal") c("meanlog", "sdlog") else c("shape", "rate")
  out <- list(id = id, dist = dist, n = nrow(d), dropped_negative = neg,
              params = setNames(list(qs(dr[,1]), qs(dr[,2])), pn),
              mean = qs(ns$mean), sd = qs(ns$sd), median = qs(ns$median),
              q95 = qs(ns$q95), diag = diag, converged = converged)
  if (cache_it && converged) {
    dd <- file.path(CACHE, id); dir.create(dd, recursive = TRUE, showWarnings = FALSE)
    saveRDS(get_parameters(res)[["delay"]], file.path(dd, "dist_spec.rds"))
    saveRDS(res, file.path(dd, "dist_fit.rds"))
    write.csv(tibble(family = dist, param = pn,
      estimate = apply(dr, 2, median), ci_low = apply(dr, 2, quantile, .025),
      ci_high = apply(dr, 2, quantile, .975),
      nat_mean = median(ns$mean), nat_sd = median(ns$sd), nat_median = median(ns$median),
      nat_q90 = median(ns$q90), nat_q95 = median(ns$q95),
      n = nrow(d), dropped = neg), file.path(dd, "summary.csv"), row.names = FALSE)
    meta <- list(input = C3, input_sha256 = sha, delay = id, columns = sp$cols,
      obs_date = as.character(OBS), case_filter = "classification in (confirmed, suspected)",
      n_pairs = nrow(d), dropped_negative = neg, note = sp$note %||% "",
      options = list(dist = dist, samples = SAMPLES, warmup = 500, seed = SEED,
                     censoring = "double_interval_daily", right_truncation = TRUE),
      prior_source = "estimate_dist defaults (weakly informative)",
      packages = list(EpiNow2 = as.character(packageVersion("EpiNow2")),
                      rstan = as.character(packageVersion("rstan"))),
      seed = SEED, reused_cached_fit = FALSE, mcmc = diag, converged = converged,
      engines = "bayesian (estimate_dist); frequentist cross-check where applicable",
      citations = c("EpiNow2", "primarycensored", "Park et al. 2024 doi:10.1101/2024.01.12.24301247",
                    "Charniga et al. 2024 doi:10.1371/journal.pcbi.1012520"))
    write_json(meta, file.path(dd, "metadata.json"), auto_unbox = TRUE, pretty = TRUE)
    file.copy("scripts/modelling/run_estimate_dist.R", file.path(dd, "run_estimate_dist.R"), overwrite = TRUE)
    # delay_params.json for Bayesian-only delays (frequentist engine fills the others)
    if (id %in% c("incubation", "serial_interval")) {
      ci <- function(v) list(est = round(median(v), 3), lo = round(quantile(v, .025)[[1]], 3), hi = round(quantile(v, .975)[[1]], 3))
      write_json(list(dist = dist, param1 = ci(dr[,1]), param2 = ci(dr[,2]),
        param_names = pn, mean = ci(ns$mean), sd = ci(ns$sd), median = ci(ns$median),
        p95 = ci(ns$q95), n = nrow(d), truncation_adjusted = TRUE,
        censoring = "double_interval", reference_date = "2027-01-08",
        input_sha256 = sha, engine = "bayesian_epinow2"),
        file.path(dd, "delay_params.json"), auto_unbox = TRUE, pretty = TRUE)
    }
  }
  out
}

`%||%` <- function(a, b) if (is.null(a)) b else a
results <- list()
for (id in names(specs)) {
  if (length(ONLY) && !(id %in% ONLY)) next
  sp <- specs[[id]]
  cat("== fitting", id, "(", sp$dist, ") n =", nrow(sp$data), "\n")
  results[[id]] <- fit_one(id, sp, sp$dist, cache_it = TRUE)
  cat("   mean", results[[id]]$mean, "| rhat", results[[id]]$diag$max_rhat,
      "| ess", results[[id]]$diag$min_ess, "| div%", results[[id]]$diag$div_pct,
      "| converged", results[[id]]$converged, "\n")
  if (!is.null(sp$alt)) {
    alt <- fit_one(paste0(id, "_alt"), sp, sp$alt, cache_it = FALSE)
    results[[paste0(id, "_", sp$alt)]] <- alt
    cat("   alt", sp$alt, "mean", alt$mean, "| converged", alt$converged, "\n")
  }
}
dir.create("outputs/modelling/delays", recursive = TRUE, showWarnings = FALSE)
write_json(results, paste0("outputs/modelling/delays/bayesian_fits_summary", if (length(ONLY)) "_retry" else "", ".json"), auto_unbox = TRUE, pretty = TRUE)
cat("done\n")
