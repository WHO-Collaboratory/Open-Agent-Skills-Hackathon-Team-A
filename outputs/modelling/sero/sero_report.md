# Infection severity from the contact serosurvey — Scenario B

Extract 2026-04-29, complete through 2026-04-28. Written to `outputs/modelling/sero/`
(project-organisation layout; the skill's default `outputs/sero_ifr/` maps here, file
names unchanged).

## 1. Headline

Among **542 contacts named by notified cases**, bled 14–28 days after their last contact
(samples 25 Mar – 28 Apr 2026), about one infection in three was detected as a confirmed
case: ascertainment **33.7% (95% CI 26.6–41.6%)**. With the competing-outcomes CFR 3.30%
(2.75–3.90%) from `outputs/modelling/severity/cfr_summary.csv`:

**IFR = 1.11% (95% CI 0.8–1.5%)**, provisional (45% of confirmed cases are still
unresolved, so the CFR and hence the IFR are provisional). This describes **named contacts,
not the city** (section 6).

## 2. Seroprevalence

Raw 145/542 = **26.8% (23.2–30.6%)**; **corrected 29.8% (25.2–34.2%)** (Rogan–Gladen,
Se 87.3%, Sp 98.9%, data dictionary).

| Stratum | n | positive | raw % | corrected % (95% CI) | interpretable |
|---|---|---|---|---|---|
| All | 542 | 145 | 26.8 | 29.8 (25.2–34.2) | yes |
| Lifelo | 252 | 67 | 26.6 | 29.6 (22.5–36.3) | yes |
| Mita | 132 | 41 | 31.1 | 34.8 (26.2–43.9) | yes |
| Renren | 65 | 18 | 27.7 | 30.8 (17.5–44.6) | no (small) |
| Renna | 54 | 12 | 22.2 | 24.5 (11.5–38.8) | no (small) |
| Ostan | 39 | 7 | 17.9 | 19.5 (7.6–34.5) | no (small) |
| Age 0–4 | 44 | 18 | 40.9 | 46.2 (30.4–64.6) | no (small) |
| Age 5–14 | 125 | 59 | 47.2 | 53.5 (42.1–64.2) | yes |
| Age 15–64 | 343 | 61 | 17.8 | 19.4 (14.5–24.7) | yes |
| Age 65+ | 30 | 7 | 23.3 | 25.8 (10.3–41.3) | no (small) |
| Male | 238 | 62 | 26.1 | 28.9 (22.5–35.5) | yes |
| Female | 304 | 83 | 27.3 | 30.4 (24.5–36.6) | yes |

Health zone is the **naming case's** zone; zones overlap and do not differ. Children 5–14
are seropositive far more often than adults 15–64 (53.5% vs 19.4%) while contributing
proportionally fewer confirmed cases — milder, less-investigated infection in children.
Small strata are flagged not interpretable.

## 3. Infections, ascertainment and IFR

Main estimator (methods.md): confirmed participants are infected by definition, so their
serology is not used; missed infections come from serology among the **others sampled late
enough to seroconvert** (≥ 18 days after last contact, check 2). Corrected infected share
among those others **29.6%** (raw 62/233), applied to all 471 others:

- estimated infections among the 542: **210** → **0.39 infections per listed contact
  (0.31–0.49)**;
- ascertainment = 71/210 = **33.7% (26.6–41.6%)**; **IFR = 1.11% (0.8–1.5%)**.

| Analysis | n | ascertainment (95% CI) | IFR (95% CI) |
|---|---|---|---|
| **Main: others sampled ≥ 18 d after exposure** | 542 | **0.337 (0.266–0.416)** | **0.011 (0.008–0.015)** |
| No timing restriction | 542 | 0.405 (0.333–0.484) | 0.013 (0.010–0.017) |
| Late-sampled threshold 14 d | 542 | 0.405 (0.334–0.484) | 0.013 (0.010–0.017) |
| Late-sampled threshold 22 d | 542 | 0.355 (0.261–0.476) | 0.012 (0.008–0.017) |
| Lower bound: serology in confirmed / in all | 542 | 0.354 (0.271–0.434) | 0.012 (0.009–0.015) |
| Unlinked notified + suspected counted as confirmed | 542 | 0.384 (0.311–0.480) | 0.013 (0.010–0.016) |
| Exclude lost-to-follow-up | 488 | 0.334 (0.268–0.408) | 0.011 (0.008–0.014) |
| Exclude lost-to-follow-up + unknown status | 479 | 0.334 (0.266–0.416) | 0.011 (0.008–0.014) |
| Assay Se 0.843 / 0.903 | 542 | 0.330 / 0.345 | 0.011 / 0.011 |
| Assay Sp 0.979 / 0.999 | 542 | 0.344 / 0.331 | 0.011 / 0.011 |

**No row changes the conclusion:** ascertainment 0.33–0.41, IFR 1.1–1.3%, always well below
the 3.3% CFR. The only material lever is the timing restriction — using all others (238 of
whom were bled at 14–17 days, too early for many) raises ascertainment to 0.405, i.e. it
under-counts missed infections. Assay variation moves the IFR by < 0.1 points, because
prevalence (27%) is far above the false-positive rate (1.1%).

