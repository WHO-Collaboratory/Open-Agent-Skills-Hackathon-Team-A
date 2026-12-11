# Indicators — scenario B (extract 2026-04-29)

Produced by the `indicators` skill. **Path mapping:** per project layout,
outputs live here (`outputs/descriptive/indicators/`) instead of the skill's
default `outputs/indicators/`; the generating script is
`scripts/descriptive/indicators.R` (run from the repo root with
`Rscript scripts/descriptive/indicators.R`).

Files (skill's per-group naming kept):

- `severity_risk.csv` — CFR (naive, resolved, notified), hospitalisation risk,
  test positivity, secondary attack rate among contacts, crude seroprevalence,
  vaccination among confirmed vs population coverage. Wilson 95% CIs.
- `population_rates.csv` — cumulative attack rate and mortality rate per
  100,000 (overall, by ward), alerts per 10,000 by ward. Exact Poisson CIs.
- `delays.csv` — onset->reporting (overall, by health zone, by week),
  onset->test (overall, by week), onset->admission, reporting->test. Median,
  IQR (in ci_lower/ci_upper), 2.5th/97.5th percentiles.
- `completeness.csv` — % missing for sex, age, ward, onset, outcome (overall
  and by health zone), outcome missing among cases old enough to be resolved.
- `surveillance_performance.csv` — alert cascade (overall, by ward, by week),
  testing coverage of validated alerts (overall, by ward, by week), contact
  tracing coverage and follow-up status, confirmed cases previously listed as
  contacts.
- `indicators.csv` — all of the above in one tidy table:
  indicator, level, stratum, value, numerator, denominator, period
  (+ unit, ci_lower, ci_upper, group).
- `indicators_report.md` — interpretation, definitions and caveats (serves as
  the skill's `indicators_summary.md`, renamed per user instruction).
