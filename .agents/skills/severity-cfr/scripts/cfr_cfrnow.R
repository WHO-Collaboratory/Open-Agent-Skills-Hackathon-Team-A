# OPTIONAL Bayesian cross-check of the CFR with the cfrnow package
# (epiforecasts; Funk). The headline stays the competing-outcomes CFR from
# cfr.py, which also uses records with an outcome date but no outcome type.
#
#   Rscript cfr_cfrnow.R --input <tmpdir>/cfrnow_input.csv \
#       --ref <YYYY-MM-DD> --out <out> [--sens all|main] [--chains 4] [--iter 1000]
#       [--keep-input false]
#
# The input file is deleted after fitting (record-level dates can re-identify
# people) unless --keep-input true.
#
# Input: the line list written by cfr.py --export-linelist (one row per case:
# onset_date, onset_lower, onset_upper, outcome_type = death / recovered /
# untyped / pending, outcome_date, grouping columns). No names or ids.
#
# Model (cfrnow::fit_cfr): mixture-cure survival model. Each case dies with
# probability `prob` after an interval-censored onset-to-death delay, or
# recovers after an onset-to-recovery delay (two-outcome fit); unresolved
# cases are right-censored at the reference date. Both delays are
# co-estimated with the CFR (full posterior uncertainty), with real-time
# right truncation and onset/outcome day censoring via primarycensored.
#
# cfrnow cannot represent an outcome with a date but no type, so those
# records are excluded in the main fit (missing at random) and counted as
# deaths, then as recoveries, in sensitivity fits. Outcomes with a type but
# no date get onset + the median observed delay of their type (capped at the
# reference date) in the main fit, and are excluded in a sensitivity fit.

suppressPackageStartupMessages({
  library(cfrnow)
  library(jsonlite)
})

args <- commandArgs(trailingOnly = TRUE)
opt <- list(input = NULL, ref = NULL, out = ".", sens = "all", chains = 4,
            iter = 1000, seed = 1, max_delay = 120, `keep-input` = "false")
for (i in seq(1, length(args), by = 2)) opt[[sub("^--", "", args[i])]] <- args[i + 1]
if (is.null(opt$input) || is.null(opt$ref)) {
  stop("Usage: Rscript cfr_cfrnow.R --input <csv> --ref <YYYY-MM-DD> --out <dir>")
}
opt$chains <- as.integer(opt$chains); opt$iter <- as.integer(opt$iter)
opt$seed <- as.integer(opt$seed); opt$max_delay <- as.integer(opt$max_delay)
ref <- as.Date(opt$ref)
dir.create(opt$out, showWarnings = FALSE, recursive = TRUE)
logf <- file.path(opt$out, "cfrnow_log.txt")
log_lines <- character()
say <- function(...) {
  x <- paste0(...)
  log_lines <<- c(log_lines, x)
  message(x)
}

ll0 <- read.csv(opt$input, stringsAsFactors = FALSE)
if (tolower(opt$`keep-input`) != "true") {
  on.exit(unlink(opt$input), add = TRUE)
  if (!interactive()) invisible(file.remove(opt$input))  # remove now; data are in memory
}
for (v in c("onset_date", "onset_lower", "onset_upper", "outcome_date")) {
  ll0[[v]] <- as.Date(ll0[[v]])
}
say("cfrnow ", as.character(packageVersion("cfrnow")), "; reference date ", ref,
    "; ", nrow(ll0), " cases; outcome types: ",
    paste(names(table(ll0$outcome_type)), table(ll0$outcome_type), sep = "=",
          collapse = ", "))

