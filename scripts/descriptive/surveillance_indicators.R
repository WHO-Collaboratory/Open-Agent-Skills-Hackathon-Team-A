# surveillance-indicators: system performance measures (reads C5 + C3).
# Run from the project root: Rscript scripts/descriptive/surveillance_indicators.R
# Definitions adopted (user delegated defaults, 2026-12-11): tested =
# classification in {confirmed, not_a_case}; cases = confirmed + suspected;
# tracing-coverage via name linkage (names used for matching only, never
# written out); months by onset; tracing era from 2026-12-02.
suppressPackageStartupMessages({
  library(dplyr); library(tidyr); library(readr); library(readxl); library(lubridate)
})

c3 <- "data-scenario-A/processed/outbreak_data_2027-01-09_clean_20261211_113312.xlsx"
odir <- "outputs/descriptive/indicators"; dir.create(odir, recursive = TRUE, showWarnings = FALSE)

ll  <- read_excel(c3, sheet = "Linelist") |>
  mutate(across(c(onset_date, date_notified, date_test, admission_date, outcome_date), as.Date))
cts <- read_excel(c3, sheet = "Contacts") |>
  mutate(across(c(first_contact, last_contact, date_traced), as.Date))
place_long <- read_csv("outputs/descriptive/place/spatial_counts_long.csv", show_col_types = FALSE)

cases <- ll |> filter(classification %in% c("confirmed", "suspected"))

wilson <- function(x, n) { # Wilson 95% CI
  z <- 1.96; p <- x/n; d <- 1 + z^2/n
  c <- (p + z^2/(2*n))/d; h <- z*sqrt(p*(1-p)/n + z^2/(4*n^2))/d
  tibble(estimate = round(p, 3), ci_low = round(pmax(0, c - h), 3), ci_high = round(pmin(1, c + h), 3))
}
row_prop <- function(ind, strata, x, n) bind_cols(
  tibble(indicator = ind, strata = strata, numerator = x, denominator = n),
  wilson(x, n), tibble(ci_method = "wilson"))
row_delay <- function(ind, strata, d) {
  d <- d[!is.na(d)]
  tibble(indicator = ind, strata = strata, numerator = NA, denominator = length(d),
         estimate = median(as.numeric(d)), ci_low = quantile(as.numeric(d), .25),
         ci_high = quantile(as.numeric(d), .75), ci_method = "median_IQR")
}

# ---- timeliness (crude; estimate-delays owns fitted distributions) --------
cases <- cases |> mutate(month = format(onset_date, "%Y-%m"),
                         d_notif = as.numeric(date_notified - onset_date),
                         d_test  = as.numeric(date_test - onset_date),
                         d_adm   = as.numeric(admission_date - onset_date))
neg_notif <- sum(cases$d_notif < 0, na.rm = TRUE)
timeliness <- bind_rows(
  row_delay("onset_to_notification_days", "overall", cases$d_notif),
  row_delay("onset_to_test_days", "overall", cases$d_test),
  row_delay("onset_to_admission_days", "overall", cases$d_adm),
  cases |> filter(!is.na(month)) |> group_by(month) |> group_map(~row_delay("onset_to_notification_days", .y$month, .x$d_notif)) |> bind_rows(),
  cases |> filter(!is.na(month)) |> group_by(month) |> group_map(~row_delay("onset_to_test_days", .y$month, .x$d_test)) |> bind_rows())
write_csv(timeliness, file.path(odir, "timeliness.csv"))

# ---- completeness ----------------------------------------------------------
n_cases <- nrow(cases)
completeness <- bind_rows(
  row_prop("field_complete_onset_date", "cases", sum(!is.na(cases$onset_date)), n_cases),
  row_prop("field_complete_date_notified", "cases", sum(!is.na(cases$date_notified)), n_cases),
  row_prop("field_complete_age", "cases", sum(!is.na(cases$age_years)), n_cases),
  row_prop("field_complete_sex", "cases", sum(!(is.na(cases$sex) | cases$sex == "Missing")), n_cases),
  row_prop("field_complete_sub_county", "cases", sum(!(is.na(cases$sub_county) | cases$sub_county == "Missing")), n_cases),
  row_prop("field_complete_outcome_among_closed", "cases>=30d old",
           {cc <- cases |> filter(onset_date <= as.Date("2026-12-09")); sum(!is.na(cc$outcome))},
           nrow(cases |> filter(onset_date <= as.Date("2026-12-09")))))
# detection: new cases already on a contact list (by name linkage; names not written)
norm <- function(x) trimws(tolower(x))
on_list <- cases |> filter(!is.na(name)) |>
  mutate(on_contact_list = norm(name) %in% norm(cts$contact_name),
         era = ifelse(onset_date >= as.Date("2026-12-02"), "tracing_era", "pre_tracing"))
completeness <- bind_rows(completeness,
  row_prop("cases_already_on_contact_list", "overall", sum(on_list$on_contact_list), nrow(on_list)),
  on_list |> filter(!is.na(era)) |> group_by(era) |> group_map(~row_prop("cases_already_on_contact_list", .y$era, sum(.x$on_contact_list), nrow(.x))) |> bind_rows())
