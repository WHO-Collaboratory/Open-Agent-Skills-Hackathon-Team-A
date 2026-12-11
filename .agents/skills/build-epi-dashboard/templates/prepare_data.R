# Prepare a case linelist and boundary data for the epishiny dashboard.
#
# Run from the project root:  Rscript dashboard/prepare_data.R
# Writes:  dashboard/data/linelist.rds, dashboard/data/areas.rds,
#          dashboard/data/meta.rds, dashboard/data/data_checks.csv
#
# Edit only the CONFIGURATION block. Everything dataset-specific lives there:
# file paths, column names, category codes and labels. app.R reads its settings
# from meta.rds, so it normally needs no data-specific edits.

suppressPackageStartupMessages({
  library(dplyr)
  library(sf)
})

`%||%` <- function(x, y) if (is.null(x)) y else x

# ---- CONFIGURATION ---------------------------------------------------------------
config <- list(
  # Files. The linelist can be .xlsx/.xls, .csv, .tsv, .rds or .parquet;
  # boundaries anything sf::read_sf() reads (.geojson, .shp, .gpkg).
  linelist_file  = "path/to/linelist.xlsx",
  linelist_sheet = NULL,              # Excel sheet name or number; NULL = first sheet
  geo_file       = "path/to/boundaries.geojson",
  geo_name_var   = "name",            # area-name column in the boundaries
  geo_pop_var    = "population",      # population column in the boundaries; NULL if none
  out_dir        = "dashboard/data",

  # Text shown on the dashboard
  title          = "Outbreak dashboard",          # e.g. "<Disease> outbreak, <Area>"
  place_label    = "Area",                        # e.g. "District", "Sub-county"
  extract_date   = NULL,              # as.Date("YYYY-MM-DD"); NULL = latest date in the data

  # Column mapping: linelist column names. Set an optional column to NULL if
  # the data has none.
  cols = list(
    id             = "id",            # optional: record id (ignored when de-duplicating)
    place          = "place",         # required: values must match geo_name_var
    age            = "age",           # optional: numeric age in years (person module)
    sex            = "sex",           # optional (person module)
    classification = "case_class",    # optional: confirmed / probable / suspected / not a case
    outcome        = "outcome"        # optional: died / recovered (CFR line)
  ),
  # Date columns offered in the dashboard: names = labels, values = columns.
  # The first one is the default epicurve axis (usually onset). At least one.
  date_vars = c(
    "Date of onset"  = "date_onset",
    "Date of report" = "date_report"
  ),
  report_date = "date_report",        # optional: used for the reporting delay; NULL if none

  # De-duplication. "ignore_id": rows identical on every column except the id
  # are duplicates (catches re-entry under a new id; only safe when the linelist
  # has enough columns to tell cases apart). "exact": only fully identical rows.
  dedup_rule = "ignore_id",

  # Direct identifiers removed before saving (names, phone numbers, addresses...)
  drop_cols = c("name", "surname", "phone", "address"),

  # Value recoding: raw value = label, in display order. Raw values not listed
  # become NA ("Not recorded"). NULL = keep values as they are.
  sex_levels            = c(f = "Female", m = "Male"),
  female_level          = "Female",   # labels the age pyramid uses for each side
  male_level            = "Male",
  classification_levels = c(
    confirmed = "Confirmed", probable = "Probable",
    suspected = "Suspected", not_a_case = "Not a case"
  ),
  case_levels    = c("Confirmed", "Probable", "Suspected"),  # labels shown as cases
  outcome_levels = c(died = "Died", recovered = "Recovered"),
  outcome_blank  = "Pending",         # label for a blank outcome; NULL to keep NA
  death_level     = "Died",           # outcome labels for the CFR line
  recovered_level = "Recovered",

  # Other categorical columns offered as group variables: names = labels.
  extra_group_vars = c(),             # e.g. c("Hospital" = "hospital")
  blank_labels     = c(),             # e.g. c(hospital = "Not admitted")

  # Age groups matching the population denominators (used as a group variable)
  # and the age-pyramid bands.
  age_breaks     = c(0, 5, 15, 65, Inf),
  age_labels     = c("0-4", "5-14", "15-64", "65+"),
  pyramid_breaks = c(0, 5, 15, 25, 35, 45, 55, 65, Inf),

  # Outputs of other analyses shown in extra modules (see
  # references/extra-modules.md): name = short name, value = path. Each is
  # copied to <out_dir>/extra/<name>.<ext>. Empty = core dashboard only.
  extra_outputs = c()                 # e.g. c(forecast = "outputs/forecast/main/forecast_timeseries.csv")
)
# ---- END CONFIGURATION ------------------------------------------------------------

