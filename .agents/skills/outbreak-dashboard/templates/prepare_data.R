# Prepare linelist and boundary data for the epishiny dashboard.
#
# Run from the project root:  Rscript scripts/reporting/dashboard/prepare_data.R
# Writes:  scripts/reporting/dashboard/data/linelist.rds, areas.rds, meta.rds,
#          scripts/reporting/dashboard/data/data_checks.csv
#
# Adapt ONLY the CONFIGURATION block to the dataset; the code below reads
# every dataset-specific value from it.

suppressPackageStartupMessages({
  library(readxl)
  library(dplyr)
  library(sf)
})

# ---- CONFIGURATION -----------------------------------------------------------
# Every dataset-specific value lives here. Inputs are the cleaned (C3)
# workbook from clean-linelist and the join-checked GeoJSON — never raw/.
linelist_file  <- "<data folder>/processed/<cleaned_workbook>.xlsx"  # C3 output
linelist_sheet <- "<Linelist sheet name>"
geo_file       <- "<data folder>/processed/<areas>.geojson"
geo_name_var   <- "<area name column>"   # in the geojson AND the linelist
geo_pop_var    <- "<population column>"  # in the geojson (for attack rates)
extract_date   <- as.Date("<YYYY-MM-DD>")
out_dir        <- "scripts/reporting/dashboard/data"

# Column roles in the linelist
id_var         <- "<record id column>"
name_vars      <- c("<name column>")     # direct identifiers: dropped before saving
case_type_var  <- "<classification column>"
sex_var        <- "<sex column>"
age_var        <- "<numeric age column>"
outcome_var    <- "<outcome column>"
hospital_var   <- "<hospital column>"    # NA if none
date_prefix    <- "date_"                # date columns start with this

# Factor codes as recorded in the data -> labels shown in the app
case_type_levels <- c("<confirmed code>", "<suspected code>", "<not a case code>")
case_type_labels <- c("Confirmed case", "Suspected case", "Not a case")
sex_levels       <- c("<female code>", "<male code>")
sex_labels       <- c("Female", "Male")
outcome_levels   <- c("<died code>", "<recovered code>", "<pending code>")
outcome_labels   <- c("Died", "Recovered", "Pending")

# Age groups matching the population denominators, used as a group variable
age_breaks     <- c(0, 5, 15, 65, Inf)
age_labels     <- c("0-4", "5-14", "15-64", "65+")

# Deduplication is OFF by default: C3 data from clean-linelist is already
# deduplicated, and removing again risks dropping legitimate repeats.
# Set TRUE only when the input did NOT come through the cleaning pipeline.
dedupe         <- FALSE
# -------------------------------------------------------------------------------

dir.create(out_dir, showWarnings = FALSE, recursive = TRUE)

# ---- Load ----------------------------------------------------------------------
ll_raw <- read_excel(linelist_file, sheet = linelist_sheet)
areas  <- read_sf(geo_file)

# ---- Clean ---------------------------------------------------------------------
# Duplicates (only when dedupe = TRUE): rows identical on every column except
# the id are treated as the same record entered twice.
dup <- if (isTRUE(dedupe)) duplicated(select(ll_raw, -all_of(id_var))) else
  rep(FALSE, nrow(ll_raw))

ll <- ll_raw[!dup, ] |>
  select(-any_of(name_vars)) |>                       # never ship names to the app
  mutate(
    across(starts_with(date_prefix), as.Date),        # epishiny works on Date columns
    case_type = factor(.data[[case_type_var]],
                       levels = case_type_levels, labels = case_type_labels),
    sex       = factor(.data[[sex_var]], levels = sex_levels, labels = sex_labels),
    age_group = cut(.data[[age_var]], breaks = age_breaks,
                    labels = age_labels, right = FALSE),
    outcome   = factor(coalesce(.data[[outcome_var]], outcome_levels[3]),
                       levels = outcome_levels, labels = outcome_labels)
  )
if (!is.na(hospital_var)) {
  ll <- mutate(ll, hospital = coalesce(.data[[hospital_var]], "Not admitted"))
}

# ---- Checks ----------------------------------------------------------------------
date_cols <- names(ll)[startsWith(names(ll), date_prefix)]
onset_col  <- date_cols[1]   # TODO set explicitly if the first date is not onset
report_col <- "<date of report column>"
checks <- tibble::tribble(
  ~check, ~n,
  "Rows in source",                               nrow(ll_raw),
  "Duplicate rows removed",                       sum(dup),
  "Records kept",                                 nrow(ll),
  "Confirmed",                                    sum(ll$case_type == "Confirmed case", na.rm = TRUE),
  "Suspected",                                    sum(ll$case_type == "Suspected case", na.rm = TRUE),
  "Not a case",                                   sum(ll$case_type == "Not a case", na.rm = TRUE),
  "Classification missing or unrecognised",       sum(is.na(ll$case_type)),
  "Onset date missing",                           sum(is.na(ll[[onset_col]])),
  "Age missing",                                  sum(is.na(ll[[age_var]])),
  "Sex missing or unrecognised",                  sum(is.na(ll$sex)),
  "Area not in boundaries",                       sum(!ll[[geo_name_var]] %in% areas[[geo_name_var]]),
  "Any date after the extract date",              sum(sapply(date_cols, \(v) sum(ll[[v]] > extract_date, na.rm = TRUE))),
  "Onset after report date",                      sum(ll[[onset_col]] > ll[[report_col]], na.rm = TRUE),
  "Deaths among confirmed and suspected",         sum(ll$outcome == "Died" & ll$case_type != "Not a case", na.rm = TRUE)
)
print(checks, n = Inf)
write.csv(checks, file.path(out_dir, "data_checks.csv"), row.names = FALSE)

if (any(!ll[[geo_name_var]] %in% areas[[geo_name_var]])) {
  stop("Some linelist places do not match the boundary names: fix before building the map.")
}

# Onset-to-report delay among cases: tells the user how much of the recent
# epicurve is still incomplete. (If estimate-delays has already fitted this
# delay, prefer its summary in outputs/modelling/delays/ and record that here.)
cases <- filter(ll, case_type != "Not a case")
delay <- as.numeric(cases[[report_col]] - cases[[onset_col]])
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
