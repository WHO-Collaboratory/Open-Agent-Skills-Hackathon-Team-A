# Composite outbreak indicators (indicators skill).
# Case set for risks: confirmed cases (suspected excluded from numerators,
# reported separately). Run from project root.
suppressPackageStartupMessages({
  library(dplyr); library(tidyr); library(readr); library(readxl)
})
clean <- "data-scenario-A/cleaned/outbreak_data_2027-01-09_clean.xlsx"
out <- "outputs/indicators"; dir.create(out, recursive = TRUE, showWarnings = FALSE)

ll <- read_excel(clean, "Linelist") %>%
  mutate(across(starts_with("date_"), as.Date),
         age = suppressWarnings(as.numeric(age)))
ct <- read_excel(clean, "Contacts") %>%
  mutate(across(starts_with("date_"), as.Date))
se <- read_excel(clean, "Serosurvey")
al <- read_excel(clean, "Alerts") %>%
  mutate(across(c(alerts, investigated, validated), as.numeric))
pop <- read_excel(clean, "Population") %>%
  mutate(population = as.numeric(population))
POP <- sum(pop$population)

wilson <- function(x, n) {
  if (n == 0) return(c(NA, NA, NA))
  p <- x/n; z <- 1.96
  d <- 1 + z^2/n; c0 <- (p + z^2/(2*n))/d; hw <- z*sqrt(p*(1-p)/n + z^2/(4*n^2))/d
  c(p, max(0, c0-hw), min(1, c0+hw))
}
poisci <- function(x, pt, scale = 1e5) {
  lo <- if (x == 0) 0 else qchisq(.025, 2*x)/2
  hi <- qchisq(.975, 2*(x+1))/2
  c(x/pt, lo/pt, hi/pt) * scale
}
qrow <- function(d) {
  d <- d[!is.na(d)]
  tibble(n = length(d), median = median(d),
         q25 = quantile(d, .25), q75 = quantile(d, .75),
         p2.5 = quantile(d, .025), p97.5 = quantile(d, .975),
         n_negative = sum(d < 0))
}

conf <- ll %>% filter(classification == "confirmed")
tested <- ll %>% filter(classification %in% c("confirmed", "not_a_case"))

# ---- severity & risk ----
risks <- list()
addr <- function(name, strata, x, n) {
  w <- wilson(x, n)
  risks[[length(risks)+1]] <<- tibble(indicator = name, strata = strata,
    numerator = x, denominator = n, estimate = round(w[1], 4),
    ci_low = round(w[2], 4), ci_high = round(w[3], 4))
}
addr("case_fatality_risk_naive", "confirmed, all", sum(conf$outcome == "died", na.rm = TRUE), nrow(conf))
res <- conf %>% filter(!is.na(outcome))
addr("case_fatality_risk_resolved", "confirmed, known outcome", sum(res$outcome == "died"), nrow(res))
addr("hospitalisation_risk", "confirmed, all", sum(!is.na(conf$date_of_admission)), nrow(conf))
addr("test_positivity", "tested (confirmed+not_a_case)", nrow(conf), nrow(tested))
addr("secondary_attack_rate_contacts", "all contacts", sum(ct$became_case == "true", na.rm = TRUE), nrow(ct))
x_pos <- sum(se$result == "positive"); n_se <- nrow(se)
addr("seroprevalence_raw", "all sampled contacts", x_pos, n_se)
sens <- .927; spec <- .985
rg <- function(p) max(0, min(1, (p + spec - 1) / (sens + spec - 1)))
w <- wilson(x_pos, n_se)
risks[[length(risks)+1]] <- tibble(indicator = "seroprevalence_rogan_gladen",
  strata = "all sampled contacts; sens 92.7%, spec 98.5%", numerator = x_pos,
  denominator = n_se, estimate = round(rg(w[1]), 4),
  ci_low = round(rg(w[2]), 4), ci_high = round(rg(w[3]), 4))
for (sc in sort(unique(conf$sub_county))) {
  d <- conf %>% filter(sub_county == sc)
  addr("case_fatality_risk_naive", paste0("confirmed, ", sc),
       sum(d$outcome == "died", na.rm = TRUE), nrow(d))
}
risks <- bind_rows(risks)
write_csv(risks, file.path(out, "severity_risk.csv"))

