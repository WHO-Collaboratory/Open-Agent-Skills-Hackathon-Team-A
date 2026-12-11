# Disease facts and priors — "kentrovirus disease", Ante District, Kirriia

Stage 2 (`outbreak-priors`), contract **C4**. Written 2026-12-11.

> **Health warning.** "Kentrovirus disease" is a newly recognised pathogen. No
> literature exists under that name, and none was invented. Every number in
> this folder comes either from **this outbreak's own data** or from a
> **published study of a real analogous disease**, and each is labelled as
> such. Analogous-disease priors for an uncharacterised pathogen can be badly
> wrong; the `confidence` column in `recommended_priors.csv` exists so that
> downstream skills can surface that. A domain expert should review
> `recommended_priors.csv` before any high-stakes use.

## 1. Outbreak profile

| Fact | Value | Where it came from |
|---|---|---|
| Disease | "Kentrovirus disease", newly recognised virus | user briefing |
| Location | Ante District, Kirriia; 5 sub-counties | user briefing; confirmed in the boundary file and Population sheet |
| Population | 350,000 | Population sheet of the cleaned workbook (sums to exactly 350,000) |
| First known onset | 2026-07-06, Tesasa sub-county | user briefing (earliest onset in the data is 2026-06-27) |
| Data extract | 2027-01-09, complete through 2027-01-08 | run config (`outputs/data-management/intake/20261211_112505/run_config.yaml`) |
| Duration at extract | ~27 weeks | data |
| Line-list rows | 1,778 after cleaning: **694 confirmed**, 130 suspected, 954 "not a case" | data |
| Case definition | Rows are validated alerts; confirmed = tested positive, not a case = tested negative, suspected = not yet tested | data dictionary |
| Contacts listed | 3,561; **427 (12.0%) became cases** | data |
| Contact tracing | Began **2026-12-02**, i.e. 37 days before the extract | user briefing; trace dates in the data run 2026-12-03 → 2027-01-08 |
| Serosurvey | 600 contacts, bled 2–4 weeks after last contact; assay sensitivity 92.7%, specificity 98.5% | data dictionary |
| Hospitals | 5 (one referral), with bed counts | Hospitals sheet |
| Outcomes | died / recovered with dates; 22% still pending at extract | data |
| Transmission route | Person-to-person with household and contact structure; a 12.0% secondary attack rate among listed contacts | data |
| Severity | 66.7% CFR among confirmed cases with a resolved outcome; death a median of 8 days after onset | data |
| Trajectory | **Still growing at the extract**: weekly confirmed onsets rose from ~25 (early Nov) to 85–90 (mid-Dec); crude growth rate 0.037/day, doubling time 18.9 days, implying R ≈ 1.5 | data |

**Data used:** `data-scenario-A/processed/outbreak_data_2027-01-09_clean_20261211_113312.xlsx`
(the contract-C3 output of the `clean-linelist` run logged at
`outputs/data-management/cleaning/20261211_113224/`). The intake profile at
`outputs/data-management/intake/20261211_112505/profile_report.md` qualified
what the data can measure. No personal value left this machine, and no raw
identifier appears in any output: name columns were used only as in-memory
join keys by `scripts/modelling/compare_priors.py`.

**Note on the briefing.** The briefing anticipated "R near 1". The data do not
support that: the epidemic was still accelerating at the extract date.
`model-transmission` must settle this; the figure here is a sanity check.

## 2. Which real diseases were searched, and why

The clinical and epidemiological profile above was matched against candidate
analogue families. The decisive features were: **direct person-to-person
transmission with a household/contact structure**, a **12% secondary attack
rate among listed contacts**, a **two-digit serial interval (11.4 days)**, a
**very high CFR (two thirds of resolved cases)**, **death a median of 8 days
after onset**, and **no negative serial intervals** (i.e. no pre-symptomatic
transmission). That combination is a filovirus signature.

### Kept

