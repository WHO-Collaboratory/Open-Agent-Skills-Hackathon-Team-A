# descriptive-aggregates: the project's count layer (contract C5).
# Run from the project root: Rscript scripts/descriptive/descriptive_aggregates.R
# Reads C3 (cleaned workbook) + boundary GeoJSON; writes outputs/descriptive/.
# Ask-gate decisions (user delegated defaults, 2026-12-11): onset_date, daily,
# cases = confirmed + suspected, 10-y age bands to 70+, residence sub_county,
# hospitalised = non-missing admission_date, series end pinned at 2027-01-08.

suppressPackageStartupMessages({
  library(dplyr); library(tidyr); library(readr); library(readxl)
  library(incidence2); library(lubridate); library(sf); library(janitor)
})

c3        <- "data-scenario-A/processed/outbreak_data_2027-01-09_clean_20261211_113312.xlsx"
geo_path  <- "data-scenario-A/raw/areas.geojson"
series_end <- as.Date("2027-01-08")   # data complete through the 8th

dir.create("outputs/descriptive/time",   recursive = TRUE, showWarnings = FALSE)
dir.create("outputs/descriptive/place",  recursive = TRUE, showWarnings = FALSE)
dir.create("outputs/descriptive/person", recursive = TRUE, showWarnings = FALSE)

ll    <- read_excel(c3, sheet = "Linelist")  |> mutate(across((ends_with("_date") | starts_with("date_") | matches("_contact$")) & !ends_with("_imputed"), as.Date))
cts   <- read_excel(c3, sheet = "Contacts")  |> mutate(across(c(first_contact, last_contact, date_traced), as.Date))
sero  <- read_excel(c3, sheet = "Serosurvey")|> mutate(date_sampled = as.Date(date_sampled))
alerts<- read_excel(c3, sheet = "Alerts")    |> mutate(date = as.Date(date))
geo   <- st_read(geo_path, quiet = TRUE)

stopifnot(!any(ll$onset_date > series_end + 1, na.rm = TRUE))

# ----- included records: cases = confirmed + suspected --------------------
ll <- ll |> mutate(
  classification = coalesce(classification, "Missing"),
  sex        = coalesce(sex, "Missing"),
  sub_county = coalesce(sub_county, "Missing"),
  age_group  = cut(suppressWarnings(as.numeric(age_years)),
                   breaks = c(seq(0, 70, 10), Inf), right = FALSE,
                   labels = c("0-9","10-19","20-29","30-39","40-49","50-59","60-69","70+")),
  age_group  = factor(ifelse(is.na(age_group), "Missing", as.character(age_group)),
                      levels = c("0-9","10-19","20-29","30-39","40-49","50-59","60-69","70+","Missing")),
  outcome    = coalesce(outcome, ifelse(classification == "not_a_case", "not_applicable", "pending")),
  hospitalised = !is.na(admission_date))

cases <- ll |> filter(classification %in% c("confirmed", "suspected"))
n_cases <- nrow(cases)
n_missing_onset <- sum(is.na(cases$onset_date))

# ----- TIME ---------------------------------------------------------------
tcases <- cases |> filter(!is.na(onset_date))
write_series <- function(df, groups = NULL, path) {
  inc <- incidence2::incidence(df, date_index = "onset_date", groups = groups,
                               complete_dates = TRUE)
  out <- inc |> as_tibble() |> rename(date = date_index) |> select(-count_variable)
  if (!is.null(groups)) out <- out |>
      complete(date = seq(min(out$date), max(out$date), by = "day"),
               !!sym(groups), fill = list(count = 0L))
  # extend to the pinned series end
  if (max(out$date) < series_end) {
    pad <- seq(max(out$date) + 1, series_end, by = "day")
    if (is.null(groups)) out <- bind_rows(out, tibble(date = pad, count = 0L))
    else out <- bind_rows(out, crossing(date = pad, !!sym(groups) := unique(out[[groups]]), count = 0L))
  }
  out <- arrange(out, across(everything()))
  write_csv(out, path); out
}
ov  <- write_series(tcases, NULL, "outputs/descriptive/time/temporal_series_overall.csv")
bys <- write_series(tcases, "sex", "outputs/descriptive/time/temporal_series_by_sex.csv")
bya <- write_series(tcases |> mutate(age_group = as.character(age_group)), "age_group",
                    "outputs/descriptive/time/temporal_series_by_age_group.csv")
