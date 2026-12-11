# Descriptive place tables

Source: `data-scenario-A/processed/outbreak_data_2027-01-09_clean_20261211_113312.xlsx` + `data-scenario-A/raw/areas.geojson`. Extract date 2027-01-09, data complete through 2027-01-08.
Spatial level: sub_county (residence). Cases = confirmed + suspected; hospitalised = non-missing admission_date.

Files: linelist/alerts/contacts/serosurvey_counts_by_sub_county.csv, spatial_counts_long.csv,
spatial_counts_by_sub_county.geojson, checks_spatial_variables.csv, indicator_definitions.csv.

Checks: 0 unmatched place values; 
linelist records missing sub_county: 0.

## Definitions

dataset | indicator | type | numerator | denominator | scale | rounding | notes
--- | --- | --- | --- | --- | --- | --- | ---
linelist | records | count | all linelist rows |  |  |  | includes not_a_case
linelist | confirmed | count | classification == confirmed |  |  |  | 
linelist | suspected | count | classification == suspected |  |  |  | untested alerts
linelist | not_a_case | count | classification == not_a_case |  |  |  | tested negative
linelist | class_missing | count | classification missing |  |  |  | 
linelist | deaths | count | outcome == died among records not ruled out |  |  |  | confirmed + suspected
linelist | deaths_confirmed | count | outcome == died among confirmed cases |  |  |  | sitrep headline deaths
linelist | deaths_suspected | count | outcome == died among suspected cases |  |  |  | 
linelist | recovered | count | outcome == recovered among records not ruled out |  |  |  | 
linelist | outcome_pending | count | outcome blank among records not ruled out |  |  |  | pending at extract
linelist | hospitalised | count | non-missing admission_date among confirmed+suspected |  |  |  | definition: admission date present
linelist | confirmed_rate_per_10k | rate | confirmed | population | 10000 | 1 dp | 
linelist | confirmed_suspected_rate_per_10k | rate | confirmed + suspected | population | 10000 | 1 dp | attack rate
linelist | deaths_rate_per_10k | rate | deaths | population | 10000 | 1 dp | 
linelist | deaths_confirmed_rate_per_10k | rate | deaths_confirmed | population | 10000 | 1 dp | 
alerts | raised | count | sum of Alerts |  |  |  | aggregated table
alerts | investigated | count | sum of Investigated |  |  |  | 
alerts | validated | count | sum of Validated |  |  |  | 
alerts | pct_investigated | percentage | investigated | raised | 100 | 1 dp | 
alerts | pct_validated | percentage | validated | raised | 100 | 1 dp | 
contacts | named | count | contact rows |  |  |  | sub_county = residence of naming case
contacts | traced | count | non-missing date_traced |  |  |  | tracing began 2026-12-02
contacts | status_case | count | status == case |  |  |  | 
contacts | status_under_followup | count | status == under_followup |  |  |  | 
contacts | status_lost | count | status == lost_to_followup |  |  |  | 
contacts | status_unknown | count | status == unknown |  |  |  | kept as real category
contacts | status_missing | count | status missing |  |  |  | 
contacts | became_case | count | became_case == yes |  |  |  | 
contacts | pct_traced | percentage | traced | named | 100 | 1 dp | 
serosurvey | sampled | count | participants |  |  |  | 
serosurvey | positive | count | result == positive |  |  |  | 
serosurvey | negative | count | result == negative |  |  |  | 
serosurvey | result_missing | count | result missing |  |  |  | 
serosurvey | pct_positive | percentage | positive | sampled | 100 | 1 dp | 