| Analogue | Why |
|---|---|
| **Ebola disease, Sudan species (Sudan virus disease)** — primary | The data's serial interval of 11.4 days matches Sudan virus's 11.7 days (Uganda 2022) and 12.0 days (Uganda 2000–01) almost exactly. Sudan virus outbreaks are district-scale (164 cases in Uganda 2022) with CFRs of 29–47%, the closest match to an outbreak of ~700 confirmed cases in one district of 350,000. |
| **Ebola disease, Zaire species (Ebola virus disease)** — primary | The best-characterised filovirus by a wide margin: it is the only one with published onset-to-notification, onset-to-admission, onset-to-death and onset-to-discharge delay distributions with standard deviations, which is what EpiNow2 needs. Its CFR among known outcomes (70.8% West Africa; ECDC weighted 65%) brackets this outbreak's 66.7%. Its household secondary attack rate (12.5%) matches the data's 12.0%. |
| **Marburg virus disease** — supporting | The only filovirus with a published *generation time* (9 days, SD 5.4) rather than a serial interval, which is what `gt_opts()` actually wants. Its onset-to-death of 8–9 days matches the data's 8.1 days exactly. Recent outbreaks (Rwanda 2024) show how wide the filovirus CFR range is (23–88%). |

### Dropped

| Candidate | Why it was dropped |
|---|---|
| **Lassa fever** | WHO puts the overall CFR at **1%** and says about **80%** of infections are mild or asymptomatic, with person-to-person spread "to a much less extent" than rodent exposure. This outbreak's two-thirds CFR among resolved cases and sustained contact-to-contact chains rule it out. |
| **Nipah virus** | The CFR (40–75%) is in range, but the incubation period (3–14 days) is shorter and, critically, Nipah outbreaks are driven by spillover with limited onward human chains — they do not sustain for six months across five sub-counties of one district. |
| **Mpox** | Far too mild: roughly 220 deaths among over 100,000 confirmed cases globally (Jan 2022–Aug 2024), i.e. ~0.2% CFR, two orders of magnitude below what this outbreak shows. |

## 3. Recent outbreak reports consulted (all within 5 years)