byg <- write_series(tcases, "sub_county", "outputs/descriptive/time/temporal_series_by_sub_county.csv")
byc <- write_series(tcases, "classification", "outputs/descriptive/time/temporal_series_by_classification.csv")

# verify stratified sums equal overall per date
chk <- function(long, nm) {
  s <- long |> group_by(date) |> summarise(count = sum(count)) |> arrange(date)
  o <- ov |> arrange(date)
  stopifnot(identical(s$date, o$date), identical(as.integer(s$count), as.integer(o$count)))
  cat("time check ok:", nm, "\n")
}
chk(bys, "sex"); chk(bya, "age_group"); chk(byg, "sub_county"); chk(byc, "classification")

# ----- TIME: daily operational series (sitrep "today / last 7 days") ------
# The epicurve uses date of ONSET. A sitrep's "today" means activity recorded
# today, so these series use the operational date of each event instead:
# alerts and tests by their own date, cases by date_notified, deaths by
# outcome_date. Every series is zero-filled to 2027-01-08.
tdir <- "outputs/descriptive/time"
zero_fill <- function(df, from, to, groups = NULL) {
  grid <- if (is.null(groups)) tibble(date = seq(from, to, by = "day")) else
    crossing(date = seq(from, to, by = "day"),
             !!sym(groups) := sort(unique(df[[groups]])))
  grid |> left_join(df, by = c("date", groups)) |>
    mutate(across(where(is.numeric), ~replace_na(., 0))) |> arrange(across(everything()))
}

# 1. Alerts raised / investigated / validated, by day (and by sub-county)
al_from <- min(alerts$date, na.rm = TRUE)
al_day <- alerts |> group_by(date) |> summarise(raised = sum(alerts),
    investigated = sum(investigated), validated = sum(validated), .groups = "drop") |>
  zero_fill(al_from, series_end) |>
  mutate(not_investigated = raised - investigated, not_validated = raised - validated,
         pct_investigated = ifelse(raised > 0, round(100*investigated/raised, 1), NA_real_),
         pct_validated    = ifelse(raised > 0, round(100*validated/raised, 1), NA_real_))
write_csv(al_day, file.path(tdir, "alerts_daily.csv"))
al_day_sc <- alerts |> group_by(date, sub_county) |> summarise(raised = sum(alerts),
    investigated = sum(investigated), validated = sum(validated), .groups = "drop") |>
  zero_fill(al_from, series_end, "sub_county")
write_csv(al_day_sc, file.path(tdir, "alerts_daily_by_sub_county.csv"))

# 2. Samples tested by day: positive = confirmed, negative = not_a_case
tested <- ll |> filter(!is.na(date_test), classification %in% c("confirmed", "not_a_case"))
te_from <- min(tested$date_test, na.rm = TRUE)
te_day <- tested |> group_by(date = date_test) |> summarise(tested = n(),
    positive = sum(classification == "confirmed"),
    negative = sum(classification == "not_a_case"), .groups = "drop") |>
  zero_fill(te_from, series_end) |>
  mutate(pct_positive = ifelse(tested > 0, round(100*positive/tested, 1), NA_real_))
write_csv(te_day, file.path(tdir, "testing_daily.csv"))
te_day_sc <- tested |> group_by(date = date_test, sub_county) |> summarise(tested = n(),
    positive = sum(classification == "confirmed"),
    negative = sum(classification == "not_a_case"), .groups = "drop") |>
  zero_fill(te_from, series_end, "sub_county")
write_csv(te_day_sc, file.path(tdir, "testing_daily_by_sub_county.csv"))

# 3. Cases by date of notification (the sitrep's reporting clock)
rep_cases <- cases |> filter(!is.na(date_notified))
rp_from <- min(rep_cases$date_notified, na.rm = TRUE)
rp_day <- rep_cases |> count(date = date_notified, classification, name = "count") |>
  zero_fill(rp_from, series_end, "classification")
write_csv(rp_day, file.path(tdir, "reported_daily_by_classification.csv"))
rp_day_sc <- rep_cases |> count(date = date_notified, sub_county, classification, name = "count") |>
  complete(date, sub_county, classification, fill = list(count = 0L)) |>
  filter(date >= rp_from, date <= series_end) |> arrange(date, sub_county, classification)
write_csv(rp_day_sc, file.path(tdir, "reported_daily_by_sub_county.csv"))

