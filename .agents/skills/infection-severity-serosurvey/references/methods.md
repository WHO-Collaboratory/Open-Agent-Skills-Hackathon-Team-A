# Serosurvey methods

## Assay correction (Rogan–Gladen)

    corrected prevalence = (raw prevalence + Sp − 1) / (Se + Sp − 1), truncated to [0, 1]

- **Low prevalence is mostly false positives:** with Sp = 98%, 2% of uninfected
  people test positive. Specificity therefore usually matters most; the script varies it.
- **Assay uncertainty:** when validation sample sizes are given, the bootstrap draws Se
  and Sp from beta distributions. Otherwise they are treated as exact, and only the
  sensitivity rows show their effect.

Reference: Rogan WJ, Gladen B (1978). *Am J Epidemiol* 107(1): 71–76.

## Ascertainment: count confirmed cases directly

Antibodies appear about two weeks after symptom **onset**, which is later than two
weeks after infection. In a contact survey, contacts are bled 2–4 weeks after their
last contact, so many contacts who became confirmed cases are bled before they have
antibodies, while infections that caused no illness (and so were never detected) have
had more time. Serology therefore finds a smaller share of the confirmed infections than
of the missed ones.

**Main estimate (direct count):**

    infected share among others = corrected positives among others sampled
                                  >= late_sampling_days after exposure / their number
    ascertainment = confirmed participants
                    / (confirmed participants + infected share among others × all others)

- **Confirmed participants are infected by definition** (laboratory-confirmed), so
  their antibody result is not needed.
- **Missed infections** come from serology among the others, using only those bled late
  enough after exposure to have antibodies (`late_sampling_days`; choose it where
  positivity among the others levels off in the exposure timing table).
- **Assumptions:** the late-sampled others are representative of all others; infections
  among others happened before or at last contact; the linkage to the line list is right.
- **Without an exposure date** all others are used. Others bled too early are then
  missed, so ascertainment (and the IFR) leans high; report that.

**Lower bound (serology ratio):**

    ascertainment = corrected infected among confirmed participants
                    / corrected infected among all participants

- It assumes confirmed and missed infections are equally likely to have antibodies at
  sampling. When confirmed cases are bled before seroconverting (check the onset and
  exposure timing tables), its numerator is too small and ascertainment is biased low.

**Scenario A example (data to 8 Jan 2027):** others had 0 of 167 positive at 14–17 days
after last contact, then 6–7% from 18 days. Confirmed contacts were only 25–43% positive
across 14–28 days, because most were bled within 14 days of onset. The serology ratio
gave ascertainment 0.65; the direct count with a 21-day threshold gave 0.74.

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
