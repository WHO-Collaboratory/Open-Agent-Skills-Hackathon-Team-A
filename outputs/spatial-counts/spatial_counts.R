# Spatial counts for descriptive epidemiology (spatial-counts skill).
# Counts by sub_county (finest level) and study-area total, from the
# cleaned workbook; rates from the Population table; geometry from
# areas.geojson. Run from the project root.
suppressPackageStartupMessages({
  library(dplyr); library(tidyr); library(readr); library(readxl); library(sf)
})

clean <- "data-scenario-A/cleaned/outbreak_data_2027-01-09_clean.xlsx"
out <- "outputs/spatial-counts"
dir.create(out, recursive = TRUE, showWarnings = FALSE)

ll <- read_excel(clean, "Linelist")
ct <- read_excel(clean, "Contacts")
se <- read_excel(clean, "Serosurvey")
al <- read_excel(clean, "Alerts")
pop <- read_excel(clean, "Population") %>%
  mutate(population = as.numeric(population)) %>%
  group_by(sub_county) %>% summarise(population = sum(population))
geo <- st_read("data-scenario-A/raw/areas.geojson", quiet = TRUE)

units <- sort(geo$sub_county)

# ---- Step 2: checks -------------------------------------------------------
checks <- list()
chk <- function(df, name, var = "sub_county") {
  v <- df[[var]]
  vals <- unique(na.omit(v))
  un_val <- setdiff(vals, units)
  un_ref <- setdiff(units, vals)
  n <- nrow(df)
  rows <- list()
  for (x in un_val) rows[[length(rows)+1]] <- tibble(
    dataset = name, variable = var, check = "unmatched_value", value = x,
    n = sum(v == x, na.rm = TRUE), pct = round(100*sum(v == x, na.rm=TRUE)/n, 1))
  for (x in un_ref) rows[[length(rows)+1]] <- tibble(
    dataset = name, variable = var, check = "unmatched_reference_unit",
    value = x, n = 0L, pct = 0)
  rows[[length(rows)+1]] <- tibble(
    dataset = name, variable = var, check = "missing", value = NA_character_,
    n = sum(is.na(v)), pct = round(100*sum(is.na(v))/n, 1))
  bind_rows(rows)
}
checks <- bind_rows(chk(ll, "linelist"), chk(ct, "contacts"),
                    chk(se, "serosurvey"), chk(al, "alerts"))
write_csv(checks, file.path(out, "checks_spatial_variables.csv"))

# ---- Step 3: aggregate ----------------------------------------------------
area_key <- function(v) ifelse(is.na(v), "(missing)", v)
all_areas <- c(units, "(missing)")
pad <- function(df) df %>%
  complete(area = all_areas) %>%
  mutate(across(where(is.numeric), ~ replace_na(.x, 0))) %>%
  filter(area != "(missing)" | rowSums(across(where(is.numeric))) > 0)

ll_c <- ll %>% mutate(area = area_key(sub_county)) %>% group_by(area) %>%
  summarise(
    records = n(),
    confirmed = sum(classification == "confirmed", na.rm = TRUE),
    suspected = sum(classification == "suspected", na.rm = TRUE),
    not_a_case = sum(classification == "not_a_case", na.rm = TRUE),
    classification_missing = sum(is.na(classification)),
    deaths = sum(outcome == "died" & classification != "not_a_case", na.rm = TRUE),
    recovered = sum(outcome == "recovered" & classification != "not_a_case", na.rm = TRUE),
    outcome_pending = sum(is.na(outcome) & classification != "not_a_case", na.rm = TRUE),
    hospitalised = sum(!is.na(date_of_admission) & classification != "not_a_case")) %>%
  pad()
ct_c <- ct %>% mutate(area = area_key(sub_county)) %>% group_by(area) %>%
  summarise(named = n(),
            traced = sum(!is.na(date_traced)),
            status_under_followup = sum(status == "under_followup", na.rm = TRUE),
            status_lost = sum(status == "lost_to_followup", na.rm = TRUE),
            status_became_case = sum(status == "case", na.rm = TRUE),
            status_unknown = sum(status == "unknown" | is.na(status))) %>%
  pad()