# 4. Deaths by date of outcome (cases only)
died <- cases |> filter(outcome == "died", !is.na(outcome_date))
dd_from <- min(died$outcome_date, na.rm = TRUE)
dd_day <- died |> group_by(date = outcome_date) |>
  summarise(deaths = n(), deaths_confirmed = sum(classification == "confirmed"),
            deaths_suspected = sum(classification == "suspected"), .groups = "drop") |>
  zero_fill(dd_from, series_end)
write_csv(dd_day, file.path(tdir, "deaths_daily.csv"))
dd_day_sc <- died |> group_by(date = outcome_date, sub_county) |>
  summarise(deaths = n(), deaths_confirmed = sum(classification == "confirmed"),
            deaths_suspected = sum(classification == "suspected"), .groups = "drop") |>
  zero_fill(dd_from, series_end, "sub_county")
write_csv(dd_day_sc, file.path(tdir, "deaths_daily_by_sub_county.csv"))

# 5. Contacts traced by day (date_traced is the only contact-activity date;
#    there is no "due for follow-up" date in the source, so a follow-up
#    completion series cannot be built - recorded in the sitrep footer).
traced <- cts |> filter(!is.na(date_traced)) |> mutate(status = coalesce(status, "Missing"))
ct_from <- min(traced$date_traced, na.rm = TRUE)
ct_day <- traced |> group_by(date = date_traced) |> summarise(traced = n(),
    became_case = sum(became_case %in% TRUE),
    lost_to_followup = sum(status == "lost_to_followup"),
    under_followup = sum(status == "under_followup"), .groups = "drop") |>
  zero_fill(ct_from, series_end)
write_csv(ct_day, file.path(tdir, "contacts_daily.csv"))

# checks: daily series reconcile with the totals already written
stopifnot(sum(al_day$raised) == sum(alerts$alerts),
          sum(al_day_sc$raised) == sum(alerts$alerts),
          sum(te_day$tested) == nrow(tested),
          sum(te_day_sc$tested) == nrow(tested),
          sum(rp_day$count) == nrow(rep_cases),
          sum(rp_day_sc$count) == nrow(rep_cases),
          sum(dd_day$deaths) == nrow(died),
          sum(dd_day_sc$deaths) == nrow(died),
          sum(ct_day$traced) == nrow(traced))
cat("daily operational series ok: alerts", sum(al_day$raised), "| tested", sum(te_day$tested),
    "| notified cases", sum(rp_day$count), "| deaths", sum(dd_day$deaths),
    "| contacts traced", sum(ct_day$traced), "\n")

# ----- PERSON -------------------------------------------------------------
pdir <- "outputs/descriptive/person"
age_sex <- cases |> count(age_group, sex, name = "count") |>
  complete(age_group, sex, fill = list(count = 0L))
write_csv(age_sex, file.path(pdir, "person_age_sex.csv"))

count_by <- function(var) {
  tab <- cases |> count(.data[[var]], name = "count") |>
    mutate(pct = round(100 * count / sum(count), 1))
  write_csv(tab, file.path(pdir, paste0("person_counts_by_", var, ".csv"))); tab
}
for (v in c("classification", "sex", "age_group", "outcome", "sub_county", "hospitalised")) count_by(v)

crosstab <- function(rows, cols) {
  wide <- cases |> count(.data[[rows]], .data[[cols]]) |>
    complete(.data[[rows]], .data[[cols]], fill = list(n = 0L)) |>
    pivot_wider(names_from = all_of(cols), values_from = n)
  write_csv(wide, file.path(pdir, paste0("person_crosstab_", rows, "_by_", cols, ".csv"))); wide
}
crosstab("age_group", "outcome"); crosstab("age_group", "sex")
crosstab("classification", "sex"); crosstab("sub_county", "outcome")

stopifnot(sum(age_sex$count) == n_cases)

# ----- PLACE --------------------------------------------------------------
gdir <- "outputs/descriptive/place"
ref_units <- sort(geo$sub_county)

