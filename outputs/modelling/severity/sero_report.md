# Infections, ascertainment and IFR — kentrovirus serosurvey, Ante District

Serosurvey: 600 contacts named by notified cases, sampled 2026-07-29 to
2027-01-08 across the five sub-counties, clustered by naming case (320
clusters). CFR handed over from Module A: competing-outcomes **60.5%**
(bootstrap CI 56.5–63.9%).

## Headline

**The serology does not stretch to a reliable IFR.** The main estimate is
an IFR of **41.8% (95% CI 29.9–62.2%)** with ascertainment 69% (49–100%),
but the sensitivity rows span **6.5% to 60.5%** and the timing check shows
why: most linked participants were bled before they could seroconvert.
Treat the IFR as *lower than the CFR, probably substantially, but not
quantified by these data*.

## Seroprevalence

Corrected for assay performance: **6.2% (3.7–9.0%)** among the 600
contacts (49 raw positives, 8.2% crude). By sub-county, only Surte (5.6%,
2.6–8.7%, n=290) and the 15–64 age group (8.0%, 5.0–11.4%, n=344) have
enough participants to interpret; Selteli's 15.2% rests on 54 people and
is not interpretable. **This is seroprevalence among traced contacts of
cases, not among the population of Ante District** — contacts are by
definition exposed, so the district-wide figure is lower.

## Ascertainment and IFR

| analysis | ascertainment | IFR (95% CI) |
|---|---|---|
| **Main**: serology in confirmed ÷ serology in all | 0.690 (0.49–1.00) | **0.418 (0.299–0.622)** |
| Cross-check: only confirmed with onset ≥21 d before sampling | 0.107 (0.02–0.37) | 0.065 (0.014–0.223) |
| Upper bound: every confirmed participant counted as infected | 0.865 (0.72–1.00) | 0.523 (0.435–0.628) |
| Suspected/unlinked notified counted as confirmed | 0.769 (0.56–1.00) | 0.465 (0.339–0.628) |
| Exclude participants sampled after their recorded death | 0.559 (0.35–1.00) | 0.338 (0.204–0.621) |
| Assay Se 0.92 / 0.967 / 1.0 | 0.690 each | 0.418 each |
| Assay Sp 0.95 / 0.977 / 1.0 | 1.000 / 0.690 / 0.531 | 0.605 / 0.418 / 0.321 |

**Specificity dominates**, as expected at low prevalence: moving Sp from
0.95 to 1.0 moves the IFR from 60.5% to 32.1%. The timing cross-check
(6.5%) and the main row (41.8%) disagree by a factor of six — that spread,
not either number, is the honest result.

## Checks done

- **Assay**: no performance data came with the kentrovirus assay. Adopted
  analogue: anti-glycoprotein IgG ELISA from the Sierra Leone Ebola
  hotspot serosurvey — **Se 96.7% (30 PCR-confirmed survivors), Sp 97.7%
  (132 low-exposure controls)**, Glynn et al., PLOS Negl Trop Dis 2016
  (https://pmc.ncbi.nlm.nih.gov/articles/PMC5112953). Validation sample
  sizes are small, so the bootstrap draws Se/Sp from beta distributions.
- **Seroconversion timing** (assumed 21 days, filovirus IgG): positivity
  by days from onset to sampling was 0% (<7 d, n=12), 6% (7–13 d, n=33),
  94% (14–20 d, n=18), 100% (21–27 d, n=4). The assay behaves as expected,
  but **45 of the 67 linked participants were sampled before day 14** — too
  early. This is why the ≥21-day cross-check rests on 4 people and why the
  main row overstates ascertainment.
- **Linkage**: 12 line-list records share a linkage key with another
  record, so those links are ambiguous; 5 repeated ids remain from
  cleaning. Keys were never printed.
- **Sample date vs death date**: **23 participants have a death date
  before their sample date — impossible.** Either the name link is wrong,
  a date is wrong, or the sample belongs to someone else. This must be
  resolved before the IFR is used, and it means **survivor bias cannot be
  called limited**. The exclusion row (IFR 33.8%) shows the direction.
- **Bootstrap**: 320 clusters resampled whole, by naming case.
- **Cap**: several rows hit 100% ascertainment — corrected infections among
  confirmed exceeded those among all participants, a small-numbers artefact
  that widens every upper CI to 1.0.

## Other unusual findings

- Only 67 of 600 participants could be given a days-since-onset value, so
  the timing table — the check that matters most here — rests on a ninth of
  the survey.
- Selteli's crude positivity (16.7%) is three times Lova's (5.8%) on small
  numbers; worth a look alongside its low alert-investigation rate (70.6%).
- Sampling ran from July, i.e. from early in the outbreak, so many samples
  predate most transmission.
- **Independent check from `outbreak-priors`**: 17% of serosurvey
  participants name-match a contact recorded as having become a case, yet
  only 8.2% tested positive (6.2% corrected). Either the name links are
  noisy — intake flagged 47% of `Serosurvey.named_by` values as unmatched
  to `Contacts.Contact` — or the survey deliberately sampled contacts who
  did not become cases. Both readings undermine the "serology in confirmed"
  numerator that the main ascertainment row depends on, and both point the
  same way as the 23 impossible death dates: the linkage, not the assay, is
  the weak link here.

## Assumptions and limitations

Contacts are followed up and tested far more than the general population,
so ascertainment among them is higher than district-wide and the **true
population IFR is lower than any row above**. The analysis assumes the
linked line-list records belong to the sampled participants (the 23
impossible dates say that fails for some), that seroconversion takes ~21
days uniformly, and that assay performance borrowed from an Ebola ELISA
applies to this virus — none of which is verified for kentrovirus.
Antibody waning over the six-month sampling window is not modelled and
would bias seroprevalence down.

## What a person must check

The 23 death-before-sample records and a private sample of name links; the
sampling frame (how contacts were chosen for bleeding, and whether early
sampling was systematic); and whether any population-based serosurvey is
planned — that, not this contact survey, is what would give a usable IFR.

Files: `seroprevalence.csv`, `ascertainment_ifr.csv`,
`seropositivity_by_days_since_onset.csv`, `seroprevalence.png`,
`sero_log.txt`, `sero_config.json`.
