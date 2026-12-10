#!/usr/bin/env Rscript
# Reusable R Outbreak Data Schema Standardization Pipeline
#
# Implements WHO Go.Data core schemas/option sets (Linelist, Contacts, Serosurvey)
# and complementary public-health/geospatial standards (EWARS/IDSR, WHO MFL,
# OCHA COD-PS/COD-AB, Epiverse/socialmixr, RFC 7946, ISO 8601, ICD-10, LOINC, SNOMED CT).
#
# Usage (relative paths only):
#   Rscript clean_outbreak_data.R <input_dir> <output_dir> [disease_icd10]
# Example:
#   Rscript 2_scripts/clean_outbreak_data.R ../input .. B34.9

required_pkgs <- c("readxl", "dplyr", "stringr", "readr", "jsonlite", "writexl")
missing_pkgs <- required_pkgs[!vapply(required_pkgs, requireNamespace, logical(1), quietly = TRUE)]
if (length(missing_pkgs) > 0) {
  stop(
    "Missing required R package(s): ", paste(missing_pkgs, collapse = ", "),
    "\nInstall with: install.packages(c(", paste(sprintf('"%s"', missing_pkgs), collapse = ", "), "))",
    call. = FALSE
  )
}

suppressPackageStartupMessages({
  library(readxl)
  library(dplyr)
  library(stringr)
  library(readr)
  library(jsonlite)
  library(writexl)
})

# --- CLI arguments (relative paths) ---
args <- commandArgs(trailingOnly = TRUE)
input_dir <- if (length(args) >= 1) args[1] else "input"
output_dir <- if (length(args) >= 2) args[2] else "standardized_output"
disease_icd10 <- if (length(args) >= 3) args[3] else "B34.9"

dir_clean <- file.path(output_dir, "1_clean_data")
dir_tables <- file.path(dir_clean, "tables")
dir_restricted <- file.path(dir_clean, "restricted")
dir_summary <- file.path(output_dir, "3_cleansing_summary")
dir_dict <- file.path(output_dir, "4_data_dictionary")
for (d in c(dir_clean, dir_tables, dir_restricted, dir_summary, dir_dict)) {
  dir.create(d, recursive = TRUE, showWarnings = FALSE)
}

# --- Controlled Vocabularies (WHO Go.Data optionSets + extensions) ---
sex_map <- c(
  "f" = "female", "f." = "female", "female" = "female", "woman" = "female",
  "feminin" = "female", "féminin" = "female",
  "m" = "male", "m." = "male", "male" = "male", "man" = "male", "masculin" = "male",
  "u" = "unknown", "unk" = "unknown", "unknown" = "unknown"
)

class_map <- c(
  "confirmed case" = "confirmed", "confirmed" = "confirmed", "conf" = "confirmed",
  "conf." = "confirmed", "lab confirmed" = "confirmed",
  "confirmed_sympt" = "confirmed", "confirmed_asymp" = "confirmed",
  "probable" = "probable", "probable case" = "probable", "prob" = "probable",
  "suspected case" = "suspect", "suspected" = "suspect", "suspect" = "suspect",
  "not a case" = "not_a_case", "not case" = "not_a_case", "not_a_case" = "not_a_case",
  "discarded" = "not_a_case", "negative" = "not_a_case", "ruled out" = "not_a_case"
)

outcome_map <- c(
  "died" = "deceased", "dead" = "deceased", "deceased" = "deceased", "death" = "deceased",
  "recovered" = "recovered", "recov" = "recovered", "discharged" = "recovered",
  "alive" = "alive"
)

followup_map <- c(
  "under_followup" = "under_fup", "under_fup" = "under_fup", "under follow-up" = "under_fup",
  "lost_to_followup" = "lost_fup", "lost_fup" = "lost_fup", "lost to follow-up" = "lost_fup",
  "completed" = "completed", "follow-up completed" = "completed",
  "case" = "case", "became_case" = "case",
  "unknown" = "unknown", "died" = "died", "never_ill" = "never_ill"
)

result_map <- c(
  "positive" = "positive", "pos" = "positive", "+" = "positive",
  "negative" = "negative", "neg" = "negative", "-" = "negative",
  "inconclusive" = "inconclusive", "indeterminate" = "inconclusive"
)

