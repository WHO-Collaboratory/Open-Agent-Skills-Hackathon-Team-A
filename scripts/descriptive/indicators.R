#!/usr/bin/env Rscript
# indicators.R -- "indicators" skill, scenario B
# Composite surveillance-performance and severity indicators from the cleaned,
# anonymised 2026-04-29 extract (complete through 2026-04-28).
# Input : data-scenario-B/processed/outbreak_data_2026-04-29_clean_anon.xlsx
# Output: outputs/descriptive/indicators/
#   - one CSV per indicator group (skill naming): severity_risk.csv,
#     population_rates.csv, delays.csv, completeness.csv,
#     surveillance_performance.csv
#   - indicators.csv  : tidy long table (indicator, level, stratum, value,
#     numerator, denominator, period)
#   - indicators_report.md : interpretation (serves as indicators_summary.md)
# Run   : Rscript scripts/descriptive/indicators.R   (from the repo root)

suppressPackageStartupMessages({
  library(readxl); library(dplyr); library(tidyr); library(readr)
})

root <- normalizePath(".")
infile <- file.path(root, "data-scenario-B/processed/outbreak_data_2026-04-29_clean_anon.xlsx")
outdir <- file.path(root, "outputs/descriptive/indicators")
dir.create(outdir, recursive = TRUE, showWarnings = FALSE)

EXTRACT_DATE <- as.Date("2026-04-29")
PERIOD <- "2026-03-02 to 2026-04-28"

ll   <- read_excel(infile, sheet = "linelist")
ct   <- read_excel(infile, sheet = "contacts")
vx   <- read_excel(infile, sheet = "vaccinations")
sero <- read_excel(infile, sheet = "serosurvey")
al   <- read_excel(infile, sheet = "alerts")
pop  <- read_excel(infile, sheet = "population")

date_cols <- grep("^date", names(ll), value = TRUE)
ll <- ll %>% mutate(across(all_of(date_cols), as.Date))
al <- al %>% mutate(date = as.Date(date))
ct <- ct %>% mutate(across(starts_with("date"), as.Date))

iso_week <- function(d) as.Date(cut(d, "week"))

ll <- ll %>% mutate(
  confirmed = case_type == "Confirmed case",
  notified  = case_type %in% c("Confirmed case", "Suspected case"),
  died      = !is.na(outcome) & outcome == "died",
  recovered = !is.na(outcome) & outcome == "recovered",
  admitted  = !is.na(date_admission) | !is.na(hospital),
  tested    = !is.na(date_test),
  vaccinated = !is.na(vaccination_status) & vaccination_status == "vaccinated",
  week_report = iso_week(date_reporting),
  d_onset_report = as.numeric(date_reporting - date_onset),
  d_onset_test   = as.numeric(date_test - date_onset),
  d_onset_adm    = as.numeric(date_admission - date_onset),
  d_report_test  = as.numeric(date_test - date_reporting)
)
pop_ward <- pop %>% group_by(ward) %>% summarise(population = sum(population), .groups = "drop")
pop_total <- sum(pop$population)