# checks on spatial variables
checks <- list()
add_check <- function(ds, var, values, n_total) {
  vals <- values[!is.na(values) & values != "Missing"]
  un   <- setdiff(unique(vals), ref_units)
  miss <- sum(is.na(values) | values == "Missing")
  rows <- list()
  for (u in un) rows[[length(rows)+1]] <- tibble(dataset = ds, variable = var,
      check = "unmatched_value", value = u, n = sum(vals == u), pct = round(100*sum(vals == u)/n_total, 1))
  for (r in setdiff(ref_units, unique(vals))) rows[[length(rows)+1]] <- tibble(dataset = ds,
      variable = var, check = "unmatched_reference_unit", value = r, n = 0L, pct = 0)
  rows[[length(rows)+1]] <- tibble(dataset = ds, variable = var, check = "missing",
      value = NA_character_, n = miss, pct = round(100*miss/n_total, 1))
  bind_rows(rows)
}
checks <- bind_rows(
  add_check("linelist",  "sub_county", ll$sub_county, nrow(ll)),
  add_check("contacts",  "sub_county", cts$sub_county, nrow(cts)),
  add_check("serosurvey","sub_county", sero$sub_county, nrow(sero)),
  add_check("alerts",    "sub_county", alerts$sub_county, nrow(alerts)))
write_csv(checks, file.path(gdir, "checks_spatial_variables.csv"))

pop <- geo |> st_drop_geometry() |> select(sub_county, population)

# linelist counts by sub-county (all records; categories complete)
ll_cnt <- ll |> group_by(sub_county) |> summarise(
  records      = n(),
  confirmed    = sum(classification == "confirmed"),
  suspected    = sum(classification == "suspected"),
  not_a_case   = sum(classification == "not_a_case"),
  class_missing= sum(classification == "Missing"),
  deaths       = sum(outcome == "died"       & classification != "not_a_case"),
  deaths_confirmed = sum(outcome == "died" & classification == "confirmed"),
  deaths_suspected = sum(outcome == "died" & classification == "suspected"),
  recovered    = sum(outcome == "recovered"  & classification != "not_a_case"),
  outcome_pending = sum(outcome == "pending" & classification != "not_a_case"),
  hospitalised = sum(hospitalised & classification %in% c("confirmed","suspected")), .groups = "drop") |>
  right_join(tibble(sub_county = ref_units), by = "sub_county") |>
  mutate(across(where(is.numeric), ~replace_na(., 0L))) |>
  bind_rows(ll |> summarise(sub_county = "Ante District (total)",
    records = n(), confirmed = sum(classification=="confirmed"),
    suspected = sum(classification=="suspected"), not_a_case = sum(classification=="not_a_case"),
    class_missing = sum(classification=="Missing"),
    deaths = sum(outcome=="died" & classification!="not_a_case"),
    deaths_confirmed = sum(outcome=="died" & classification=="confirmed"),
    deaths_suspected = sum(outcome=="died" & classification=="suspected"),
    recovered = sum(outcome=="recovered" & classification!="not_a_case"),
    outcome_pending = sum(outcome=="pending" & classification!="not_a_case"),
    hospitalised = sum(hospitalised & classification %in% c("confirmed","suspected")))) |>
  left_join(bind_rows(pop, tibble(sub_county = "Ante District (total)", population = sum(pop$population))), by = "sub_county") |>
  mutate(confirmed_rate_per_10k = round(1e4 * confirmed / population, 1),
         confirmed_suspected_rate_per_10k = round(1e4 * (confirmed + suspected) / population, 1),
         deaths_rate_per_10k = round(1e4 * deaths / population, 1),
         deaths_confirmed_rate_per_10k = round(1e4 * deaths_confirmed / population, 1))
write_csv(ll_cnt, file.path(gdir, "linelist_counts_by_sub_county.csv"))

al_cnt <- alerts |> group_by(sub_county) |> summarise(
  raised = sum(alerts), investigated = sum(investigated), validated = sum(validated), .groups = "drop") |>
  bind_rows(summarise(alerts, sub_county = "Ante District (total)", raised = sum(alerts),
                      investigated = sum(investigated), validated = sum(validated))) |>
  mutate(pct_investigated = round(100 * investigated / raised, 1),
         pct_validated    = round(100 * validated / raised, 1))
write_csv(al_cnt, file.path(gdir, "alerts_counts_by_sub_county.csv"))

ct_cnt <- cts |> mutate(status = coalesce(status, "Missing")) |> group_by(sub_county) |>
  summarise(named = n(), traced = sum(!is.na(date_traced)),
            status_case = sum(status == "case"), status_under_followup = sum(status == "under_followup"),
            status_lost = sum(status == "lost_to_followup"), status_unknown = sum(status == "unknown"),
            status_missing = sum(status == "Missing"), became_case = sum(became_case %in% TRUE), .groups = "drop") |>
  bind_rows(cts |> mutate(status = coalesce(status, "Missing")) |> summarise(sub_county = "Ante District (total)",
    named = n(), traced = sum(!is.na(date_traced)), status_case = sum(status=="case"),
    status_under_followup = sum(status=="under_followup"), status_lost = sum(status=="lost_to_followup"),
    status_unknown = sum(status=="unknown"), status_missing = sum(status=="Missing"),
    became_case = sum(became_case %in% TRUE))) |>
  mutate(pct_traced = round(100 * traced / named, 1))