loinc_result_map <- c("positive" = "LA6576-8", "negative" = "LA6577-6", "inconclusive" = "LA9663-1")
snomed_result_map <- c("positive" = "10828004", "negative" = "260385009", "inconclusive" = "419984006")
snomed_outcome_map <- c("deceased" = "419099009", "recovered" = "438949009", "alive" = "438949009")

# --- Helper Functions ---
clean_chr <- function(x) {
  out <- str_squish(as.character(x))
  out[out == "" | is.na(out)] <- NA_character_
  out
}

norm_name <- function(x) {
  tolower(clean_chr(x))
}

map_vocab_vec <- function(x, lut) {
  vals <- tolower(clean_chr(x))
  mapped <- unname(lut[vals])
  ifelse(is.na(vals), NA_character_, ifelse(is.na(mapped), clean_chr(x), mapped))
}

parse_age_vec <- function(x) {
  vals <- clean_chr(x)
  num_str <- str_match(vals, "^(\\d+)\\s*(?:yrs|years|yr|y|ans)?$")[, 2]
  age <- suppressWarnings(as.integer(num_str))
  age[!is.na(age) & (age < 0 | age > 120)] <- NA_integer_
  age
}

infer_dayfirst <- function(vec) {
  vals <- clean_chr(vec)
  m <- str_match(vals, "^(\\d{1,2})[/-](\\d{1,2})[/-](\\d{4})$")
  a <- suppressWarnings(as.integer(m[, 2]))
  b <- suppressWarnings(as.integer(m[, 3]))
  day_gt <- sum(!is.na(a) & a > 12 & b <= 12)
  mon_gt <- sum(!is.na(b) & b > 12 & a <= 12)
  day_gt >= mon_gt
}

parse_iso_date_vec <- function(x, dayfirst = TRUE) {
  if (inherits(x, "Date")) return(format(x, "%Y-%m-%d"))
  if (inherits(x, "POSIXt")) return(format(as.Date(x), "%Y-%m-%d"))
  vals <- clean_chr(x)
  res <- rep(NA_character_, length(vals))
  fmts <- c("%Y-%m-%d", "%Y/%m/%d", "%d %B %Y", "%d %b %Y", "%B %d, %Y", "%b %d, %Y")
  fmts <- c(fmts, if (dayfirst) c("%d/%m/%Y", "%d-%m-%Y", "%m/%d/%Y", "%m-%d-%Y") else c("%m/%d/%Y", "%m-%d-%Y", "%d/%m/%Y", "%d-%m-%Y"))
  for (fmt in fmts) {
    todo <- which(is.na(res) & !is.na(vals))
    if (length(todo) == 0) break
    parsed <- suppressWarnings(as.Date(vals[todo], format = fmt))
    ok <- !is.na(parsed)
    if (any(ok)) res[todo[ok]] <- format(parsed[ok], "%Y-%m-%d")
  }
  res
}

map_admin_vec <- function(x, canonical_admins) {
  vals <- clean_chr(x)
  low_canon <- setNames(canonical_admins, tolower(canonical_admins))
  vapply(vals, function(v) {
    if (is.na(v)) return(NA_character_)
    if (v %in% canonical_admins) return(v)
    lv <- tolower(v)
    if (lv %in% names(low_canon)) return(unname(low_canon[lv]))
    dists <- adist(lv, names(low_canon))[1, ]
    best_i <- which.min(dists)
    sim <- 1 - dists[best_i] / max(nchar(lv), nchar(names(low_canon)[best_i]))
    if (sim >= 0.72) return(canonical_admins[best_i])
    v
  }, character(1), USE.NAMES = FALSE)
}

# --- 1. Discover input files ---
xlsx_files <- list.files(input_dir, pattern = "\\.xlsx$", full.names = TRUE)
xlsx_files <- xlsx_files[!grepl("^~\\$", basename(xlsx_files))]
if (length(xlsx_files) == 0) stop("No .xlsx workbook found in ", input_dir)
xlsx_path <- xlsx_files[1]
sheets <- excel_sheets(xlsx_path)

extract_date <- str_extract(basename(xlsx_path), "\\d{4}-\\d{2}-\\d{2}")