se_c <- se %>% mutate(area = area_key(sub_county)) %>% group_by(area) %>%
  summarise(sampled = n(),
            positive = sum(result == "positive", na.rm = TRUE),
            negative = sum(result == "negative", na.rm = TRUE),
            result_other = sum(is.na(result) | !result %in% c("positive","negative"))) %>%
  pad()
al_c <- al %>% mutate(area = area_key(sub_county),
                      across(c(alerts, investigated, validated), as.numeric)) %>%
  group_by(area) %>%
  summarise(raised = sum(alerts, na.rm = TRUE),
            investigated = sum(investigated, na.rm = TRUE),
            validated = sum(validated, na.rm = TRUE)) %>%
  pad()

pct <- function(n, d) ifelse(is.na(d) | d == 0, NA_real_, round(100 * n / d, 1))
rate10k <- function(n, p) ifelse(is.na(p) | p == 0, NA_real_, round(1e4 * n / p, 1))

ll_c <- ll_c %>% left_join(pop, by = c(area = "sub_county")) %>%
  mutate(confirmed_rate_per_10k = rate10k(confirmed, population),
         confirmed_suspected_rate_per_10k = rate10k(confirmed + suspected, population),
         deaths_rate_per_10k = rate10k(deaths, population))
al_c <- al_c %>% mutate(pct_investigated = pct(investigated, raised),
                        pct_validated = pct(validated, raised))
ct_c <- ct_c %>% mutate(pct_traced = pct(traced, named))
se_c <- se_c %>% mutate(pct_positive = pct(positive, sampled))

total_row <- function(df, name) {
  tot <- df %>% summarise(across(where(is.numeric) &
    !matches("^pct_|_rate_per_10k$"), sum, na.rm = TRUE)) %>%
    mutate(area = "Study area (total)")
  tot
}
tot_ll <- total_row(ll_c) %>%
  mutate(confirmed_rate_per_10k = rate10k(confirmed, population),
         confirmed_suspected_rate_per_10k = rate10k(confirmed + suspected, population),
         deaths_rate_per_10k = rate10k(deaths, population))
tot_ct <- total_row(ct_c) %>% mutate(pct_traced = pct(traced, named))
tot_se <- total_row(se_c) %>% mutate(pct_positive = pct(positive, sampled))
tot_al <- total_row(al_c) %>% mutate(pct_investigated = pct(investigated, raised),
                                     pct_validated = pct(validated, raised))

write_csv(bind_rows(ll_c, tot_ll), file.path(out, "linelist_counts_by_sub_county.csv"))
write_csv(bind_rows(ct_c, tot_ct), file.path(out, "contacts_counts_by_sub_county.csv"))
write_csv(bind_rows(se_c, tot_se), file.path(out, "serosurvey_counts_by_sub_county.csv"))
write_csv(bind_rows(al_c, tot_al), file.path(out, "alerts_counts_by_sub_county.csv"))

long <- bind_rows(
  ll_c %>% mutate(dataset = "linelist"),
  ct_c %>% mutate(dataset = "contacts"),
  se_c %>% mutate(dataset = "serosurvey"),
  al_c %>% mutate(dataset = "alerts")) %>%
  pivot_longer(-c(area, dataset), names_to = "indicator", values_to = "value") %>%
  mutate(spatial_level = "sub_county") %>%
  select(spatial_level, area, dataset, indicator, value) %>%
  filter(!is.na(value))
write_csv(long, file.path(out, "spatial_counts_long.csv"))

# geometry join
g <- geo %>% left_join(ll_c %>% select(-population), by = c(sub_county = "area")) %>%
  left_join(al_c %>% select(area, raised, investigated, validated,
                            pct_investigated, pct_validated),
            by = c(sub_county = "area"))
stopifnot(nrow(g) == nrow(geo))
unlink(file.path(out, "spatial_counts_by_sub_county.geojson"))
st_write(g, file.path(out, "spatial_counts_by_sub_county.geojson"), quiet = TRUE)

