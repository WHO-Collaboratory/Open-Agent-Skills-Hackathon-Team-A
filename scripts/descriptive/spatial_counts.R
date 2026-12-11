# spatial_counts.R -- spatial-counts skill, scenario B (influenza A(H5N12), Kirmi City)
#
# Produces choropleth-ready count/rate tables by ward and by health zone from the
# cleaned, anonymised 2026-04-29 extract, plus spatial-variable quality checks.
#
# Run from the project root:  Rscript scripts/descriptive/spatial_counts.R
#
# Path note (project-organisation skill supersedes the spatial-counts skill's
# paths): the skill asks for scripts/spatial_counts.R and outputs/spatial-counts/;
# this project writes the script to scripts/descriptive/spatial_counts.R and all
# outputs to outputs/descriptive/spatial/ (file NAMES unchanged).

suppressPackageStartupMessages({
  library(dplyr)
  library(tidyr)
  library(readr)
  library(readxl)
  library(sf)
  library(janitor)
  library(purrr)
  library(stringr)
})

# ---- Parameters -------------------------------------------------------------

data_xlsx   <- "data-scenario-B/processed/outbreak_data_2026-04-29_clean_anon.xlsx"
areas_gj    <- "data-scenario-B/raw/areas.geojson"
zones_gj    <- "data-scenario-B/raw/health_zones.geojson"
out_dir     <- "outputs/descriptive/spatial"

extract_date  <- as.Date("2026-04-29")
complete_thru <- as.Date("2026-04-28")              # data complete through this date
recent_start  <- complete_thru - 13                  # last 14 days by onset: 2026-04-15..2026-04-28
study_area    <- "Kirmi City"
cfr_small_denom_threshold <- 20                      # flag CFR where confirmed < 20

dir.create(out_dir, recursive = TRUE, showWarnings = FALSE)

# ---- Read reference geography ----------------------------------------------

areas <- st_read(areas_gj, quiet = TRUE) |> clean_names()
zones <- st_read(zones_gj, quiet = TRUE) |> clean_names()

stopifnot(nrow(areas) == 30, nrow(zones) == 5)

ward_ref <- areas |> st_drop_geometry() |>
  select(ward, health_zone, population_geojson = population)
zone_ref <- zones |> st_drop_geometry() |>
  select(health_zone, population_geojson = population)

# ---- Read data --------------------------------------------------------------

sheets <- c("linelist", "contacts", "vaccinations", "serosurvey",
            "alerts", "facilities", "population", "mobility")
dat <- set_names(sheets) |> map(\(s) read_excel(data_xlsx, sheet = s) |> clean_names())

ll <- dat$linelist |>
  mutate(across(starts_with("date_"), as.Date))

# ---- Population denominators: geojson vs population sheet -------------------

pop_sheet_ward <- dat$population |>
  group_by(ward) |>
  summarise(population_sheet = sum(population), .groups = "drop")

pop_cmp <- full_join(ward_ref, pop_sheet_ward, by = "ward")
pop_sources_agree <- all(!is.na(pop_cmp$population_geojson) &
                         !is.na(pop_cmp$population_sheet) &
                         pop_cmp$population_geojson == pop_cmp$population_sheet)
message("Population sources (geojson vs population sheet) agree per ward: ", pop_sources_agree)

pop_ward <- ward_ref |> select(ward, population = population_geojson)
pop_zone <- zone_ref |> select(health_zone, population = population_geojson)

# zone populations should equal the sum of their wards
zone_pop_consistent <- ward_ref |>
  group_by(health_zone) |>
  summarise(p = sum(population_geojson), .groups = "drop") |>
  left_join(pop_zone, by = "health_zone") |>
  summarise(ok = all(p == population)) |> pull(ok)
message("Health-zone geojson population equals sum of ward populations: ", zone_pop_consistent)

# ---- Step 2: spatial-variable checks ---------------------------------------