geojson_files <- list.files(input_dir, pattern = "\\.geojson$", full.names = TRUE)
canonical_admins <- character(0)
if (length(geojson_files) > 0) {
  gj <- fromJSON(geojson_files[1], simplifyVector = FALSE)
  for (i in seq_along(gj$features)) {
    props <- gj$features[[i]]$properties
    sc <- clean_chr(props$sub_county %||% props[["Sub-county"]] %||% props$name)
    if (!is.na(sc)) {
      canonical_admins <- c(canonical_admins, sc)
      gj$features[[i]]$properties$sub_county <- sc
      gj$features[[i]]$properties$admin_code <- sprintf("ADM2_%03d", i)
    }
  }
  write_json(gj, file.path(dir_clean, "areas_standardized.geojson"), auto_unbox = TRUE, pretty = TRUE)
}

if (length(canonical_admins) == 0 && "Population" %in% sheets) {
  pop_tmp <- read_excel(xlsx_path, sheet = "Population")
  canonical_admins <- sort(unique(clean_chr(pop_tmp[[1]])))
}
admin_code_map <- setNames(sprintf("ADM2_%03d", seq_along(canonical_admins)), canonical_admins)

# --- 2. Standardize Linelist (Go.Data CASE) ---
ll_raw <- read_excel(xlsx_path, sheet = "Linelist", col_types = "text")
names(ll_raw) <- str_trim(names(ll_raw))
date_cols_ll <- intersect(c("onset_date", "Date notified", "date_test", "admission_date", "outcome_date", "first_contact", "last_contact"), names(ll_raw))
dayfirst <- infer_dayfirst(unlist(ll_raw[date_cols_ll], use.names = FALSE))

ll_clean <- tibble(
  raw_row = seq_len(nrow(ll_raw)) + 1L,
  original_case_id = clean_chr(ll_raw[["Case ID"]]),
  raw_name = clean_chr(ll_raw[["Name"]]),
  raw_cls = clean_chr(ll_raw[["Classification"]]),
  raw_sex = clean_chr(ll_raw[["Sex"]]),
  raw_age = clean_chr(ll_raw[["Age (years)"]]),
  raw_sc = clean_chr(ll_raw[["Sub-county"]]),
  raw_out = clean_chr(ll_raw[["Outcome"]]),
  classification = map_vocab_vec(ll_raw[["Classification"]], class_map),
  sex = map_vocab_vec(ll_raw[["Sex"]], sex_map),
  age_years = parse_age_vec(ll_raw[["Age (years)"]]),
  sub_county = map_admin_vec(ll_raw[["Sub-county"]], canonical_admins),
  onset_date = parse_iso_date_vec(ll_raw[["onset_date"]], dayfirst),
  date_notified = parse_iso_date_vec(ll_raw[["Date notified"]], dayfirst),
  date_test = parse_iso_date_vec(ll_raw[["date_test"]], dayfirst),
  admission_date = parse_iso_date_vec(ll_raw[["admission_date"]], dayfirst),
  hospital_name = clean_chr(ll_raw[["Hospital"]]),
  outcome = map_vocab_vec(ll_raw[["Outcome"]], outcome_map),
  outcome_date = parse_iso_date_vec(ll_raw[["outcome_date"]], dayfirst),
  first_contact_date = parse_iso_date_vec(ll_raw[["first_contact"]], dayfirst),
  last_contact_date = parse_iso_date_vec(ll_raw[["last_contact"]], dayfirst)
) %>%
  mutate(
    admin_code = unname(admin_code_map[sub_county]),
    outcome_snomed_ct = unname(snomed_outcome_map[outcome]),
    disease_icd10 = ifelse(classification %in% c("confirmed", "probable", "suspect"), disease_icd10, NA_character_),
    cleaning_comment = mapply(function(rc, cl, rs, sx, ra, ag, rsc, sc, ro, ou, oid, od, dn) {
      notes <- character(0)
      routine_cls <- c("Confirmed case", "Not a case", "Suspected case")
      routine_sex <- c("f", "F", "m", "M", "female", "Female", "male", "Male")
      routine_out <- c("died", "recovered", "alive")
      if (!is.na(rc) && !is.na(cl) && !(rc %in% routine_cls) && rc != cl) notes <- c(notes, paste0("classification: '", rc, "'->'", cl, "'"))
      if (!is.na(rs) && !is.na(sx) && !(rs %in% routine_sex) && rs != sx) notes <- c(notes, paste0("sex: '", rs, "'->'", sx, "'"))
      if (!is.na(ra) && !is.na(ag) && ra != as.character(ag)) notes <- c(notes, paste0("age_years: stripped unit ('", ra, "'->", ag, ")"))
      if (!is.na(rsc) && !is.na(sc) && rsc != sc) notes <- c(notes, paste0("sub_county: '", rsc, "'->'", sc, "'"))
      if (!is.na(ro) && !is.na(ou) && !(ro %in% routine_out) && ro != ou) notes <- c(notes, paste0("outcome: '", ro, "'->'", ou, "'"))
      if (is.na(oid)) notes <- c(notes, "case_id: generated_surrogate_id")
      if (!is.na(od) && !is.na(dn) && od > dn) notes <- c(notes, "FLAG: chronological_inversion (onset_date>date_notified)")
      if (length(notes) == 0) "" else paste(notes, collapse = "; ")
    }, raw_cls, classification, raw_sex, sex, raw_age, age_years, raw_sc, sub_county, raw_out, outcome, original_case_id, onset_date, date_notified, USE.NAMES = FALSE)
  )

