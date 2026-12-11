# Delay distributions — scenario A (reference date 2027-01-08)

Fitted on confirmed cases; daily (double-interval) censoring and right truncation handled by `fit_delays.py` (stated in each log). Each delay applies only to people who had that end event.

## 1. Results

| delay                 | best fit   |   n |   mean |   sd |   median |   q95 |
|:----------------------|:-----------|----:|-------:|-----:|---------:|------:|
| onset_to_death        | gamma      | 290 |    8.4 |  4.2 |      7.7 |   nan |
| onset_to_recovery     | lognormal  | 143 |   25.1 | 17.1 |     20.7 |   nan |
| onset_to_admission    | weibull    | 378 |    3.8 |  2   |      3.6 |   nan |
| onset_to_notification | gamma      | 566 |    8.7 | 10   |      5.3 |   nan |

## 2. Checks

**onset_to_death** exclusions:

| category                          |   records |
|:----------------------------------|----------:|
| usable                            |       290 |
| missing both dates                |         1 |
| missing onset only                |        29 |
| missing outcome_date only         |        30 |
| negative delay (end before start) |         2 |
| TOTAL eligible                    |       352 |

Log notes: WARNING: 5 repeated ids remain after de-duplication (records differ in other fields). Check with data management.; WARNING: 26 records with report before onset; these delays are excluded from delay fits.; WARNING: 10 records with admission before onset; these delays are excluded from delay fits.; WARNING: 6 records with outcome_date before onset; these delays are excluded from delay fits.; CHECK: 133 records have an outcome date but no outcome. They are treated as pending; they may be unrecorded deaths or recoveries. Report this and run the sensitivity analysis.

**onset_to_recovery** exclusions:

| category                          |   records |
|:----------------------------------|----------:|
| usable                            |       143 |
| missing both dates                |         2 |
| missing onset only                |        17 |
| missing outcome_date only         |        14 |
| negative delay (end before start) |         0 |
| TOTAL eligible                    |       176 |

Log notes: WARNING: 5 repeated ids remain after de-duplication (records differ in other fields). Check with data management.; WARNING: 26 records with report before onset; these delays are excluded from delay fits.; WARNING: 10 records with admission before onset; these delays are excluded from delay fits.; WARNING: 6 records with outcome_date before onset; these delays are excluded from delay fits.; CHECK: 133 records have an outcome date but no outcome. They are treated as pending; they may be unrecorded deaths or recoveries. Report this and run the sensitivity analysis.

**onset_to_admission** exclusions:

| category                          |   records |
|:----------------------------------|----------:|
| usable                            |       378 |
| missing both dates                |        34 |
| missing onset only                |        32 |
| missing admission only            |       247 |
| negative delay (end before start) |         3 |
| TOTAL eligible                    |       694 |

Log notes: WARNING: 5 repeated ids remain after de-duplication (records differ in other fields). Check with data management.; WARNING: 26 records with report before onset; these delays are excluded from delay fits.; WARNING: 10 records with admission before onset; these delays are excluded from delay fits.; WARNING: 6 records with outcome_date before onset; these delays are excluded from delay fits.; CHECK: 133 records have an outcome date but no outcome. They are treated as pending; they may be unrecorded deaths or recoveries. Report this and run the sensitivity analysis.

**onset_to_notification** exclusions:

| category                          |   records |
|:----------------------------------|----------:|
| usable                            |       566 |
| missing both dates                |         7 |
| missing onset only                |        59 |
| missing report only               |        52 |
| negative delay (end before start) |        10 |
| TOTAL eligible                    |       694 |

Log notes: WARNING: 5 repeated ids remain after de-duplication (records differ in other fields). Check with data management.; WARNING: 26 records with report before onset; these delays are excluded from delay fits.; WARNING: 10 records with admission before onset; these delays are excluded from delay fits.; WARNING: 6 records with outcome_date before onset; these delays are excluded from delay fits.; CHECK: 133 records have an outcome date but no outcome. They are treated as pending; they may be unrecorded deaths or recoveries. Report this and run the sensitivity analysis.

No official totals were provided in a briefing, so no comparison was possible.

## 3. Sensitivity analyses

**onset_to_death**:

| analysis                                      |   n | dist      |    mean |   mean_lo |   mean_hi |   median |     p95 | note                                                 |
|:----------------------------------------------|----:|:----------|--------:|----------:|----------:|---------:|--------:|:-----------------------------------------------------|
| Main                                          | 290 | gamma     | 8.42583 |   7.97982 |   8.9173  |  7.74864 | 16.2457 | nan                                                  |
| No right-truncation correction                | 290 | gamma     | 8.1446  | nan       | nan       |  7.50479 | 15.608  | correction changes the mean by +0.3 d                |
| Observed, start >= 45 d before reference date | 103 | empirical | 8.78641 |   8.01942 |   9.68107 |  8       | 17      | long follow-up: little truncation; compare with Main |
| Observed, start >= 60 d before reference date |  68 | empirical | 8.58824 |   7.68787 |   9.67684 |  8       | 17      | long follow-up: little truncation; compare with Main |
| Observed, start >= 75 d before reference date |  43 | empirical | 9.25581 |   8.18488 |  10.7442  |  9       | 17      | long follow-up: little truncation; compare with Main |
| Classes confirmed+suspected                   | 313 | gamma     | 8.39752 |   8.00324 |   8.9104  |  7.73426 | 16.1159 | nan                                                  |

