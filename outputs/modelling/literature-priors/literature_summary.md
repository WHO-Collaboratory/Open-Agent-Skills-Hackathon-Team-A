# Literature priors — pandemic influenza A(H5N12), Kirmi City, Ostloora

*Produced by the `literature-priors` skill (steps 2–4, 6–7). Every number below comes
from a source that was actually opened (journal page, Europe PMC record/full text, or
WHO document); no citation is invented. The **data-vs-literature comparison (step 5)
will be appended after the line list is cleaned** — it is not included here.*

## 1. Outbreak profile (from the taskforce briefing)

| Item | Value |
|---|---|
| Disease | "Pandemic influenza A(H5N12)" — a **novel (fictional) influenza A subtype** with sustained human-to-human transmission |
| Setting | Kirmi City, Ostloora (fictional); pop. 858,000; 30 wards in 5 health zones; urban; 30 health facilities, 1 referral hospital (capacity limited) |
| Timeline | First known onset 6 March 2026; data extract 29 April 2026 (complete through 28 April); outbreak ongoing |
| Size at extract | ~8,600 confirmed + ~1,900 suspected among ~51,700 validated alerts; 122 deaths among not-ruled-out alerts; ~2,100 hospital admissions |
| Case classification | alert → investigated → validated → tested; positive = confirmed, negative = not a case, untested = suspected. **Testing capacity varies by ward** → ascertainment is capacity-dependent |
| Interventions | Reactive single-dose vaccination from 24 March 2026 in wards with notified cases (dose register by ward/day); contact tracing (contacts named by cases) |
| Serology | Contact serosurvey, n=542; assay sensitivity 87.3%, specificity 98.9%; sampled 2–4 weeks after last contact |

All facts above come from the briefing; the outbreak data themselves have not been read
for this document (step 5 is done by the main session after cleaning).

## 2. Analogue diseases chosen (fictional pathogen — do not search "H5N12")

| Analogue | Keep/drop | Reason |
|---|---|---|
| **2009 influenza A(H1N1)pdm09** | **Keep (primary)** | The only modern, well-measured pandemic of a novel influenza A subtype with sustained human-to-human spread in an unvaccinated urban population — primary source for R0/Rt, serial interval, CFR/IFR, hospitalisation ratio, vaccine response. |
| **Avian influenza A(H5N1) human cases** | **Keep (severity upper bound)** | A novel avian-origin H5 subtype; gives the plausible upper bound of severity (crude CFR ~48–54% among detected, mostly hospitalised cases) and avian-origin incubation/serial-interval values — but its transmission parameters (R0 < 0.2) do **not** apply to a sustained pandemic. |
| **Avian influenza A(H7N9) human cases** | **Keep (severe-case delays)** | Best-measured novel avian subtype for hospital delays (onset→admission, admission→death/discharge) and hospitalised fatality in a resource-constrained setting. |
| **Seasonal influenza** | **Keep (structure defaults only)** | Supplies defaults where pandemic data are thin (seasonal R ~1.28, serial interval ~2.2 d, asymptomatic fraction) — use for sensitivity, not headline priors. |
| 1918 pandemic influenza | Partially (bounds) | Used only as the upper transmission bound (median R 1.80) and for the only direct pandemic-influenza overdispersion estimate (k = 0.94). |

The observed Kirmi City picture (large city-wide outbreak, ~2,100 admissions and 122
deaths among ~10,500 cases) resembles a transmissible pandemic much more than avian
spillover: **H1N1pdm09 parameters are the central priors; H5N1/H7N9 define the severity
tail** for sensitivity analysis.

## 3. Key priors (full detail and second sources in `priors.csv`)

