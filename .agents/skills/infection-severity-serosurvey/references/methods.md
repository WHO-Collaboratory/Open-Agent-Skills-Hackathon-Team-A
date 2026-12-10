# Serosurvey methods

## Assay correction (Rogan–Gladen)

    corrected prevalence = (raw prevalence + Sp − 1) / (Se + Sp − 1), truncated to [0, 1]

- **Low prevalence is mostly false positives:** with Sp = 98%, 2% of uninfected
  people test positive. Specificity therefore usually matters most; the script varies it.
- **Assay uncertainty:** when validation sample sizes are given, the bootstrap draws Se
  and Sp from beta distributions. Otherwise they are treated as exact, and only the
  sensitivity rows show their effect.

Reference: Rogan WJ, Gladen B (1978). *Am J Epidemiol* 107(1): 71–76.

## Ascertainment: why serology is used on both sides

Antibodies take about 1–3 weeks to appear. In a contact survey, many recently ill
contacts are bled before they could have antibodies.

**Main estimate (unbiased by timing):**

    ascertainment = corrected infected among confirmed participants
                    / corrected infected among all participants

- **Both counts use serology,** so an infection too recent to show antibodies is
  missing from both, whether or not it was detected as a case.
- **Assumption:** detected and undetected infections seroconvert at the same speed.

**Upper bound (biased upwards when sampling is early):**

    ascertainment = confirmed participants / (confirmed + corrected infected among the rest)

- **What goes wrong:** it counts every confirmed contact as infected, but finds
  undetected infections by serology only.
- **Effect:** recent undetected infections are missed while recent detected ones are
  counted, so ascertainment (and the IFR) is too high.

**Timing cross-check:**

    ascertainment = confirmed participants with onset ≥ seroconversion_days before sampling
                    / corrected infected among all participants

## Clustered uncertainty

Contacts named by the same case (or living in the same household) are correlated.
Resampling individuals understates uncertainty. The bootstrap resamples whole clusters
when `columns.cluster` is given.

## IFR

    IFR ≈ CFR × ascertainment

- **CFR:** the headline CFR among confirmed cases from `severity-cfr` (competing-outcomes
  if available, otherwise Nishiura), with its bootstrap CI.
- **Survivor bias:** participants who died before sampling should be missing from the
  survey. Check sample date against death date for every linked death. Deaths dated
  before sampling are impossible and signal a linkage or date error. Report them, and
  do not draw conclusions about survivor bias until they are resolved.
- **Contacts:** contacts are detected more often than the general population, so the
  population IFR is probably lower.
- **Reporting:** give the main IFR, its CI, and the range across sensitivity rows.

## Alternative for contact-based surveys (check only)

    infected contacts ≈ corrected prevalence × (contacts − deaths) + deaths
    IFR(contacts) = deaths among contacts / infected contacts

This needs the serosurvey to be a random sample of surviving contacts.