**onset_to_recovery**:

| analysis                                      |   n | dist      |    mean |   mean_lo |   mean_hi |   median |     p95 | note                                                 |
|:----------------------------------------------|----:|:----------|--------:|----------:|----------:|---------:|--------:|:-----------------------------------------------------|
| Main                                          | 143 | lognormal | 25.0806 |   21.2075 |   31.0296 |  20.7399 | 57.1749 | nan                                                  |
| No right-truncation correction                | 143 | lognormal | 19.7494 |  nan      |  nan      |  16.9005 | 42.3284 | correction changes the mean by +5.3 d                |
| Observed, start >= 45 d before reference date |  74 | empirical | 23.6622 |   20.824  |   26.7872 |  19      | 49.05   | long follow-up: little truncation; compare with Main |
| Observed, start >= 60 d before reference date |  40 | empirical | 24.625  |   19.4469 |   28.4294 |  19.5    | 53.4    | long follow-up: little truncation; compare with Main |
| Observed, start >= 75 d before reference date |  21 | empirical | 27      |   20.9988 |   34.5286 |  24      | 47      | long follow-up: little truncation; compare with Main |
| Classes confirmed+suspected                   | 161 | lognormal | 25.2208 |   21.419  |   31.4881 |  20.6486 | 58.4402 | nan                                                  |

**onset_to_admission**:

| analysis                                      |   n | dist      |    mean |   mean_lo |   mean_hi |   median |     p95 | note                                                 |
|:----------------------------------------------|----:|:----------|--------:|----------:|----------:|---------:|--------:|:-----------------------------------------------------|
| Main                                          | 378 | weibull   | 3.822   |   3.5923  |   4.09013 |  3.5947  | 7.44157 | nan                                                  |
| No right-truncation correction                | 378 | weibull   | 3.79376 | nan       | nan       |  3.56508 | 7.40341 | correction changes the mean by +0.0 d                |
| Observed, start >= 45 d before reference date | 127 | empirical | 3.88976 |   3.54311 |   4.29173 |  4       | 7       | long follow-up: little truncation; compare with Main |
| Observed, start >= 60 d before reference date |  79 | empirical | 3.96203 |   3.55601 |   4.48101 |  4       | 7       | long follow-up: little truncation; compare with Main |
| Observed, start >= 75 d before reference date |  48 | empirical | 4.10417 |   3.60417 |   4.66719 |  4       | 7       | long follow-up: little truncation; compare with Main |
| Classes confirmed+suspected                   | 416 | weibull   | 3.84446 |   3.64273 |   3.99909 |  3.62693 | 7.42378 | nan                                                  |

**onset_to_notification**:

| analysis                                      |   n | dist      |    mean |   mean_lo |   mean_hi |   median |     p95 | note                                                 |
|:----------------------------------------------|----:|:----------|--------:|----------:|----------:|---------:|--------:|:-----------------------------------------------------|
| Main                                          | 566 | gamma     | 8.65666 |   7.76575 |   9.86462 |  5.257   | 28.6879 | nan                                                  |
| No right-truncation correction                | 566 | gamma     | 6.88744 | nan       | nan       |  4.28003 | 22.4738 | correction changes the mean by +1.8 d                |
| Observed, start >= 45 d before reference date | 195 | empirical | 8.54359 |   7.6459  |   9.53    |  6       | 22.3    | long follow-up: little truncation; compare with Main |
| Observed, start >= 60 d before reference date | 115 | empirical | 8.33913 |   7.22609 |   9.74804 |  6       | 22      | long follow-up: little truncation; compare with Main |
| Observed, start >= 75 d before reference date |  68 | empirical | 7.57353 |   6.02647 |   9.20699 |  6       | 21.65   | long follow-up: little truncation; compare with Main |
| Classes confirmed+suspected                   | 664 | gamma     | 9.37038 |   8.5278  |  10.4049  |  5.72481 | 30.9297 | nan                                                  |

## 4. Other findings
- `onset_to_notification` has a long tail (sd ~ mean); a minority of cases are notified weeks after onset.
- 10 negative onset-to-notification delays were excluded (flagged upstream by the cleaning pipeline as date-order violations).
- Area-level fits (see `*_by_area.csv`): interpret only rows with reliable = True.

## 5. Assumptions and limitations
- Right-truncation correction assumes delay distribution is stable over time.
- Only records with both dates contribute; if severe or recent cases lack dates more often, estimates are biased.
- onset_to_recovery rests on 143 records and is right-truncated hardest (longest delay); treat its tail as uncertain.

## 6. What a person must check
- The date-order violations flagged in the pipeline's unresolved_issues.csv.
- That onset_to_notification's long tail is real (late investigation) and not data entry error.
- Area differences before using area-specific delays.
