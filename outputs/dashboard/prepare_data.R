# Prepare linelist and boundary data for the epishiny dashboard.
# Run from the project root:  Rscript outputs/dashboard/prepare_data.R
# Adapted from .agents/skills/build-epi-dashboard/templates/prepare_data.R
# to the pipeline-cleaned workbook (snake_case schema).

suppressPackageStartupMessages({
  library(readxl)
  library(dplyr)
  library(sf)
})

# ---- CONFIGURATION -----------------------------------------------------------
linelist_file  <- "data-scenario-A/cleaned/outbreak_data_2027-01-09_clean.xlsx"
linelist_sheet <- "Linelist"
geo_file       <- "data-scenario-A/raw/areas.geojson"
geo_name_var   <- "sub_county"
geo_pop_var    <- "population"
extract_date   <- as.Date("2027-01-09")
out_dir        <- "outputs/dashboard/data"
age_breaks     <- c(0, 5, 15, 65, Inf)
age_labels     <- c("0-4", "5-14", "15-64", "65+")

dir.create(out_dir, showWarnings = FALSE, recursive = TRUE)

# ---- Load ----------------------------------------------------------------------
ll_raw <- read_excel(linelist_file, sheet = linelist_sheet)
areas  <- read_sf(geo_file)

# ---- Clean ---------------------------------------------------------------------
# The cleaning pipeline already removed exact duplicates; this re-checks rows
# identical on every substantive column (ignoring ids and imputation flags).
# (name stays in the comparison: rows differing only in id are the same
# record under two ids; the pipeline flagged these as D4 for human review)
dup <- duplicated(select(ll_raw, -any_of(c("case_id", "row_id"))))

ll <- ll_raw[!dup, ] |>
  select(-any_of(c("name", "name_imputed"))) |>       # never ship names to the app
  mutate(
    across(starts_with("date_"), as.Date),
    age = suppressWarnings(as.numeric(age)),
    case_type = factor(classification,
                       levels = c("confirmed", "suspected", "not_a_case"),
                       labels = c("Confirmed case", "Suspected case", "Not a case")),
    sex       = factor(sex, levels = c("female", "male"), labels = c("Female", "Male")),
    age_group = cut(age, breaks = age_breaks, labels = age_labels, right = FALSE),
    outcome   = factor(
      coalesce(outcome, "pending"),
      levels = c("died", "recovered", "pending"),
      labels = c("Died", "Recovered", "Pending")
    ),
    hospital  = coalesce(hospital_name, "Not admitted")
  )

# ---- Checks ----------------------------------------------------------------------
date_cols <- names(ll)[startsWith(names(ll), "date_")]
checks <- tibble::tribble(
  ~check, ~n,
  "Rows in source",                               nrow(ll_raw),
  "Duplicate rows removed here",                  sum(dup),
  "Records kept",                                 nrow(ll),
  "Confirmed",                                    sum(ll$case_type == "Confirmed case", na.rm = TRUE),
  "Suspected",                                    sum(ll$case_type == "Suspected case", na.rm = TRUE),
  "Not a case",                                   sum(ll$case_type == "Not a case", na.rm = TRUE),
  "Classification missing or unrecognised",       sum(is.na(ll$case_type)),
  "Onset date missing",                           sum(is.na(ll$date_of_onset)),
  "Age missing",                                  sum(is.na(ll$age)),
  "Sex missing or unrecognised",                  sum(is.na(ll$sex)),
  "Sub-county not in boundaries",                 sum(!ll$sub_county %in% areas[[geo_name_var]]),
  "Any date after the extract date",              sum(sapply(date_cols, \(v) sum(ll[[v]] > extract_date, na.rm = TRUE))),
  "Onset after report date",                      sum(ll$date_of_onset > ll$date_of_notification, na.rm = TRUE),
  "Deaths among confirmed and suspected",         sum(ll$outcome == "Died" & ll$case_type != "Not a case", na.rm = TRUE)
)
print(checks, n = Inf)
write.csv(checks, file.path(out_dir, "data_checks.csv"), row.names = FALSE)

if (any(!ll$sub_county %in% areas[[geo_name_var]])) {
  stop("Some linelist places do not match the boundary names: fix before building the map.")
}

# Onset-to-report delay among cases: marks the incomplete recent period.
cases <- filter(ll, case_type != "Not a case")
delay <- as.numeric(cases$date_of_notification - cases$date_of_onset)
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
  "Saved %d records (%d duplicates removed here). Onset-to-report delay: median %s, 90th percentile %s days.",
  nrow(ll), sum(dup), meta$delay_median, meta$delay_p90
))