write_csv(ct_cnt, file.path(gdir, "contacts_counts_by_sub_county.csv"))

se_cnt <- sero |> mutate(result = coalesce(result, "Missing")) |> group_by(sub_county) |>
  summarise(sampled = n(), positive = sum(result == "positive"),
            negative = sum(result == "negative"), result_missing = sum(result == "Missing"), .groups = "drop") |>
  bind_rows(sero |> mutate(result = coalesce(result, "Missing")) |> summarise(sub_county = "Ante District (total)",
    sampled = n(), positive = sum(result=="positive"), negative = sum(result=="negative"),
    result_missing = sum(result=="Missing"))) |>
  mutate(pct_positive = round(100 * positive / sampled, 1))
write_csv(se_cnt, file.path(gdir, "serosurvey_counts_by_sub_county.csv"))

long <- bind_rows(
  ll_cnt |> select(-population) |> pivot_longer(-sub_county, names_to = "indicator") |> mutate(dataset = "linelist"),
  al_cnt |> pivot_longer(-sub_county, names_to = "indicator") |> mutate(dataset = "alerts"),
  ct_cnt |> pivot_longer(-sub_county, names_to = "indicator") |> mutate(dataset = "contacts"),
  se_cnt |> pivot_longer(-sub_county, names_to = "indicator") |> mutate(dataset = "serosurvey")) |>
  transmute(spatial_level = "sub_county", area = sub_county, dataset, indicator, value)
write_csv(long, file.path(gdir, "spatial_counts_long.csv"))

gj <- geo |> left_join(ll_cnt |> filter(sub_county != "Ante District (total)") |>
                       select(-population), by = "sub_county")
stopifnot(nrow(gj) == nrow(geo))
st_write(gj, file.path(gdir, "spatial_counts_by_sub_county.geojson"), delete_dsn = TRUE, quiet = TRUE)

# indicator definitions (single data frame -> csv + README section)
defs <- tribble(
  ~dataset, ~indicator, ~type, ~numerator, ~denominator, ~scale, ~rounding, ~notes,
  "linelist","records","count","all linelist rows","", "", "", "includes not_a_case",
  "linelist","confirmed","count","classification == confirmed","","","","",
  "linelist","suspected","count","classification == suspected","","","","untested alerts",
  "linelist","not_a_case","count","classification == not_a_case","","","","tested negative",
  "linelist","class_missing","count","classification missing","","","","",
  "linelist","deaths","count","outcome == died among records not ruled out","","","","confirmed + suspected",
  "linelist","deaths_confirmed","count","outcome == died among confirmed cases","","","","sitrep headline deaths",
  "linelist","deaths_suspected","count","outcome == died among suspected cases","","","","",
  "linelist","recovered","count","outcome == recovered among records not ruled out","","","","",
  "linelist","outcome_pending","count","outcome blank among records not ruled out","","","","pending at extract",
  "linelist","hospitalised","count","non-missing admission_date among confirmed+suspected","","","","definition: admission date present",
  "linelist","confirmed_rate_per_10k","rate","confirmed","population","10000","1 dp","",
  "linelist","confirmed_suspected_rate_per_10k","rate","confirmed + suspected","population","10000","1 dp","attack rate",
  "linelist","deaths_rate_per_10k","rate","deaths","population","10000","1 dp","",
  "linelist","deaths_confirmed_rate_per_10k","rate","deaths_confirmed","population","10000","1 dp","",
  "alerts","raised","count","sum of Alerts","","","","aggregated table",
  "alerts","investigated","count","sum of Investigated","","","","",
  "alerts","validated","count","sum of Validated","","","","",
  "alerts","pct_investigated","percentage","investigated","raised","100","1 dp","",
  "alerts","pct_validated","percentage","validated","raised","100","1 dp","",
  "contacts","named","count","contact rows","","","","sub_county = residence of naming case",
  "contacts","traced","count","non-missing date_traced","","","","tracing began 2026-12-02",
  "contacts","status_case","count","status == case","","","","",
  "contacts","status_under_followup","count","status == under_followup","","","","",
  "contacts","status_lost","count","status == lost_to_followup","","","","",
  "contacts","status_unknown","count","status == unknown","","","","kept as real category",
  "contacts","status_missing","count","status missing","","","","",
  "contacts","became_case","count","became_case == yes","","","","",
  "contacts","pct_traced","percentage","traced","named","100","1 dp","",
  "serosurvey","sampled","count","participants","","","","",
  "serosurvey","positive","count","result == positive","","","","",
  "serosurvey","negative","count","result == negative","","","","",
  "serosurvey","result_missing","count","result missing","","","","",
  "serosurvey","pct_positive","percentage","positive","sampled","100","1 dp","")
