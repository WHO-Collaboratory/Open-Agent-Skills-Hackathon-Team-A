# paired_draws.R — sketch of the paired-posterior-draw extraction for
# intervention-impact.
#
# WHY THIS FILE EXISTS. The pre/post comparison is only valid when every
# quantity for a given posterior draw comes from THE SAME draw: R_pre and
# R_post must be computed within draw i and only then summarised across
# draws. Summarising each window first and differencing the summaries —
# or joining two samples that were extracted separately and re-indexed —
# silently produces unpaired (wrong) intervals that are usually far too
# narrow or too wide. Keep the draw index (`sample`) attached from
# extraction to the final quantile call.
#
# ADAPT the extraction calls to the installed EpiNow2 version
# (`?estimates`, the fit object's `$estimates$samples` layout, or
# `rstan::extract` / cmdstanr draws); the pairing logic below must not
# change.

suppressPackageStartupMessages({
  library(data.table)
})

# --- 1. Load the calibrated fit and its metadata (C6 cache) ---------------
fit_dir <- "outputs/modelling/cache/epinow2/<fit_id>"
fit <- readRDS(file.path(fit_dir, "epinow_fit.rds"))
meta <- jsonlite::read_json(file.path(fit_dir, "metadata.json"))
stopifnot(isTRUE(meta$converged))

# rt_reference is always present in fits written by model-transmission.
# "onset" => warn: windows are shifted by one incubation period; do not
# claim infection-date alignment.
rt_reference <- meta$rt_reference

# --- 2. Extract per-draw Rt (and growth rate) by date ---------------------
# ADAPT: the goal is one long table with columns
#   date | sample | value  (one row per posterior draw per day)
# e.g. for current EpiNow2 releases the samples live under
# fit$estimates$samples with variable == "R" (and "growth_rate").
samples <- as.data.table(fit$estimates$samples)
rt <- samples[variable == "R", .(date, sample, value)]
gr <- samples[variable == "growth_rate", .(date, sample, value)]
stopifnot(nrow(rt) > 0, "sample" %in% names(rt))

# Keep only well-informed days: exclude "estimate based on partial data"
# and "forecast" (ADAPT: the type column name/levels to the version).
if ("type" %in% names(samples)) {
  ok_dates <- unique(samples[variable == "R" & type == "estimate", date])
  rt <- rt[date %in% ok_dates]
  gr <- gr[date %in% ok_dates]
}

# --- 3. Define the windows (defaults; log every choice) -------------------
intervention_date <- as.Date("<YYYY-MM-DD>")   # the user's intervention date
gt_mean <- as.numeric("<mean generation time, days, from meta$distributions>")
pre_len <- max(2 * gt_mean, 14)
buffer  <- gt_mean

pre_window  <- c(intervention_date - pre_len, intervention_date - 1)
post_window <- c(intervention_date + buffer + 1, max(rt$date))
stopifnot(post_window[2] >= post_window[1])    # else: too recent, stop upstream

win <- function(dt, w) dt[date >= w[1] & date <= w[2]]

# --- 4. Pair WITHIN draw: one row per sample ------------------------------
# Window mean per draw, then merge BY SAMPLE. Never summarise a window
# before pairing; never drop or reorder the sample key.
pair_windows <- function(dt) {
  pre  <- win(dt, pre_window )[, .(pre  = mean(value)), by = sample]
  post <- win(dt, post_window)[, .(post = mean(value)), by = sample]
  merged <- merge(pre, post, by = "sample")   # inner join on the draw id
  # Guard: every draw must appear exactly once on each side.
  stopifnot(nrow(merged) == uniqueN(dt$sample),
            !anyDuplicated(merged$sample))
  merged
}

R  <- pair_windows(rt)
r_ <- pair_windows(gr)

# --- 5. Per-draw contrasts, then summarise across draws -------------------
R[, `:=`(delta = post - pre, rel_pct = 100 * (post - pre) / pre)]

summarise_draws <- function(x) {
  qs <- unname(quantile(x, c(.05, .25, .4, .5, .6, .75, .95), na.rm = TRUE))
  list(median = qs[4], mean = mean(x), sd = sd(x),
       lower_90 = qs[1], lower_50 = qs[2], lower_20 = qs[3],
       upper_20 = qs[5], upper_50 = qs[6], upper_90 = qs[7])
}

row_for <- function(measure, x) c(list(measure = measure), summarise_draws(x))
results <- rbindlist(list(
  row_for("R_pre",            R$pre),
  row_for("R_post",           R$post),
  row_for("delta_R",          R$delta),
  row_for("rel_change_pct",   R$rel_pct),
  row_for("growth_rate_pre",  r_$pre),
  row_for("growth_rate_post", r_$post)
))

# Probabilities are per-draw indicator means — also paired by construction.
probs <- data.table(
  measure = c("prob_reduced", "prob_post_below_1"),
  value   = c(mean(R$post < R$pre), mean(R$post < 1))
)
stopifnot(all(probs$value >= 0 & probs$value <= 1))

# --- 6. Hand off ----------------------------------------------------------
# Feed `results` and `probs` into intervention_summary.csv (schema in
# SKILL.md), with region/intervention columns, windows and notes added.
# The counterfactual (if requested) must ALSO run per draw:
# forecast_infections()/simulate_infections() keyed by the same sample ids,
# infections_averted computed per draw, then summarised.
