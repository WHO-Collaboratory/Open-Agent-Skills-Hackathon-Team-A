# Literature priors — scenario pathogen (Ebola-like analogues)

Prepared 2026-12-10 for the modelling team.
Data used: `data-scenario-A/cleaned/outbreak_data_2027-01-09_clean.xlsx`
(Linelist, Contacts, Serosurvey sheets; the skill's default
`data-scenario-A/processed/` does not exist, so the cleaned pipeline output
was used). Data-side values recomputed by `compare.py` in this folder.
This is a fictional training scenario; the pathogen is referred to throughout
as the **scenario pathogen** and is not asserted to be any real disease.

## 1. Outbreak profile

| Item | Value | Source |
|---|---|---|
| Setting | 5 sub-counties (Surte, Lova, Tesasa, Bartebar, Selteli), pop 350,000 | briefing |
| Period | Jul 2026 – Jan 2027; extract 2027-01-09 | briefing + data |
| Cases | 694 confirmed, 130 suspected (954 investigated records not_a_case) | data |
| Transmission | close contact; SAR among named contacts 12.0% (427/3561) | briefing + data |
| Severity | naive CFR 50.7% (352/694); resolved-outcome CFR 66.7% (352/528) | data |
| Hospitalisation | 55% (scenario analysis) / 59.5% with an admission date | data |
| Incubation | median 12 d (IQR 8–16; 95% range 4–27; n=217) | data (scenario analysis) |
| Interventions | contact tracing + quarantine (48% of contacts traced), dedicated hospital beds; no vaccination | briefing + data |
| Age/space pattern | all ages affected; attack rate highest in Surte (555/100k) | data |

## 2. Analogues chosen (fictional pathogen → 2 kept, 1 dropped)

- **Ebola virus disease, Zaire (KEPT — primary analogue):** matches on every
  axis — close-contact transmission, incubation mean ~9.7–12.7 d, CFR 50–90%,
  high hospitalisation, household SAR 12.5% vs scenario 12.0%, and nearly
  identical delay distributions (see §4).
- **Marburg virus disease (KEPT — secondary analogue):** same transmission
  routes and severity band (CFR 24–88%, average ~50%), incubation 2–21 d; its
  shorter generation time (9 d) and R0 1.59 provide the lower sensitivity
  bound for transmission priors.
- **Lassa fever (DROPPED):** predominantly rodent-to-human with limited
  person-to-person spread, ~80% of infections asymptomatic/mild and overall
  CFR ~1% (15% among hospitalised) — incompatible with the scenario's 50.7%
  naive CFR and 12% contact SAR.

## 3. Key priors from the literature (full table in `priors.csv`)

| Parameter | EVD (Zaire) | Marburg | Sources |
|---|---|---|---|
| Incubation | mean 9.7–12.7 d, range 2–21 d | 2–21 d | WHO ERT 2014; Van Kerkhove 2015; Chowell & Nishiura 2014; WHO fact sheets |
| Serial interval / generation time | 15.3 d (SD 9.3); outbreak means 10–16.1 d; Sudan-Uganda 12.0 d (SD 5.2) | 9.0 d (SD 5.4) — single source | WHO ERT 2014; Van Kerkhove 2015; Chowell & Nishiura 2014; Ajelli & Merler 2012 |
| R0 | 1.71–2.02 (West Africa); 1.4–4.7 across outbreaks; most 1.5–2.5 | 1.59 (1.53–1.66) — single source | WHO ERT 2014; Van Kerkhove 2015; Chowell & Nishiura 2014; Ajelli & Merler 2012 |
| Effective R under control | 1.3–1.9 (quoted via one review) | contained if isolation <2–3 d after onset | Chowell & Nishiura 2014; Ajelli & Merler 2012; Kucharski 2015 |
| CFR | 70.8% (68.6–72.8) known outcomes; ~50% average, 25–90% range; Zaire 69–88% | ~50% average, 24–88%; Angola 88% | WHO ERT 2014; WHO fact sheets; Van Kerkhove 2015; Ajelli & Merler 2012 |
| CFR by age | highest ≤4 y and ≥45 y, lowest 10–15 y (pattern only — single source) | not found | WHO ERT children letter 2015 |
| Hospitalisation ratio | **not found** in sources opened | not found | — |
| Asymptomatic infections | 27.1% (14.5–39.6) — single source (meta-analysis) | not found | Dean 2016 |
| Household SAR | 12.5% (8.6–16.3); 0.8% without direct contact; 47.9% nursing care | not found | Dean 2016 |
| Onset→hospitalisation | 5.0 d (SD 4.7); means 3.2–5.3 | — | WHO ERT 2014; Van Kerkhove 2015 |
| Onset→notification | 6.1 d (SD 8.5) — single source | — | WHO ERT 2014 |
| Onset→death | 7.5 d (SD 6.8); means 6–10.1 | median 7 d (5–9) | WHO ERT 2014; Van Kerkhove 2015; Ajelli & Merler 2012 |
| Intervention effect | beds/isolation averted ~56,600 cases (48,300–84,500), Sierra Leone | 20% contact reduction can contain | Kucharski 2015; Ajelli & Merler 2012 |