# ---- helpers ---------------------------------------------------------------
wilson <- function(x, n, conf = 0.95) {
  z <- qnorm(1 - (1 - conf) / 2); p <- x / n
  den <- 1 + z^2 / n
  ctr <- (p + z^2 / (2 * n)) / den
  hw  <- z * sqrt(p * (1 - p) / n + z^2 / (4 * n^2)) / den
  c(lo = max(0, ctr - hw), hi = min(1, ctr + hw))
}
prop_row <- function(indicator, level, stratum, x, n, period = PERIOD, scale = 100) {
  ci <- if (n > 0) wilson(x, n) else c(lo = NA, hi = NA)
  tibble(indicator, level, stratum = as.character(stratum),
         value = round(scale * x / n, 2), ci_lower = round(scale * ci["lo"], 2),
         ci_upper = round(scale * ci["hi"], 2), numerator = x, denominator = n,
         unit = ifelse(scale == 100, "%", paste0("per ", format(scale, big.mark = ","))),
         period)
}
rate_row <- function(indicator, level, stratum, x, n, period = PERIOD, scale = 1e5) {
  pt <- poisson.test(x)
  tibble(indicator, level, stratum = as.character(stratum),
         value = round(scale * x / n, 2),
         ci_lower = round(scale * pt$conf.int[1] / n, 2),
         ci_upper = round(scale * pt$conf.int[2] / n, 2),
         numerator = x, denominator = n,
         unit = paste0("per ", format(scale, big.mark = ",")), period)
}
delay_row <- function(indicator, level, stratum, d, period = PERIOD) {
  d <- d[!is.na(d)]
  if (!length(d)) return(tibble())
  q <- quantile(d, c(.5, .25, .75, .025, .975))
  tibble(indicator, level, stratum = as.character(stratum),
         value = q[1], ci_lower = q[2], ci_upper = q[3],  # IQR in ci columns
         p2.5 = q[4], p97.5 = q[5], numerator = NA_real_, denominator = length(d),
         unit = "days (median; ci_* = IQR)", period)
}

conf <- ll %>% filter(confirmed)

# ======================= 1. SEVERITY AND RISK ===============================
sev <- bind_rows(
  prop_row("CFR naive (confirmed)", "overall", "all",
           sum(conf$died), nrow(conf)),
  prop_row("CFR resolved (confirmed, died/(died+recovered))", "overall", "all",
           sum(conf$died), sum(conf$died) + sum(conf$recovered)),
  prop_row("CFR naive (notified: confirmed+suspected)", "overall", "all",
           sum(ll$died[ll$notified]), sum(ll$notified)),
  prop_row("Hospitalisation risk (confirmed)", "overall", "all",
           sum(conf$admitted), nrow(conf)),
  prop_row("Test positivity (confirmed / tested validated alerts)", "overall", "all",
           nrow(conf), sum(ll$tested)),
  prop_row("Secondary attack rate among listed contacts (was_case)", "overall", "all",
           sum(ct$was_case), nrow(ct)),
  prop_row("Seroprevalence (crude, serosurvey)", "overall", "all",
           sum(sero$result == "positive"), nrow(sero)),
  prop_row("Vaccinated among confirmed cases", "overall", "all",
           sum(conf$vaccinated), sum(!is.na(conf$vaccination_status))),
  prop_row("Population vaccination coverage (doses/pop, campaign from 2026-03-24)",
           "overall", "all", sum(vx$doses), pop_total)
)
# naive CFR by health zone
sev <- bind_rows(sev, conf %>% filter(!is.na(health_zone)) %>%
  group_by(health_zone) %>% summarise(x = sum(died), n = n(), .groups = "drop") %>%
  rowwise() %>%
  do(prop_row("CFR naive (confirmed)", "health_zone", .$health_zone, .$x, .$n)))
write_csv(sev, file.path(outdir, "severity_risk.csv"))

# ======================= 2. POPULATION RATES ================================
rates <- bind_rows(
  rate_row("Cumulative attack rate (confirmed)", "overall", "all", nrow(conf), pop_total),
  rate_row("Mortality rate (deaths among confirmed)", "overall", "all",
           sum(conf$died), pop_total),
  conf %>% filter(ward %in% pop_ward$ward) %>% count(ward) %>%
    left_join(pop_ward, by = "ward") %>% rowwise() %>%
    do(rate_row("Cumulative attack rate (confirmed)", "ward", .$ward, .$n, .$population)),
  al %>% group_by(ward) %>% summarise(x = sum(alerts), .groups = "drop") %>%
    left_join(pop_ward, by = "ward") %>% rowwise() %>%
    do(rate_row("Alerts per 10,000 population", "ward", .$ward, .$x, .$population,
                scale = 1e4))
)
write_csv(rates, file.path(outdir, "population_rates.csv"))