spatial_vars <- tribble(
  ~dataset,        ~variable,       ~level,
  "linelist",      "ward",          "ward",
  "linelist",      "health_zone",   "health_zone",
  "contacts",      "ward",          "ward",
  "contacts",      "health_zone",   "health_zone",
  "vaccinations",  "ward",          "ward",
  "vaccinations",  "health_zone",   "health_zone",
  "serosurvey",    "ward",          "ward",
  "serosurvey",    "health_zone",   "health_zone",
  "alerts",        "ward",          "ward",
  "alerts",        "health_zone",   "health_zone",
  "facilities",    "ward",          "ward",
  "population",    "ward",          "ward",
  "mobility",      "origin",        "ward",
  "mobility",      "destination",   "ward"
)

check_one <- function(dataset, variable, level) {
  d <- dat[[dataset]]
  ref_units <- if (level == "ward") ward_ref$ward else zone_ref$health_zone
  v <- d[[variable]]
  n_tot <- nrow(d)

  missing_n <- sum(is.na(v) | str_trim(as.character(v)) == "")
  obs <- tibble(value = v) |>
    filter(!is.na(value), str_trim(as.character(value)) != "") |>
    count(value, name = "n")

  unmatched_vals <- obs |>
    filter(!value %in% ref_units) |>
    transmute(check = "unmatched_value", value = as.character(value), n,
              pct = round(100 * n / n_tot, 1))

  unmatched_ref <- tibble(value = setdiff(ref_units, obs$value)) |>
    mutate(check = "unmatched_reference_unit", n = 0L, pct = NA_real_) |>
    select(check, value, n, pct)

  missing_row <- tibble(check = "missing", value = NA_character_,
                        n = missing_n, pct = round(100 * missing_n / n_tot, 1))

  bind_rows(unmatched_vals, unmatched_ref, missing_row) |>
    mutate(dataset = dataset, variable = variable, .before = 1)
}

checks <- pmap(spatial_vars, check_one) |> list_rbind()
write_csv(checks, file.path(out_dir, "checks_spatial_variables.csv"))

n_unmatched_values <- checks |> filter(check == "unmatched_value") |> nrow()
message("Unmatched spatial values across all datasets/variables: ", n_unmatched_values)
message("Missing spatial values (rows of check 'missing' with n > 0): ",
        checks |> filter(check == "missing", n > 0) |> nrow())

# ward -> health_zone consistency against the geojson, for datasets with both
hz_consistency <- map(c("linelist", "contacts", "vaccinations", "serosurvey", "alerts"), \(s) {
  dat[[s]] |>
    distinct(ward, health_zone) |>
    left_join(ward_ref |> select(ward, hz_ref = health_zone), by = "ward") |>
    filter(is.na(hz_ref) | health_zone != hz_ref) |>
    mutate(dataset = s, .before = 1)
}) |> list_rbind()
if (nrow(hz_consistency) > 0) {
  warning("ward -> health_zone pairs inconsistent with the geojson:")
  print(hz_consistency)
} else {
  message("ward -> health_zone pairs consistent with areas.geojson in every dataset.")
}

# ---- Step 3: aggregation helpers -------------------------------------------

# Rate helper: NA when denominator is zero/missing, never 0/Inf/NaN
rate_per <- function(num, denom, scale, dp = 1) {
  ifelse(is.na(denom) | denom == 0, NA_real_, round(scale * num / denom, dp))
}

ref_tbl <- function(level) {
  if (level == "ward") pop_ward |> rename(area = ward)
  else pop_zone |> rename(area = health_zone)
}

# -- linelist -----------------------------------------------------------------