cc <- config$cols
dir.create(config$out_dir, showWarnings = FALSE, recursive = TRUE)

# ---- Load --------------------------------------------------------------------------
read_linelist <- function(path, sheet = NULL) {
  ext <- tolower(tools::file_ext(path))
  switch(ext,
    xlsx = , xls = readxl::read_excel(path, sheet = sheet %||% 1, guess_max = 1e5),
    csv     = readr::read_csv(path, show_col_types = FALSE, guess_max = 1e5),
    tsv     = readr::read_tsv(path, show_col_types = FALSE, guess_max = 1e5),
    rds     = readRDS(path),
    parquet = arrow::read_parquet(path),
    stop("Unsupported linelist format: .", ext)
  )
}
ll_raw <- as_tibble(read_linelist(config$linelist_file, config$linelist_sheet))
areas  <- read_sf(config$geo_file)

# Stop early if the mapping names columns that are not there.
mapped <- c(unlist(cc), unname(config$date_vars), config$report_date,
            unname(config$extra_group_vars))
missing_cols <- setdiff(mapped, names(ll_raw))
if (length(missing_cols)) {
  stop("Columns in the configuration but not in the linelist: ",
       paste(missing_cols, collapse = ", "))
}
geo_cols <- c(config$geo_name_var, config$geo_pop_var)
if (length(setdiff(geo_cols, names(areas)))) {
  stop("Columns not in the boundaries: ", paste(setdiff(geo_cols, names(areas)), collapse = ", "))
}

# ---- Helpers -----------------------------------------------------------------------
# Convert to Date. Excel gives POSIXct or serial numbers; text must be ISO or
# day/month/year. Values that fail to parse are counted in the checks.
to_date <- function(x) {
  if (inherits(x, "Date")) return(x)
  if (inherits(x, "POSIXt")) return(as.Date(x))
  if (is.numeric(x)) return(as.Date(x, origin = "1899-12-30"))
  x <- trimws(as.character(x))
  x[x == ""] <- NA
  as.Date(x, optional = TRUE, tryFormats = c("%Y-%m-%d", "%d/%m/%Y", "%d-%m-%Y", "%Y/%m/%d"))
}

# Recode raw codes to labelled factor levels. Blank becomes `blank` if given.
recode_levels <- function(x, map = NULL, blank = NULL) {
  x <- trimws(as.character(x))
  x[x == ""] <- NA
  if (is.null(map)) {
    out <- x
    lev <- sort(unique(na.omit(x)))
  } else {
    out <- unname(map[x])
    lev <- unique(unname(map))
  }
  if (!is.null(blank)) {
    out[is.na(x)] <- blank
    lev <- unique(c(lev, blank))
  }
  factor(out, levels = lev)
}

# Values present in the data but absent from a recode map (become NA).
unmapped <- function(x, map) {
  if (is.null(map)) return(0L)
  x <- trimws(as.character(x))
  sum(!is.na(x) & x != "" & !x %in% names(map))
}

# ---- Clean -------------------------------------------------------------------------
# Duplicates: see dedup_rule in the configuration.
dup <- if (config$dedup_rule == "exact") duplicated(ll_raw) else duplicated(select(ll_raw, -any_of(cc$id)))
ll  <- ll_raw[!dup, ]

date_cols <- unique(c(unname(config$date_vars), config$report_date))
date_text_na <- sapply(date_cols, \(v) sum(!is.na(ll[[v]]) & trimws(as.character(ll[[v]])) != ""))
ll <- mutate(ll, across(all_of(date_cols), to_date))
date_unparsed <- date_text_na - sapply(date_cols, \(v) sum(!is.na(ll[[v]])))

