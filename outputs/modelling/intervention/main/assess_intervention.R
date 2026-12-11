#!/usr/bin/env Rscript
# intervention-impact — did contact tracing (from 2026-12-02) reduce transmission?
# Built on .agents/skills/intervention-impact/templates/paired_draws.R.
# Pairing logic unchanged; only the extraction call is adapted to EpiNow2 1.9.0
# (fit$estimates$samples is defunct -> get_samples()).
# Run from the project root: Rscript scripts/modelling/assess_intervention.R
suppressPackageStartupMessages({
  library(EpiNow2); library(data.table); library(readr); library(jsonlite); library(tibble)
})

FIT_ID <- "main"
fit_dir <- file.path("outputs/modelling/cache/epinow2", FIT_ID)
out_dir <- file.path("outputs/modelling/intervention", FIT_ID)
dir.create(out_dir, recursive = TRUE, showWarnings = FALSE)

meta <- fromJSON(file.path(fit_dir, "metadata.json"))
stopifnot(isTRUE(meta$converged))
rt_reference <- meta$rt_reference                 # "infection" here
fit <- readRDS(file.path(fit_dir, "epinow_fit.rds"))

intervention_date  <- as.Date("2026-12-02")
intervention_label <- "Contact tracing started"
gt_mean <- 11.8                                   # C6 serial_interval = the fit's GT

samples <- as.data.table(get_samples(fit, format = "data.table"))
rt <- samples[variable == "R", .(date, sample, value, type)]
gr <- samples[variable == "growth_rate", .(date, sample, value, type)]
inf <- samples[variable == "infections", .(date, sample, value, type)]
stopifnot(nrow(rt) > 0, "sample" %in% names(rt))

last_estimate <- max(rt[type == "estimate"]$date)
last_data     <- max(rt[type != "forecast"]$date)

# --- windows (defaults, logged) -------------------------------------------
pre_len <- max(2 * gt_mean, 14); buffer <- gt_mean
pre_window  <- c(intervention_date - pre_len, intervention_date - 1)
post_start  <- intervention_date + buffer + 1
post_window <- c(post_start, last_data)

# STOP CONDITION: the post window must contain well-informed days.
post_is_partial <- post_start > last_estimate
stop_condition_fired <- post_is_partial

win <- function(dt, w) dt[date >= w[1] & date <= w[2]]
pair_windows <- function(dt, pw, qw) {
  pre  <- win(dt, pw)[, .(pre  = mean(value)), by = sample]
  post <- win(dt, qw)[, .(post = mean(value)), by = sample]
  merged <- merge(pre, post, by = "sample")       # inner join on the draw id
  stopifnot(nrow(merged) == uniqueN(dt$sample), !anyDuplicated(merged$sample))
  merged
}
summarise_draws <- function(x) {
  qs <- unname(quantile(x, c(.05, .25, .4, .5, .6, .75, .95), na.rm = TRUE))
  list(median = qs[4], mean = mean(x), sd = sd(x), lower_90 = qs[1], lower_50 = qs[2],
       lower_20 = qs[3], upper_20 = qs[5], upper_50 = qs[6], upper_90 = qs[7])
}
row_for <- function(m, x, unit, notes) c(list(measure = m), summarise_draws(x),
                                         list(unit = unit, notes = notes))

build <- function(pw, qw, tag, note) {
  R <- pair_windows(rt, pw, qw); r_ <- pair_windows(gr, pw, qw)
  R[, `:=`(delta = post - pre, rel_pct = 100 * (post - pre) / pre)]
  rows <- rbindlist(list(
    row_for("R_pre", R$pre, "reproduction number", note),
    row_for("R_post", R$post, "reproduction number", note),
    row_for("delta_R", R$delta, "reproduction number", note),
    row_for("rel_change_pct", R$rel_pct, "%", note),
    row_for("growth_rate_pre", r_$pre, "per day", note),
    row_for("growth_rate_post", r_$post, "per day", note)), fill = TRUE)
  probs <- data.table(
    measure = c("prob_reduced", "prob_post_below_1"),
    median = c(mean(R$post < R$pre), mean(R$post < 1)),
    unit = "probability", notes = note)
  out <- rbindlist(list(rows, probs), fill = TRUE)
  out[, analysis := tag]
  out[]
}

main <- build(pre_window, post_window, "main (post window rests on partial data)",
  sprintf("post window %s..%s is entirely 'estimate based on partial data': the last well-informed infection date is %s",
          post_window[1], post_window[2], last_estimate))