# Remove exact standardized duplicates
n_before <- nrow(ll_clean)
ll_dedup <- ll_clean %>%
  distinct(across(-c(raw_row, raw_cls, raw_sex, raw_age, raw_sc, raw_out, cleaning_comment)), .keep_all = TRUE)
n_exact_dups <- n_before - nrow(ll_dedup)

# Assign pseudonymised surrogate case_id
missing_id_idx <- which(is.na(ll_dedup$original_case_id))
ll_dedup$case_id <- ifelse(is.na(ll_dedup$original_case_id), NA_character_, paste0("CASE_", ll_dedup$original_case_id))
if (length(missing_id_idx) > 0) {
  ll_dedup$case_id[missing_id_idx] <- sprintf("CASE_SYN_%04d", seq_along(missing_id_idx))
}

name_to_case <- ll_dedup %>%
  filter(!is.na(raw_name)) %>%
  mutate(nn = norm_name(raw_name)) %>%
  distinct(nn, .keep_all = TRUE) %>%
  select(nn, case_id)
case_lookup <- setNames(name_to_case$case_id, name_to_case$nn)

pii_crosswalk <- ll_dedup %>%
  filter(!is.na(raw_name)) %>%
  transmute(entity_type = "case", surrogate_id = case_id, original_id = coalesce(original_case_id, ""), full_name = raw_name)

ll_analytical <- ll_dedup %>%
  select(
    case_id, classification, disease_icd10, sex, age_years, sub_county, admin_code,
    onset_date, date_notified, date_test, admission_date, hospital_name,
    outcome, outcome_snomed_ct, outcome_date, first_contact_date, last_contact_date,
    cleaning_comment
  )

# --- 3. Standardize Contacts (Go.Data CONTACT) ---
c_raw <- read_excel(xlsx_path, sheet = "Contacts")
c_clean <- tibble(
  contact_id = sprintf("CONT_%05d", seq_len(nrow(c_raw))),
  raw_contact = clean_chr(c_raw[["Contact"]]),
  source_case_id = unname(case_lookup[norm_name(c_raw[["Case"]])]),
  sub_county = map_admin_vec(c_raw[["Sub-county"]], canonical_admins),
  age_years = parse_age_vec(c_raw[["Age (years)"]]),
  sex = map_vocab_vec(c_raw[["Sex"]], sex_map),
  first_contact_date = parse_iso_date_vec(c_raw[["first_contact"]], dayfirst),
  last_contact_date = parse_iso_date_vec(c_raw[["last_contact"]], dayfirst),
  became_case = as.logical(c_raw[["Became case"]]),
  followup_status = map_vocab_vec(c_raw[["Status"]], followup_map),
  date_traced = parse_iso_date_vec(c_raw[["Date traced"]], dayfirst)
) %>%
  mutate(admin_code = unname(admin_code_map[sub_county]))

