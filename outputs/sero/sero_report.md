# Serosurvey: infections, ascertainment and IFR — scenario A (data as of 2027-01-08)

## 1. Headline
**IFR ≈ 38% (95% CI 28–48%) among contacts of notified cases**, from CFR 60.5% × ascertainment 62.2% (46.8–78.5%). The range across sensitivity rows is **29–49%**. This applies to the sampled population (contacts named by cases, bled 2–4 weeks after last contact), not the general population. **A data-integrity problem (23 participants with a recorded death before their sample date) must be resolved before this IFR is used for decisions**; excluding them gives IFR 29.3% (18.3–42.0%).

## 2. Seroprevalence
Corrected seroprevalence among sampled contacts: **7.3% (4.9–10.0%)** (raw 8.2%, 49/600; Rogan–Gladen with Se 92.7%, Sp 98.5% from the assay validation quoted in the data dictionary). By area, only Surte is interpretable (6.7%, 3.3–10.5%); Selteli's higher point value (16.6%) rests on 54 samples. Only the 15–64 group is interpretable by age (9.2%).

## 3. Ascertainment and IFR
| analysis | n | ascertainment (95% CI) | IFR (95% CI) |
|---|---|---|---|
| **Main: serology in confirmed ÷ serology in all** | 600 | 0.622 (0.468–0.785) | 0.376 (0.278–0.481) |
| Cross-check: confirmed with onset ≥14 d before sampling | 600 | 0.502 (0.372–0.676) | 0.303 (0.226–0.410) |
| Upper bound: every confirmed participant counted infected | 600 | 0.817 (0.714–0.906) | 0.494 (0.426–0.554) |
| Suspected + unlinked notified as confirmed | 600 | 0.812 (0.663–0.955) | 0.491 (0.401–0.583) |
| Exclude deaths recorded before sampling | 577 | 0.485 (0.303–0.690) | 0.293 (0.183–0.420) |
| Exclude lost-to-follow-up contacts | 471 | 0.594 (0.443–0.746) | 0.359 (0.269–0.453) |
| Assay Sp 0.975 / 0.995 | 600 | 0.710 / 0.557 | 0.430 / 0.337 |

Roughly **a third to a half of infections among contacts never become confirmed cases**; the disease is severe even at infection level (IFR ~0.3–0.5), far above the population IFR of most pathogens, consistent with the chosen analogues. Specificity assumptions matter most among assay parameters, as expected at low prevalence.

## 4. Checks done
1. **Linkage:** all 600 participants matched to the Contacts table; line-list linkage by name (keys never printed); 5 repeated line-list ids noted upstream.
2. **Seroconversion timing:** among confirmed participants, positivity is 0/12 at <7 d from onset, 2/33 at 7–13 d, 17/18 at 14–20 d and 4/4 at 21–27 d — confirming the 14-day seroconversion assumption and that the main estimator (serology on both sides) is unbiased by early sampling, while the "upper bound" row overstates ascertainment.
3. **Assay:** validation sample sizes not given, so CIs exclude assay uncertainty; Se/Sp varied in sensitivity rows instead.
4. **Clustering:** bootstrap resamples 320 clusters (naming case).
5. **Sample date vs death date:** of 41 participants linked to a recorded death, **23 have the death before the sample date — impossible**. Wrong link, wrong date, or a sample from someone else. Reported as a data-integrity problem; the exclusion row is given above. Survivor bias cannot be judged until this is resolved.
6. No large subgroup shows implausible serology (no zero-positive large groups).

## 5. Other unusual findings
- Selteli: highest point seroprevalence but smallest sample; worth a larger survey if Selteli's hospital pressure persists.
- No participant was sampled before exposure ended; the sampling window matches the protocol (2–4 weeks post contact).

## 6. Assumptions and limitations
Contacts are traced and tested more than the general population, so **population ascertainment is lower and the population IFR is likely lower** than these contact-based values. Linkage is by name and can mismatch. The IFR inherits the CFR's assumptions (deaths fully notified).

## 7. What a person must check
- The 23 death-before-sampling records (links and dates) — blocking issue for the IFR.
- A private spot-check of name-based links.
- Whether lost-to-follow-up contacts differ systematically (the exclusion row suggests modest sensitivity).