agg_linelist <- function(level) {
  by <- if (level == "ward") "ward" else "health_zone"
  not_ruled_out <- ll$case_type != "Not a case"

  counts <- ll |>
    mutate(area = .data[[by]]) |>
    group_by(area) |>
    summarise(
      records                      = n(),
      confirmed                    = sum(case_type == "Confirmed case"),
      suspected                    = sum(case_type == "Suspected case"),
      not_a_case                   = sum(case_type == "Not a case"),
      confirmed_suspected          = confirmed + suspected,
      deaths                       = sum(case_type != "Not a case" & !is.na(outcome) & outcome == "died"),
      deaths_confirmed             = sum(case_type == "Confirmed case" & !is.na(outcome) & outcome == "died"),
      recovered                    = sum(case_type != "Not a case" & !is.na(outcome) & outcome == "recovered"),
      outcome_alive                = sum(case_type != "Not a case" & !is.na(outcome) & outcome == "alive"),
      outcome_pending              = sum(case_type != "Not a case" & is.na(outcome)),
      hospitalised                 = sum(case_type != "Not a case" & !is.na(date_admission)),
      confirmed_recent14           = sum(case_type == "Confirmed case" &
                                           !is.na(date_onset) &
                                           date_onset >= recent_start & date_onset <= complete_thru),
      confirmed_suspected_recent14 = sum(case_type %in% c("Confirmed case", "Suspected case") &
                                           !is.na(date_onset) &
                                           date_onset >= recent_start & date_onset <= complete_thru),
      .groups = "drop"
    )

  ref_tbl(level) |>
    left_join(counts, by = "area") |>
    mutate(across(where(is.numeric) & !population, \(x) replace_na(x, 0L))) |>
    mutate(
      confirmed_rate_per_10k                    = rate_per(confirmed, population, 1e4),
      confirmed_suspected_rate_per_10k          = rate_per(confirmed_suspected, population, 1e4),
      deaths_rate_per_10k                       = rate_per(deaths, population, 1e4),
      confirmed_recent14_rate_per_10k           = rate_per(confirmed_recent14, population, 1e4),
      confirmed_suspected_recent14_rate_per_10k = rate_per(confirmed_suspected_recent14, population, 1e4),
      cfr_naive_pct    = ifelse(confirmed == 0, NA_real_, round(100 * deaths_confirmed / confirmed, 1)),
      cfr_small_denom  = as.integer(confirmed < cfr_small_denom_threshold)
    )
}

# -- alerts (already aggregated: sum the daily counts) ------------------------

agg_alerts <- function(level) {
  by <- if (level == "ward") "ward" else "health_zone"
  counts <- dat$alerts |>
    mutate(area = .data[[by]]) |>
    group_by(area) |>
    summarise(raised = sum(alerts), investigated = sum(investigated),
              validated = sum(validated), .groups = "drop")
  ref_tbl(level) |> select(-population) |>
    left_join(counts, by = "area") |>
    mutate(across(where(is.numeric), \(x) replace_na(x, 0))) |>
    mutate(pct_investigated = rate_per(investigated, raised, 100),
           pct_validated    = rate_per(validated, raised, 100))
}

# -- contacts (ward = residence of the NAMING CASE, per data dictionary) ------

agg_contacts <- function(level) {
  by <- if (level == "ward") "ward" else "health_zone"
  counts <- dat$contacts |>
    mutate(area = .data[[by]]) |>
    group_by(area) |>
    summarise(
      named                  = n(),
      status_under_followup  = sum(status == "under_followup"),
      status_lost_to_followup = sum(status == "lost_to_followup"),
      status_case            = sum(status == "case"),
      status_unknown         = sum(status == "unknown"),
      traced                 = status_under_followup + status_case,
      .groups = "drop"
    )
  ref_tbl(level) |> select(-population) |>
    left_join(counts, by = "area") |>
    mutate(across(where(is.numeric), \(x) replace_na(x, 0L))) |>
    mutate(pct_traced = rate_per(traced, named, 100))
}

# -- serosurvey (ward = residence of the NAMING CASE, per data dictionary) ----

agg_serosurvey <- function(level) {
  by <- if (level == "ward") "ward" else "health_zone"
  counts <- dat$serosurvey |>
    mutate(area = .data[[by]]) |>
    group_by(area) |>
    summarise(sampled = n(),
              positive = sum(result == "positive"),
              negative = sum(result == "negative"),
              .groups = "drop")
  ref_tbl(level) |> select(-population) |>
    left_join(counts, by = "area") |>
    mutate(across(where(is.numeric), \(x) replace_na(x, 0L))) |>
    mutate(pct_positive = rate_per(positive, sampled, 100))
}

