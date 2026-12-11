# Hospital severity methods

## Hospital fatality ratio (HFR)

| Estimator | What it does | Bias |
|---|---|---|
| Naive | deaths / admitted | Too low: patients still in hospital counted as survivors |
| Resolved | deaths / (deaths + recoveries) | Too high: deaths happen sooner than discharges |
| Delay-adjusted (Nishiura) | deaths / Σ P(death observed by now), from the admission-to-death delay | Treats pending patients past the usual time to death as survivors |
| Competing risks (Aalen–Johansen) | Cumulative incidence of death and recovery from admission; HFR = CIF_death / (CIF_death + CIF_recovery) | Treats pending patients as still at risk (censored at the reference date) |

**Why the two adjusted estimators can disagree:**
- **Long-pending patients** (admitted long ago, no outcome) count as survivors in the
  Nishiura estimate but as censored in the Aalen–Johansen estimate.
- **If they are really unrecorded recoveries,** Nishiura is closer.
- **If they are lost to follow-up at random,** Aalen–Johansen is closer.

- **Blank outcomes** (outcome date, no type) count as survivors in Nishiura.

**Headline = the range between the two**, with the widest 95% CI. Do not pick one
unless hospital records show what happened to pending and blank-outcome patients.

## Direction of occupancy error

Occupancy reconstructed from a line list can be wrong in either direction:
- **too low:** admissions not yet reported (the incomplete recent period);
- **too high:** pending patients counted as still in hospital who have actually left
  or died without a record.

Unless a hospital census settles it, say current occupancy is uncertain in both directions.

## Occupancy scenarios

| Scenario | Who occupies an outbreak bed |
|---|---|
| Lower | Confirmed cases only |
| **Main** | Confirmed + unconfirmed (suspected/probable); ruled-out patients until their negative test |
| Upper | Every admitted alert for the whole stay |

How each stay is built:
- **Start:** the admission date. If missing, onset + the median onset-to-admission
  delay (or the report date).
- **End:** the discharge or outcome date.
  - Known outcome without a date: admission + the median stay for that outcome.
  - Pending and admitted more than the 95th percentile of stay ago: admission +
    median stay (probably missing follow-up).
  - Otherwise pending: still in hospital.

## Reporting delay

- **Measure:** admission to line-list entry. Its 90th percentile marks the recent
  period in which admissions are incomplete.
- **Effect:** occupancy and weekly admissions in that period are underestimates.
  A fall there is not evidence of decline.