| Parameter | Central prior (analogue) | Uncertainty / range | Source |
|---|---|---|---|
| Incubation period | 1.4 d median (influenza A, log-normal) | 95% CI 1.3–1.5; avian-origin subtypes 3.1–3.3 d (95th pct ~6 d) | Lessler 2009; Cowling 2013 |
| Serial interval | 2.8 d mean (H1N1pdm09) | ~3 d (95% CI 2.4–3.6) in Boëlle review; H5N1 households 6.8 d (CrI 0.3–13.3) | Vink 2014; Boëlle 2011; Ward 2025 |
| R0 (pandemic influenza) | 1.46 median | IQR 1.30–1.70 (78 estimates); adjusted range 1.2–2.3 | Biggerstaff 2014; Boëlle 2011 |
| Early Rt range | 1.2–3.1 unadjusted, higher early; 1.2–2.3 adjusted | review of 24 community studies | Boëlle 2011 |
| Onset→report | **not found** in literature — estimate from line list | lab surveillance delays typically ~1–2 weeks (context only) | JMIR 2026 (context) |
| Onset→admission | 4.2 d mean (H7N9, 95% CI 3.7–4.9); 4.9 d median (H5N1) | single source for this delay | Cowling 2013 |
| Onset→death | 10 d median (H1N1pdm09, Beijing, n=69) | 7 d in US children (n=317) | Yang 2010; Cox 2011 |
| Onset→recovery | not found directly; shedding 4.8 d (95% CI 4.3–5.3) as mild-case proxy | — | Carrat 2008 |
| Length of stay | 3 d median (H1N1 paediatric, n=506; mean 6.5) | severe avian cases much longer (18.7–41.7 d); ICU H1N1 20 d (IQR 11–30) | Khandaker 2012; Cowling 2013 |
| sCFR (H1N1pdm09) | 0.048% (95% CrI 0.026–0.096%) US | England 0.015–0.025%; review range 0–1,200 per 100k symptomatic | Presanis 2009/2011; Wong 2013 |
| IFR (H1N1pdm09) | ~0.001–0.01% (1–10 per 100k infections) | HK cohort 7.6 per 100k (6.2–9.5) | Wong 2013; Riley 2011 |
| CFR (H5N1, severity upper bound) | 47.9% crude (478/997, WHO 2003–Mar 2026) | 53.5% historical; US 2024-25 clade 1.43% (0.04–7.7) | WHO table 2026; Ward 2025 |
| Hospitalised fatality (avian) | H7N9 35% (25–44); H5N1 70% (56–83) | — | Cowling 2013 |
| Hospitalisation ratio (symptomatic) | sCHR 1.44% (0.83–2.64%) US | England 0.54–0.55% | Presanis 2009; Presanis 2011 |
| Asymptomatic fraction | 16% (13–19%) virologic outbreak studies | 65–85% in adjusted serologic estimates; challenge ~33% | Leung 2015; Carrat 2008 |
| Age/sex | infection concentrated in children; fatality per infection rises ~1.3→220 per 100k from age 3–19 to 60+; pandemic deaths young (median 39–43 y, 85% <65); no sex effect expected | — | Riley 2011; Pebody 2010; Donaldson 2009 |
| VE, single dose monovalent pandemic vaccine | 71.9% (45.6–85.5) Europe | 56% (23–75) US; both count vaccination >14 d before onset | Valenciano 2011; Griffin 2011 |
| Time to protection | ~14–21 d (HI ≥1:40 in 95% at day 21 after one 15 µg dose) | VE studies use a 14-day lag | Greenberg 2009 |
| Reactive vaccination impact | campaign starting near peak: attack rate −13–25%, mortality −16–20%; 2 months pre-peak: −79–91% / −80–87% (model) | modelling, single source | Conway 2011 |
| Overdispersion k | 0.94 (95% CI 0.59–1.72) — near-homogeneous transmission, 1918 households | H5N1 subcritical k ~0.27–0.43 (very wide CrI); single-source for pandemic flu | Fraser 2011 via Ward 2025 |

### Parameters not found (do not invent)
- **Onset→report**: no transferable measured estimate for pandemic influenza was found — **estimate from the Kirmi line list** (notification minus onset dates).
- **Onset→recovery**: no direct literature estimate — use shedding duration (4.8 d) for mild cases and LOS for hospitalised, or estimate from line-list outcome dates.
- **Empirical (non-model) effect of a reactive influenza vaccination campaign on transmission**: not found; only modelling studies.
- **Onset→admission for H1N1pdm09 specifically**: the opened abstracts (Jain 2009 NEJM) did not state it; the avian-influenza values stand in (single source).

