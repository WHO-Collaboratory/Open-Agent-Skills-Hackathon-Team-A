# Surveillance and response performance — kentrovirus outbreak, Ante District

Data: cleaned linelist of 2027-01-09 (complete through 2027-01-08); C5 count
tables under `outputs/descriptive/`. Cases = confirmed + suspected (824 of
1,778 records); tested = classification in {confirmed, not_a_case} (a test
decides the classification); contact tracing began 2026-12-02. Proportion CIs
are Wilson 95%; alert rates use exact Poisson CIs; crude delays are
median (IQR). Script: `scripts/descriptive/surveillance_indicators.R`.

## Headlines

- **Timeliness.** Onset → notification median 5 days (IQR 2–10, n=678);
  onset → test 6 (3–11); onset → admission 4 (2–5). Notification delay
  drifted up from 3 days (Jul–Aug) to 7 (Nov), improving to 4.5 in Dec; the
  apparent 0-day median in Jan 2027 is right-truncation (recent long delays
  have not resolved yet), not a real collapse — formal correction belongs to
  `estimate-delays`.
- **Completeness.** Key fields 89–100% complete among cases (onset 90%, sex
  89%, sub-county 100%); outcome recorded for 87% of cases ≥30 days old.
  50.5% of nameable cases were already on a contact list before onset —
  29.1% pre-tracing vs **63.1% in the tracing era** (CI 58.3–67.6).
- **Coverage by area.** District-wide: 82.6% of 7,226 alerts investigated;
  32.9% of investigated validated; testing coverage 92.7%; test positivity
  42.1%; 206.5 alerts/10k population. **Surte stands out**: lowest testing
  coverage (81.2% vs ≥95.6% elsewhere), highest positivity (70.2% vs
  27.7–40.6%) and highest validation share (50.9%) — the signature of an
  under-tested, under-detected area. Selteli has the highest alert rate
  (341.7/10k) but the lowest investigation share (70.6%). Tesasa
  investigated 100% of its alerts.
- **Response.** 48.3% of 3,561 contacts traced overall (53.1% in the tracing
  era); 24.5% lost to follow-up; 88.2% of cases with onset since 2026-12-02
  have ≥1 contact listed; notification → traced median 1 day (IQR 1–2);
  last exposure → traced 4 days (0–9). Secondary attack rate among
  identified contacts 12.0% (CI 11.0–13.1), a tracing-yield measure.
- **Composites.** 59.2% of cases in the last 14 days (onset 26 Dec–8 Jan)
  arose among known contacts (CI 50.9–66.9). Detection-to-response time
  (median onset→notification + notification→traced) ≈ 6 days.

## Definitions

| indicator | numerator | denominator |
|---|---|---|
| onset_to_X_days | date_X − onset_date, cases with both | n with both dates |
| field_complete_X | cases with X non-missing | all cases (824) |
| cases_already_on_contact_list | cases whose name matches Contacts.contact_name | nameable cases (738) |
| alerts_investigated / validated | C5 alerts table sums | raised / investigated |
| testing_coverage | confirmed + not_a_case | all linelist records in area |
| test_positivity | confirmed | tested (confirmed + not_a_case) |
| alerts_per_10k_pop | alerts raised | boundary-file population ×10⁴ |
| contacts_traced | non-missing date_traced | contacts named |
| tracing_coverage_cases_with_contacts | cases (onset ≥2026-12-02) matching ≥1 Contacts.case_name | such cases (417) |
| secondary_attack_rate_among_contacts | became_case = TRUE | contacts named |
| recent_cases_from_known_contacts_14d | as on-contact-list, onset 2026-12-26..2027-01-08 | such cases (142) |

Eras: pre_tracing / tracing_era split at 2026-12-02 (by case onset, or
contact first_contact for contacts_traced).

## Data-quality signals (reported, not fixed)

- 14 cases notified before their recorded onset (negative delays).
- 280 of 1,408 linked traced contacts (20%) have date_traced before the
  naming case's notification date — tracing from alerts before notification,
  or linkage error via re-entered cases; worth a process review.
- Name-based linkage misses ~15% of contact rows whose `case_name` has no
  linelist match (spelling), so contact-list indicators are conservative.

## Deferred by scope

How deadly (CFR/IFR) → `estimate-severity`. Fitted, truncation-adjusted
delay distributions → `estimate-delays`. Bed occupancy and admissions
pressure → `hospital-burden`.
