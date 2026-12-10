---
name: indicators
description: Computes composite epidemiological indicators from outbreak data, each built from two or more fields or tables, such as risks, proportions, rates, durations, delays and response performance. Use when the user asks for indicators, key figures, severity, case-fatality, risks, rates, delays, durations, timeliness or performance measures from an outbreak data set.
---

# Composite outbreak indicators

Turn outbreak data into a reproducible set of indicators. An indicator is a ratio, rate or duration built from two or more fields. Every estimate has a numerator, denominator (or n) and an uncertainty interval.

## Inputs
- Required: an outbreak dataset, which contains one or more of the following in an Excel workbook, .csv file or collection of .csv files:
  - line list
  - contact list
  - serosurvey, with the test sensitivity and specificity
  - alert or surveillance counts
  - population by area and age
  - healthcare utilization (e.g. hospital beds filled)
- Optional: a briefing note or data dictionary
- Optional: particular indicators and/or stratification variables the user wants

## Instructions
1. **Inventory and read the briefing.** List every table with its dimensions, column types and first rows, and read the data dictionary.
2. **Define the case sets.** Identify the definitions for both the denominator and numerator of any ratio. For instance, case-fatality risks can be calculated with hospitalised, confirmed or suspected cases. When several options are possible, check which one (or ones) to use with the user.
4. **Compute the indicator groups below** wherever the data support them. Skip any indicator that lacks the data it needs, and say why. Stratify by epidemiologically-meaningful variables and any the user requests.

- Severity and risk (proportions, with Wilson 95% CIs): case-fatality risk, hospitalisation risk, test positivity, secondary attack rate among identified contacts, seroprevalence, ascertainment 
- Population rates (per 100,000, with exact Poisson CIs): cumulative attack rate, mortality rate
- Durations and delays (days, with interquartile range and 95% percentiles): delays from onset to report, test, admission, death and recovery; delays from report to test, admission to death, and admission to discharge; Incubation period, from the midpoint of the exposure window to onset; contact tracing delays from case notification to contact traced, and from last exposure to contact traced.
- Surveillance and response performance: proportion of alerts investigated, proportion of investigated alerts validated, alerts per 10,000 population, proportion of contacts traced and lost-to-follow-up, proportion of new cases already on a contact list, 

6. **Sanity-check the results before reporting,** such as checking that values lie in appropriate ranges and CIs contain the estimate.

## Outputs
Put the outputs in two sets of files
- `outputs/indicators/*.csv`: one file per indicator group, with the indicator, strata, numerator, denominator or n, estimate and uncertainty measure (e.g., 95% CI).
- `outputs/indicators/indicators_summary.md`: all the tables in one file, with written descriptions of indicator defintions and caveats such as sources of bias.

## Limitations and caveats
Flag all of the following issues that are relevant, and any others that may be important for interpretation of the results. Be clear which of these issues are supported (or strongly suggested) by data, and which are the AI's speculation based on other data of this kind:

- Recent delays and incidence are right-truncated: check whether there are cases with delays in the same order of magnitude as the data collection period.
- Case-fatality ratios are not delay-adjusted: The true value lies between the naive and resolved estimates.
- Incubation period is estimable only for cases with a recorded exposure window, who may differ from other cases.
- Suspected or unconfirmed cases not included in numerator.
- Unstable small-stratum estimates;
- Negative delays that are logically impossible, such as a contact traced before the case who named them was reported.