## 4. Serosurvey note (for the step-5 comparison to come)
The contact serosurvey (n=542) was sampled 2–4 weeks after last contact. Influenza
seroconversion is typically assessed ≥2–3 weeks after infection (VE/immunogenicity
studies use 14–21 days; Greenberg 2009), so samples drawn <2 weeks after the relevant
exposure may be false-negative; the stated assay sensitivity 87.3% / specificity 98.9%
must be used to adjust raw seropositivity (Rogan–Gladen), and both raw and adjusted
values reported. Confirmed cases bled early may not yet have seroconverted.

## 5. Recommendations for the modelling team (step 6 preview)
- **Transmission**: prior R0 ~ gamma/log-normal centred 1.5 (95% range ~1.2–2.3); generation time ~ gamma mean 2.8 d, sd ~1.5 d; incubation log-normal median 1.4 d (sensitivity: 3 d if the novel subtype behaves "avian-like").
- **Severity**: treat severity as data-led — the briefing's 122 deaths / ~8,600 confirmed (~1.4% crude, right-censored and ascertainment-biased) sits far above the H1N1pdm09 sCFR (0.015–0.05%) and far below H5N1 (48%); use the literature only to bound and to flag under-ascertainment of mild cases.
- **Vaccination**: single-dose VE prior ~60–72% (beta centred 0.65), protection lagged 14–21 days after dose; campaign effect via the dose register, not a step change alone.
- **Overdispersion**: k ≈ 0.94 → near-Poisson offspring; superspreading machinery not critical at this case count.
- Estimate from the data wherever possible (delays, hospitalisation ratio, k from contact tracing); use these priors as checks and sensitivity ranges. See `model_structure.md` for the model recommendation.

