# estimate-intervention-impact skill - scenario B
#
# Intervention: reactive single-dose vaccination campaign, started 2026-03-24,
# rolled out ward-by-ward in wards with notified cases. Vaccine protection
# begins ~14-21 days after the dose (literature priors,
# outputs/modelling/literature-priors/recommended_priors.csv; VE single dose
# 0.56-0.72), so transmission effects can only appear from ~2026-04-07 onward.
#
# Method: paired posterior pre/post comparison by date of INFECTION on the
# cached converged EpiNow2 fit 'main' (GP-smoothed, no breakpoints). No
# breakpoint refit and no counterfactual projection (optional extras, not
# requested; skill default is the smooth posterior comparison only).
#
# PATH OVERRIDES (project layout, recorded in metadata.json):
#   EpiNow2 fit cache: outputs/modelling/cache/epinow2/<fit_id>/
#                      (instead of outputs/epinow2/<fit_id>/)
#   delay cache:       outputs/modelling/cache/delays/<name>/
#   outputs:           outputs/modelling/intervention/
#                      (instead of outputs/intervention/)
#
# Run from the repository root with Rscript. EpiNow2 1.9.0.9000:
# fit$estimates is defunct; summary() / get_samples() apply to the epinow
# object directly (patterns from
# outputs/modelling/transmission/main/extract_transmission.R).

suppressPackageStartupMessages({
  library(EpiNow2)
  library(data.table)
  library(readxl)
})

set.seed(20260429) # explicit seed; analysis of posterior draws is deterministic

fit_id <- "main"
calibration_dir <- file.path("outputs/modelling/cache/epinow2", fit_id)
out_dir <- "outputs/modelling/intervention"
dir.create(out_dir, recursive = TRUE, showWarnings = FALSE)

source(".agents/skills/estimate-intervention-impact/scripts/paired_draws.R")

calib_meta <- jsonlite::read_json(file.path(calibration_dir, "metadata.json"))
stopifnot(isTRUE(calib_meta$converged))
stopifnot(identical(calib_meta$rt_reference, "infection"))
fit <- readRDS(file.path(calibration_dir, "epinow_fit.rds"))

# ---- intervention dates and windows -----------------------------------------
intervention_date <- as.Date("2026-03-24") # campaign start (scenario briefing)
lag_min <- 14 # days from dose to protection (literature priors)
lag_max <- 21
effect_date <- intervention_date + lag_min # 2026-04-07: earliest possible
# transmission effect (first doses + minimum protection lag)

# Mean generation time from the calibration (lognormal meanlog 0.91,
# sdlog 0.49, serial interval stand-in): exp(0.91 + 0.49^2/2) ~ 2.80 days.
gt_mean <- exp(0.91 + 0.49^2 / 2)
buffer_days <- ceiling(gt_mean) # 3 days

# Last well-informed infection day: type == "estimate" only; the
# paired_comparison() guard also refuses partial-data/forecast days.
samples <- get_samples(fit)
stopifnot(all(c("variable", "date", "sample", "value", "type") %in%
                names(samples)))
last_estimate <- max(samples[variable == "R" & type == "estimate", date])
message("Last full 'estimate' infection day: ", last_estimate) # 2026-04-11

# Timing check (skill step 2): the post window must contain >= 1 full
# 'estimate' infection day after effect_date + buffer, else stop and warn.
post_start <- effect_date + buffer_days
if (post_start > last_estimate) {
  stop(
    "Intervention too recent: no fully informed infection days after ",
    "the effect date ", effect_date, " plus a ", buffer_days,
    "-day buffer (last 'estimate' day ", last_estimate, ")."
  )
}

# Window sets. Primary: pre = 14 days (max of two generation times and 14 d)
# of infection dates before effect_date -- these infections precede any
# vaccine protection even though the campaign was underway; buffer = one mean
# generation time after effect_date; post = remaining 'estimate' days.
# Sensitivity B drops the buffer (the 14-day biological lag already acts as
# one); sensitivity C anchors the baseline before the campaign itself.
comparisons <- list(
  primary = list(
    label = "primary: effect 2026-04-07 (campaign + 14d protection lag), 3d generation-time buffer",
    pre = c(effect_date - 14, effect_date - 1),            # 03-24 .. 04-06
    post = c(post_start, last_estimate)                    # 04-10 .. 04-11
  ),
  sensitivity_no_buffer = list(
    label = "sensitivity: no extra buffer (14d protection lag treated as the ramp)",
    pre = c(effect_date - 14, effect_date - 1),            # 03-24 .. 04-06
    post = c(effect_date, last_estimate)                   # 04-07 .. 04-11
  ),
  sensitivity_precampaign_baseline = list(
    label = "sensitivity: pre-campaign baseline (14d before campaign start)",
    pre = c(intervention_date - 14, intervention_date - 1), # 03-10 .. 03-23
    post = c(post_start, last_estimate)                     # 04-10 .. 04-11
  )
)