Parameters with **no source found** in pages opened: hospitalisation ratio;
onset→test delay; offspring-distribution overdispersion k. Parameters resting
on a **single source**: asymptomatic proportion (Dean 2016), Marburg R0 and
generation time (Ajelli & Merler 2012), onset→notification and
hospital-stay delays (WHO ERT 2014), age-CFR pattern (WHO ERT 2015 letter),
effective R under control (values quoted via the Chowell & Nishiura review).

## 4. Data vs literature (full table in `data_vs_literature.csv`)

Every measurable parameter is **consistent** with the EVD-Zaire analogue:

- Incubation median 12 d vs EVD means 9.7–12.7 d (upper end; midpoint-of-window
  method adds noise).
- Onset→notification 5 d vs 6.1 d; onset→admission 4 d vs 3.2–5.3 d;
  onset→death 8 d vs 6–10.1 d; onset→recovery 17 d vs discharge 16.4 d;
  admission→death 4 d vs 4.2 d; admission→discharge 12 d vs 11.8 d.
- Naive CFR 50.7% is biased **down** by 166 pending outcomes; the resolved CFR
  66.7% sits in the Zaire range (69–88% across outbreaks, 70.8% West Africa).
  Use delay-adjusted/competing-risk estimators, not the naive CFR.
- SAR 12.0% vs pooled household SAR 12.5% (8.6–16.3) — near-identical.
- Serology: samples were taken 2–4 weeks after last contact, i.e. **after**
  the ~2-week seroconversion window, so timing is adequate and no exclusion is
  needed. Raw seroprevalence among sampled contacts 8.2% (49/600);
  Rogan–Gladen corrected 7.3% (sensitivity 92.7%, specificity 98.5%). The
  implied undetected share of contact infections, 7.3/(12.0+7.3) ≈ 38%, is at
  the upper end of the literature asymptomatic estimate (27.1%, CI 14.5–39.6).
- Not measurable from these data: serial interval (no linked pair onsets
  analysed), R0/Rt (needs model fitting), effect size of contact tracing
  (coverage 48% is recorded, impact is not).

## 5. Recommendations for the modelling team (full table in `recommended_priors.csv`)

1. **Generation time (EpiNow2):** gamma(mean 15.3, sd 9.3) from the EVD serial
   interval; run sensitivity with gamma(12.0, 5.2) and the Marburg
   gamma(9.0, 5.4). Literature-based — the data cannot measure it.
2. **Incubation (EpiNow2):** data-fitted gamma(mean 11.9, sd 6.0)
   (≈ lognormal meanlog 2.41, sdlog 0.52); high confidence, matches
   literature.
3. **Reporting delay (EpiNow2):** data-fitted lognormal(meanlog 1.57,
   sdlog 0.83) (natural-scale mean 6.8, sd 6.8).
