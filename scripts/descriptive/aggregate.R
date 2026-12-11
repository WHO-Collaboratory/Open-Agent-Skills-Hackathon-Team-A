#!/usr/bin/env Rscript
# aggregate.R -- "aggregate" skill, scenario B
# Aggregates the cleaned, anonymised 2026-04-29 extract into summary tables.
# Input : data-scenario-B/processed/outbreak_data_2026-04-29_clean_anon.xlsx
# Output: outputs/descriptive/aggregate/*.csv + one .png per table
# Run   : Rscript scripts/descriptive/aggregate.R   (from the repo root)

suppressPackageStartupMessages({
  library(readxl); library(dplyr); library(tidyr); library(ggplot2); library(readr)
})

root <- normalizePath(".")
infile <- file.path(root, "data-scenario-B/processed/outbreak_data_2026-04-29_clean_anon.xlsx")
outdir <- file.path(root, "outputs/descriptive/aggregate")
dir.create(outdir, recursive = TRUE, showWarnings = FALSE)
stopifnot(file.exists(infile))

EXTRACT_DATE <- as.Date("2026-04-29")   # data complete through 2026-04-28

ll   <- read_excel(infile, sheet = "linelist")
ct   <- read_excel(infile, sheet = "contacts")
vx   <- read_excel(infile, sheet = "vaccinations")
sero <- read_excel(infile, sheet = "serosurvey")
al   <- read_excel(infile, sheet = "alerts")
fac  <- read_excel(infile, sheet = "facilities")
pop  <- read_excel(infile, sheet = "population")

date_cols <- grep("^date", names(ll), value = TRUE)
ll <- ll %>% mutate(across(all_of(date_cols), as.Date))
al <- al %>% mutate(date = as.Date(date))
vx <- vx %>% mutate(date = as.Date(date))

# population age groups: 0-4, 5-14, 15-64, 65+
age_breaks <- c(-Inf, 4, 14, 64, Inf)
age_labels <- c("0-4", "5-14", "15-64", "65+")
ll <- ll %>% mutate(
  age_group = cut(age, breaks = age_breaks, labels = age_labels),
  week = as.Date(cut(coalesce(date_onset, date_reporting), "week")),  # ISO week start (Mon)
  confirmed = case_type == "Confirmed case",
  died = !is.na(outcome) & outcome == "died",
  admitted = !is.na(date_admission) | !is.na(hospital)
)
conf <- ll %>% filter(confirmed)

save_tbl <- function(df, name) write_csv(df, file.path(outdir, paste0(name, ".csv")))
save_plot <- function(p, name, w = 8, h = 5)
  ggsave(file.path(outdir, paste0(name, ".png")), p, width = w, height = h, dpi = 150)

pop_ward <- pop %>% group_by(ward) %>% summarise(population = sum(population), .groups = "drop")
pop_age  <- pop %>% group_by(age_group) %>% summarise(population = sum(population), .groups = "drop")
pop_total <- sum(pop$population)

## 1. linelist: case_type totals -------------------------------------------
t1 <- ll %>% count(case_type, name = "n") %>%
  mutate(proportion = round(n / sum(n), 4)) %>% arrange(desc(n))
save_tbl(t1, "linelist_case_type_totals")
save_plot(ggplot(t1, aes(reorder(case_type, n), n)) + geom_col(fill = "steelblue") +
  coord_flip() + labs(x = NULL, y = "validated alerts", title = "Validated alerts by classification") +
  theme_minimal(), "linelist_case_type_totals")

## 2. confirmed cases & deaths by age group x sex, attack rates ------------
t2 <- conf %>% filter(!is.na(age_group)) %>%
  group_by(age_group, sex) %>%
  summarise(cases = n(), deaths = sum(died), .groups = "drop") %>%
  filter(!is.na(sex)) %>%
  left_join(pop_age, by = "age_group") %>%
  mutate(
    population_half = population / 2,  # population sheet has no sex split; assumes 50/50
    attack_rate_per_10k = round(cases / population_half * 1e4, 2),
    death_rate_per_10k = round(deaths / population_half * 1e4, 3)
  )
save_tbl(t2, "linelist_confirmed_cases_deaths_by_age_sex")
t2b <- conf %>% filter(!is.na(age_group)) %>%
  group_by(age_group) %>% summarise(cases = n(), deaths = sum(died), .groups = "drop") %>%
  left_join(pop_age, by = "age_group") %>%
  mutate(attack_rate_per_10k = round(cases / population * 1e4, 2),
         death_rate_per_10k  = round(deaths / population * 1e4, 3))