# Sensitivity: only well-informed days, no buffer. Covers just the first days
# after the intervention, far less than one generation, so it cannot show an effect.
alt_post <- c(intervention_date, last_estimate)
alt <- build(pre_window, alt_post, "sensitivity (well-informed days only, no buffer)",
  sprintf("post window %s..%s = %d well-informed days, under one generation time: measures almost nothing",
          alt_post[1], alt_post[2], as.integer(alt_post[2] - alt_post[1] + 1)))

summary_tbl <- rbindlist(list(main, alt), fill = TRUE)
summary_tbl[, `:=`(region = "Ante District",
                   intervention_date = as.character(intervention_date),
                   intervention_label = intervention_label,
                   pre_window = paste(pre_window, collapse = ".."),
                   post_window = fifelse(analysis %like% "^main",
                                         paste(post_window, collapse = ".."),
                                         paste(alt_post, collapse = "..")))]
setcolorder(summary_tbl, c("region", "intervention_date", "intervention_label",
                           "analysis", "pre_window", "post_window", "measure"))
write_csv(as_tibble(summary_tbl), file.path(out_dir, "intervention_summary.csv"))

# --- daily timeseries with period labels ----------------------------------
qcols <- function(dt, vname) dt[, .(
  median = median(value), mean = mean(value),
  lower_90 = quantile(value, .05), lower_50 = quantile(value, .25),
  upper_50 = quantile(value, .75), upper_90 = quantile(value, .95)),
  by = .(date, type)][, variable := vname][]
ts <- rbindlist(list(qcols(rt, "R"), qcols(gr, "growth_rate"), qcols(inf, "infections")))
ts[, period := fcase(
  date >= pre_window[1] & date <= pre_window[2], "pre",
  date >= intervention_date & date < post_start,  "buffer",
  date >= post_start & date <= last_data,         "post",
  default = "outside_windows")]
ts[type == "estimate based on partial data", period := paste0(period, "_partial_data")]
ts[, `:=`(region = "Ante District", intervention_date = as.character(intervention_date))]
write_csv(as_tibble(ts), file.path(out_dir, "intervention_timeseries.csv"))

write_json(list(
  calibration_dir = fit_dir, fit_id = FIT_ID, reused_cached_fit = TRUE,
  rt_reference = rt_reference,
  intervention_dates = list(list(date = as.character(intervention_date),
                                 label = intervention_label, modelled_as_breakpoint = FALSE)),
  windows = list(pre = as.character(pre_window), buffer_days = gt_mean,
                 post = as.character(post_window),
                 sensitivity_post = as.character(alt_post)),
  window_defaults = "pre = 2 mean generation times before the date; buffer = 1 generation time; post = to the last non-forecast day",
  last_well_informed_infection_date = as.character(last_estimate),
  stop_condition_fired = stop_condition_fired,
  stop_condition_detail = paste("intervention-impact stops and warns when the intervention is too",
    "recent to observe post-intervention infections through reporting delays. The last",
    "well-informed infection date is 2026-12-05, three days after tracing began, so the",
    "post-intervention window contains no well-informed days. Results are reported with",
    "every post row flagged as partial data; they are not a verdict on the intervention."),
  breakpoint_model = FALSE, counterfactual = FALSE,
  surveillance_shift_notes = list(
    alerts_raised_per_day = "33.0 pre vs 53.1 post (+61%)",
    linelist_records_per_day = "5.9 pre vs 18.6 post (3.2x)",
    share_of_alerts_validated = "25.5% pre vs 52.5% post",
    testing_coverage = "99.8% pre vs 83.8% post",
    test_positivity = "23.4% pre vs 71.2% post (3x)",
    onset_to_notification_median = "7 days pre vs 4 days post",
    interpretation = paste("Case ascertainment rose sharply when tracing began. More infections",
      "are being detected per infection occurring, which inflates the apparent Rt after",
      "2026-12-02 and would mask a real reduction in transmission.")),
  assumptions = meta$assumptions, limitations = meta$limitations),
  file.path(out_dir, "metadata.json"), auto_unbox = TRUE, pretty = TRUE)
file.copy("scripts/modelling/assess_intervention.R",
          file.path(out_dir, "assess_intervention.R"), overwrite = TRUE)

cat("STOP CONDITION FIRED:", stop_condition_fired, "- last well-informed infection date", as.character(last_estimate), "\n")
print(summary_tbl[, .(analysis, measure, median, lower_90, upper_90)])
cat("Written to", out_dir, "\n")
