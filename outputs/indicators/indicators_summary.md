# Outbreak indicators — scenario A (extract 2027-01-09)

Case set for risks: **confirmed cases** (n=694). Suspected cases (130) are excluded from numerators. All intervals 95%.


## Severity and risk (Wilson CIs)

| indicator                      | strata                                       |   numerator |   denominator |   estimate |   ci_low |   ci_high |
|:-------------------------------|:---------------------------------------------|------------:|--------------:|-----------:|---------:|----------:|
| case_fatality_risk_naive       | confirmed, all                               |         352 |           694 |     0.5072 |   0.4701 |    0.5443 |
| case_fatality_risk_resolved    | confirmed, known outcome                     |         352 |           528 |     0.6667 |   0.6254 |    0.7055 |
| hospitalisation_risk           | confirmed, all                               |         413 |           694 |     0.5951 |   0.5582 |    0.631  |
| test_positivity                | tested (confirmed+not_a_case)                |         694 |          1648 |     0.4211 |   0.3975 |    0.4451 |
| secondary_attack_rate_contacts | all contacts                                 |         427 |          3561 |     0.1199 |   0.1096 |    0.131  |
| seroprevalence_raw             | all sampled contacts                         |          49 |           600 |     0.0817 |   0.0623 |    0.1063 |
| seroprevalence_rogan_gladen    | all sampled contacts; sens 92.7%, spec 98.5% |          49 |           600 |     0.0731 |   0.0519 |    0.1001 |
| case_fatality_risk_naive       | confirmed, Bartebar                          |          28 |            76 |     0.3684 |   0.2688 |    0.4808 |
| case_fatality_risk_naive       | confirmed, Lova                              |          53 |           109 |     0.4862 |   0.3945 |    0.5789 |
| case_fatality_risk_naive       | confirmed, Selteli                           |          33 |            78 |     0.4231 |   0.3196 |    0.5338 |
| case_fatality_risk_naive       | confirmed, Surte                             |         180 |           313 |     0.5751 |   0.5197 |    0.6286 |
| case_fatality_risk_naive       | confirmed, Tesasa                            |          58 |           118 |     0.4915 |   0.403  |    0.5806 |

*CFR is not delay-adjusted: the true value lies between the naive and resolved estimates (delay-adjusted and competing-risks estimates follow in the severity analysis). Seroprevalence corrected with Rogan-Gladen (sens 92.7%, spec 98.5%).*


## Population rates per 100,000 (exact Poisson CIs)

| indicator                       | strata     |   numerator |   denominator |   estimate |   ci_low |   ci_high |
|:--------------------------------|:-----------|------------:|--------------:|-----------:|---------:|----------:|
| cumulative_attack_rate_per_100k | study area |         694 |        350000 |      198.3 |    183.8 |     213.6 |
| mortality_rate_per_100k         | study area |         352 |        350000 |      100.6 |     90.3 |     111.6 |
| cumulative_attack_rate_per_100k | Bartebar   |          76 |         68100 |      111.6 |     87.9 |     139.7 |
| cumulative_attack_rate_per_100k | Lova       |         109 |         87900 |      124   |    101.8 |     149.6 |
| cumulative_attack_rate_per_100k | Selteli    |          78 |         35000 |      222.9 |    176.2 |     278.1 |
| cumulative_attack_rate_per_100k | Surte      |         313 |         56400 |      555   |    495.2 |     620   |
| cumulative_attack_rate_per_100k | Tesasa     |         118 |        102600 |      115   |     95.2 |     137.7 |

## Durations and delays (days)

| indicator                             |    n |   median |   q25 |   q75 |   p2.5 |   p97.5 |   n_negative |
|:--------------------------------------|-----:|---------:|------:|------:|-------:|--------:|-------------:|
| onset_to_notification                 |  576 |        5 |     2 |    10 |   0    |  24     |           10 |
| onset_to_test                         |  628 |        6 |     3 |    11 |   0    |  25.325 |            0 |
| onset_to_admission                    |  381 |        4 |     2 |     5 |   0.5  |   9     |            3 |
| onset_to_death                        |  292 |        8 |     5 |    10 |   2    |  17     |            2 |
| onset_to_recovery                     |  143 |       17 |    11 |    25 |   5.55 |  49.35  |            0 |
| notification_to_test                  |  635 |        1 |     0 |     2 |  -2    |   8     |           23 |
| admission_to_death                    |  232 |        4 |     2 |     7 |   0    |  13     |            0 |
| admission_to_discharge                |   69 |       12 |     6 |    21 |   2    |  40.9   |            0 |
| incubation_midpoint_exposure_to_onset |  217 |       12 |     8 |    16 |   4    |  27.2   |            0 |
| last_exposure_to_contact_traced       | 1671 |        4 |     0 |     9 | -11    |  23     |          350 |
| case_notification_to_contact_traced   | 1405 |        1 |     1 |     2 | -13    |  10     |          277 |

*Right truncation: recent delays (onset to recovery, admission to discharge) are of the same order as the remaining observation window and are underestimated. Incubation period uses only the 217 confirmed cases with a recorded exposure window, who may differ from other cases. Negative tracing delays (traced before last exposure / before case notification) are logically expected for contacts traced prospectively during quarantine, but 10 negative onset-to-notification delays are data errors flagged by the pipeline.*


## Surveillance and response performance

| indicator                         | strata              |   numerator |   denominator |   estimate |   ci_low |   ci_high |
|:----------------------------------|:--------------------|------------:|--------------:|-----------:|---------:|----------:|
| pct_alerts_investigated           | all                 |        5967 |          7226 |     0.8258 |   0.8168 |    0.8343 |
| pct_investigated_validated        | all                 |        1965 |          5967 |     0.3293 |   0.3175 |    0.3413 |
| pct_contacts_traced               | all                 |        1721 |          3561 |     0.4833 |   0.4669 |    0.4997 |
| pct_contacts_lost_to_followup     | all                 |         873 |          3561 |     0.2452 |   0.2313 |    0.2596 |
| pct_cases_already_on_contact_list | confirmed with name |         314 |           618 |     0.5081 |   0.4687 |    0.5473 |
| alerts_per_10k_population         | study area          |        7226 |        350000 |   206.46   | 201.72   |  211.27   |

## Caveats
- Small strata (e.g. Bartebar CFR) have wide CIs; do not rank areas on point estimates alone.
- 66 confirmed cases (9.5%) lack an onset date and are absent from onset-based delays.
- `pct_cases_already_on_contact_list` matches on names; name spelling limits sensitivity (~85% cross-table link rate; AI note: this likely undercounts).
