# generate_temporal_series.R
# temporal-date-series skill, scenario B
# Produces complete zero-filled daily and ISO-weekly time-series count tables
# from the cleaned, anonymised line list.
#
# Run from the repository root:  Rscript scripts/descriptive/generate_temporal_series.R
#
# Input : data-scenario-B/processed/outbreak_data_2026-04-29_clean_anon.xlsx
# Output: outputs/descriptive/temporal/*.csv  (+ README.md written separately)
#
# Unit of observation: one row per validated alert (row_id is unique; `id`
# pseudonyms may repeat across alerts by design of the anonymisation step).
# Series span 2026-03-01 .. 2026-04-28 (data complete through 2026-04-28;
# extract taken 2026-04-29). Counts near 2026-04-28 are right-truncated.

suppressPackageStartupMessages({
  library(readxl)
  library(dplyr)
  library(tidyr)
  library(readr)
  library(incidence2)
})

in_file <- "data-scenario-B/processed/outbreak_data_2026-04-29_clean_anon.xlsx"
out_dir <- "outputs/descriptive/temporal"
dir.create(out_dir, recursive = TRUE, showWarnings = FALSE)

date_start <- as.Date("2026-03-01")
date_end   <- as.Date("2026-04-28")
all_days   <- seq(date_start, date_end, by = "day")

## ---- Load and prepare ------------------------------------------------------

ll <- read_excel(in_file, sheet = "linelist") |>
  mutate(across(starts_with("date_"), ~ as.Date(.x)))

stopifnot(!any(duplicated(ll$row_id)))

# Guard: no event dates outside the declared span (future dates would indicate
# uncleaned data; earlier dates would require extending the series start).
evt <- c(ll$date_onset, ll$date_reporting, ll$date_admission, ll$date_outcome)
stopifnot(max(evt, na.rm = TRUE) <= date_end, min(evt, na.rm = TRUE) >= date_start)

# Age groups: reuse the population sheet's bands (0-4, 5-14, 15-64, 65+)
pop_groups <- read_excel(in_file, sheet = "population") |>
  pull(age_group) |> unique()
stopifnot(setequal(pop_groups, c("0-4", "5-14", "15-64", "65+")))

ll <- ll |>
  mutate(
    age_group = cut(age, breaks = c(0, 5, 15, 65, Inf), right = FALSE,
                    labels = c("0-4", "5-14", "15-64", "65+")),
    age_group = forcats::fct_na_value_to_level(age_group, "Missing"),
    sex       = ifelse(is.na(sex), "Missing", sex)
  )

confirmed      <- ll |> filter(case_type == "Confirmed case")
conf_susp      <- ll |> filter(case_type %in% c("Confirmed case", "Suspected case"))
deaths         <- ll |> filter(outcome == "died")   # 'alive' (ambiguous) and blank (pending) excluded
deaths_conf    <- deaths |> filter(case_type == "Confirmed case")
deaths_cs      <- deaths |> filter(case_type %in% c("Confirmed case", "Suspected case"))
admitted       <- ll |> filter(!is.na(date_admission))
admitted_conf  <- admitted |> filter(case_type == "Confirmed case")
admitted_cs    <- admitted |> filter(case_type %in% c("Confirmed case", "Suspected case"))

## ---- Helpers ---------------------------------------------------------------

# ISO week id (YYYY-Www) and Monday week-start for a Date vector
iso_week_lab   <- function(d) sub("-W(\\d)$", "-W0\\1", strftime(d, "%G-W%V"))
iso_week_start <- function(d) d - (as.integer(strftime(d, "%u")) - 1L)

all_week_starts <- unique(iso_week_start(all_days))

missing_report <- list()

# Daily series via incidence2, then completed/zero-filled over the full
# date_start..date_end span and every stratum level with tidyr::complete.
daily_series <- function(df, date_col, label, group_col = NULL) {
  n_all <- nrow(df)
  n_na  <- sum(is.na(df[[date_col]]))
  missing_report[[label]] <<- sprintf(
    "%s: %d records; %d (%.1f%%) missing %s excluded",
    label, n_all, n_na, 100 * n_na / max(n_all, 1), date_col)
  df <- df |> filter(!is.na(.data[[date_col]]))
  inc <- incidence(df, date_index = date_col, groups = group_col,
                   interval = "day", complete_dates = TRUE) |>
    as_tibble() |>
    rename(date = date_index) |>
    mutate(date = as.Date(date))
  if (is.null(group_col)) {
    inc |>
      select(date, count) |>
      complete(date = all_days, fill = list(count = 0L)) |>
      arrange(date)
  } else {
    inc |>
      select(date, all_of(group_col), count) |>
      complete(date = all_days, .data[[group_col]], fill = list(count = 0L)) |>
      arrange(date, .data[[group_col]])
  }
}

