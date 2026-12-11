# Recommended model structure — pandemic influenza A(H5N12), Kirmi City

*Step 7 of the `literature-priors` skill. Reasons and sources for each choice; all cited
values come from sources opened during the literature review (see
`literature_summary.md` references).*

## 1. Compartments

**Recommendation: SEIR with a hospital compartment and a vaccinated-protected class —
S, V, E, I (split I_mild / I_hosp at severity fraction), H, R, D.**

- **E (exposed) is needed but short.** Influenza A incubation is ~1.4 days median
  (95% CI 1.3–1.5; Lessler 2009), possibly ~3 days if the novel subtype behaves like
  avian-origin viruses (Cowling 2013). A short latent period and serial interval
  (~2.8 d; Vink 2014, Boëlle 2011) mean dynamics are fast; daily time steps.
- **No funeral or nosocomial-amplification compartments.** Respiratory droplet
  transmission; unlike VHFs there is no literature signal that funerals or hospitals
  drive influenza transmission. Hospital compartment is for **burden tracking**
  (bed occupancy vs the 30 facilities / 1 referral hospital), not transmission.
- **Asymptomatic/subclinical infection should be represented in the infection→case
  link, not necessarily as a separate transmitting class.** 16% (13–19%) of
  virologically confirmed infections are asymptomatic (Leung 2015) and adjusted
  serologic estimates are 65–85% subclinical/unascertained, so modelled infections
  will far exceed confirmed cases. A single I class with an ascertainment fraction in
  the observation model is simpler and sufficient; a separate asymptomatic class with
  reduced infectiousness is an optional refinement.
- **D (died) and discharge flows** from H, using admission→death (H7N9 median 12 d,
  H5N1 5.7 d) and LOS (H1N1 paediatric median 3 d; severe avian 18.7–41.7 d) as
  priors, re-estimated from the line list (delay-distributions skill).

## 2. Spatial and age structure

**Recommendation: metapopulation of the 30 wards (or, minimally, the 5 health zones)
coupled by the mobility matrix, with age-stratified severity; age-stratified
transmission if a contact matrix can be built from the age-group census.**

- The data support it: ward population, a ward mobility matrix and an age-group census
  exist, vaccination is by ward/day, and testing capacity varies by ward — spatial
  structure is required both for transmission and for ward-specific ascertainment.
- Age structure matters because pandemic influenza infection concentrates in children
  (Hong Kong paired-sera attack rates fell steeply with age; Riley 2011) while fatality
  per infection rises ~1.3 → 220 per 100,000 from ages 3–19 to 60+ (Riley 2011),
  and 2009 deaths clustered in <65s (Pebody 2010, Donaldson 2009). At minimum apply
  age-specific severity (IHR/IFR) to modelled infections even if mixing is homogeneous.
- Precedent: Conway et al 2011 used an age-structured deterministic SEIR of a single
  urban population (Vancouver) to evaluate the timed 2009 vaccination campaign — the
  closest published structure to the Kirmi problem (doi:10.1186/1471-2458-11-932).

## 3. Stochastic vs deterministic

**Recommendation: deterministic transmission core (ODE or discrete renewal equation)
with stochastic (negative-binomial) observation noise; stochastic dynamics only for
small-ward sensitivity checks.**

- Case counts are large (~8,600 confirmed city-wide), so demographic stochasticity in
  transmission is negligible at city and zone level (skill rule: deterministic when
  numbers are large).
- Influenza transmission is close to homogeneous: 1918 household data give
  k = 0.94 (95% CI 0.59–1.72) (Fraser 2011, read in Ward 2025) — offspring
  distribution near-Poisson, so branching-process superspreading machinery is not
  critical. Contrast subcritical avian H5N1 (k ~0.27–0.43, Ward 2025).
- Early-ward or low-incidence wards may still have small counts → keep a
  negative-binomial likelihood on observed counts rather than Poisson.
- A renewal-equation framework (e.g. EpiNow2-style, generation time gamma mean 2.8 d)
  is a pragmatic alternative to full compartments for Rt estimation and forecasting
  and matches the repository's calibrate-epinow2 pipeline.

## 4. Representing the reactive vaccination campaign (started 24 March 2026)

**Recommendation: use the dose register directly — a ward/day vaccination-coverage term
moving people S→V with leaky effectiveness and a lagged onset of protection — plus an
independent breakpoint/change in Rt as a cross-check.**