# indicator dictionary
defs <- tribble(
  ~dataset, ~indicator, ~type, ~numerator, ~denominator, ~scale, ~rounding, ~notes,
  "linelist","records","count","all rows","", "", "", "one row per validated alert",
  "linelist","confirmed","count","classification == 'confirmed'","","","","",
  "linelist","suspected","count","classification == 'suspected'","","","","",
  "linelist","not_a_case","count","classification == 'not_a_case'","","","","tested negative",
  "linelist","classification_missing","count","classification is NA","","","","",
  "linelist","deaths","count","outcome=='died' among not ruled out","","","","",
  "linelist","recovered","count","outcome=='recovered' among not ruled out","","","","",
  "linelist","outcome_pending","count","outcome NA among not ruled out","","","","blank = pending per dictionary",
  "linelist","hospitalised","count","non-missing date_of_admission among not ruled out","","","","derived: no hospitalisation flag in data",
  "linelist","population","count","census population","","","","sum over age groups",
  "linelist","confirmed_rate_per_10k","rate","confirmed","population","10000","1 dp","",
  "linelist","confirmed_suspected_rate_per_10k","rate","confirmed + suspected","population","10000","1 dp","",
  "linelist","deaths_rate_per_10k","rate","deaths","population","10000","1 dp","",
  "contacts","named","count","all rows","","","","",
  "contacts","traced","count","non-missing date_traced","","","","",
  "contacts","status_under_followup","count","status=='under_followup'","","","","",
  "contacts","status_lost","count","status=='lost_to_followup'","","","","",
  "contacts","status_became_case","count","status=='case'","","","","",
  "contacts","status_unknown","count","status=='unknown' or NA","","","","",
  "contacts","pct_traced","percentage","traced","named","100","1 dp","",
  "serosurvey","sampled","count","all rows","","","","",
  "serosurvey","positive","count","result=='positive'","","","","",
  "serosurvey","negative","count","result=='negative'","","","","",
  "serosurvey","result_other","count","result NA/other","","","","",
  "serosurvey","pct_positive","percentage","positive","sampled","100","1 dp","",
  "alerts","raised","count","sum of alerts","","","","",
  "alerts","investigated","count","sum of investigated","","","","",
  "alerts","validated","count","sum of validated","","","","",
  "alerts","pct_investigated","percentage","investigated","raised","100","1 dp","",
  "alerts","pct_validated","percentage","validated","raised","100","1 dp","")
write_csv(defs, file.path(out, "indicator_definitions.csv"))

# README
md <- c("# Spatial counts", "",
  sprintf("Source: `%s` (extract 2027-01-09); geometry `data-scenario-A/raw/areas.geojson`.", clean),
  "Level: sub_county (5 units) + study-area total. Counts by sub-county of residence as recorded.",
  "", "## Files",
  "- linelist/contacts/serosurvey/alerts_counts_by_sub_county.csv — wide, one row per unit + total",
  "- spatial_counts_long.csv — tidy handoff",
  "- spatial_counts_by_sub_county.geojson — choropleth-ready",
  "- checks_spatial_variables.csv — unmatched/missing checks",
  "- indicator_definitions.csv — all indicator definitions", "",
  "## Definitions", "",
  paste("|", paste(names(defs), collapse = " | "), "|"),
  paste("|", paste(rep("---", ncol(defs)), collapse = " | "), "|"),
  apply(defs, 1, function(r) paste("|", paste(r, collapse = " | "), "|")),
  "", "## Caveats",
  "- hospitalised = non-missing admission date (no explicit flag in the data).",
  "- Rates use the census Population sheet; reference year unverified.",
  sprintf("- Missing sub_county: linelist %d, contacts %d, serosurvey %d, alerts %d records.",
          sum(is.na(ll$sub_county)), sum(is.na(ct$sub_county)),
          sum(is.na(se$sub_county)), sum(is.na(al$sub_county))))
writeLines(unlist(md), file.path(out, "README.md"))

cat("Checks summary:\n")
print(checks %>% filter(check != "unmatched_reference_unit" | n > 0) %>%
        filter(!(check == "missing" & n == 0)) %>% as.data.frame())
cat("\nHeadline (linelist by sub-county):\n")
print(bind_rows(ll_c, tot_ll) %>%
  select(area, confirmed, suspected, deaths, hospitalised,
         confirmed_rate_per_10k) %>% as.data.frame())