# ======================= 3. DELAYS (TIMELINESS) =============================
delays <- bind_rows(
  delay_row("Onset to reporting", "overall", "all", ll$d_onset_report),
  delay_row("Onset to test", "overall", "all", ll$d_onset_test),
  delay_row("Onset to admission", "overall", "all", ll$d_onset_adm),
  delay_row("Reporting to test", "overall", "all", ll$d_report_test),
  ll %>% filter(!is.na(health_zone)) %>% group_by(health_zone) %>%
    do(delay_row("Onset to reporting", "health_zone", .$health_zone[1], .$d_onset_report)) %>%
    ungroup(),
  ll %>% filter(!is.na(week_report)) %>% group_by(week_report) %>%
    do(delay_row("Onset to reporting", "week", format(.$week_report[1]), .$d_onset_report)) %>%
    ungroup() %>% arrange(stratum),
  ll %>% filter(!is.na(week_report)) %>% group_by(week_report) %>%
    do(delay_row("Onset to test", "week", format(.$week_report[1]), .$d_onset_test)) %>%
    ungroup() %>% arrange(stratum)
) %>% select(-any_of("week_report"))
write_csv(delays, file.path(outdir, "delays.csv"))

# ======================= 4. COMPLETENESS ====================================
key_cols <- c("sex", "age", "ward", "date_onset", "outcome")
miss_overall <- lapply(key_cols, function(cc)
  prop_row(paste0("Missing: ", cc), "overall", "all", sum(is.na(ll[[cc]])), nrow(ll))) %>%
  bind_rows()
# outcome among records old enough to be resolved (reported >=14 d before extract)
old <- ll %>% filter(!is.na(date_reporting),
                     date_reporting <= EXTRACT_DATE - 14, notified)
miss_overall <- bind_rows(miss_overall,
  prop_row("Missing: outcome among notified cases reported >=14 d before extract",
           "overall", "all", sum(is.na(old$outcome)), nrow(old)))
miss_hz <- lapply(key_cols, function(cc) {
  ll %>% filter(!is.na(health_zone)) %>% group_by(health_zone) %>%
    summarise(x = sum(is.na(.data[[cc]])), n = n(), .groups = "drop") %>% rowwise() %>%
    do(prop_row(paste0("Missing: ", cc), "health_zone", .$health_zone, .$x, .$n))
}) %>% bind_rows()
completeness <- bind_rows(miss_overall, miss_hz)
write_csv(completeness, file.path(outdir, "completeness.csv"))

# ======================= 5. SURVEILLANCE & RESPONSE PERFORMANCE =============
al <- al %>% mutate(week = iso_week(date))
casc_overall <- al %>% summarise(a = sum(alerts), i = sum(investigated), v = sum(validated))
casc_ward <- al %>% group_by(ward) %>%
  summarise(a = sum(alerts), i = sum(investigated), v = sum(validated), .groups = "drop")
casc_week <- al %>% group_by(week) %>%
  summarise(a = sum(alerts), i = sum(investigated), v = sum(validated), .groups = "drop")

perf <- bind_rows(
  prop_row("Alerts investigated", "overall", "all", casc_overall$i, casc_overall$a),
  prop_row("Investigated alerts validated", "overall", "all", casc_overall$v, casc_overall$i),
  casc_ward %>% rowwise() %>%
    do(prop_row("Alerts investigated", "ward", .$ward, .$i, .$a)),
  casc_ward %>% rowwise() %>%
    do(prop_row("Investigated alerts validated", "ward", .$ward, .$v, .$i)),
  casc_week %>% rowwise() %>%
    do(prop_row("Alerts investigated", "week", format(.$week), .$i, .$a)),
  casc_week %>% rowwise() %>%
    do(prop_row("Investigated alerts validated", "week", format(.$week), .$v, .$i))
)

# testing coverage: % of validated alerts with a test date (case_type != Suspected)
tc_overall <- prop_row("Validated alerts tested", "overall", "all",
                       sum(ll$tested), nrow(ll))