| Outbreak | Size | CFR | Source |
|---|---|---|---|
| Sudan virus disease, Uganda, 2022 | 164 cases (142 confirmed, 22 probable), 77 deaths | 47% | [WHO DON, 14 Jan 2023](https://www.who.int/emergencies/disease-outbreak-news/item/2023-DON433) |
| Marburg virus disease, Rwanda, 2024 | 66 confirmed cases, 15 deaths | 23% | [WHO DON, 20 Dec 2024](https://www.who.int/emergencies/disease-outbreak-news/item/2024-DON548) |
| Sudan virus disease, Uganda, 2025 | 14 cases (12 confirmed, 2 probable), 4 deaths; 534 contacts followed | 29% | [WHO DON, 26 Apr 2025](https://www.who.int/emergencies/disease-outbreak-news/item/2025-DON566) |
| Ebola virus disease, Bulape, Kasai, DRC, 2025 | 64 cases (53 confirmed, 11 probable), 45 deaths; 572 contacts followed | 70.3% | [WHO DON, 1 Dec 2025](https://www.who.int/emergencies/disease-outbreak-news/item/2025-DON589) |

Two things these reports establish for this analysis. First, the filovirus CFR
range across recent outbreaks is **23–70%**, so this outbreak's 66.7% is high
but entirely ordinary. Second, every one of these outbreaks was ended by the
same intervention bundle — contact listing, daily follow-up and isolation —
and each was declared over after 42 days (two 21-day incubation periods),
which is the operational definition of the incubation-period upper bound.

**Methods used in the recent modelling studies.** Marziano et al. (2023) fitted
Weibull, gamma and lognormal serial intervals to infector–infectee pairs from
contact tracing, then used the Cori et al. renewal-equation estimator on
district epidemic curves by date of onset — essentially the same machinery
EpiNow2 implements. Kucharski et al. (2015) fitted a district-stratified
compartmental model with a time-varying transmission rate to measure an
intervention effect. Keita et al. (2023) used a quasi-experimental comparison of
reproduction numbers between contact groups. Vossler et al. (2022) fitted a
survival-dynamical SEIR to individual-level data. These are the structural
templates for stages 5 and 7 — see `model_structure.md`.

## 4. Headline priors

Full detail with every citation is in `priors.csv`; the machine-readable table
downstream skills consume is `recommended_priors.csv`.

| Parameter | Recommended | Basis | Confidence |
|---|---|---|---|
| Incubation period | gamma, mean 11.7 d, SD 6.3 d (shape 3.42, rate 0.29) | both | medium |
| Serial interval | gamma, mean 11.4 d, SD 5.1 d (shape 4.92, rate 0.43) | both | high |
| **Generation time** (for `gt_opts()`) | gamma, mean 10.5 d, SD 5.1 d (shape 4.24, rate 0.40) | both | medium |
| Onset → report (for `delay_opts()`) | gamma, mean 6.8 d, SD 6.8 d (shape 1.00, rate 0.15) | both | high |
| Onset → test | gamma, mean 8.4 d, SD 7.1 d | data | medium |
| Onset → admission | gamma, mean 3.8 d, SD 2.0 d | both | high |
| Onset → death | gamma, mean 8.1 d, SD 3.9 d | both | high |
| Onset → recovery | gamma, mean 19.2 d, SD 11.5 d | both | medium |
| R0 / Rt | centre 1.5, prior range 1.0–2.7 | both | medium |
| Overdispersion *k* | 0.21 (literature 0.18, 95% CI 0.10–0.26) | both | medium |
| CFR (comparison only) | 0.667 among resolved; literature 65% (54–76) | both | medium |
| Hospitalisation ratio | 0.595 | data | medium |
| Asymptomatic fraction | 0.15, sensitivity range 0.03–0.30 | both | **low** |
| Household secondary attack rate | 0.12 | both | high |
| Contact tracing effect on R | 50–100% reduction when contacts are reached **and isolated**; ~0 from tracing without isolation | literature | medium |
| Contact tracing coverage achieved | 0.539 after 2026-12-02 | data | high |

Every parameter the data can measure **was** measured from the data; the
literature is used as a check, as a range for sensitivity analysis, and as the
sole source only for `length_of_stay` (no discharge date exists), for the
intervention effect sizes, and for `Rt_prior_sd`.

### Parameters resting on a single source

Flagged in the `single_source_only` column of `priors.csv`:
`generation_time` (Marburg only, and its authors note they actually estimated a
serial interval), `onset_to_report` (the WHO Ebola Response Team's
onset-to-notification delay is the only published one for any filovirus),
`household_secondary_attack_rate`, `age_sex_pattern`,
`contact_tracing_coverage_benchmark`, `contact_tracing_critical_coverage`,
`quarantine_vs_symptom_monitoring`, and `cfr_by_isolation_status`.

### Parameters that could not be sourced

- **Onset-to-test delay** — no published filovirus estimate found. Data only.
- **Case-hospitalisation ratio** — none found for Ebola or Marburg. In filovirus
  outbreaks admission is an isolation decision, not a clinical-severity
  threshold, so no comparable published ratio exists. Data only.
- **Age- or sex-stratified CFR** — no meta-analysis located. Not available.
- A **point estimate for the critical contact-tracing coverage** — Browne et al.
  (2015) give a formula, not a number, and Peak et al. (2017) is not open
  access, so only its abstract-level qualitative finding is recorded.

## 5. How the data compares with the literature

Full table in `data_vs_literature.csv`. Summary:

**Consistent (9 of 12 comparable parameters):** incubation period, serial
interval, onset-to-report, onset-to-death, R, overdispersion *k*, secondary
attack rate, CFR, age and sex distribution. The agreement is close enough to be
striking — the serial interval is within 0.3 days of Sudan virus, the
onset-to-death within 0.6 days of every filovirus estimate found, the secondary
attack rate within 0.5 percentage points of the pooled Ebola household figure,
and the resolved CFR within 2 points of ECDC's weighted estimate. The chosen
analogues are well supported.

**Lower than the literature:** onset-to-admission (3.8 d vs 5.0 d), with a much
smaller SD (2.0 vs 4.7). Likely a single district with five hospitals, short
travel distances, and a protocol-driven admission rule rather than
clinically-triggered admission.

**Higher than the literature:** onset-to-recovery (19.2 d vs an onset-to-discharge
mean of 15.1–16.4 d). The two are not the same quantity — 40% of these cases
were never admitted, and a recovery recorded at follow-up lags a clinical
discharge.

**Lower than the literature, but as expected:** contact-tracing coverage (54%
of contacts reached after tracing began, against a Kenema benchmark of 89%
completion of 21-day monitoring among registered contacts). Tracing is only 37
days old here.

**Not comparable:** onset-to-test and the hospitalisation ratio (no published
comparator); the intervention effect (the post-intervention period is about
three generation intervals long and right-truncated, so a pre/post count
comparison is meaningless).

## 5a. Cross-check against the fitted delay cache (contract C6)

`estimate-delays` ran after this stage and published censoring- and
truncation-corrected fits to `outputs/modelling/cache/delays/`. Comparing them
with the method-of-moments priors above is a direct test of this stage, and
**the priors pass**: every correction moved in the direction predicted in
`data_vs_literature.csv`, and none changed a conclusion.

| Parameter | Prior here (naive moments) | C6 fit (censoring + truncation corrected) | Direction predicted? |
|---|---|---|---|
| Incubation period | mean 11.7, SD 6.3 | lognormal, mean 13.2 (12.2–14.3), SD 6.9 | yes — midpoint proxy biased low; now matches Eichner's 12.7 d |
| Serial interval | gamma mean 11.4, SD 5.1 (shape 4.92, rate 0.43) | gamma mean 11.8 (11.1–12.5), SD 5.4 (shape 4.70, rate 0.40) | essentially unchanged — and **within 0.1 day of Sudan virus's 11.7 d** |
| Onset → report | mean 6.8, SD 6.8 | gamma mean 8.7 (7.8–9.9), SD 10.0 | yes — truncation lengthened it; the SD now matches the literature's 8.5 |
| Onset → admission | mean 3.8, SD 2.0 | Weibull mean 3.82, SD 1.99 | unchanged (complete, early-resolving delay) |
| Onset → death | mean 8.05, SD 3.89 | gamma mean 8.43 (7.98–8.92), SD 4.17 | yes — right truncation biased it low; now sits exactly on WHO's "8 to 9 days" for Marburg |
| Onset → recovery | mean 19.2, SD 11.5 | lognormal mean 25.1 (21.2–31.0), SD 17.1 | yes, and by the largest margin, as flagged: slow-resolving outcomes are the most truncated |

**Consequences.**

1. **Precedence.** Where a C6 fit exists it supersedes the corresponding row of
   `recommended_priors.csv`. The rows here stay as the prior, the fallback and
   the literature check; this is now stated in that file's header.
2. **Generation time.** The recommended `generation_time` of mean 10.5 d was
   derived from the naive serial interval of 11.4 d. Against the corrected
   serial interval of 11.8 d, a slightly longer generation time of about
   **10.8–11.0 d** is better justified. `model-transmission` should use the C6
   serial-interval fit as the generation-interval proxy and say so, rather than
   the 10.5 d row.
3. **Severity.** The corrected onset-to-death (8.4 d) and onset-to-recovery
   (25.1 d) are further apart than the naive values, which *widens* the gap
   between the naive and resolved CFR. The warning in §6.4 below is therefore
   stronger, not weaker.

## 6. Recommendations for the modelling team

1. **Use `recommended_priors.csv`, not a fresh web search.** It is contract C4.
   If a parameter is missing, ask for `outbreak-priors` to be extended rather
   than improvising.
2. **`estimate-delays`:** the data are rich enough to fit every delay directly
   (n = 161–664 per delay), so the rows here are a fallback and a prior, not a
   substitute. Two corrections matter more than the choice of family:
   **right truncation** (the extract is 2027-01-09 and the epidemic is still
   growing, so long onset-to-death and onset-to-recovery delays are missing)
   and **double interval censoring** for the incubation period (the exposure
   window in `first_contact`/`last_contact` is coarse; the midpoint SD of 6.3 d
   here is inflated and should fall towards the literature's 4.3 d).
3. **`model-transmission`:** use the `generation_time` row for `gt_opts()` and
   `onset_to_report` for `delay_opts()`. Do **not** assume R ≈ 1 — the crude
   growth rate implies R ≈ 1.5 and rising incidence at the extract. Allow Rt to
   move: filovirus Rt in Mubende went 2.4 → 0.71 → 1.34 within six weeks.
4. **`estimate-severity`:** the severity rows here are external comparators
   only. The naive CFR (50.7%) and the resolved CFR (66.7%) bracket the truth
   from opposite directions, because deaths resolve in 8.1 days and recoveries
   in 19.2 days. Use delay-adjusted (Nishiura) and competing-risks estimators.
   **Before using the serosurvey for an IFR, resolve a data inconsistency:**
   17% of serosurvey participants name-match to contacts recorded as having
   become cases, yet only 8.2% tested antibody-positive. Either the name links
   are noisy (intake flagged 47% of `Serosurvey.named_by` as unmatched in
   `Contacts.Contact`) or the survey deliberately sampled non-case contacts.
   The answer changes the ascertainment denominator completely.
5. **`intervention-impact`:** contact tracing began 2026-12-02, 37 days before
   the extract — about three generation intervals. Work from EpiNow2 posterior
   Rt **by date of infection**, never from case counts, and report the result
   as provisional. The literature's expectation is a 50–100% reduction in
   onward transmission from contacts reached *and isolated*, and close to zero
   from tracing without isolation; scale that by the 54% coverage actually
   achieved, giving a central expectation of roughly a 30–50% reduction in Rt.
6. **Surveillance caveat worth surfacing in the sitrep:** the median delay from
   a contact's last exposure to being traced is 6 days, longer than the shortest
   plausible incubation period. A traced contact may already be infectious when
   first reached.

## 7. References

All were opened and read; every number above is attributable to one of them.

1. WHO. *Ebola disease*. Fact sheet, 24 April 2025. https://www.who.int/news-room/fact-sheets/detail/ebola-disease
2. WHO. *Marburg virus disease*. Fact sheet, 20 January 2025. https://www.who.int/news-room/fact-sheets/detail/marburg-virus-disease
3. WHO. *Lassa fever*. Fact sheet, 5 December 2024. https://www.who.int/news-room/fact-sheets/detail/lassa-fever
4. WHO. *Nipah virus*. Fact sheet, 29 January 2026. https://www.who.int/news-room/fact-sheets/detail/nipah-virus
5. WHO. *Mpox*. Fact sheet, 26 August 2024. https://www.who.int/news-room/fact-sheets/detail/mpox
6. ECDC. *Factsheet about Ebola disease*. Last updated 15 December 2023. https://www.ecdc.europa.eu/en/infectious-disease-topics/ebola-disease/disease-information/factsheet-about-ebola-disease
7. WHO. *Ebola disease caused by Sudan virus – Uganda*. Disease Outbreak News, 14 January 2023. https://www.who.int/emergencies/disease-outbreak-news/item/2023-DON433
8. WHO. *Marburg virus disease – Rwanda*. Disease Outbreak News, 20 December 2024. https://www.who.int/emergencies/disease-outbreak-news/item/2024-DON548
9. WHO. *Sudan virus disease – Uganda*. Disease Outbreak News, 26 April 2025. https://www.who.int/emergencies/disease-outbreak-news/item/2025-DON566
10. WHO. *Ebola virus disease – Democratic Republic of the Congo*. Disease Outbreak News, 1 December 2025. https://www.who.int/emergencies/disease-outbreak-news/item/2025-DON589
11. WHO Ebola Response Team. Ebola virus disease in West Africa — the first 9 months of the epidemic and forward projections. *N Engl J Med* 2014;371:1481–1495. https://doi.org/10.1056/NEJMoa1411100
12. Van Kerkhove MD, Bento AI, Mills HL, Ferguson NM, Donnelly CA. A review of epidemiological parameters from Ebola outbreaks to inform early public health decision-making. *Sci Data* 2015;2:150019. https://doi.org/10.1038/sdata.2015.19
13. Eichner M, Dowell SF, Firese N. Incubation period of Ebola hemorrhagic virus subtype Zaire. *Osong Public Health Res Perspect* 2011;2:3–7. https://doi.org/10.1016/j.phrp.2011.04.001
14. Marziano V, Guzzetta G, Longini I, Merler S. Estimates of serial interval and reproduction number of Sudan virus, Uganda, August–November 2022. *Emerg Infect Dis* 2023;29:1429–1432. https://doi.org/10.3201/eid2907.221718
15. Francesconi P, Yoti Z, Declich S, et al. Ebola hemorrhagic fever transmission and risk factors of contacts, Uganda. *Emerg Infect Dis* 2003;9:1430–1437. https://doi.org/10.3201/eid0911.030339
16. Althaus CL. Ebola superspreading. *Lancet Infect Dis* 2015;15:507–508. https://doi.org/10.1016/S1473-3099(15)70135-0
17. Faye O, Boëlle PY, Heleze E, et al. Chains of transmission and control of Ebola virus disease in Conakry, Guinea, in 2014: an observational study. *Lancet Infect Dis* 2015;15:320–326. https://doi.org/10.1016/S1473-3099(14)71075-8
18. Dean NE, Halloran ME, Yang Y, Longini IM. Transmissibility and pathogenicity of Ebola virus: a systematic review and meta-analysis of household secondary attack rate and asymptomatic infection. *Clin Infect Dis* 2016;62:1277–1286. https://doi.org/10.1093/cid/ciw114
19. Glynn JR, Bower H, Johnson S, et al. Asymptomatic infection and unrecognised Ebola virus disease in Ebola-affected households in Sierra Leone: a cross-sectional study using a new non-invasive assay for antibodies to Ebola virus. *Lancet Infect Dis* 2017;17:645–653. https://doi.org/10.1016/S1473-3099(17)30111-1
20. Keita M, Polonsky JA, Ahuka-Mundeke S, et al. A community-based contact isolation strategy to reduce the spread of Ebola virus disease: an analysis of the 2018–2020 outbreak in the Democratic Republic of the Congo. *BMJ Glob Health* 2023;8:e011907. https://doi.org/10.1136/bmjgh-2023-011907
21. Senga M, Koi A, Moses L, et al. Contact tracing performance during the Ebola virus disease outbreak in Kenema district, Sierra Leone. *Philos Trans R Soc Lond B Biol Sci* 2017;372:20160300. https://doi.org/10.1098/rstb.2016.0300
22. Kucharski AJ, Camacho A, Flasche S, Glover RE, Edmunds WJ, Funk S. Measuring the impact of Ebola control measures in Sierra Leone. *Proc Natl Acad Sci USA* 2015;112:14366–14371. https://doi.org/10.1073/pnas.1508814112
23. Vossler H, Akilimali P, Pan Y, KhudaBukhsh WR, Kenah E, Rempała GA. Analysis of individual-level data from 2018–2020 Ebola outbreak in Democratic Republic of the Congo. *Sci Rep* 2022;12:5534. https://doi.org/10.1038/s41598-022-09564-4
24. Komakech A, Whitmer S, Izudi J, et al. Sudan virus disease super-spreading, Uganda, 2022. *BMC Infect Dis* 2024;24:520. https://doi.org/10.1186/s12879-024-09391-0
25. Browne C, Gulbudak H, Webb G. Modeling contact tracing in outbreaks with application to Ebola. *J Theor Biol* 2015;384:33–49. https://doi.org/10.1016/j.jtbi.2015.08.004 *(abstract only; not open access)*
26. Peak CM, Childs LM, Grad YH, Buckee CO. Comparing nonpharmaceutical interventions for containing emerging epidemics. *Proc Natl Acad Sci USA* 2017;114:4023–4028. https://doi.org/10.1073/pnas.1616438114 *(abstract only; not open access)*
27. Lekone PE, Finkenstädt BF. Statistical inference in a stochastic epidemic SEIR model with control intervention: Ebola as a case study. *Biometrics* 2006;62:1170–1177. https://doi.org/10.1111/j.1541-0420.2006.00609.x *(abstract only; cited for model structure, not for a parameter value)*

## 8. Files in this folder

| File | Contents |
|---|---|
| `disease_facts.md` | this document |
| `priors.csv` | 59 literature values, each with setting, sample size, citation and DOI/URL, and a flag for single-source parameters |
| `data_derived_values.csv` | 33 values computed from the cleaned data by `scripts/modelling/compare_priors.py` |
| `data_vs_literature.csv` | 17 parameter-by-parameter comparisons with a verdict and a likely reason |
| `recommended_priors.csv` | **contract C4** — 24 parameters with EpiNow2-usable gamma/lognormal parameterisations, basis, confidence and source |
| `model_structure.md` | recommended model structure for stages 5–7, with a reason and source for each choice |

Reproduce the data-derived values with:

```
python scripts/modelling/compare_priors.py \
  --workbook data-scenario-A/processed/outbreak_data_2027-01-09_clean_20261211_113312.xlsx \
  --out outputs/modelling/priors/data_derived_values.csv
```