## 6. References (all opened)
1. Lessler J, Reich NG, Brookmeyer R, et al. Incubation periods of acute respiratory viral infections: a systematic review. *Lancet Infect Dis* 2009;9:291–300. doi:10.1016/s1473-3099(09)70069-6
2. Vink MA, Bootsma MCJ, Wallinga J. Serial intervals of respiratory infectious diseases: a systematic review and analysis. *Am J Epidemiol* 2014;180:865–875. doi:10.1093/aje/kwu209
3. Boëlle PY, Ansart S, Cori A, Valleron AJ. Transmission parameters of the A/H1N1 (2009) influenza virus pandemic: a review. *Influenza Other Respir Viruses* 2011;5:306–316. doi:10.1111/j.1750-2659.2011.00234.x
4. Biggerstaff M, Cauchemez S, Reed C, Gambhir M, Finelli L. Estimates of the reproduction number for seasonal, pandemic, and zoonotic influenza: a systematic review. *BMC Infect Dis* 2014;14:480. doi:10.1186/1471-2334-14-480
5. Presanis AM, De Angelis D, et al. The severity of pandemic H1N1 influenza in the United States, April–July 2009: a Bayesian analysis. *PLoS Med* 2009;6(12):e1000207. doi:10.1371/journal.pmed.1000207
6. Presanis AM, Pebody RG, et al. Changes in severity of 2009 pandemic A/H1N1 influenza in England: a Bayesian evidence synthesis. *BMJ* 2011;343:d5408. doi:10.1136/bmj.d5408
7. Wong JY, Kelly H, Ip DKM, Wu JT, Leung GM, Cowling BJ. Case fatality risk of influenza A(H1N1pdm09): a systematic review. *Epidemiology* 2013;24:830–841. doi:10.1097/ede.0b013e3182a67448
8. Riley S, Kwok KO, et al. Epidemiological characteristics of 2009 (H1N1) pandemic influenza based on paired sera from a longitudinal community cohort study. *PLoS Med* 2011;8(6):e1000442. doi:10.1371/journal.pmed.1000442
9. Donaldson LJ, Rutter PD, et al. Mortality from pandemic A/H1N1 2009 influenza in England: public health surveillance study. *BMJ* 2009;339:b5213. doi:10.1136/bmj.b5213
10. Pebody RG, McLean E, et al. Pandemic influenza A(H1N1) 2009 and mortality in the United Kingdom: risk factors for death, April 2009 to March 2010. *Euro Surveill* 2010;15(20):19571. doi:10.2807/ese.15.20.19571-en
11. Cowling BJ, Jin L, Lau EHY, et al. Comparative epidemiology of human infections with avian influenza A H7N9 and H5N1 viruses in China. *Lancet* 2013;382:129–137. Opened at https://pmc.ncbi.nlm.nih.gov/articles/PMC3777567
12. WHO. Cumulative number of confirmed human cases for avian influenza A(H5N1) reported to WHO, 2003–2026 (data as of 31 March 2026). https://cdn.who.int/media/docs/default-source/influenza/h5n1-human-case-cumulative-table/2026_table_h5n1_march.pdf
13. Ward J, Lambert JW, Russell TW, et al. Estimates of epidemiological parameters for H5N1 influenza in humans: a rapid review. *BMC Infect Dis* 2025;25:1755. doi:10.1186/s12879-025-11933-z
14. Leung NHL, Xu C, Ip DKM, Cowling BJ. The fraction of influenza virus infections that are asymptomatic: a systematic review and meta-analysis. *Epidemiology* 2015;26:862–872. doi:10.1097/ede.0000000000000340
15. Carrat F, Vergu E, Ferguson NM, et al. Time lines of infection and disease in human influenza: a review of volunteer challenge studies. *Am J Epidemiol* 2008;167:775–785. doi:10.1093/aje/kwm375
16. Valenciano M, Kissling E, et al. Estimates of pandemic influenza vaccine effectiveness in Europe, 2009–2010: I-MOVE multicentre case-control study. *PLoS Med* 2011;8(1):e1000388. doi:10.1371/journal.pmed.1000388
17. Griffin MR, Monto AS, et al. Effectiveness of non-adjuvanted pandemic influenza A vaccines for preventing pandemic influenza acute respiratory illness visits in 4 US communities. *PLoS One* 2011;6(8):e23085. doi:10.1371/journal.pone.0023085
18. Greenberg ME, Lai MH, et al. Response to a monovalent 2009 influenza A (H1N1) vaccine. *N Engl J Med* 2009;361:2405–2413. doi:10.1056/nejmoa0907413
19. Conway JM, Tuite AR, Fisman DN, et al. Vaccination against 2009 pandemic H1N1 in a population dynamical model of Vancouver, Canada: timing is everything. *BMC Public Health* 2011;11:932. doi:10.1186/1471-2458-11-932
20. Yang P, et al. Severe, critical and fatal cases of 2009 H1N1 influenza in China. *J Infect* 2010. doi:10.1016/j.jinf.2010.07.010
21. Cox CM, et al. 2009 pandemic influenza A (H1N1) deaths among children — United States, 2009–2010. *Clin Infect Dis* 2011. doi:10.1093/cid/ciq011
22. Khandaker G, et al. Neurologic complications of influenza A(H1N1)pdm09: surveillance in 6 pediatric hospitals. *Neurology* 2012;79:1474–1481. doi:10.1212/wnl.0b013e31826d5ea7
23. Fraser C, Cummings DAT, Klinkenberg D, Burke DS, Ferguson NM. Influenza transmission in households during the 1918 pandemic. *Am J Epidemiol* 2011;174:505–514. doi:10.1093/aje/kwr122 (k value read in Ward et al 2025, ref 13; abstract opened directly)

---
*Data-vs-literature comparison (step 5) to be appended by the main session after data cleaning.*


## Data vs literature (step 5, appended after cleaning)