write_csv(defs, file.path(gdir, "indicator_definitions.csv"))

readme <- c(
  "# Descriptive place tables", "",
  paste0("Source: `", c3, "` + `", geo_path, "`. Extract date 2027-01-09, data complete through 2027-01-08."),
  "Spatial level: sub_county (residence). Cases = confirmed + suspected; hospitalised = non-missing admission_date.",
  "", "Files: linelist/alerts/contacts/serosurvey_counts_by_sub_county.csv, spatial_counts_long.csv,",
  "spatial_counts_by_sub_county.geojson, checks_spatial_variables.csv, indicator_definitions.csv.", "",
  paste0("Checks: ", sum(checks$check == "unmatched_value" & checks$n > 0), " unmatched place values; "),
  paste0("linelist records missing sub_county: ", checks |> filter(dataset=="linelist", check=="missing") |> pull(n), "."),
  "", "## Definitions", "",
  paste(colnames(defs), collapse = " | "),
  paste(rep("---", ncol(defs)), collapse = " | "),
  apply(defs, 1, paste, collapse = " | "))
writeLines(readme, file.path(gdir, "README.md"))

time_readme <- c(
  "# Descriptive time series", "",
  paste0("Source: `", c3, "`. Extract 2027-01-09, data complete through 2027-01-08."),
  "All series are zero-filled daily counts; cases = confirmed + suspected.", "",
  "## By date of symptom onset (epidemic curve)", "",
  "| file | columns | definition |", "| --- | --- | --- |",
  "| temporal_series_overall.csv | date, count | cases by onset date |",
  "| temporal_series_by_sex.csv | date, sex, count | as above, by sex ('Missing' kept) |",
  "| temporal_series_by_age_group.csv | date, age_group, count | 10-year bands to 70+ |",
  "| temporal_series_by_sub_county.csv | date, sub_county, count | residence |",
  "| temporal_series_by_classification.csv | date, classification, count | confirmed / suspected |",
  "", "## By operational date (situation-report 'today' and 'last 7 days')", "",
  "| file | columns | definition |", "| --- | --- | --- |",
  "| alerts_daily.csv | date, raised, investigated, validated, not_investigated, not_validated, pct_investigated, pct_validated | Alerts sheet, by alert date; percentages of alerts raised that day |",
  "| alerts_daily_by_sub_county.csv | date, sub_county, raised, investigated, validated | as above, by sub-county |",
  "| testing_daily.csv | date, tested, positive, negative, pct_positive | linelist records with a test date; positive = confirmed, negative = not_a_case (untested suspected cases have no test date) |",
  "| testing_daily_by_sub_county.csv | date, sub_county, tested, positive, negative | as above, by sub-county |",
  "| reported_daily_by_classification.csv | date, classification, count | cases by date_notified |",
  "| reported_daily_by_sub_county.csv | date, sub_county, classification, count | as above, by sub-county |",
  "| deaths_daily.csv | date, deaths, deaths_confirmed, deaths_suspected | cases with outcome = died, by outcome_date |",
  "| deaths_daily_by_sub_county.csv | date, sub_county, deaths, deaths_confirmed, deaths_suspected | as above, by sub-county |",
  "| contacts_daily.csv | date, traced, became_case, lost_to_followup, under_followup | contacts by date_traced; there is no 'due for follow-up' date in the source, so follow-up completion per day cannot be derived |")
writeLines(time_readme, file.path(tdir, "README.md"))

cat("included cases:", n_cases, "of", nrow(ll), "records; missing onset among cases:",
    n_missing_onset, sprintf("(%.1f%%)", 100*n_missing_onset/n_cases), "\n")
cat("onset range:", format(min(tcases$onset_date)), "to", format(max(tcases$onset_date)), "\n")
cat("C5 written.\n")