# ---- population rates ----
rates <- bind_rows(
  tibble(indicator = "cumulative_attack_rate_per_100k", strata = "study area",
         numerator = nrow(conf), denominator = POP) %>%
    bind_cols(setNames(as_tibble(t(round(poisci(nrow(conf), POP), 1))),
                       c("estimate","ci_low","ci_high"))),
  tibble(indicator = "mortality_rate_per_100k", strata = "study area",
         numerator = sum(conf$outcome=="died", na.rm=TRUE), denominator = POP) %>%
    bind_cols(setNames(as_tibble(t(round(poisci(sum(conf$outcome=="died", na.rm=TRUE), POP), 1))),
                       c("estimate","ci_low","ci_high"))))
pr <- pop %>% group_by(sub_county) %>% summarise(population = sum(population))
for (sc in pr$sub_county) {
  x <- sum(conf$sub_county == sc, na.rm = TRUE); p <- pr$population[pr$sub_county == sc]
  rates <- bind_rows(rates, tibble(indicator = "cumulative_attack_rate_per_100k",
    strata = sc, numerator = x, denominator = p) %>%
    bind_cols(setNames(as_tibble(t(round(poisci(x, p), 1))),
                       c("estimate","ci_low","ci_high"))))
}
write_csv(rates, file.path(out, "population_rates.csv"))

# ---- delays ----
ndays <- function(a, b) as.numeric(b - a)
dl <- list()
addd <- function(name, d) dl[[length(dl)+1]] <<- bind_cols(tibble(indicator = name), qrow(d))
addd("onset_to_notification", ndays(conf$date_of_onset, conf$date_of_notification))
addd("onset_to_test", ndays(conf$date_of_onset, conf$date_of_test))
addd("onset_to_admission", ndays(conf$date_of_onset, conf$date_of_admission))
died <- conf %>% filter(outcome == "died")
recv <- conf %>% filter(outcome == "recovered")
addd("onset_to_death", ndays(died$date_of_onset, died$date_of_outcome))
addd("onset_to_recovery", ndays(recv$date_of_onset, recv$date_of_outcome))
addd("notification_to_test", ndays(conf$date_of_notification, conf$date_of_test))
addd("admission_to_death", ndays(died$date_of_admission, died$date_of_outcome))
addd("admission_to_discharge", ndays(recv$date_of_admission, recv$date_of_outcome))
expw <- conf %>% filter(!is.na(date_of_first_contact), !is.na(date_of_last_contact))
mid <- expw$date_of_first_contact + floor((expw$date_of_last_contact - expw$date_of_first_contact)/2)
addd("incubation_midpoint_exposure_to_onset", ndays(mid, expw$date_of_onset))
addd("last_exposure_to_contact_traced", ndays(ct$date_of_last_contact, ct$date_traced))
ctj <- ct %>% left_join(ll %>% select(name, date_of_notification) %>%
                          distinct(name, .keep_all = TRUE),
                        by = c(case_name = "name"))
addd("case_notification_to_contact_traced", ndays(ctj$date_of_notification, ctj$date_traced))
delays <- bind_rows(dl)
write_csv(delays, file.path(out, "delays.csv"))

# ---- surveillance & response ----
sv <- list()
adds <- function(name, strata, x, n) {
  w <- wilson(x, n)
  sv[[length(sv)+1]] <<- tibble(indicator = name, strata = strata, numerator = x,
    denominator = n, estimate = round(w[1], 4), ci_low = round(w[2], 4),
    ci_high = round(w[3], 4))
}
adds("pct_alerts_investigated", "all", sum(al$investigated), sum(al$alerts))
adds("pct_investigated_validated", "all", sum(al$validated), sum(al$investigated))
adds("pct_contacts_traced", "all", sum(!is.na(ct$date_traced)), nrow(ct))
adds("pct_contacts_lost_to_followup", "all", sum(ct$status == "lost_to_followup", na.rm = TRUE), nrow(ct))
new_cases <- conf %>% filter(!is.na(name))
adds("pct_cases_already_on_contact_list", "confirmed with name",
     sum(tolower(trimws(new_cases$name)) %in% tolower(trimws(ct$contact_name))),
     nrow(new_cases))
sv <- bind_rows(sv)
alert_rate <- tibble(indicator = "alerts_per_10k_population", strata = "study area",
  numerator = sum(al$alerts), denominator = POP) %>%
  bind_cols(setNames(as_tibble(t(round(poisci(sum(al$alerts), POP, 1e4), 2))),
                     c("estimate","ci_low","ci_high")))
sv <- bind_rows(sv, alert_rate)
write_csv(sv, file.path(out, "surveillance_response.csv"))

cat("severity/risk:\n"); print(as.data.frame(risks %>% filter(!grepl(", [A-Z]", strata))))
cat("\nrates:\n"); print(as.data.frame(rates))
cat("\ndelays:\n"); print(as.data.frame(delays))
cat("\nsurveillance:\n"); print(as.data.frame(sv))