recoded <- list(sex = config$sex_levels, classification = config$classification_levels,
                outcome = config$outcome_levels)
recoded <- recoded[names(recoded) %in% names(Filter(Negate(is.null), cc))]
n_unmapped <- vapply(names(recoded), \(v) unmapped(ll[[cc[[v]]]], recoded[[v]]), integer(1))

# Standard internal names, so app.R does not depend on the source column names.
ll <- ll |>
  mutate(place = as.character(.data[[cc$place]]))
if (!is.null(cc$classification)) {
  ll$classification <- recode_levels(ll[[cc$classification]], config$classification_levels)
}
if (!is.null(cc$sex))     ll$sex     <- recode_levels(ll[[cc$sex]], config$sex_levels)
if (!is.null(cc$outcome)) ll$outcome <- recode_levels(ll[[cc$outcome]], config$outcome_levels, config$outcome_blank)
if (!is.null(cc$age)) {
  ll$age       <- suppressWarnings(as.numeric(ll[[cc$age]]))
  ll$age_group <- cut(ll$age, breaks = config$age_breaks, labels = config$age_labels, right = FALSE)
}
for (v in unname(config$extra_group_vars)) {
  blank <- if (v %in% names(config$blank_labels)) config$blank_labels[[v]]
  ll[[v]] <- recode_levels(ll[[v]], blank = blank)
}

# Keep only what the dashboard uses; this also drops identifiers.
keep <- c(cc$id, "place", "classification", "sex", "age", "age_group", "outcome",
          date_cols, unname(config$extra_group_vars))
ll <- ll |>
  select(any_of(keep)) |>
  select(-any_of(config$drop_cols))

# Cases = rows whose classification is a case level (all rows if no classification).
is_case <- if (is.null(cc$classification)) rep(TRUE, nrow(ll)) else ll$classification %in% config$case_levels
extract_date <- config$extract_date %||%
  max(do.call(c, lapply(date_cols, \(v) max(ll[[v]], na.rm = TRUE))), na.rm = TRUE)
onset_var <- unname(config$date_vars[1])

# ---- Checks --------------------------------------------------------------------------
chk <- function(check, n) tibble::tibble(check = check, n = as.integer(n))
checks <- bind_rows(
  chk("Rows in source", nrow(ll_raw)),
  chk(paste0("Duplicate rows removed (rule: ", config$dedup_rule, ")"), sum(dup)),
  chk("Records kept", nrow(ll)),
  if (!is.null(cc$classification)) bind_rows(
    lapply(levels(ll$classification), \(l) chk(paste0("Classification: ", l), sum(ll$classification == l, na.rm = TRUE))),
    chk("Classification missing or unrecognised", sum(is.na(ll$classification)))
  ),
  chk("Cases (shown on the dashboard)", sum(is_case)),
  chk(paste0(names(config$date_vars)[1], " missing among cases"), sum(is.na(ll[[onset_var]][is_case]))),
  chk(paste0("Date values that could not be parsed (", date_cols, ")"), date_unparsed),
  chk("Any date after the extract date",
      sum(sapply(date_cols, \(v) sum(ll[[v]] > extract_date, na.rm = TRUE)))),
  if (!is.null(config$report_date) && config$report_date != onset_var)
    chk("Onset after report date", sum(ll[[onset_var]] > ll[[config$report_date]], na.rm = TRUE)),
  if (!is.null(cc$age)) bind_rows(
    chk("Age missing among cases", sum(is.na(ll$age[is_case]))),
    chk("Age outside 0-120", sum(ll$age < 0 | ll$age > 120, na.rm = TRUE))
  ),
  if (!is.null(cc$sex)) chk("Sex missing or unrecognised among cases", sum(is.na(ll$sex[is_case]))),
  if (length(n_unmapped)) chk(paste0("Values not in the recode maps (", names(n_unmapped), ")"), n_unmapped),
  chk(paste0(config$place_label, " missing"), sum(is.na(ll$place))),
  chk(paste0(config$place_label, " not in boundaries"),
      sum(!is.na(ll$place) & !ll$place %in% areas[[config$geo_name_var]])),
  if (!is.null(cc$outcome)) chk("Deaths among cases", sum(ll$outcome[is_case] == config$death_level, na.rm = TRUE))
)
print(checks, n = Inf)
write.csv(checks, file.path(config$out_dir, "data_checks.csv"), row.names = FALSE)