- **Coverage term:** daily doses per ward (register exists) → cumulative single-dose
  coverage c_w(t); effective immunity = c_w(t − τ) × VE, applied as a reduction in
  susceptibles (leaky vaccine). Prior VE for one dose of a matched pandemic vaccine:
  71.9% (95% CI 45.6–85.5; Valenciano 2011) / 56% (23–75; Griffin 2011) → beta prior
  centred ~0.65.
- **Lag τ:** 14–21 days — VE studies only count vaccination >14 days before onset
  (Valenciano 2011; Griffin 2011); HI ≥1:40 reached by day 21 after one dose
  (Greenberg 2009); Conway 2011 assumed 2 weeks. With a 24 March start, protection
  begins ~7–14 April — only ~2 weeks before the data cut, so expect a modest
  observable effect; Conway 2011 shows campaigns starting near the peak cut attack
  rates only ~13–25% vs ~79–91% when started two months earlier.
- **Rt change-point:** additionally estimate Rt with a breakpoint ~7–21 days after
  24 March (estimate-intervention-impact skill); attribute to vaccination only with
  the coverage term, since contact tracing and behaviour change coincide.
- Contact tracing: represent, if at all, as part of the overall Rt trend; no usable
  influenza-specific effect estimate was found.

## 5. Observation model (linking model infections to the Kirmi data)

**Recommendation: infections → symptomatic (fraction ~70–85%) → ascertained as alerts →
validated → tested, with ward- and time-varying ascertainment and explicit delay +
right-truncation handling.**

- **Reporting delay:** onset→report must be **estimated from the line list** (no
  transferable literature estimate was found; mark was "not found" in `priors.csv`).
  Fit a censoring/truncation-aware distribution (estimate-delays skill).
- **Right truncation:** the outbreak is ongoing and the extract is complete only
  through 28 April 2026; recent onsets are incompletely observed → truncation
  correction in any Rt/forecast model (EpiNow2 handles this) and delay-adjusted CFR
  (deaths lag onsets by ~7–10 days; Yang 2010, Cox 2011).
- **Testing-capacity-dependent ascertainment:** untested-but-validated cases are
  "suspected", and testing capacity varies by ward → model the confirmed count as a
  binomial draw from true symptomatic cases with probability π_w(t) linked to ward
  testing throughput; include suspected cases in a combined likelihood or as an upper
  bound. Precedent for multi-level ascertainment synthesis: Presanis 2009/2011
  Bayesian evidence synthesis, which explicitly modelled detection probabilities at
  each severity level (case → hospital → ICU → death).
- **Under-ascertainment of infections:** serologic studies imply 65–85% of infections
  are never ascertained as cases (Leung 2015); anchor total-infection estimates with
  the contact serosurvey, adjusting for assay sensitivity 87.3%/specificity 98.9%
  (Rogan–Gladen) and excluding/flagging samples drawn <2 weeks after exposure
  (seroconversion by day ~14–21; Greenberg 2009) — the infection-severity-serosurvey
  skill implements this.
- **Noise:** negative-binomial observation noise; day-of-week reporting effects if
  visible in the data.

## 6. Modelling studies with a similar structure (all opened)

| Study | Structure used | Relevance |
|---|---|---|
| Conway et al 2011, BMC Public Health (doi:10.1186/1471-2458-11-932) | Age-structured deterministic SEIR of an urban population with a timed, age-targeted vaccination campaign (leaky vaccine, 2-week protection lag, R0 1.4) | Template for the reactive-vaccination term and timing analysis |
| Presanis et al 2009 PLoS Med (doi:10.1371/journal.pmed.1000207); Presanis et al 2011 BMJ (doi:10.1136/bmj.d5408) | Bayesian evidence synthesis across surveillance levels with explicit detection probabilities | Template for the observation/ascertainment model (confirmed vs suspected vs serology) |
| Ward et al 2025, BMC Infect Dis (doi:10.1186/s12879-025-11933-z) | Negative-binomial branching process for subcritical transmission; parameter synthesis | Source of k and avian-subtype parameters; branching process NOT recommended here (counts too large) |
| Boëlle et al 2011 (doi:10.1111/j.1750-2659.2011.00234.x); Biggerstaff et al 2014 (doi:10.1186/1471-2334-14-480) | Renewal-equation / growth-rate R estimation across the 2009 pandemic | Justifies renewal-equation Rt estimation with gamma generation time mean ~2.8 d |
| Riley et al 2011 PLoS Med (doi:10.1371/journal.pmed.1000442) | Serology-anchored infection attack-rate and per-infection severity estimation | Template for combining the contact serosurvey with the line list |
