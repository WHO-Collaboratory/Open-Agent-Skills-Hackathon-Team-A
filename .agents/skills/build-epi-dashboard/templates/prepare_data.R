# Prepare linelist and boundary data for the epishiny dashboard.
#
# Run from the project root:  Rscript dashboard/prepare_data.R
# Writes:  dashboard/data/linelist.rds, dashboard/data/areas.rds,
#          dashboard/data/meta.rds, dashboard/data/data_checks.csv
#
# Adapt the CONFIGURATION block and the column names in "Clean" to the data.

suppressPackageStartupMessages({
  library(readxl)
  library(dplyr)
  library(sf)
})

# ---- CONFIGURATION -----------------------------------------------------------
linelist_file  <- "data-scenario-A/processed/outbreak_data_processed_2027-01-09.xlsx"
linelist_sheet <- "Linelist"
geo_file       <- "data-scenario-A/processed/areas.geojson"
geo_name_var   <- "sub_county"   # place-name column in the geojson, also in the linelist
geo_pop_var    <- "population"   # population column in the geojson (for attack rates)
extract_date   <- as.Date("2027-01-09")
out_dir        <- "dashboard/data"
# Age groups matching the population denominators, used as a group variable
age_breaks     <- c(0, 5, 15, 65, Inf)
age_labels     <- c("0-4", "5-14", "15-64", "65+")

dir.create(out_dir, showWarnings = FALSE, recursive = TRUE)

# ---- Load ----------------------------------------------------------------------
ll_raw <- read_excel(linelist_file, sheet = linelist_sheet)
areas  <- read_sf(geo_file)

# ---- Clean ---------------------------------------------------------------------
# Duplicates: the same record entered twice under different ids. Rows identical
# on every column except the id are treated as duplicates.
dup <- duplicated(select(ll_raw, -id))

ll <- ll_raw[!dup, ] |>
  select(-any_of(c("case_name"))) |>                  # never ship names to the app
  mutate(
    across(starts_with("date_"), as.Date),            # epishiny works on Date columns
    case_type = factor(case_type, levels = c("Confirmed case", "Suspected case", "Not a case")),
    sex       = factor(sex, levels = c("f", "m"), labels = c("Female", "Male")),
    age_group = cut(age, breaks = age_breaks, labels = age_labels, right = FALSE),
    outcome   = factor(
      coalesce(outcome, "pending"),
      levels = c("died", "recovered", "pending"),
      labels = c("Died", "Recovered", "Pending")
    ),
    hospital  = coalesce(hospital, "Not admitted")
  )

# ---- Checks ----------------------------------------------------------------------
date_cols <- names(ll)[startsWith(names(ll), "date_")]
checks <- tibble::tribble(
  ~check, ~n,
  "Rows in source",                               nrow(ll_raw),
  "Duplicate rows removed",                       sum(dup),
  "Records kept",                                 nrow(ll),
  "Confirmed",                                    sum(ll$case_type == "Confirmed case", na.rm = TRUE),
  "Suspected",                                    sum(ll$case_type == "Suspected case", na.rm = TRUE),
  "Not a case",                                   sum(ll$case_type == "Not a case", na.rm = TRUE),
  "Classification missing or unrecognised",       sum(is.na(ll$case_type)),
  "Onset date missing",                           sum(is.na(ll$date_onset)),
  "Age missing",                                  sum(is.na(ll$age)),
  "Sex missing or unrecognised",                  sum(is.na(ll$sex)),
  "Sub-county not in boundaries",                 sum(!ll[[geo_name_var]] %in% areas[[geo_name_var]]),
  "Any date after the extract date",              sum(sapply(date_cols, \(v) sum(ll[[v]] > extract_date, na.rm = TRUE))),
  "Onset after report date",                      sum(ll$date_onset > ll$date_reporting, na.rm = TRUE),
  "Deaths among confirmed and suspected",         sum(ll$outcome == "Died" & ll$case_type != "Not a case", na.rm = TRUE)
)
print(checks, n = Inf)
write.csv(checks, file.path(out_dir, "data_checks.csv"), row.names = FALSE)

if (any(!ll[[geo_name_var]] %in% areas[[geo_name_var]])) {
  stop("Some linelist places do not match the boundary names: fix before building the map.")
}

# Onset-to-report delay among cases: tells the user how much of the recent
# epicurve is still incomplete.
cases <- filter(ll, case_type != "Not a case")
delay <- as.numeric(cases$date_reporting - cases$date_onset)
delay <- delay[!is.na(delay) & delay >= 0]
meta <- list(
  extract_date = extract_date,
  source       = linelist_file,
  n_dups       = sum(dup),
  delay_median = median(delay),
  delay_p90    = unname(quantile(delay, 0.9)),
  delay_n      = length(delay)
)

# ---- Save -------------------------------------------------------------------------
areas <- areas |>
  select(all_of(c(geo_name_var, geo_pop_var))) |>
  st_make_valid()

saveRDS(ll,    file.path(out_dir, "linelist.rds"))
saveRDS(areas, file.path(out_dir, "areas.rds"))
saveRDS(meta,  file.path(out_dir, "meta.rds"))

message(sprintf(
  "Saved %d records (%d duplicates removed). Onset-to-report delay: median %s, 90th percentile %s days.",
  nrow(ll), sum(dup), meta$delay_median, meta$delay_p90
))