contact_lookup <- setNames(c_clean$contact_id, norm_name(c_clean$raw_contact))
pii_crosswalk <- bind_rows(
  pii_crosswalk,
  c_clean %>% filter(!is.na(raw_contact)) %>% transmute(entity_type = "contact", surrogate_id = contact_id, original_id = "", full_name = raw_contact)
)
contacts_analytical <- c_clean %>%
  select(contact_id, source_case_id, sub_county, admin_code, age_years, sex, first_contact_date, last_contact_date, became_case, followup_status, date_traced)

# --- 4. Standardize Serosurvey (Go.Data LAB_RESULT + LOINC/SNOMED) ---
s_raw <- read_excel(xlsx_path, sheet = "Serosurvey")
sero_analytical <- tibble(
  participant_id = clean_chr(s_raw[["participant_id"]]),
  contact_id = unname(contact_lookup[norm_name(s_raw[["contact_name"]])]),
  source_case_id = unname(case_lookup[norm_name(s_raw[["named_by"]])]),
  sub_county = map_admin_vec(s_raw[["Sub-county"]], canonical_admins),
  date_sampled = parse_iso_date_vec(s_raw[["date_sampled"]], dayfirst),
  age_years = parse_age_vec(s_raw[["age"]]),
  sex = map_vocab_vec(s_raw[["sex"]], sex_map),
  sample_type = "blood",
  test_type = "serology",
  result = map_vocab_vec(s_raw[["result"]], result_map)
) %>%
  mutate(
    admin_code = unname(admin_code_map[sub_county]),
    result_loinc = unname(loinc_result_map[result]),
    result_snomed_ct = unname(snomed_result_map[result])
  ) %>%
  select(participant_id, contact_id, source_case_id, sub_county, admin_code, date_sampled, age_years, sex, sample_type, test_type, result, result_loinc, result_snomed_ct)

# --- 5. Standardize Alerts, Hospitals, Population, Mixing ---
a_raw <- read_excel(xlsx_path, sheet = "Alerts")
alerts_analytical <- tibble(
  alert_date = parse_iso_date_vec(a_raw[["Date"]], dayfirst),
  epi_week = format(as.Date(parse_iso_date_vec(a_raw[["Date"]], dayfirst)), "%G-W%V"),
  sub_county = map_admin_vec(a_raw[["Sub-county"]], canonical_admins),
  alerts_total = as.integer(a_raw[["Alerts"]]),
  alerts_investigated = as.integer(a_raw[["Investigated"]]),
  alerts_validated = as.integer(a_raw[["Validated"]])
) %>%
  mutate(admin_code = unname(admin_code_map[sub_county])) %>%
  select(alert_date, epi_week, sub_county, admin_code, alerts_total, alerts_investigated, alerts_validated)

h_raw <- read_excel(xlsx_path, sheet = "Hospitals")
hospitals_analytical <- tibble(
  facility_id = sprintf("FAC_%03d", seq_len(nrow(h_raw))),
  facility_name = clean_chr(h_raw[["Hospital"]]),
  sub_county = map_admin_vec(h_raw[["Sub-county"]], canonical_admins),
  facility_type = tolower(clean_chr(h_raw[["Type"]])),
  outbreak_beds = as.integer(h_raw[["Beds"]]),
  longitude = as.numeric(h_raw[["longitude"]]),
  latitude = as.numeric(h_raw[["latitude"]])
) %>%
  mutate(admin_code = unname(admin_code_map[sub_county])) %>%
  select(facility_id, facility_name, sub_county, admin_code, facility_type, outbreak_beds, longitude, latitude)

p_raw <- read_excel(xlsx_path, sheet = "Population")
pop_analytical <- tibble(
  sub_county = map_admin_vec(p_raw[["sub_county"]], canonical_admins),
  age_group = clean_chr(p_raw[["age_group"]]),
  population = as.integer(p_raw[["population"]])
) %>%
  mutate(admin_code = unname(admin_code_map[sub_county])) %>%
  select(sub_county, admin_code, age_group, population)

m_raw <- read_excel(xlsx_path, sheet = "Mixing")
mixing_analytical <- tibble(
  origin = map_admin_vec(m_raw[["origin"]], canonical_admins),
  destination = map_admin_vec(m_raw[["destination"]], canonical_admins),
  share_of_contacts = as.numeric(m_raw[["share_of_contacts"]])
) %>%
  mutate(
    origin_admin_code = unname(admin_code_map[origin]),
    destination_admin_code = unname(admin_code_map[destination])
  ) %>%
  select(origin, origin_admin_code, destination, destination_admin_code, share_of_contacts)

