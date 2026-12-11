# Spatial counts

Source: `data-scenario-A/cleaned/outbreak_data_2027-01-09_clean.xlsx` (extract 2027-01-09); geometry `data-scenario-A/raw/areas.geojson`.
Level: sub_county (5 units) + study-area total. Counts by sub-county of residence as recorded.

## Files
- linelist/contacts/serosurvey/alerts_counts_by_sub_county.csv — wide, one row per unit + total
- spatial_counts_long.csv — tidy handoff
- spatial_counts_by_sub_county.geojson — choropleth-ready
- checks_spatial_variables.csv — unmatched/missing checks
- indicator_definitions.csv — all indicator definitions

## Definitions

| dataset | indicator | type | numerator | denominator | scale | rounding | notes |
| --- | --- | --- | --- | --- | --- | --- | --- |
| linelist | records | count | all rows |  |  |  | one row per validated alert |
| linelist | confirmed | count | classification == 'confirmed' |  |  |  |  |
| linelist | suspected | count | classification == 'suspected' |  |  |  |  |
| linelist | not_a_case | count | classification == 'not_a_case' |  |  |  | tested negative |
| linelist | classification_missing | count | classification is NA |  |  |  |  |
| linelist | deaths | count | outcome=='died' among not ruled out |  |  |  |  |
| linelist | recovered | count | outcome=='recovered' among not ruled out |  |  |  |  |
| linelist | outcome_pending | count | outcome NA among not ruled out |  |  |  | blank = pending per dictionary |
| linelist | hospitalised | count | non-missing date_of_admission among not ruled out |  |  |  | derived: no hospitalisation flag in data |
| linelist | population | count | census population |  |  |  | sum over age groups |
| linelist | confirmed_rate_per_10k | rate | confirmed | population | 10000 | 1 dp |  |
| linelist | confirmed_suspected_rate_per_10k | rate | confirmed + suspected | population | 10000 | 1 dp |  |
| linelist | deaths_rate_per_10k | rate | deaths | population | 10000 | 1 dp |  |
| contacts | named | count | all rows |  |  |  |  |
| contacts | traced | count | non-missing date_traced |  |  |  |  |
| contacts | status_under_followup | count | status=='under_followup' |  |  |  |  |
| contacts | status_lost | count | status=='lost_to_followup' |  |  |  |  |
| contacts | status_became_case | count | status=='case' |  |  |  |  |
| contacts | status_unknown | count | status=='unknown' or NA |  |  |  |  |
| contacts | pct_traced | percentage | traced | named | 100 | 1 dp |  |
| serosurvey | sampled | count | all rows |  |  |  |  |
| serosurvey | positive | count | result=='positive' |  |  |  |  |
| serosurvey | negative | count | result=='negative' |  |  |  |  |
| serosurvey | result_other | count | result NA/other |  |  |  |  |
| serosurvey | pct_positive | percentage | positive | sampled | 100 | 1 dp |  |
| alerts | raised | count | sum of alerts |  |  |  |  |
| alerts | investigated | count | sum of investigated |  |  |  |  |
| alerts | validated | count | sum of validated |  |  |  |  |
| alerts | pct_investigated | percentage | investigated | raised | 100 | 1 dp |  |
| alerts | pct_validated | percentage | validated | raised | 100 | 1 dp |  |

## Caveats
- hospitalised = non-missing admission date (no explicit flag in the data).
- Rates use the census Population sheet; reference year unverified.
- Missing sub_county: linelist 0, contacts 0, serosurvey 0, alerts 0 records.
