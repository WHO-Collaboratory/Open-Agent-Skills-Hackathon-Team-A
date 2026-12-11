# Aggregate tables — scenario B (extract 2026-04-29, complete through 2026-04-28)

Produced by the `aggregate` skill. **Path mapping:** per project layout, outputs
live here (`outputs/descriptive/aggregate/`) instead of the skill's default
location; the generating script is `scripts/descriptive/aggregate.R`
(run from the repo root with `Rscript scripts/descriptive/aggregate.R`).
File names follow the skill's convention `<source sheet>_<content>.csv` with a
matching `.png` chart per table.

Input: `data-scenario-B/processed/outbreak_data_2026-04-29_clean_anon.xlsx`.

## Tables

| File | Source sheet | Holds |
|---|---|---|
| linelist_case_type_totals | linelist | Validated alerts by classification (Confirmed / Suspected / Not a case), counts and proportions |
| linelist_confirmed_cases_deaths_by_age_sex | linelist + population | Confirmed cases and deaths by age group x sex with attack rates per 10,000 (sex-specific rates assume a 50/50 population sex split: the population sheet has no sex) |
| linelist_confirmed_attack_rate_by_age | linelist + population | Confirmed cases, deaths and attack/death rates per 10,000 by population age group (0-4, 5-14, 15-64, 65+) |
| linelist_confirmed_age_sex_pyramid | linelist | Age-sex pyramid counts for confirmed cases (M negative for plotting) |
| linelist_outcome_by_case_type | linelist | Outcome (recovered / died / alive / pending-blank) by classification |
| linelist_admissions_by_hospital | linelist + facilities | Cumulative admissions, confirmed admissions and deaths per hospital, with ward, type and bed counts |
| linelist_weekly_cases_by_case_type | linelist | Weekly epicurve by classification (week of onset, reporting date if onset missing) |
| linelist_weekly_confirmed_by_health_zone | linelist | Weekly confirmed cases by health zone (time x place) |
| linelist_confirmed_by_ward_attack_rate | linelist + population | Confirmed cases, deaths and attack rate per 10,000 by ward |
| contacts_status_by_health_zone | contacts | Contact follow-up status by health zone |
| vaccinations_doses_coverage_by_ward | vaccinations + population | Total doses, first campaign day and doses per 100 population by ward (reactive campaign from 2026-03-24) |
| serosurvey_positivity_by_health_zone | serosurvey | Seropositivity by health zone (n = 542; participants are named contacts of cases, not a population sample) |
| alerts_weekly_cascade | alerts | Weekly alerts -> investigated -> validated counts and proportions |
| facilities_beds_by_ward_type | facilities | Hospital counts and beds by ward and type (referral/local) |

## Not aggregated

- **population** — already an aggregate (ward x age group); used as the denominator.
- **mobility** — already an aggregate origin-destination share matrix.
- **data_dictionary** — metadata, not line items.

## Caveats

- The alerts sheet totals 64,182 validated alerts, but the linelist (described as
  one row per validated alert) has 52,559 rows: ~18% of validated alerts never
  reach the linelist (or the two systems count differently). Alert-based and
  linelist-based denominators therefore differ.
- 3,832 linelist `id` values are duplicated; row-level counts are used throughout.
- The last partial week (2026-04-27/28) and recent onsets are right-truncated.
- Outcome is blank (pending) for 21% of rows; death counts will rise as outcomes resolve.