# -- vaccinations (doses, not persons) ----------------------------------------

agg_vaccinations <- function(level) {
  by <- if (level == "ward") "ward" else "health_zone"
  counts <- dat$vaccinations |>
    mutate(area = .data[[by]]) |>
    group_by(area) |>
    summarise(doses = sum(doses), .groups = "drop")
  ref_tbl(level) |>
    left_join(counts, by = "area") |>
    mutate(doses = replace_na(doses, 0)) |>
    mutate(doses_per_10k = rate_per(doses, population, 1e4))
}

# -- facilities ---------------------------------------------------------------

agg_facilities <- function(level) {
  fac <- dat$facilities |>
    left_join(ward_ref |> select(ward, health_zone), by = "ward")
  by <- if (level == "ward") "ward" else "health_zone"
  counts <- fac |>
    mutate(area = .data[[by]]) |>
    group_by(area) |>
    summarise(facilities = n(), beds = sum(beds), .groups = "drop")
  ref_tbl(level) |> select(-population) |>
    left_join(counts, by = "area") |>
    mutate(across(where(is.numeric), \(x) replace_na(x, 0L)))
}

# ---- Build tables, add total rows, write wide CSVs --------------------------

aggregators <- list(
  linelist     = agg_linelist,
  contacts     = agg_contacts,
  vaccinations = agg_vaccinations,
  serosurvey   = agg_serosurvey,
  alerts       = agg_alerts,
  facilities   = agg_facilities
)

# recompute derived indicators on the totals row from summed counts (never averaged)
derived_recipes <- list(
  linelist = \(d) d |> mutate(
    confirmed_rate_per_10k                    = rate_per(confirmed, population, 1e4),
    confirmed_suspected_rate_per_10k          = rate_per(confirmed_suspected, population, 1e4),
    deaths_rate_per_10k                       = rate_per(deaths, population, 1e4),
    confirmed_recent14_rate_per_10k           = rate_per(confirmed_recent14, population, 1e4),
    confirmed_suspected_recent14_rate_per_10k = rate_per(confirmed_suspected_recent14, population, 1e4),
    cfr_naive_pct   = ifelse(confirmed == 0, NA_real_, round(100 * deaths_confirmed / confirmed, 1)),
    cfr_small_denom = as.integer(confirmed < cfr_small_denom_threshold)),
  contacts     = \(d) d |> mutate(pct_traced = rate_per(traced, named, 100)),
  vaccinations = \(d) d |> mutate(doses_per_10k = rate_per(doses, population, 1e4)),
  serosurvey   = \(d) d |> mutate(pct_positive = rate_per(positive, sampled, 100)),
  alerts       = \(d) d |> mutate(pct_investigated = rate_per(investigated, raised, 100),
                                  pct_validated    = rate_per(validated, raised, 100)),
  facilities   = \(d) d
)

add_total_row <- function(tbl, dataset) {
  derived_cols <- c("confirmed_rate_per_10k", "confirmed_suspected_rate_per_10k",
                    "deaths_rate_per_10k", "confirmed_recent14_rate_per_10k",
                    "confirmed_suspected_recent14_rate_per_10k", "cfr_naive_pct",
                    "cfr_small_denom", "pct_traced", "doses_per_10k", "pct_positive",
                    "pct_investigated", "pct_validated")
  totals <- tbl |>
    summarise(across(where(is.numeric) & !any_of(derived_cols), sum)) |>
    mutate(area = paste0(study_area, " (total)"))
  totals <- derived_recipes[[dataset]](totals)
  bind_rows(tbl, totals)
}

wide_tables <- list()
for (dataset in names(aggregators)) {
  for (level in c("ward", "health_zone")) {
    tbl <- aggregators[[dataset]](level) |> add_total_row(dataset)
    wide_tables[[paste(dataset, level, sep = "|")]] <- tbl
    write_csv(tbl, file.path(out_dir, sprintf("%s_counts_by_%s.csv", dataset, level)))
  }
}