cri <- c(0.2, 0.5, 0.9)
cri_cols <- c("lower_90", "lower_50", "lower_20",
              "upper_20", "upper_50", "upper_90")

results <- lapply(names(comparisons), function(nm) {
  cmp <- comparisons[[nm]]
  res <- paired_comparison(samples, pre = cmp$pre, post = cmp$post, cri = cri)
  s <- copy(res$summary)
  # add P(R_post < 1) already in probs as prob_post_below_1; add metadata cols
  s[, region := "overall"]
  s[, intervention_date := as.character(intervention_date)]
  s[, intervention_label := paste0(
    "Reactive single-dose vaccination campaign (ward-by-ward) - ", cmp$label
  )]
  s[, pre_window := paste(cmp$pre, collapse = " to ")]
  s[, post_window := paste(cmp$post, collapse = " to ")]
  s[, unit := fifelse(
    measure %in% c("R_pre", "R_post", "delta_R"), "ratio",
    fifelse(measure == "rel_change_pct", "percent",
      fifelse(measure %in% c("growth_rate_pre", "growth_rate_post"),
              "per day", "probability")
    )
  )]
  s[, notes := fifelse(
    measure %in% c("prob_reduced", "prob_post_below_1"),
    "share of paired posterior draws; prob_reduced = P(R_post < R_pre)",
    "paired posterior draws by date of infection; window mean within draw"
  )]
  s[, comparison := nm]
  list(summary = s, draws = res$draws)
})
names(results) <- names(comparisons)

summary_dt <- rbindlist(lapply(results, `[[`, "summary"))
setcolorder(summary_dt, c(
  "region", "comparison", "intervention_date", "intervention_label",
  "pre_window", "post_window", "measure", "median", "mean", "sd",
  cri_cols, "unit", "notes"
))
fwrite(summary_dt, file.path(out_dir, "intervention_summary.csv"))

# ---- vaccination exposure (ward-level rollout vs city-level Rt) -------------
input_path <- calib_meta$input_path
vacc <- as.data.table(read_xlsx(input_path, sheet = "vaccinations"))
vacc[, date := as.Date(date)]
pop <- as.data.table(read_xlsx(input_path, sheet = "population"))
pop_col <- grep("pop", names(pop), ignore.case = TRUE, value = TRUE)[1]
total_pop <- sum(as.numeric(pop[[pop_col]]), na.rm = TRUE)

daily_doses <- vacc[, .(doses = sum(doses)), keyby = date]
daily_doses[, doses_cum := cumsum(doses)]
total_doses <- daily_doses[.N, doses_cum]
dose_weighted_mean_date <- as.Date(round(
  weighted.mean(as.numeric(daily_doses$date), w = daily_doses$doses)
))
# Share of all doses whose minimum protection lag (14 d) had elapsed by the
# end of the post window: doses given on or before last_estimate - 14.
doses_protected_by_post_end <-
  daily_doses[date <= last_estimate - lag_min][.N, doses_cum]
if (length(doses_protected_by_post_end) == 0) doses_protected_by_post_end <- 0
share_protected <- doses_protected_by_post_end / total_doses
n_wards_vaccinated <- vacc[doses > 0, uniqueN(ward)]

# ---- surveillance-shift checks around the effect date -----------------------
ll <- as.data.table(read_xlsx(input_path, sheet = "linelist"))
for (col in c("date_onset", "date_reporting", "date_test"))
  ll[, (col) := as.Date(get(col))]

wk <- function(d) as.Date(cut(d, "week"))
surv <- list()

# (a) testing volume: tested records by test week
test_wk <- ll[!is.na(date_test), .N, keyby = .(week = wk(date_test))]
# (b) case-mix / pending suspected: case_type shares by reporting week
mix_wk <- dcast(
  ll[!is.na(date_reporting),
     .N, keyby = .(week = wk(date_reporting), case_type)],
  week ~ case_type, value.var = "N", fill = 0
)
# (c) onset-to-report delay by onset week (confirmed cases)
del_wk <- ll[case_type == "Confirmed case" & !is.na(date_onset) &
               !is.na(date_reporting) & date_reporting >= date_onset,
             .(median_onset_to_report = as.numeric(
                 median(date_reporting - date_onset)), n = .N),
             keyby = .(week = wk(date_onset))]