# Weekly (ISO week) roll-up of a completed daily table
weekly_series <- function(daily, group_col = NULL) {
  wk <- daily |>
    mutate(week_start = iso_week_start(date),
           iso_week   = iso_week_lab(date)) |>
    group_by(across(all_of(c("week_start", "iso_week", group_col)))) |>
    summarise(count = sum(count), .groups = "drop")
  if (is.null(group_col)) {
    wk |> complete(week_start = all_week_starts, fill = list(count = 0L)) |>
      mutate(iso_week = iso_week_lab(week_start)) |>
      select(week_start, iso_week, count) |> arrange(week_start)
  } else {
    wk |> complete(week_start = all_week_starts, .data[[group_col]],
                   fill = list(count = 0L)) |>
      mutate(iso_week = iso_week_lab(week_start)) |>
      select(week_start, iso_week, all_of(group_col), count) |>
      arrange(week_start, .data[[group_col]])
  }
}

write_pair <- function(daily, stem, group_col = NULL) {
  write_csv(daily, file.path(out_dir, paste0(stem, ".csv")))
  write_csv(weekly_series(daily, group_col),
            file.path(out_dir, paste0(sub("^temporal_series_", "temporal_series_weekly_", stem), ".csv")))
}

## ---- Overall series --------------------------------------------------------

d_overall <- daily_series(confirmed, "date_onset", "confirmed cases by onset")
write_pair(d_overall, "temporal_series_overall")

write_pair(daily_series(conf_susp, "date_onset",
                        "confirmed+suspected cases by onset"),
           "temporal_series_onset_confirmed_suspected")

write_pair(daily_series(confirmed, "date_reporting",
                        "confirmed cases by reporting"),
           "temporal_series_reporting_confirmed")

write_pair(daily_series(conf_susp, "date_reporting",
                        "confirmed+suspected cases by reporting"),
           "temporal_series_reporting_confirmed_suspected")

write_pair(daily_series(deaths_conf, "date_outcome",
                        "deaths (confirmed) by outcome date"),
           "temporal_series_deaths_confirmed")

write_pair(daily_series(deaths_cs, "date_outcome",
                        "deaths (confirmed+suspected) by outcome date"),
           "temporal_series_deaths_confirmed_suspected")

write_pair(daily_series(admitted_conf, "date_admission",
                        "admissions (confirmed)"),
           "temporal_series_admissions_confirmed")

write_pair(daily_series(admitted_cs, "date_admission",
                        "admissions (confirmed+suspected)"),
           "temporal_series_admissions_confirmed_suspected")

## ---- Stratified series (confirmed cases by date of onset) ------------------

strata <- c(health_zone = "health_zone", ward = "ward",
            age_group = "age_group", sex = "sex")

strat_daily <- list()
for (s in strata) {
  strat_daily[[s]] <- daily_series(
    confirmed, "date_onset",
    paste0("confirmed cases by onset, by ", s), group_col = s)
  write_pair(strat_daily[[s]], paste0("temporal_series_by_", s), group_col = s)
}

# By case type: all validated alerts (Confirmed / Suspected / Not a case), by onset
d_casetype <- daily_series(ll, "date_onset", "all alerts by onset, by case_type",
                           group_col = "case_type")
write_pair(d_casetype, "temporal_series_by_case_type", group_col = "case_type")

## ---- Verification ----------------------------------------------------------

stopifnot(nrow(d_overall) == length(all_days),
          all(d_overall$date == all_days))

for (s in names(strat_daily)) {
  chk <- strat_daily[[s]] |> group_by(date) |> summarise(count = sum(count))
  stopifnot(all(chk$date == d_overall$date),
            all(chk$count == d_overall$count))
  cat(sprintf("OK: by_%s stratum sums match overall on every date\n", s))
}

cat("\n--- Missing-date / inclusion report ---\n")
invisible(lapply(missing_report, function(x) cat(x, "\n")))

cat("\n--- Summary ---\n")
cat(sprintf("Series span: %s to %s (%d days, %d ISO weeks)\n",
            date_start, date_end, length(all_days), length(all_week_starts)))
cat(sprintf("Total confirmed cases in overall onset series: %d\n",
            sum(d_overall$count)))
cat(sprintf("Files written to %s: %d\n", out_dir,
            length(list.files(out_dir, pattern = "\\.csv$"))))
cat("\nLast 5 days, confirmed cases by onset (right-truncated near 2026-04-28):\n")
print(as.data.frame(tail(d_overall, 5)))