write_csv(completeness, file.path(odir, "completeness.csv"))

# ---- coverage by area (from C5, not recomputed) ----------------------------
gv <- function(ds, ind, area) place_long |> filter(dataset == ds, indicator == ind, area == !!area) |> pull(value)
areas <- setdiff(unique(place_long$area), "Ante District (total)")
pop <- read_csv("outputs/descriptive/place/linelist_counts_by_sub_county.csv", show_col_types = FALSE) |>
  select(sub_county, population) |> filter(sub_county != "Ante District (total)")
coverage <- bind_rows(lapply(c(areas, "Ante District (total)"), function(a) {
  raised <- gv("alerts", "raised", a); inv <- gv("alerts", "investigated", a); val <- gv("alerts", "validated", a)
  rec <- gv("linelist", "records", a); conf <- gv("linelist", "confirmed", a)
  nac <- gv("linelist", "not_a_case", a); susp <- gv("linelist", "suspected", a)
  p <- if (a == "Ante District (total)") sum(pop$population, na.rm = TRUE) else pop$population[pop$sub_county == a]
  pt <- poisson.test(round(raised)); rate <- 1e4 * raised / p
  bind_rows(
    row_prop("alerts_investigated", a, inv, raised),
    row_prop("alerts_validated_of_investigated", a, val, inv),
    row_prop("testing_coverage", a, conf + nac, rec),
    row_prop("test_positivity", a, conf, conf + nac),
    tibble(indicator = "alerts_per_10k_pop", strata = a, numerator = raised, denominator = p,
           estimate = round(rate, 1), ci_low = round(1e4 * pt$conf.int[1] / p, 1),
           ci_high = round(1e4 * pt$conf.int[2] / p, 1), ci_method = "exact_poisson"))
}))
write_csv(coverage, file.path(odir, "coverage_by_area.csv"))

# ---- response performance --------------------------------------------------
cts2 <- cts |> mutate(status = coalesce(status, "Missing"))
named <- nrow(cts2); traced <- sum(!is.na(cts2$date_traced))
# tracing delay: case notification -> contact traced (link by naming case)
notif_by_name <- ll |> filter(!is.na(name), !is.na(date_notified)) |> mutate(k = norm(name)) |>
  group_by(k) |> summarise(date_notified = min(date_notified), .groups = "drop")
trc <- cts2 |> filter(!is.na(date_traced)) |> mutate(k = norm(case_name)) |>
  left_join(notif_by_name, by = "k") |>
  mutate(d_trace = as.numeric(date_traced - date_notified),
         d_exp   = as.numeric(date_traced - last_contact))
neg_trace <- sum(trc$d_trace < 0, na.rm = TRUE)
# tracing coverage: cases (onset >= 2026-12-02) with >=1 contact listed
cov_cases <- cases |> filter(!is.na(name), onset_date >= as.Date("2026-12-02")) |>
  mutate(has_contact = norm(name) %in% norm(cts2$case_name))
sar <- sum(cts2$became_case %in% TRUE)
response <- bind_rows(
  row_prop("contacts_traced", "overall", traced, named),
  cts2 |> mutate(era = ifelse(first_contact >= as.Date("2026-12-02"), "tracing_era", "pre_tracing")) |>
    filter(!is.na(era)) |> group_by(era) |>
    group_map(~row_prop("contacts_traced", .y$era, sum(!is.na(.x$date_traced)), nrow(.x))) |> bind_rows(),
  row_prop("contacts_lost_to_followup", "overall", sum(cts2$status == "lost_to_followup"), named),
  row_prop("tracing_coverage_cases_with_contacts", "onset>=2026-12-02", sum(cov_cases$has_contact), nrow(cov_cases)),
  row_prop("secondary_attack_rate_among_contacts", "all contacts", sar, named),
  row_delay("notification_to_traced_days", "traced contacts", trc$d_trace),
  row_delay("last_exposure_to_traced_days", "traced contacts", trc$d_exp))
write_csv(response, file.path(odir, "response_performance.csv"))

# ---- composites ------------------------------------------------------------
recent <- on_list |> filter(onset_date >= as.Date("2026-12-26"))
composite <- bind_rows(
  row_prop("recent_cases_from_known_contacts_14d", "onset 2026-12-26..2027-01-08",
           sum(recent$on_contact_list), nrow(recent)),
  tibble(indicator = "detection_to_response_days", strata = "median onset->notif + notif->traced",
         numerator = NA, denominator = NA,
         estimate = median(cases$d_notif, na.rm = TRUE) + median(trc$d_trace, na.rm = TRUE),
         ci_low = NA, ci_high = NA, ci_method = "sum_of_medians"))
write_csv(composite, file.path(odir, "composite_indicators.csv"))

cat("negative onset->notif delays:", neg_notif, "| negative notif->trace delays:", neg_trace, "\n")
cat("headline: notif median", median(cases$d_notif, na.rm = TRUE),
    "| traced", traced, "/", named,
    "| tracing coverage", sum(cov_cases$has_contact), "/", nrow(cov_cases),
    "| on-list overall", sum(on_list$on_contact_list), "/", nrow(on_list), "\n")
cat("indicators written to", odir, "\n")
