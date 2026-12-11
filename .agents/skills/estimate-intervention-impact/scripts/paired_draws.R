# Paired pre/post comparison for the estimate-intervention-impact skill.
#
# Source this file from assess_intervention.R and call paired_comparison() on
# the posterior samples of a calibrated fit:
#
#   fit <- readRDS("outputs/epinow2/<fit_id>/epinow_fit.rds")
#   out <- paired_comparison(
#     EpiNow2::get_samples(fit),
#     pre = c(pre_start, pre_end), post = c(post_start, post_end)
#   )
#
# For a regional fit, call it once per region on
# EpiNow2::get_samples(fit$regional[[region]]).
#
# Each posterior draw is one joint trajectory of Rt over all dates, so the
# window means and their difference are taken within a draw and only then
# summarised across draws. Summarising each window first and subtracting the
# summaries treats the windows as independent and gives the wrong interval.
#
# Written against EpiNow2 1.9.0, where get_samples() returns one row per
# variable, date and sample, with R and growth_rate indexed by the date of
# infection (or of onset when the fit has no incubation delay).

suppressPackageStartupMessages(library(data.table))

# Mean of `variable` over the days in `window`, one value per draw.
window_draws <- function(samples, variable, window) {
  keep <- samples$variable == variable &
    samples$date >= window[1] & samples$date <= window[2]
  x <- as.data.table(samples)[keep]
  if (nrow(x) == 0) {
    stop("No ", variable, " samples between ", window[1], " and ", window[2])
  }
  days <- seq(window[1], window[2], by = "day")
  if (!all(days %in% x$date)) {
    stop(
      "The fit has no ", variable, " for part of the window ", window[1],
      " to ", window[2], "; its first day is ",
      min(samples$date[samples$variable == variable])
    )
  }
  if (any(x$type != "estimate")) {
    stop(
      "Window ", window[1], " to ", window[2], " includes days that are not ",
      "of type 'estimate' (partial data or forecast)"
    )
  }
  x <- x[, .(value = mean(value)), keyby = sample]
  x
}

summarise_draws <- function(x, cri = c(0.2, 0.5, 0.9)) {
  out <- list(median = median(x), mean = mean(x), sd = sd(x))
  for (level in cri) {
    pct <- round(level * 100)
    out[[paste0("lower_", pct)]] <- quantile(x, (1 - level) / 2, names = FALSE)
    out[[paste0("upper_", pct)]] <- quantile(x, (1 + level) / 2, names = FALSE)
  }
  as.data.table(out)
}

# `samples`: EpiNow2::get_samples() output for one overall or one regional fit.
# `pre`, `post`: length-2 Date vectors (first and last day, inclusive).
# `cri`: credible interval levels; use the levels the fit was run with.
# Returns `summary` (one row per measure) and `draws` (one row per draw).
paired_comparison <- function(samples, pre, post, cri = c(0.2, 0.5, 0.9)) {
  r_pre <- window_draws(samples, "R", pre)
  r_post <- window_draws(samples, "R", post)
  g_pre <- window_draws(samples, "growth_rate", pre)
  g_post <- window_draws(samples, "growth_rate", post)
  draws <- Reduce(
    function(a, b) merge(a, b, by = "sample"),
    list(
      setnames(r_pre, "value", "R_pre"),
      setnames(r_post, "value", "R_post"),
      setnames(g_pre, "value", "growth_rate_pre"),
      setnames(g_post, "value", "growth_rate_post")
    )
  )
  if (nrow(draws) != nrow(r_pre) || nrow(draws) != nrow(r_post)) {
    stop("Pre and post windows do not share the same posterior draws")
  }
  draws[, delta_R := R_post - R_pre]
  draws[, rel_change_pct := 100 * (R_post - R_pre) / R_pre]

  measures <- c(
    "R_pre", "R_post", "delta_R", "rel_change_pct",
    "growth_rate_pre", "growth_rate_post"
  )
  summary <- rbindlist(lapply(measures, function(m) {
    cbind(measure = m, summarise_draws(draws[[m]], cri))
  }))
  probs <- data.table(
    measure = c("prob_reduced", "prob_post_below_1"),
    mean = c(mean(draws$R_post < draws$R_pre), mean(draws$R_post < 1))
  )
  list(
    summary = rbind(summary, probs, fill = TRUE),
    draws = draws
  )
}