save_tbl(t2b, "linelist_confirmed_attack_rate_by_age")
save_plot(ggplot(t2b, aes(age_group, attack_rate_per_10k)) + geom_col(fill = "firebrick") +
  labs(x = "age group", y = "confirmed cases / 10,000 pop",
       title = "Cumulative attack rate by age group (confirmed)") + theme_minimal(),
  "linelist_confirmed_attack_rate_by_age")

## 3. age-sex pyramid (confirmed) ------------------------------------------
t3 <- conf %>% filter(!is.na(age_group), sex %in% c("F", "M")) %>%
  count(age_group, sex, name = "cases") %>%
  mutate(pyramid_count = ifelse(sex == "M", -cases, cases))
save_tbl(t3, "linelist_confirmed_age_sex_pyramid")
save_plot(ggplot(t3, aes(age_group, pyramid_count, fill = sex)) +
  geom_col() + coord_flip() +
  scale_y_continuous(labels = abs) +
  labs(x = "age group", y = "confirmed cases (M left / F right)",
       title = "Age-sex pyramid, confirmed cases") + theme_minimal(),
  "linelist_confirmed_age_sex_pyramid")

## 4. outcome breakdown by case_type ---------------------------------------
t4 <- ll %>%
  mutate(outcome = ifelse(is.na(outcome), "pending (blank)", outcome)) %>%
  count(case_type, outcome, name = "n") %>%
  group_by(case_type) %>% mutate(proportion = round(n / sum(n), 4)) %>% ungroup()
save_tbl(t4, "linelist_outcome_by_case_type")
save_plot(ggplot(t4, aes(case_type, n, fill = outcome)) + geom_col(position = "fill") +
  labs(x = NULL, y = "proportion", title = "Outcome breakdown by classification") +
  theme_minimal(), "linelist_outcome_by_case_type")

## 5. hospital admissions by hospital, with bed counts ----------------------
t5 <- ll %>% filter(admitted, !is.na(hospital)) %>%
  group_by(hospital) %>%
  summarise(admissions = n(),
            confirmed_admissions = sum(confirmed),
            deaths_among_admitted = sum(died), .groups = "drop") %>%
  full_join(fac %>% select(hospital, ward, type, beds), by = "hospital") %>%
  mutate(across(c(admissions, confirmed_admissions, deaths_among_admitted),
                ~replace_na(.x, 0L)),
         cumulative_admissions_per_bed = round(admissions / beds, 2)) %>%
  arrange(desc(admissions))
save_tbl(t5, "linelist_admissions_by_hospital")
save_plot(ggplot(t5 %>% slice_head(n = 15),
  aes(reorder(hospital, admissions), admissions, fill = type)) +
  geom_col() + coord_flip() +
  labs(x = NULL, y = "cumulative admissions", title = "Admissions by hospital (top 15)") +
  theme_minimal(), "linelist_admissions_by_hospital")

## 6. weekly epicurve by case_type (time) -----------------------------------
t6 <- ll %>% filter(!is.na(week)) %>%
  count(week, case_type, name = "n") %>% arrange(week)
save_tbl(t6, "linelist_weekly_cases_by_case_type")
save_plot(ggplot(t6, aes(week, n, fill = case_type)) + geom_col() +
  labs(x = "week (onset date; reporting date if missing)", y = "validated alerts",
       title = "Weekly epicurve by classification") + theme_minimal(),
  "linelist_weekly_cases_by_case_type")

## 7. weekly confirmed cases by health zone (time x place) ------------------
t7 <- conf %>% filter(!is.na(week), !is.na(health_zone)) %>%
  count(week, health_zone, name = "confirmed_cases") %>% arrange(week)
save_tbl(t7, "linelist_weekly_confirmed_by_health_zone")
save_plot(ggplot(t7, aes(week, confirmed_cases, colour = health_zone)) +
  geom_line(linewidth = 0.8) +
  labs(x = "week of onset", y = "confirmed cases",
       title = "Weekly confirmed cases by health zone") + theme_minimal(),
  "linelist_weekly_confirmed_by_health_zone")

## 8. confirmed cases, deaths and attack rate by ward (place) ---------------
t8 <- conf %>% filter(!is.na(ward)) %>%
  group_by(health_zone, ward) %>%
  summarise(confirmed_cases = n(), deaths = sum(died), .groups = "drop") %>%
  left_join(pop_ward, by = "ward") %>%
  mutate(attack_rate_per_10k = round(confirmed_cases / population * 1e4, 2)) %>%
  arrange(desc(attack_rate_per_10k))
save_tbl(t8, "linelist_confirmed_by_ward_attack_rate")
save_plot(ggplot(t8, aes(reorder(ward, attack_rate_per_10k), attack_rate_per_10k,
  fill = health_zone)) + geom_col() + coord_flip() +
  labs(x = NULL, y = "confirmed cases / 10,000 pop",
       title = "Cumulative attack rate by ward (confirmed)") + theme_minimal(),
  "linelist_confirmed_by_ward_attack_rate", h = 7)