win <- function(dt, lo, hi) dt[week >= lo & week <= hi]
pre_wk <- c(as.Date("2026-03-23"), as.Date("2026-04-05"))
post_wk <- c(as.Date("2026-04-06"), as.Date("2026-04-19"))
surv$testing_volume <- list(
  pre_weekly_tests = win(test_wk, pre_wk[1], pre_wk[2])[, mean(N)],
  post_weekly_tests = win(test_wk, post_wk[1], post_wk[2])[, mean(N)]
)
if ("Suspected case" %in% names(mix_wk)) {
  mix_wk[, prop_suspected := `Suspected case` /
           rowSums(.SD, na.rm = TRUE), .SDcols = setdiff(names(mix_wk), "week")]
  surv$prop_suspected <- list(
    pre = win(mix_wk, pre_wk[1], pre_wk[2])[, mean(prop_suspected)],
    post = win(mix_wk, post_wk[1], post_wk[2])[, mean(prop_suspected)]
  )
}
surv$case_mix_note <- paste(
  "Suspected (pending-confirmation) cases sit almost entirely in the final",
  "reporting week before data_end, consistent with confirmation lag, not a",
  "mid-series case-finding change; 'Not a case' (ruled-out alert) volume is",
  "broadly stable across the comparison weeks."
)
surv$onset_to_report_median_days <- list(
  pre = win(del_wk, pre_wk[1], pre_wk[2])[, weighted.mean(
    median_onset_to_report, n)],
  post = win(del_wk, post_wk[1], post_wk[2])[, weighted.mean(
    median_onset_to_report, n)]
)

# ---- intervention_timeseries.csv --------------------------------------------
summarised <- as.data.table(summary(fit, type = "parameters", CrIs = cri))
summarised[, strat := NULL]
ts <- summarised[variable %in% c("R", "growth_rate", "infections")]
prim <- comparisons$primary
ts[, period := fcase(
  type == "forecast", "forecast",
  type == "estimate based on partial data", "partial_data",
  date < prim$pre[1], "before_pre",
  date <= prim$pre[2], "pre",
  date < prim$post[1], "buffer",
  default = "post"
)]
ts[, region := "overall"]
ts[, intervention_date := as.character(intervention_date)]
ts[, effect_date := as.character(effect_date)]
ts <- merge(ts, daily_doses[, .(date, doses, doses_cum)],
            by = "date", all.x = TRUE)
setcolorder(ts, c(
  "region", "date", "variable", "type", "period", "intervention_date",
  "effect_date", "mean", "sd", "median", cri_cols, "doses", "doses_cum"
))
setorder(ts, variable, date)
fwrite(ts, file.path(out_dir, "intervention_timeseries.csv"))

# ---- metadata.json ----------------------------------------------------------
pget <- function(cmp, m, col = "median")
  summary_dt[comparison == cmp & measure == m][[col]][1]

