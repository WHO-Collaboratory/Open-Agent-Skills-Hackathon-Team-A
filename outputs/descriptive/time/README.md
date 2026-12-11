# Descriptive time series

Source: `data-scenario-A/processed/outbreak_data_2027-01-09_clean_20261211_113312.xlsx`. Extract 2027-01-09, data complete through 2027-01-08.
All series are zero-filled daily counts; cases = confirmed + suspected.

## By date of symptom onset (epidemic curve)

| file | columns | definition |
| --- | --- | --- |
| temporal_series_overall.csv | date, count | cases by onset date |
| temporal_series_by_sex.csv | date, sex, count | as above, by sex ('Missing' kept) |
| temporal_series_by_age_group.csv | date, age_group, count | 10-year bands to 70+ |
| temporal_series_by_sub_county.csv | date, sub_county, count | residence |
| temporal_series_by_classification.csv | date, classification, count | confirmed / suspected |

## By operational date (situation-report 'today' and 'last 7 days')

| file | columns | definition |
| --- | --- | --- |
| alerts_daily.csv | date, raised, investigated, validated, not_investigated, not_validated, pct_investigated, pct_validated | Alerts sheet, by alert date; percentages of alerts raised that day |
| alerts_daily_by_sub_county.csv | date, sub_county, raised, investigated, validated | as above, by sub-county |
| testing_daily.csv | date, tested, positive, negative, pct_positive | linelist records with a test date; positive = confirmed, negative = not_a_case (untested suspected cases have no test date) |
| testing_daily_by_sub_county.csv | date, sub_county, tested, positive, negative | as above, by sub-county |
| reported_daily_by_classification.csv | date, classification, count | cases by date_notified |
| reported_daily_by_sub_county.csv | date, sub_county, classification, count | as above, by sub-county |
| deaths_daily.csv | date, deaths, deaths_confirmed, deaths_suspected | cases with outcome = died, by outcome_date |
| deaths_daily_by_sub_county.csv | date, sub_county, deaths, deaths_confirmed, deaths_suspected | as above, by sub-county |
| contacts_daily.csv | date, traced, became_case, lost_to_followup, under_followup | contacts by date_traced; there is no 'due for follow-up' date in the source, so follow-up completion per day cannot be derived |