**Uncertainty propagation:** 2,000 bootstrap replicates for the main row (500 per
sensitivity row) resampling **whole naming-case clusters**; each replicate paired with an
independent CFR draw from a logit-normal matched to 2.75–3.90%; IFR draw = CFR draw ×
ascertainment draw; CIs are 2.5/97.5 percentiles. Assay Se/Sp are exact (no validation
denominators), so assay error appears only in the assay rows, not the main CI.

## 4. Checks done

1. **Linkage.** 542/542 matched the contacts sheet. 71 linked to a **confirmed** line-list
   record (50 sero+, 21 sero−); 471 not in the line list (95 sero+, 376 sero−). **9 are
   flagged `was_case = TRUE` but unlinked** — not confirmed in the main analysis, confirmed
   in a sensitivity row (0.384). 202 line-list records share a name with another; of the
   names used here only one hit two rows, both confirmed, so links used are unambiguous.
2. **Seroconversion timing.** From onset (confirmed): 0/13 positive at 7–13 days, 36/40
   (90%) at 14–20, 10/13 (77%) at 21–27 — **13 confirmed participants bled < 14 days after
   onset**. From exposure: the not-confirmed level off from 18 days (13.9% at 14–17 d, then
   29.1%, 25.9%, 21.1%), hence `late_sampling_days = 18`; the confirmed are still rising
   over the same window (59.5% → 91.7%). Confirmed cases seroconvert late relative to
   sampling, so the serology-ratio row is a **lower bound**, not the unbiased estimate.
3. **Assay.** Se 87.3%, Sp 98.9% (data dictionary); **validation sample sizes not given**,
   so the main CI excludes assay uncertainty — see the assay rows.
4. **Clustering.** 433 naming-case clusters (mean 1.25, max 4): weak clustering. Re-run with
   **ward** (29 clusters): ascertainment 0.337 (0.243–0.395), seroprevalence 29.8%
   (26.0–33.6%) — same point estimates, similar CI width.
5. **Sample date vs death date.** **No participant links to a recorded death** (66 of 71
   confirmed recovered, 6 no outcome), so the impossible-date table is empty. That is itself
   the finding: the survey holds **zero fatal infections** and says nothing about whether
   contacts who died were bled. Survivor bias is untested; if the dead were bled less often,
   infections are under-counted and the IFR biased high.
6. **Implausible subgroup.** **0/54 lost-to-follow-up and 0/9 unknown-status contacts are
   seropositive** (0/63), though their timing matches the rest (median 18 d). Against ~27%
   expected this is near-impossible by chance (p ≈ 10⁻⁷) and most likely reflects how those
   records were produced or recorded, not true zero infection. Excluding them leaves
   ascertainment at 0.334 (they leave both sides), but overall seroprevalence is
   **under-stated**: among the other 479, raw positivity is 30.3%.

## 5. Other unusual findings

- No participant was sampled before exposure ended: 14–28 days (median 17), as designed.
  Sampling 25 Mar – 28 Apr, last contacts 8 Mar – 14 Apr; nothing after the extract.
- No duplicate participants (542 unique ids and names). 91.5% of naming cases are
  themselves confirmed cases.
- Ascertainment by age (indicative): 0–4 0.36, 5–14 0.32, 15–64 0.37, 65+ 0.18 — the last
  rests on 2 confirmed participants; do not use.

## 6. Assumptions and limitations

- **Contacts are not population-representative**: a high-exposure, actively traced group.
  29.8% seropositive says nothing about city-wide seroprevalence, and contacts are tested
  far more often than the general population, so 33.7% ascertainment is an **upper bound**
  for the city; the population IFR is probably **below 1.11%**. Scaling confirmed cases by
  1/0.337 (8,790 → ~26,000 infections) is an illustrative lower bound on total infections,
  not a city-wide estimate.
- Assumes the 233 late-sampled others represent all 471, infections occurred at or before
  last contact, and name linkage is correct. `seroconversion_days = 14` from the data
  dictionary, consistent with the onset table.
- The IFR is a product of two estimates; its CI assumes they are independent. Infections
  among contacts are not necessarily caused by the naming case.

## 7. What a person must check

1. The **0/63 seropositive** among lost-to-follow-up and unknown-status contacts — artefact?
2. The **9 participants flagged as cases with no line-list record**.
3. A sample of **name links** to the line list, checked privately.
4. Whether any contact who **died** was eligible for bleeding (survivor bias untested).
5. The provisional CFR once outcomes resolve, before the IFR is used operationally.

## Files

All in `outputs/modelling/sero/`: `sero_config.json`, `seroprevalence.csv`,
`ascertainment_ifr.csv`, `seropositivity_by_days_since_onset.csv`,
`seropositivity_by_days_since_exposure.csv`, `seroprevalence.png`, `sero_log.txt`,
`sero_report.md`. No personal identifiers appear in any output.