tc_ward <- ll %>% filter(!is.na(ward)) %>% group_by(ward) %>%
  summarise(x = sum(tested), n = n(), .groups = "drop") %>% rowwise() %>%
  do(prop_row("Validated alerts tested", "ward", .$ward, .$x, .$n))
tc_week <- ll %>% filter(!is.na(week_report)) %>% group_by(week_report) %>%
  summarise(x = sum(tested), n = n(), .groups = "drop") %>% rowwise() %>%
  do(prop_row("Validated alerts tested", "week", format(.$week_report), .$x, .$n))
perf <- bind_rows(perf, tc_overall, tc_ward, tc_week)

# contact tracing ------------------------------------------------------------
n_notified <- sum(ll$notified)
n_naming <- n_distinct(ct$from)
perf <- bind_rows(perf,
  tibble(indicator = "Contacts listed per notified case (confirmed+suspected)",
         level = "overall", stratum = "all",
         value = round(nrow(ct) / n_notified, 3), ci_lower = NA, ci_upper = NA,
         numerator = nrow(ct), denominator = n_notified, unit = "ratio", period = PERIOD),
  tibble(indicator = "Contacts listed per naming case (unique 'from')",
         level = "overall", stratum = "all",
         value = round(nrow(ct) / n_naming, 2), ci_lower = NA, ci_upper = NA,
         numerator = nrow(ct), denominator = n_naming, unit = "ratio", period = PERIOD),
  prop_row("Notified cases with >=1 listed contact", "overall", "all",
           sum(ll$case_name[ll$notified] %in% ct$from, na.rm = TRUE), n_notified),
  ct %>% count(status) %>% rowwise() %>%
    do(prop_row("Contact follow-up status", "status", .$status, .$n, nrow(ct)))
)
# % of confirmed cases previously listed as contacts
conf_named <- conf %>% filter(!is.na(case_name))
in_contacts <- conf_named$case_name %in% ct$to
# stricter: listed with first contact on/before the case's onset
ct_first <- ct %>% filter(!is.na(date_first_contact)) %>%
  group_by(to) %>% summarise(first_listed = min(date_first_contact), .groups = "drop")
strict <- conf_named %>% left_join(ct_first, by = c("case_name" = "to")) %>%
  mutate(prior = !is.na(first_listed) & !is.na(date_onset) & first_listed <= date_onset)
perf <- bind_rows(perf,
  prop_row("Confirmed cases appearing in contact list ('to' match, any time)",
           "overall", "all", sum(in_contacts), nrow(conf_named)),
  prop_row("Confirmed cases listed as contact on/before own onset",
           "overall", "all", sum(strict$prior), nrow(conf_named)),
  prop_row("Listed contacts who became cases (was_case)", "overall", "all",
           sum(ct$was_case), nrow(ct)))
write_csv(perf, file.path(outdir, "surveillance_performance.csv"))

# ======================= TIDY indicators.csv ================================
tidy <- bind_rows(
  sev %>% mutate(group = "severity_risk"),
  rates %>% mutate(group = "population_rates"),
  delays %>% mutate(group = "delays"),
  completeness %>% mutate(group = "completeness"),
  perf %>% mutate(group = "surveillance_performance")
) %>%
  select(indicator, level, stratum, value, numerator, denominator, period,
         unit, ci_lower, ci_upper, group)
write_csv(tidy, file.path(outdir, "indicators.csv"))

# sanity checks ---------------------------------------------------------------
stopifnot(all(tidy$value[tidy$unit == "%"] >= 0 & tidy$value[tidy$unit == "%"] <= 100,
              na.rm = TRUE))
ci_ok <- with(tidy %>% filter(!is.na(ci_lower), unit == "%"),
              all(ci_lower <= value + 1e-6 & value <= ci_upper + 1e-6))
stopifnot(ci_ok)
stopifnot(sum(ll$d_onset_report < 0, na.rm = TRUE) == 0)

cat(sprintf("indicators.R done: %d indicator rows -> %s\n", nrow(tidy), outdir))