## 9. contacts: status by health zone ---------------------------------------
t9 <- ct %>% count(health_zone, status, name = "contacts") %>%
  group_by(health_zone) %>% mutate(proportion = round(contacts / sum(contacts), 4)) %>%
  ungroup()
save_tbl(t9, "contacts_status_by_health_zone")
save_plot(ggplot(t9, aes(health_zone, contacts, fill = status)) + geom_col(position = "fill") +
  labs(x = NULL, y = "proportion of contacts", title = "Contact follow-up status by health zone") +
  theme_minimal(), "contacts_status_by_health_zone")

## 10. vaccinations: doses and coverage by ward ------------------------------
t10 <- vx %>% group_by(health_zone, ward) %>%
  summarise(doses = sum(doses), first_dose_day = min(date[doses > 0], na.rm = TRUE),
            .groups = "drop") %>%
  left_join(pop_ward, by = "ward") %>%
  mutate(coverage_per_100 = round(doses / population * 100, 1)) %>%
  arrange(desc(coverage_per_100))
save_tbl(t10, "vaccinations_doses_coverage_by_ward")
save_plot(ggplot(t10, aes(reorder(ward, coverage_per_100), coverage_per_100,
  fill = health_zone)) + geom_col() + coord_flip() +
  labs(x = NULL, y = "doses per 100 population",
       title = "Reactive vaccination coverage by ward (from 2026-03-24)") + theme_minimal(),
  "vaccinations_doses_coverage_by_ward", h = 7)

## 11. serosurvey: positivity by health zone ---------------------------------
t11 <- sero %>%
  group_by(health_zone) %>%
  summarise(n = n(), positive = sum(result == "positive"),
            pct_positive = round(100 * positive / n, 1), .groups = "drop")
t11 <- bind_rows(t11, sero %>% summarise(health_zone = "TOTAL", n = n(),
  positive = sum(result == "positive"), pct_positive = round(100 * positive / n(), 1)))
save_tbl(t11, "serosurvey_positivity_by_health_zone")
save_plot(ggplot(t11 %>% filter(health_zone != "TOTAL"),
  aes(health_zone, pct_positive)) + geom_col(fill = "darkgreen") +
  labs(x = NULL, y = "% seropositive", title = "Serosurvey positivity by health zone (n=542)") +
  theme_minimal(), "serosurvey_positivity_by_health_zone")

## 12. alerts: weekly cascade ------------------------------------------------
t12 <- al %>% mutate(week = as.Date(cut(date, "week"))) %>%
  group_by(week) %>%
  summarise(alerts = sum(alerts), investigated = sum(investigated),
            validated = sum(validated), .groups = "drop") %>%
  mutate(pct_investigated = round(100 * investigated / alerts, 1),
         pct_validated_of_investigated = round(100 * validated / investigated, 1))
save_tbl(t12, "alerts_weekly_cascade")
save_plot(t12 %>% pivot_longer(c(alerts, investigated, validated)) %>%
  ggplot(aes(week, value, colour = name)) + geom_line(linewidth = 0.8) +
  labs(x = "week", y = "count", colour = NULL, title = "Weekly alert cascade") +
  theme_minimal(), "alerts_weekly_cascade")

## 13. facilities: beds by ward and type -------------------------------------
t13 <- fac %>% group_by(ward, type) %>%
  summarise(hospitals = n(), beds = sum(beds), .groups = "drop") %>% arrange(desc(beds))
save_tbl(t13, "facilities_beds_by_ward_type")
save_plot(ggplot(t13, aes(reorder(ward, beds), beds, fill = type)) + geom_col() +
  coord_flip() + labs(x = NULL, y = "beds", title = "Hospital beds by ward and type") +
  theme_minimal(), "facilities_beds_by_ward_type", h = 7)

## checks --------------------------------------------------------------------
stopifnot(sum(t1$n) == nrow(ll))
stopifnot(sum(t8$confirmed_cases) == sum(conf$ward %in% pop_ward$ward))
stopifnot(all(t2b$attack_rate_per_10k >= 0))
stopifnot(max(ll$date_reporting, na.rm = TRUE) < EXTRACT_DATE)
neg_delay <- sum(ll$date_reporting < ll$date_onset, na.rm = TRUE)

cat(sprintf(
  "aggregate.R done. %d tables written to %s\nlinelist rows: %d | confirmed: %d | deaths (all): %d\nalerts sheet validated total: %d (vs %d linelist rows -- discrepancy noted)\nnegative onset->report delays: %d\nduplicated linelist ids: %d (row-level counts used)\n",
  13, outdir, nrow(ll), nrow(conf), sum(ll$died), sum(al$validated), nrow(ll),
  neg_delay, sum(duplicated(ll$id))))