# Median observed delay per outcome type, for undated outcomes.
med_delay <- function(type) {
  x <- with(ll0, as.numeric(outcome_date - onset_date)[outcome_type == type &
                                                          !is.na(outcome_date)])
  x <- x[x >= 0]
  if (length(x)) stats::median(x) else 0
}
md <- c(death = med_delay("death"), recovered = med_delay("recovered"))
nodate <- with(ll0, outcome_type %in% c("death", "recovered") & is.na(outcome_date))
say("Outcomes with a type but no date: ", sum(nodate), " (deaths ",
    sum(nodate & ll0$outcome_type == "death"), ", recoveries ",
    sum(nodate & ll0$outcome_type == "recovered"), "). Main fit: date = onset + ",
    "median delay (death ", md["death"], " d, recovery ", md["recovered"],
    " d), capped at the reference date.")

# Build a cfrnow line list from a version of the data.
build <- function(d, untyped = c("exclude", "death", "recovered"),
                  undated = c("impute", "exclude")) {
  untyped <- match.arg(untyped); undated <- match.arg(undated)
  if (untyped == "exclude") {
    d <- d[d$outcome_type != "untyped", ]
  } else {
    d$outcome_type[d$outcome_type == "untyped"] <- untyped
  }
  nd <- d$outcome_type %in% c("death", "recovered") & is.na(d$outcome_date)
  if (undated == "exclude") {
    d <- d[!nd, ]
  } else {
    imp <- d$onset_date[nd] + md[d$outcome_type[nd]]
    d$outcome_date[nd] <- pmin(imp, ref)
  }
  data.frame(
    onset_date = d$onset_date, onset_lower = d$onset_lower,
    onset_upper = d$onset_upper,
    death_date = as.Date(ifelse(d$outcome_type == "death", d$outcome_date, NA),
                         origin = "1970-01-01"),
    recovery_date = as.Date(ifelse(d$outcome_type == "recovered", d$outcome_date, NA),
                            origin = "1970-01-01")
  )
}

# Weakly informative priors on the delays (log scale): the data dominate.
death_delay <- LogNormal(meanlog = Normal(2, 1), sdlog = Normal(0.5, 0.3))
recovery_delay <- LogNormal(meanlog = Normal(3, 1), sdlog = Normal(0.5, 0.3))
say("Priors: prob ~ Beta(1, 1); onset->death LogNormal(meanlog ~ N(2, 1), ",
    "sdlog ~ N(0.5, 0.3)); onset->recovery LogNormal(meanlog ~ N(3, 1), ",
    "sdlog ~ N(0.5, 0.3)). Chains ", opt$chains, ", iterations ", opt$iter,
    ", seed ", opt$seed, ".")

fit_one <- function(label, d, two_outcome = TRUE, loss = NULL) {
  say("Fitting: ", label)
  # Record package warnings (e.g. records dropped as unusable) in the log.
  keep_warning <- function(w) {
    say("  WARNING from cfrnow: ", conditionMessage(w))
    invokeRestart("muffleWarning")
  }
  pd <- withCallingHandlers(prepare_cfr_data(d, obs_time = ref, max_delay = opt$max_delay),
                            warning = keep_warning)
  t0 <- Sys.time()
  fit <- tryCatch(withCallingHandlers(
    fit_cfr(pd, delay = death_delay, prob_prior = Beta(1, 1),
            recovery_delay = if (two_outcome) recovery_delay else NULL,
            loss_prior = loss, chains = opt$chains, iter = opt$iter,
            seed = opt$seed, backend = "cmdstanr", refresh = 0, silent = 2),
    warning = keep_warning), error = function(e) e)
  if (inherits(fit, "error")) {
    say("  FAILED: ", conditionMessage(fit))
    return(data.frame(analysis = label, quantity = "prob", error = conditionMessage(fit)))
  }
  s <- as.data.frame(summary(fit))
  s$analysis <- label
  s$n_cases <- pd$n_cases; s$n_deaths <- pd$n_deaths; s$n_cens <- pd$n_cens
  s$minutes <- round(as.numeric(difftime(Sys.time(), t0, units = "mins")), 1)
  p <- s[s$quantity == "prob", ]
  say(sprintf("  prob (CFR) median %.3f (95%% CrI %.3f-%.3f); rhat %.3f; ess_bulk %.0f; %s min",
              p$q50, p$q2.5, p$q97.5, p$rhat, p$ess_bulk, s$minutes[1]))
  if (any(s$rhat > 1.01, na.rm = TRUE) || any(s$ess_bulk < 400, na.rm = TRUE)) {
    say("  CONVERGENCE WARNING: rhat > 1.01 or ess_bulk < 400. Do not report this ",
        "fit as the headline; rerun with more iterations.")
  }
  s
}