# per-unit category sums must equal the dataset record count (nothing silently excluded)
ll_ward <- wide_tables[["linelist|ward"]] |> filter(!str_detect(area, "total"))
stopifnot(sum(ll_ward$records) == nrow(ll),
          all(ll_ward$confirmed + ll_ward$suspected + ll_ward$not_a_case == ll_ward$records),
          all(ll_ward$deaths + ll_ward$recovered + ll_ward$outcome_alive +
                ll_ward$outcome_pending == ll_ward$confirmed + ll_ward$suspected))

# ---- Combined long CSV -------------------------------------------------------

long_tbl <- imap(wide_tables, \(tbl, key) {
  parts <- str_split_1(key, fixed("|"))
  tbl |>
    pivot_longer(-area, names_to = "indicator", values_to = "value") |>
    mutate(spatial_level = parts[2], dataset = parts[1], .before = 1)
}) |> list_rbind() |>
  select(spatial_level, area, dataset, indicator, value)

write_csv(long_tbl, file.path(out_dir, "spatial_counts_long.csv"))

# ---- Mapping-ready geometry files -------------------------------------------

gj_ward <- areas |>
  select(ward, health_zone, area_km2) |>
  left_join(wide_tables[["linelist|ward"]] |>
              filter(!str_detect(area, "total")) |> rename(ward = area),
            by = "ward") |>
  left_join(wide_tables[["vaccinations|ward"]] |>
              filter(!str_detect(area, "total")) |>
              select(ward = area, doses, doses_per_10k),
            by = "ward")
stopifnot(nrow(gj_ward) == 30, !any(st_is_empty(gj_ward)))
ward_gj_path <- file.path(out_dir, "spatial_counts_by_ward.geojson")
if (file.exists(ward_gj_path)) file.remove(ward_gj_path)
st_write(gj_ward, ward_gj_path, quiet = TRUE)

gj_zone <- zones |>
  select(health_zone, area_km2) |>
  left_join(wide_tables[["linelist|health_zone"]] |>
              filter(!str_detect(area, "total")) |> rename(health_zone = area),
            by = "health_zone") |>
  left_join(wide_tables[["vaccinations|health_zone"]] |>
              filter(!str_detect(area, "total")) |>
              select(health_zone = area, doses, doses_per_10k),
            by = "health_zone")
stopifnot(nrow(gj_zone) == 5, !any(st_is_empty(gj_zone)))
zone_gj_path <- file.path(out_dir, "spatial_counts_by_health_zone.geojson")
if (file.exists(zone_gj_path)) file.remove(zone_gj_path)
st_write(gj_zone, zone_gj_path, quiet = TRUE)

# ---- Indicator dictionary ----------------------------------------------------