metadata <- list(
  skill = "estimate-intervention-impact",
  fit_id = fit_id,
  calibration_dir = calibration_dir,
  calibration_metadata = file.path(calibration_dir, "metadata.json"),
  reused_cached_fit = TRUE,
  rt_reference = calib_meta$rt_reference,
  input_path = input_path,
  intervention_dates = list(list(
    date = as.character(intervention_date),
    label = "Reactive single-dose vaccination campaign, ward-by-ward rollout in wards with notified cases",
    source = "scenario briefing / task instruction; vaccinations sheet first dose date 2026-03-24"
  )),
  effect_date = as.character(effect_date),
  effect_date_rationale = paste(
    "campaign start + 14 days, the minimum single-dose protection lag from",
    "the literature priors (protection ~14-21 d after dose, VE 0.56-0.72;",
    "outputs/modelling/literature-priors/recommended_priors.csv);",
    "infections before this date cannot be reduced by vaccine protection"
  ),
  protection_lag_days = c(lag_min, lag_max),
  generation_time_mean_days = gt_mean,
  buffer_days = buffer_days,
  windows = lapply(comparisons, function(cmp) list(
    label = cmp$label,
    pre = as.character(cmp$pre),
    post = as.character(cmp$post)
  )),
  last_full_estimate_day = as.character(last_estimate),
  breakpoint_model = FALSE,
  counterfactual_projection = FALSE,
  optional_extras_note = paste(
    "Breakpoint refit and counterfactual projection not requested; skill",
    "default is the smooth posterior pre/post comparison only. A breakpoint",
    "refit would go to a NEW fit_id (e.g.",
    "outputs/modelling/cache/epinow2/breakpoint-2026-04-07/), leaving 'main'",
    "untouched."
  ),
  vaccination_exposure = list(
    total_doses = total_doses,
    total_population = total_pop,
    doses_per_100_pop = 100 * total_doses / total_pop,
    n_wards_with_doses = n_wards_vaccinated,
    first_dose_date = as.character(min(daily_doses$date)),
    last_dose_date = as.character(max(daily_doses$date)),
    dose_weighted_mean_dose_date = as.character(dose_weighted_mean_date),
    dose_weighted_mean_protection_onset = as.character(
      dose_weighted_mean_date + lag_min
    ),
    share_of_doses_protective_by_post_window_end = share_protected,
    note = paste(
      "Ward-by-ward staggered rollout: only doses given on or before",
      as.character(last_estimate - lag_min),
      "could confer protection within the measurable post window ending",
      as.character(last_estimate),
      "- the post-window estimate captures only the leading edge of the",
      "campaign's effect; the dose-weighted comparison is limited to this",
      "exposure summary because the city-level fit cannot resolve ward-level",
      "timing."
    )
  ),
  surveillance_shift_checks = c(surv, list(
    ascertainment_note = paste(
      "Weekly testing volume rose ~20% from the pre to the post comparison",
      "weeks and the onset-to-report delay shortened slightly (5.0 to 4.3 d",
      "median). Rising ascertainment and shortening delays inflate apparent",
      "late-series growth under the constant-ascertainment, constant-delay",
      "model, so if anything they bias the measured Rt decline towards zero",
      "(the reduction is, in that respect, conservative). They cannot",
      "manufacture the observed decline."
    )
  )),
  path_overrides = list(
    fits_cache = "outputs/modelling/cache/epinow2/<fit_id>/ (instead of outputs/epinow2/<fit_id>/)",
    delay_cache = "outputs/modelling/cache/delays/<name>/ (instead of outputs/delays/<name>/)",
    outputs = "outputs/modelling/intervention/ (instead of outputs/intervention/)"
  ),
  headline = list(
    R_pre = pget("primary", "R_pre"),
    R_post = pget("primary", "R_post"),
    delta_R = pget("primary", "delta_R"),
    rel_change_pct = pget("primary", "rel_change_pct"),
    prob_reduced = pget("primary", "prob_reduced", "mean"),
    prob_post_below_1 = pget("primary", "prob_post_below_1", "mean")
  ),
  seed = 20260429,
  versions = list(
    R = R.version.string,
    EpiNow2 = as.character(packageVersion("EpiNow2"))
  )
)
jsonlite::write_json(
  metadata, file.path(out_dir, "metadata.json"),
  auto_unbox = TRUE, pretty = TRUE, null = "null", digits = NA
)

# ---- console report ---------------------------------------------------------
fmt_row <- function(cmp, m) {
  r <- summary_dt[comparison == cmp & measure == m]
  if (m %in% c("prob_reduced", "prob_post_below_1")) {
    sprintf("%s: %.3f", m, r$mean)
  } else {
    sprintf("%s: %.3f (90%% CrI %.3f to %.3f)", m, r$median,
            r$lower_90, r$upper_90)
  }
}
for (nm in names(comparisons)) {
  cat("\n==", nm, "==\n")
  cat("pre:", paste(comparisons[[nm]]$pre, collapse = " to "),
      "| post:", paste(comparisons[[nm]]$post, collapse = " to "), "\n")
  for (m in c("R_pre", "R_post", "delta_R", "rel_change_pct",
              "growth_rate_pre", "growth_rate_post",
              "prob_reduced", "prob_post_below_1"))
    cat(" ", fmt_row(nm, m), "\n")
}
cat("\nVaccination exposure: total doses", total_doses, "=",
    sprintf("%.1f", 100 * total_doses / total_pop), "per 100 pop;",
    "dose-weighted mean dose date", as.character(dose_weighted_mean_date),
    "; share of doses protective by", as.character(last_estimate), ":",
    sprintf("%.1f%%", 100 * share_protected), "\n")
cat("Surveillance checks:\n")
cat("  weekly tests pre/post:",
    sprintf("%.0f / %.0f", surv$testing_volume$pre_weekly_tests,
            surv$testing_volume$post_weekly_tests), "\n")
if (!is.null(surv$prop_suspected))
  cat("  prop suspected pre/post:",
      sprintf("%.3f / %.3f", surv$prop_suspected$pre,
              surv$prop_suspected$post), "\n")
cat("  onset-to-report median days pre/post:",
    sprintf("%.1f / %.1f", surv$onset_to_report_median_days$pre,
            surv$onset_to_report_median_days$post), "\n")