Computed by `scripts/modelling/literature-priors/compare.py` on the anonymised cleaned workbook (`data-scenario-B/processed/outbreak_data_2026-04-29_clean_anon.xlsx`).



## Data vs literature (step 5, appended after cleaning)

Computed by `scripts/modelling/literature-priors/compare.py` on the anonymised cleaned workbook (`data-scenario-B/processed/outbreak_data_2026-04-29_clean_anon.xlsx`).

| parameter                                   | data_value                             | literature_range                                                                        | verdict                                                 | likely_reason                                                                                                                                                |
|:--------------------------------------------|:---------------------------------------|:----------------------------------------------------------------------------------------|:--------------------------------------------------------|:-------------------------------------------------------------------------------------------------------------------------------------------------------------|
| onset_to_report                             | median 4 d (IQR 2-6, n=7850)           | not found in literature                                                                 | data only                                               | no transferable literature estimate; use data value                                                                                                          |
| onset_to_admission                          | median 2 d (IQR 1-3, n=1199)           | 4.2-4.9 d (avian A(H7N9)/A(H5N1), Cowling 2013)                                         | lower                                                   | active alert-based surveillance finds cases earlier than passive avian-case series                                                                           |
| onset_to_death                              | median 9 d (IQR 7-12, n=102)           | 7-10 d (A(H1N1)pdm09: Yang 2010, Cox 2011)                                              | consistent                                              | matches A(H1N1)pdm09 fatal-case series                                                                                                                       |
| onset_to_recovery                           | median 7 d (IQR 4-10, n=4282)          | ~4.8 d shedding as mild-case proxy (Carrat 2008)                                        | higher                                                  | administrative recovery recording lags true clinical recovery; shedding is only a proxy                                                                      |
| onset_after_last_contact (incubation proxy) | median 1 d (IQR 0-2, n=459)            | incubation 1.4 d (H1N1pdm09) to 3.1-3.3 d (avian)                                       | lower                                                   | last-contact dates truncate the exposure window (contact often ongoing at onset); true incubation likely 1.5-3 d                                             |
| CFR_confirmed                               | naive 1.33% (117/8790); resolved 2.38% | sCFR 0.015-0.048% (H1N1pdm09); 47.9% crude (H5N1); 1.4% (US H5N1 2024-25)               | higher than H1N1pdm09, far lower than hospitalised H5N1 | confirmed-case denominator misses mild/untested infections (testing is capacity-limited); resolved CFR also inflated by right-censoring of recent recoveries |
| hospitalisation_ratio_confirmed             | 14.5% (1271/8790)                      | 0.54-1.44% of symptomatic (H1N1pdm09)                                                   | higher                                                  | denominator is confirmed (tested) cases, and testing prioritises severe/admitted patients; not comparable with symptomatic-case ratios                       |
| age_pattern                                 | confirmed: median age 13, 67% under 25 | H1N1pdm09 skewed young (median ~20s, strongly <25)                                      | consistent (even younger)                               | pandemic subtype with no prior population immunity hits children hardest                                                                                     |
| sex_pattern                                 | F 52% / M 48%                          | no strong sex pattern expected                                                          | consistent                                              | no sex skew                                                                                                                                                  |
| serosurvey_positivity_contacts              | raw 26.8%, test-adjusted 29.8% (n=542) | household secondary infection risk ~13% (Vink/Lau meta-analyses, H1N1pdm09 range 3-38%) | higher                                                  | contacts of cases (not household-representative); suggests substantial subclinical infection and under-ascertainment                                         |

**Reading:** the outbreak behaves like a pandemic influenza of a novel subtype that is substantially more severe than A(H1N1)pdm09 (confirmed-case CFR ~1.3-2.4% vs sCFR ~0.05%) but nowhere near hospitalised-H5N1 severity; it is strongly paediatric (median age 13); surveillance finds and admits cases fast (report 4 d, admission 2 d); and the contact serosurvey (adjusted ~30% positive) points to a large subclinical/undetected fraction, so true IFR will be far below the confirmed-case CFR. Recommended modelling priors are in `recommended_priors.csv`.