# --- 6. Export 1_clean_data, 3_cleansing_summary, 4_data_dictionary ---
tables_list <- list(
  Linelist = ll_analytical,
  Contacts = contacts_analytical,
  Serosurvey = sero_analytical,
  Alerts = alerts_analytical,
  Hospitals = hospitals_analytical,
  Population = pop_analytical,
  Mixing = mixing_analytical
)

dict_rows <- bind_rows(lapply(names(tables_list), function(nm) {
  df <- tables_list[[nm]]
  tibble(
    sheet = nm,
    column = names(df),
    type = vapply(df, function(col) class(col)[1], character(1)),
    standard = case_when(
      nm == "Linelist" ~ "WHO Go.Data (CASE) + ICD-10 + SNOMED CT",
      nm == "Contacts" ~ "WHO Go.Data (CONTACT / RELATIONSHIP)",
      nm == "Serosurvey" ~ "WHO Go.Data (LAB_RESULT) + LOINC + SNOMED CT + WHO Unity",
      nm == "Alerts" ~ "WHO EWARS / IDSR + DHIS2 Aggregate",
      nm == "Hospitals" ~ "WHO MFL / HeRAMS + WGS 84",
      nm == "Population" ~ "OCHA COD-PS + HXL",
      nm == "Mixing" ~ "Epiverse / socialmixr",
      TRUE ~ "Standardized"
    )
  )
}))

for (nm in names(tables_list)) {
  write_csv(tables_list[[nm]], file.path(dir_tables, paste0(tolower(nm), ".csv")), na = "")
}
write_xlsx(c(tables_list, list(Dictionary = dict_rows)), file.path(dir_clean, "clean_outbreak_data.xlsx"))
write_csv(pii_crosswalk, file.path(dir_restricted, "pii_id_crosswalk.csv"), na = "")
write_csv(dict_rows, file.path(dir_dict, "data_dictionary.csv"), na = "")

log_df <- tibble(
  table = c("Linelist", "Contacts", "Serosurvey", "Hospitals"),
  column = c("*", "Case/Contact", "result", "longitude/latitude"),
  rule = c("exact_duplicates_removed", "pii_pseudonymised", "loinc_and_snomed_coded", "cast_coords_to_wgs84_float"),
  rows_affected = c(n_exact_dups, nrow(contacts_analytical), nrow(sero_analytical), nrow(hospitals_analytical))
)
write_csv(log_df, file.path(dir_summary, "standardization_log.csv"))

unresolved_df <- bind_rows(
  ll_dedup %>%
    filter(!is.na(onset_date) & !is.na(date_notified) & onset_date > date_notified) %>%
    transmute(table = "Linelist", raw_row = raw_row, record_id = case_id, issue_type = "chronological_inversion", detail = paste0("onset_date (", onset_date, ") > date_notified (", date_notified, ")")),
  ll_dedup %>%
    filter(is.na(original_case_id)) %>%
    transmute(table = "Linelist", raw_row = raw_row, record_id = case_id, issue_type = "missing_original_case_id", detail = "Generated surrogate ID")
)
write_csv(unresolved_df, file.path(dir_summary, "unresolved_issues.csv"))

summary_md <- c(
  "# Schema Standardization & Cleansing Summary (R Pipeline)",
  "",
  paste0("- **Source workbook**: `", basename(xlsx_path), "`"),
  paste0("- **Extract date**: `", coalesce(extract_date, "not specified"), "`"),
  paste0("- **Linelist rows**: ", nrow(ll_raw), " raw -> ", nrow(ll_analytical), " standardized (", n_exact_dups, " exact duplicates removed)"),
  paste0("- **Standards applied**: WHO Go.Data, EWARS/IDSR, WHO MFL, OCHA COD-PS/COD-AB, Epiverse/socialmixr, ISO 8601, ICD-10 (`", disease_icd10, "` provisional), LOINC (`LA6576-8`/`LA6577-6`/`LA9663-1`), SNOMED CT."),
  paste0("- **Unresolved issues flagged**: ", nrow(unresolved_df))
)
writeLines(summary_md, file.path(dir_summary, "cleansing_summary.md"))

cat("R standardization complete ->", output_dir, "\n")
