# Temporal date series from the cleaned linelist (temporal-date-series skill).
# Case = classification 'confirmed' (suspected reported separately).
# Date = date_of_onset for epi curves; notification series also produced
# for reporting-delay / nowcasting work. Zero-filled via incidence2.
suppressPackageStartupMessages({
  library(readxl); library(dplyr); library(tidyr); library(readr)
  library(incidence2); library(lubridate)
})

ll <- read_excel("data-scenario-A/cleaned/outbreak_data_2027-01-09_clean.xlsx",
                 sheet = "Linelist")
extract_date <- as.Date("2027-01-09")
end_bound <- extract_date - 1

ll <- ll %>%
  mutate(across(starts_with("date_"), ~ as.Date(.x)),
         age = suppressWarnings(as.numeric(age)),
         age_group = cut(age, c(0, 5, 15, 65, Inf),
                         labels = c("0-4", "5-14", "15-64", "65+"),
                         right = FALSE),
         age_group = forcats::fct_na_value_to_level(age_group, "Missing"),
         sex = replace_na(sex, "Missing"),
         sub_county = replace_na(sub_county, "Missing"))

n_total <- nrow(ll)
cases <- ll %>% filter(classification == "confirmed")
n_conf <- nrow(cases)
n_susp <- sum(ll$classification == "suspected", na.rm = TRUE)
n_missing_onset <- sum(is.na(cases$date_of_onset))
cases_d <- cases %>% filter(!is.na(date_of_onset))

dir.create("outputs/descriptive", recursive = TRUE, showWarnings = FALSE)

span <- range(cases_d$date_of_onset)
mk <- function(df, groups = NULL, interval = "day", datecol = "date_of_onset") {
  inc <- incidence(df, date_index = datecol, groups = groups,
                   interval = interval, complete_dates = TRUE)
  out <- as.data.frame(inc) %>% rename(date = date_index, count = count)
  if (interval == "day") {
    # extend to end bound with zeros
    full <- seq(span[1], end_bound, by = "day")
    if (is.null(groups)) {
      out <- out %>% complete(date = full, fill = list(count = 0L))
    } else {
      out <- out %>%
        complete(date = full, !!sym(groups), fill = list(count = 0L)) %>%
        filter(!is.na(.data[[groups]]))
    }
  }
  out %>% select(-any_of("count_variable"))
}

write_csv(mk(cases_d), "outputs/descriptive/temporal_series_overall.csv")
write_csv(mk(cases_d, "age_group"), "outputs/descriptive/temporal_series_by_age_group.csv")
write_csv(mk(cases_d, "sex"), "outputs/descriptive/temporal_series_by_sex.csv")
write_csv(mk(cases_d, "sub_county"), "outputs/descriptive/temporal_series_by_sub_county.csv")
write_csv(mk(cases_d, interval = "isoweek"), "outputs/descriptive/temporal_series_weekly_overall.csv")

# confirmed + suspected by classification (context series)
cs <- ll %>% filter(classification %in% c("confirmed", "suspected"),
                    !is.na(date_of_onset))
write_csv(mk(cs, "classification"), "outputs/descriptive/temporal_series_by_classification.csv")

# notification-date series (for reporting delay / nowcasting)
cn <- cases %>% filter(!is.na(date_of_notification))
inc_n <- incidence(cn, date_index = "date_of_notification",
                   interval = "day", complete_dates = TRUE)
as.data.frame(inc_n) %>% rename(date = date_index, count = count) %>%
  select(date, count) %>%
  complete(date = seq(min(.$date), end_bound, by = "day"), fill = list(count = 0L)) %>%
  write_csv("outputs/descriptive/temporal_series_notification.csv")

# deaths by date of outcome (confirmed, died)
dd <- cases %>% filter(outcome == "died", !is.na(date_of_outcome))
inc_d <- incidence(dd, date_index = "date_of_outcome",
                   interval = "day", complete_dates = TRUE)
as.data.frame(inc_d) %>% rename(date = date_index, count = count) %>%
  select(date, count) %>%
  complete(date = seq(min(.$date), end_bound, by = "day"), fill = list(count = 0L)) %>%
  write_csv("outputs/descriptive/temporal_series_deaths.csv")

# verification: stratified sums equal overall
ov <- read_csv("outputs/descriptive/temporal_series_overall.csv", show_col_types = FALSE)
for (f in c("age_group", "sex", "sub_county")) {
  st <- read_csv(sprintf("outputs/descriptive/temporal_series_by_%s.csv", f),
                 show_col_types = FALSE) %>%
    group_by(date) %>% summarise(count = sum(count), .groups = "drop")
  stopifnot(all.equal(ov$count[match(st$date, ov$date)], st$count))
}
cat(sprintf(
  "Rows: %d total; %d confirmed (cases), %d suspected, %d not a case.\n",
  n_total, n_conf, n_susp, sum(ll$classification == "not_a_case", na.rm = TRUE)))
cat(sprintf("Confirmed with missing onset excluded: %d (%.1f%%).\n",
            n_missing_onset, 100 * n_missing_onset / n_conf))
cat(sprintf("Onset span: %s to %s; zero-filled to %s.\n",
            span[1], span[2], end_bound))
cat("Stratified sums verified equal to overall. Done.\n")