defs <- tribble(
  ~dataset, ~indicator, ~type, ~numerator, ~denominator, ~scale, ~rounding, ~notes,
  "linelist", "population", "count", "census population of the unit (areas.geojson; identical to population sheet summed over age groups)", NA, NA, "integer", "reference denominator, not a linelist count",
  "linelist", "records", "count", "all linelist rows (validated alerts)", NA, NA, "integer", "includes 'Not a case'",
  "linelist", "confirmed", "count", "case_type == 'Confirmed case'", NA, NA, "integer", NA,
  "linelist", "suspected", "count", "case_type == 'Suspected case'", NA, NA, "integer", "not yet tested at extract",
  "linelist", "not_a_case", "count", "case_type == 'Not a case'", NA, NA, "integer", "tested negative; kept so classification sums to records",
  "linelist", "confirmed_suspected", "count", "case_type in ('Confirmed case','Suspected case')", NA, NA, "integer", NA,
  "linelist", "deaths", "count", "outcome == 'died' among records not ruled out (case_type != 'Not a case')", NA, NA, "integer", NA,
  "linelist", "deaths_confirmed", "count", "outcome == 'died' among confirmed cases", NA, NA, "integer", "numerator of cfr_naive_pct",
  "linelist", "recovered", "count", "outcome == 'recovered' among records not ruled out", NA, NA, "integer", NA,
  "linelist", "outcome_alive", "count", "outcome == 'alive' among records not ruled out", NA, NA, "integer", NA,
  "linelist", "outcome_pending", "count", "outcome missing (blank) among records not ruled out", NA, NA, "integer", "blank outcome means pending per data dictionary",
  "linelist", "hospitalised", "count", "non-missing date_admission among records not ruled out", NA, NA, "integer", "no explicit hospitalisation flag in the data; derived from date_admission",
  "linelist", "confirmed_recent14", "count", "confirmed with date_onset in 2026-04-15..2026-04-28", NA, NA, "integer", "last 14 complete days by onset; cases with missing onset excluded from the window",
  "linelist", "confirmed_suspected_recent14", "count", "confirmed+suspected with date_onset in 2026-04-15..2026-04-28", NA, NA, "integer", "last 14 complete days by onset; cases with missing onset excluded from the window",
  "linelist", "confirmed_rate_per_10k", "rate", "confirmed", "population", "10000", "1 dp", "cumulative attack rate (confirmed)",
  "linelist", "confirmed_suspected_rate_per_10k", "rate", "confirmed + suspected", "population", "10000", "1 dp", "cumulative attack rate (confirmed + suspected)",
  "linelist", "deaths_rate_per_10k", "rate", "deaths", "population", "10000", "1 dp", NA,
  "linelist", "confirmed_recent14_rate_per_10k", "rate", "confirmed_recent14", "population", "10000", "1 dp", "recent (14-day) attack rate, user-requested",
  "linelist", "confirmed_suspected_recent14_rate_per_10k", "rate", "confirmed_suspected_recent14", "population", "10000", "1 dp", "recent (14-day) attack rate, user-requested",
  "linelist", "cfr_naive_pct", "percentage", "deaths_confirmed", "confirmed", "100", "1 dp", "naive CFR, user-requested; NA when confirmed == 0; interpret with caution where cfr_small_denom == 1",
  "linelist", "cfr_small_denom", "count", "1 if confirmed < 20, else 0", NA, NA, "integer", "flag for small CFR denominators, user-requested",
  "contacts", "named", "count", "all contact rows (contacts named by cases)", NA, NA, "integer", "ward/health_zone is the NAMING CASE's residence, not the contact's",
  "contacts", "status_under_followup", "count", "status == 'under_followup'", NA, NA, "integer", NA,
  "contacts", "status_lost_to_followup", "count", "status == 'lost_to_followup'", NA, NA, "integer", NA,
  "contacts", "status_case", "count", "status == 'case'", NA, NA, "integer", "contact became a notified case",
  "contacts", "status_unknown", "count", "status == 'unknown'", NA, NA, "integer", NA,
  "contacts", "traced", "count", "status in ('under_followup','case')", NA, NA, "integer", "reached by the tracing team; lost/unknown not counted as traced",
  "contacts", "pct_traced", "percentage", "traced", "named", "100", "1 dp", NA,
  "vaccinations", "population", "count", "census population of the unit (areas.geojson)", NA, NA, "integer", "reference denominator",
  "vaccinations", "doses", "count", "sum of daily doses in the vaccination register", NA, NA, "integer", "doses, not persons vaccinated",
  "vaccinations", "doses_per_10k", "rate", "doses", "population", "10000", "1 dp", "vaccination coverage proxy per 10,000 residents, user-requested; doses, not persons",
  "serosurvey", "sampled", "count", "all serosurvey rows (participants bled)", NA, NA, "integer", "ward/health_zone is the NAMING CASE's residence",
  "serosurvey", "positive", "count", "result == 'positive'", NA, NA, "integer", "raw antibody result, not corrected for test sensitivity/specificity",
  "serosurvey", "negative", "count", "result == 'negative'", NA, NA, "integer", NA,
  "serosurvey", "pct_positive", "percentage", "positive", "sampled", "100", "1 dp", NA,
  "alerts", "raised", "count", "sum of 'alerts' (alerts by date of alert)", NA, NA, "integer", NA,
  "alerts", "investigated", "count", "sum of 'investigated'", NA, NA, "integer", NA,
  "alerts", "validated", "count", "sum of 'validated'", NA, NA, "integer", NA,
  "alerts", "pct_investigated", "percentage", "investigated", "raised", "100", "1 dp", NA,
  "alerts", "pct_validated", "percentage", "validated", "raised", "100", "1 dp", NA,
  "facilities", "facilities", "count", "number of facilities in the unit", NA, NA, "integer", NA,
  "facilities", "beds", "count", "sum of beds set aside for the outbreak", NA, NA, "integer", "the referral hospital also admits cases from other wards"
)
write_csv(defs, file.path(out_dir, "indicator_definitions.csv"))