bad_places <- setdiff(na.omit(ll$place), areas[[config$geo_name_var]])
if (length(bad_places)) {
  stop("Linelist places not in the boundaries (fix before building the map): ",
       paste(head(bad_places, 20), collapse = ", "))
}
if (sum(is_case) < 10) warning("Fewer than 10 cases after cleaning: check the case_levels mapping.")

# ---- Reporting delay -----------------------------------------------------------------
# Onset-to-report delay among cases: how much of the recent epicurve is incomplete.
delay <- numeric(0)
if (!is.null(config$report_date) && config$report_date != onset_var) {
  delay <- as.numeric(ll[[config$report_date]][is_case] - ll[[onset_var]][is_case])
  delay <- delay[!is.na(delay) & delay >= 0]
}

# ---- Group variables offered in the dashboard ---------------------------------------
group_vars <- c(
  if (!is.null(cc$classification)) c("Classification" = "classification"),
  setNames("place", config$place_label),
  if (!is.null(cc$sex)) c("Sex" = "sex"),
  if (!is.null(cc$age)) c("Age group" = "age_group"),
  if (!is.null(cc$outcome)) c("Outcome" = "outcome"),
  config$extra_group_vars
)

meta <- list(
  title           = config$title,
  place_label     = config$place_label,
  source          = basename(config$linelist_file),
  extract_date    = extract_date,
  n_dups          = sum(dup),
  date_vars       = config$date_vars,
  group_vars      = group_vars,
  case_levels     = if (!is.null(cc$classification)) config$case_levels,
  has_person      = !is.null(cc$age) && !is.null(cc$sex),
  female_level    = config$female_level,
  male_level      = config$male_level,
  pyramid_breaks  = config$pyramid_breaks,
  has_outcome     = !is.null(cc$outcome),
  death_level     = config$death_level,
  recovered_level = config$recovered_level,
  geo_name_var    = config$geo_name_var,
  geo_pop_var     = config$geo_pop_var,
  delay_median    = if (length(delay)) median(delay),
  delay_p90       = if (length(delay)) unname(quantile(delay, 0.9)),
  delay_n         = length(delay)
)

# ---- Extra analysis outputs ----------------------------------------------------------
# Copy into the app folder so it is self-contained, and record where each came from.
meta$extra <- list()
if (length(config$extra_outputs)) {
  extra_dir <- file.path(config$out_dir, "extra")
  dir.create(extra_dir, showWarnings = FALSE)
  for (nm in names(config$extra_outputs)) {
    src <- config$extra_outputs[[nm]]
    if (!file.exists(src)) stop("Extra output not found: ", src)
    dest <- file.path(extra_dir, paste0(nm, ".", tools::file_ext(src)))
    file.copy(src, dest, overwrite = TRUE)
    meta$extra[[nm]] <- list(source = src, file = file.path("data", "extra", basename(dest)), modified = as.Date(file.mtime(src)))
  }
  message("Copied extra outputs: ", paste(names(config$extra_outputs), collapse = ", "))
}

# ---- Save ------------------------------------------------------------------------------
areas <- areas |>
  select(all_of(geo_cols)) |>
  st_make_valid()

saveRDS(ll,    file.path(config$out_dir, "linelist.rds"))
saveRDS(areas, file.path(config$out_dir, "areas.rds"))
saveRDS(meta,  file.path(config$out_dir, "meta.rds"))

message(sprintf(
  "Saved %d records (%d duplicates removed), %d cases. Onset-to-report delay: %s.",
  nrow(ll), sum(dup), sum(is_case),
  if (length(delay)) sprintf("median %s, 90th percentile %s days", meta$delay_median, meta$delay_p90) else "not available"
))