res <- list()
res[[1]] <- fit_one("Main: two-outcome, untyped excluded, undated imputed",
                    build(ll0, "exclude", "impute"))
if (opt$sens == "all") {
  res[[2]] <- fit_one("Sensitivity: untyped outcomes as deaths",
                      build(ll0, "death", "impute"))
  res[[3]] <- fit_one("Sensitivity: untyped outcomes as recoveries",
                      build(ll0, "recovered", "impute"))
  res[[4]] <- fit_one("Sensitivity: undated outcomes excluded",
                      build(ll0, "exclude", "exclude"))
  res[[5]] <- fit_one("Sensitivity: one-outcome (recoveries as resolved, no recovery delay)",
                      build(ll0, "exclude", "impute"), two_outcome = FALSE)
  res[[6]] <- fit_one("Sensitivity: recoveries may be lost to follow-up (loss_prior)",
                      build(ll0, "exclude", "impute"),
                      loss = list(death = 0, recovery = Beta(1, 1)))
}
all <- do.call(rbind, lapply(res, function(x) {
  for (c in c("mean", "q2.5", "q50", "q97.5", "rhat", "ess_bulk", "n_cases",
              "n_deaths", "n_cens", "minutes", "error")) if (!c %in% names(x)) x[[c]] <- NA
  x[, c("analysis", "quantity", "mean", "q2.5", "q50", "q97.5", "rhat", "ess_bulk",
        "n_cases", "n_deaths", "n_cens", "minutes", "error")]
}))
write.csv(all, file.path(opt$out, "cfrnow_summary.csv"), row.names = FALSE)

# Figure: CFR posterior (median, 95% CrI) for every fit; main fit in red.
pr <- all[all$quantity == "prob" & !is.na(all$q50), ]
if (nrow(pr)) {
  png(file.path(opt$out, "cfrnow_figure.png"), width = 1500, height = 300 + 100 * nrow(pr),
      res = 150)
  par(mar = c(4.5, 19, 3, 1))
  y <- rev(seq_len(nrow(pr)))
  col <- ifelse(seq_len(nrow(pr)) == 1, "#c0392b", "#7f8c8d")
  plot(NA, xlim = c(0, 1.18), ylim = c(0.5, nrow(pr) + 0.5), yaxt = "n", xaxt = "n",
       xlab = "Case fatality ratio (posterior median, 95% credible interval)", ylab = "",
       main = paste0("Bayesian cross-check (cfrnow): CFR, data to ", ref), cex.main = 0.95)
  abline(v = seq(0, 1, 0.2), col = "grey90")
  axis(1, at = seq(0, 1, 0.2), labels = paste0(seq(0, 100, 20), "%"))
  segments(pr$q2.5, y, pr$q97.5, y, col = col, lwd = 2)
  points(pr$q50, y, pch = 19, col = col)
  axis(2, at = y, labels = vapply(strwrap(pr$analysis, 38, simplify = FALSE), paste, "",
                                  collapse = "\n"), las = 1, cex.axis = 0.7, tick = FALSE)
  # Values in a fixed column right of the axis range, never on the intervals.
  text(1.02, y, sprintf("%.1f%% (%.1f-%.1f)", 100 * pr$q50, 100 * pr$q2.5, 100 * pr$q97.5),
       adj = 0, cex = 0.7, font = ifelse(y == max(y), 2, 1))
  dev.off()
}
say("Written: cfrnow_summary.csv, cfrnow_figure.png, cfrnow_log.txt in ", opt$out)
writeLines(log_lines, logf)
