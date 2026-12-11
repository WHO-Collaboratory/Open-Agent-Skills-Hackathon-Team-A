# Recommended model structure — scenario pathogen (Ebola-like analogues)

Scenario: 5 sub-counties (Surte, Lova, Tesasa, Bartebar, Selteli; pop 350,000),
Jul 2026 – Jan 2027, data extract 2027-01-09; 694 confirmed and 130 suspected
cases; close-contact transmission; contact tracing with quarantine (48% of
contacts traced) and dedicated hospital beds; no vaccination.

The pathogen is fictional; structural choices are based on Ebola virus disease
(Zaire) as primary analogue and Marburg virus disease as secondary analogue
(see `literature_summary.md`).

## 1. Compartments: SEIHR, with an optional funeral (F) compartment — SEIHFR

**Recommendation:** S → E → I → {H (hospitalised), R (recovered), D (died)},
with hospital transmission at a reduced rate, i.e. the Legrand et al. (2007)
SEIHFR structure with the funeral compartment optional.

- **E (exposed, non-infectious):** incubation is long (data: median 12 d) and
  analogues transmit only after symptom onset ("People cannot transmit the
  disease before they show symptoms" — WHO Ebola fact sheet). An SEIR-type
  latency is therefore essential; an SIR model would badly distort timing.
- **H (hospital):** 55–60% of confirmed cases are admitted (data), admission is
  fast (median 4 d after onset), and healthcare settings amplify transmission
  in both analogues (WHO Ebola and Marburg fact sheets; healthcare workers were
  ~27% of cases in Congo 1995, quoted in Chowell & Nishiura 2014). Isolation in
  beds was the dominant measurable control in Sierra Leone (Kucharski et al.
  2015), so the model needs an H compartment with a transmission rate below the
  community rate to represent the scenario's dedicated beds.
- **F (funeral) — include as a sensitivity arm:** burial transmission alone
  contributed ~1.8 secondary cases per case in Congo 1995 (Legrand et al. 2007
  estimates quoted in Chowell & Nishiura 2014) and burial contact is a named
  route for both analogues (WHO fact sheets). The scenario data, however,
  records no funeral exposures, so the F compartment cannot be identified from
  these data alone; fit the SEIHR model first and add F in sensitivity
  analysis.
- **Asymptomatic/undetected infections:** add an unobserved infected fraction
  (or fold it into the observation model as under-ascertainment). Literature:
  27.1% (95% CI 14.5–39.6) of infections asymptomatic (Dean et al. 2016);
  data-implied ~38% of contact infections undetected (corrected seroprevalence
  7.3% vs 12.0% of contacts becoming cases). Assume these contribute little or
  no transmission, as in the analogue literature (transmission requires direct
  contact with a symptomatic person; SAR without direct contact 0.8%, Dean et
  al. 2016).

**Sources:** Legrand et al. 2007 (structure, via Chowell & Nishiura 2014,
doi:10.1186/s12916-014-0196-0); Kucharski et al. 2015
(doi:10.1073/pnas.1508814112); Dean et al. 2016 (doi:10.1093/cid/ciw114);
WHO fact sheets (Ebola, Marburg).

## 2. Spatial structure: 5 sub-county patches with the empirical mixing matrix

**Recommendation:** metapopulation with one patch per sub-county, coupled by
the `Mixing` sheet (origin–destination share_of_contacts) in the cleaned
workbook; patch populations from the `Population` sheet.

- Attack rates differ five-fold across sub-counties (Surte 555/100k is
  highest), so a homogeneous model would misfit both the epi curve and final
  sizes.
- Kucharski et al. (2015) showed Ebola R0 varied from 0.5 to 8.4 across Sierra
  Leone districts, and modelled each district separately — strong precedent
  that sub-national heterogeneity matters for filovirus-like outbreaks.
- The data directly supply the mixing matrix, so patch coupling is estimated
  from data, not assumed.

## 3. Stochastic vs deterministic: stochastic

**Recommendation:** stochastic implementation (e.g. a renewal/branching process
with negative-binomial offspring, or a stochastic SEIHR per patch).

- Patch-level counts are small (694 confirmed across 5 patches over 6 months);
  several patches will have weeks with few cases, where demographic noise and
  fade-out matter.
- Transmission is heterogeneous: SAR ranges from 0.8% (no direct contact) to
  47.9% (nursing care) (Dean et al. 2016), implying an overdispersed offspring
  distribution; estimate the negative-binomial k from the Contacts sheet
  (secondary cases per index case).
- Precedent: Kucharski et al. (2015) used a stochastic transmission model for
  district-level Ebola data of comparable size.

A deterministic SEIHR run is still useful for rapid scenario exploration at the
aggregate (all-area) level, where counts are larger.

## 4. Interventions

**Recommendation:** represent interventions as changes in transmission, with
dates taken from the data:

- **Contact tracing + quarantine (48% of contacts traced):** reduce the
  effective transmission of traced infected contacts from the date tracing
  scaled up. Mechanistically: a fraction 0.48 × SAR of would-be community
  transmission chains is interrupted at quarantine. Support: isolation
  beginning within 2–3 days of onset can contain a Marburg outbreak, and a
  ~20% reduction in potentially infectious contacts can also contain it
  (Ajelli & Merler 2012); case isolation in beds averted ~56,600 cases in
  Sierra Leone (Kucharski et al. 2015).
- **Hospital beds:** lower in-hospital transmission rate (H compartment) from
  the date dedicated beds opened; the mean onset-to-admission of ~4 days
  bounds the infectious time spent in the community for admitted cases.
- **Rt formulation:** in the EpiNow2/renewal-equation framework, let Rt vary
  smoothly (random walk or Gaussian process) and, in a second model, add
  explicit change points at intervention dates; compare fit. Effective R for
  EVD under early control was 1.3–1.9 (estimates quoted in Chowell & Nishiura
  2014), so a prior allowing Rt to remain above 1 after interventions is
  appropriate.
- No vaccination compartment: none is deployed in the scenario.

## 5. Observation model

**Recommendation:** link infections to notified cases with:

- **Reporting delay:** onset → notification lognormal(meanlog 1.57,
  sdlog 0.83) (data: median 5 d, IQR 2–10, n=664; consistent with 6.1 ± 8.5 d
  in WHO ERT 2014). Incubation gamma(mean 11.9, sd 6.0) (data, n=217) maps
  infections to onsets.
- **Right truncation:** the extract (2027-01-09) censors recent notifications,
  outcomes (166 confirmed cases pending) and recoveries; use truncation-aware
  likelihoods (EpiNow2 handles this for case counts; for CFR use the
  resolved-outcome or delay-adjusted estimator — naive 50.7% vs resolved
  66.7% shows the size of the bias).
- **Under-ascertainment:** scale reported cases by the undetected-infection
  fraction, prior 0.25–0.40 undetected (data-implied 38% from contact
  serology after Rogan–Gladen correction with sensitivity 92.7% and
  specificity 98.5%; literature 27.1%, 95% CI 14.5–39.6, Dean et al. 2016).
  Serosurvey timing (2–4 weeks after last contact, after the ~2-week
  seroconversion window) is adequate, so no timing exclusion is needed.
- **Case classification:** fit to confirmed cases; treat the 130 suspected
  cases as a sensitivity analysis band on the case count (suspected cases may
  include non-cases: 954 investigated records were classified not_a_case).

## Summary of modelling-study precedents

| Choice | Precedent | Source |
|---|---|---|
| SEIHFR compartments (hospital + funeral transmission) | Legrand et al. 2007, calibrated to Congo 1995 and Uganda 2000 | quoted in Chowell & Nishiura 2014, doi:10.1186/s12916-014-0196-0 |
| District/patch-level stochastic model, bed isolation as intervention | Kucharski et al. 2015, Sierra Leone | doi:10.1073/pnas.1508814112 |
| Isolation-timing and contact-reduction thresholds | Ajelli & Merler 2012, Marburg Angola 2005 | doi:10.1371/journal.pone.0050948 |
| Renewal-equation Rt estimation with reporting delays | Nishiura & Chowell Rt estimates for 2014 epidemic | quoted in Chowell & Nishiura 2014 |