4. **R0 prior:** lognormal, natural-scale mean 2.0, sd 0.5 (support ~1.2–3.2),
   from the analogue range 1.3–2.5; let Rt vary and expect 0.9–1.9 after
   interventions.
5. **Severity:** CFR prior beta(352, 176) (resolved outcomes, 66.7%); report
   delay-adjusted CFR, never naive. Hospitalisation 55–60% from data only.
6. **Under-ascertainment:** 0.25–0.40 of infections undetected (serology +
   Dean 2016); apply in the observation model.
7. **Estimate from the data next:** overdispersion k from secondary cases per
   index case in the Contacts sheet; CFR by age (check the U-shaped analogue
   pattern); Rt change points at the tracing and bed-opening dates.
8. **Model structure:** SEIHR (+ optional funeral compartment), 5 sub-county
   patches with the empirical mixing matrix, stochastic with
   negative-binomial offspring, truncation-aware observation model — see
   `model_structure.md`.

## 6. References (all opened and read on 2026-12-10)

1. WHO Ebola Response Team (2014). Ebola Virus Disease in West Africa — The
   First 9 Months of the Epidemic and Forward Projections. *N Engl J Med*
   371:1481–95. doi:10.1056/NEJMoa1411100
   (read via https://pmc.ncbi.nlm.nih.gov/articles/PMC4235004/)
2. Van Kerkhove MD, Bento AI, Mills HL, Ferguson NM, Donnelly CA (2015). A
   review of epidemiological parameters from Ebola outbreaks to inform early
   public health decision-making. *Scientific Data* 2:150019.
   doi:10.1038/sdata.2015.19
3. Chowell G, Nishiura H (2014). Transmission dynamics and control of Ebola
   virus disease (EVD): a review. *BMC Medicine* 12:196.
   doi:10.1186/s12916-014-0196-0
   (read via https://pmc.ncbi.nlm.nih.gov/articles/PMC4207625/; quotes
   Legrand J et al. 2007, *Epidemiol Infect* 135:610–21, for the SEIHFR model)
4. Dean NE, Halloran ME, Yang Y, Longini IM (2016). Transmissibility and
   Pathogenicity of Ebola Virus: A Systematic Review and Meta-analysis of
   Household Secondary Attack Rate and Asymptomatic Infection. *Clin Infect
   Dis* 62(10):1277–86. doi:10.1093/cid/ciw114
   (read via https://pmc.ncbi.nlm.nih.gov/articles/PMC4845791/)
5. Kucharski AJ, Camacho A, Flasche S, Glover RE, Edmunds WJ, Funk S (2015).
   Measuring the impact of Ebola control measures in Sierra Leone. *PNAS*
   112(46):14366–71. doi:10.1073/pnas.1508814112
   (read via https://pmc.ncbi.nlm.nih.gov/articles/PMC4655521/)
6. Ajelli M, Merler S (2012). Transmission Potential and Design of Adequate
   Control Measures for Marburg Hemorrhagic Fever. *PLoS ONE* 7(12):e50948.
   doi:10.1371/journal.pone.0050948
7. WHO Ebola Response Team (2015). Ebola Virus Disease among Children in West
   Africa. *N Engl J Med* 372:1274–7. doi:10.1056/NEJMc1415318
   (read via https://pmc.ncbi.nlm.nih.gov/articles/PMC4393247/)
8. WHO. Ebola virus disease — fact sheet (accessed 2026-12-10).
   https://www.who.int/news-room/fact-sheets/detail/ebola-virus-disease
9. WHO. Marburg virus disease — fact sheet (accessed 2026-12-10).
   https://www.who.int/news-room/fact-sheets/detail/marburg-virus-disease
10. WHO. Lassa fever — fact sheet (accessed 2026-12-10).
    https://www.who.int/news-room/fact-sheets/detail/lassa-fever

> Note (run 2, 2026-12-11): outputs reused unchanged from the 2026-12-10 run — same data, same sources; web literature re-verification not repeated.