# every indicator column in the outputs must have a definition row
out_indicators <- setdiff(unique(long_tbl$indicator), "population")
stopifnot(all(out_indicators %in% defs$indicator))

# ---- README ------------------------------------------------------------------

defs_md <- defs |>
  mutate(across(everything(), \(x) replace_na(as.character(x), ""))) |>
  (\(d) c(paste0("| ", paste(names(d), collapse = " | "), " |"),
          paste0("|", paste(rep("---", ncol(d)), collapse = "|"), "|"),
          pmap_chr(d, \(...) paste0("| ", paste(c(...), collapse = " | "), " |"))))()

missing_onset_conf <- sum(ll$case_type == "Confirmed case" & is.na(ll$date_onset))
missing_onset_cs   <- sum(ll$case_type %in% c("Confirmed case", "Suspected case") & is.na(ll$date_onset))

readme <- c(
  "# Spatial counts -- scenario B (Kirmi City, influenza A(H5N12))",
  "",
  sprintf("Generated by `scripts/descriptive/spatial_counts.R` on %s.", Sys.Date()),
  "",
  "## Note on paths (project-organisation override)",
  "",
  "The `spatial-counts` skill writes to `scripts/spatial_counts.R` and",
  "`outputs/spatial-counts/`. Per the `project-organisation` skill, which",
  "supersedes other skills' paths, the mapping used here is:",
  "",
  "| skill asked for | written to |",
  "|---|---|",
  "| `scripts/spatial_counts.R` | `scripts/descriptive/spatial_counts.R` |",
  "| `outputs/spatial-counts/*` | `outputs/descriptive/spatial/*` (same file names) |",
  "",
  "## Sources",
  "",
  "- Data: `data-scenario-B/processed/outbreak_data_2026-04-29_clean_anon.xlsx`",
  "  (cleaned, anonymised extract of 2026-04-29; data complete through 2026-04-28).",
  "  Sheets used: linelist, contacts, vaccinations, serosurvey, alerts,",
  "  facilities, population; mobility checked spatially but not aggregated",
  "  (it holds contact shares, not countable events). Variable meanings taken",
  "  from the workbook's `data_dictionary` sheet.",
  "- Reference geography: `data-scenario-B/raw/areas.geojson` (30 wards, with",
  "  population, area_km2, health_zone) and `data-scenario-B/raw/health_zones.geojson`",
  "  (5 health zones, with population).",
  sprintf("- Population denominators: taken from **areas.geojson / health_zones.geojson**; the workbook's population sheet (ward x age group) sums to **identical** ward totals (agreement checked in the script: %s). Health-zone populations equal the sum of their wards (%s).",
          pop_sources_agree, zone_pop_consistent),
  "",
  "## Spatial levels",
  "",
  "- **ward** (30 units) -- the finest level in every sheet.",
  "- **health_zone** (5 units) -- wards nest exactly in zones; every dataset's",
  "  ward -> health_zone pairs match areas.geojson.",
  "",
  "## Output files",
  "",
  "- `linelist_counts_by_ward.csv` / `linelist_counts_by_health_zone.csv` -- cases by classification, deaths, recovered, alive, pending, hospitalised (admissions), cumulative and recent-14-day counts, attack rates per 10,000, naive CFR with small-denominator flag.",
  "- `contacts_counts_by_ward.csv` / `contacts_counts_by_health_zone.csv` -- contacts named, follow-up status breakdown, traced, % traced (attributed to the naming case's ward).",
  "- `vaccinations_counts_by_ward.csv` / `vaccinations_counts_by_health_zone.csv` -- doses given and doses per 10,000 residents.",
  "- `serosurvey_counts_by_ward.csv` / `serosurvey_counts_by_health_zone.csv` -- participants sampled, positive/negative, % positive (attributed to the naming case's ward).",
  "- `alerts_counts_by_ward.csv` / `alerts_counts_by_health_zone.csv` -- alerts raised, investigated, validated, % investigated, % validated.",
  "- `facilities_counts_by_ward.csv` / `facilities_counts_by_health_zone.csv` -- facilities and outbreak beds.",
  "- `spatial_counts_long.csv` -- all of the above in long form (`spatial_level`, `area`, `dataset`, `indicator`, `value`): the handoff format.",
  "- `spatial_counts_by_ward.geojson` / `spatial_counts_by_health_zone.geojson` -- reference geometries joined with the linelist indicators and vaccination doses: choropleth-ready.",
  "- `checks_spatial_variables.csv` -- unmatched values, unmatched reference units, missing spatial info, per dataset and variable.",
  "- `indicator_definitions.csv` -- definition of every indicator (also rendered below).",
  "",
  "Each wide CSV ends with a `Kirmi City (total)` row; totals are computed from",
  "summed counts, never by averaging per-unit rates.",
  "",
  "## Headline checks",
  "",
  sprintf("- Geography match: all 30 wards and all 5 health zones in every sheet match the geojson exactly (unmatched values: %d; reference units receiving no linelist records: %d).",
          n_unmatched_values,
          checks |> filter(dataset == "linelist", check == "unmatched_reference_unit") |> nrow()),
  sprintf("- Missing spatial info: %s.",
          if (all(checks$n[checks$check == "missing"] == 0)) "none -- no record in any sheet is missing ward or health_zone"
          else "see checks_spatial_variables.csv"),
  sprintf("- Recent window: last 14 complete days by onset = %s to %s. %d confirmed (%d confirmed+suspected) records have a missing onset date and cannot enter the recent window; they remain in cumulative counts.",
          recent_start, complete_thru, missing_onset_conf, missing_onset_cs),
  "",
  "## Caveats for map readers",
  "",
  "- `suspected` are untested at extract; some will become confirmed, some ruled out.",
  "- `cfr_naive_pct` is deaths-to-date / confirmed-to-date: it ignores pending outcomes and reporting delay; `cfr_small_denom == 1` flags wards with < 20 confirmed cases, where the CFR is unstable.",
  "- `hospitalised` is derived from a non-missing `date_admission` (no explicit flag exists); the referral hospital (Ilvelko) also admits cases from other wards, so facility-based burden is not the same as residence-based counts.",
  "- Contacts and serosurvey rows are located by the **naming case's** residence, not the contact's.",
  "- `doses_per_10k` counts doses, not persons vaccinated.",
  "- Counts are by ward of residence as recorded; whether a map should use residence or place of reporting is an epidemiological choice to confirm.",
  "",
  "## Definitions",
  "",
  defs_md,
  ""
)
writeLines(readme, file.path(out_dir, "README.md"))

# ---- Console summary ---------------------------------------------------------

top5 <- function(col) {
  ll_ward |> arrange(desc(.data[[col]])) |> slice_head(n = 5) |>
    select(area, population, confirmed, all_of(col))
}
message("\nTop 5 wards by cumulative confirmed attack rate per 10k:")
print(top5("confirmed_rate_per_10k"))
message("\nTop 5 wards by recent 14-day confirmed attack rate per 10k:")
print(top5("confirmed_recent14_rate_per_10k"))
message("\nDone. Outputs in ", out_dir)
