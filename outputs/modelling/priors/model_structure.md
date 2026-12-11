# Recommended model structure — "kentrovirus disease", Ante District

Stage 2 (`outbreak-priors`), step 7. Companion to `disease_facts.md` and
`recommended_priors.csv`. Written 2026-12-11.

This is a recommendation for stages 5–7 (`model-transmission`,
`project-incidence`, `intervention-impact`) and for any bespoke mechanistic
model. The default engine in this pipeline is **EpiNow2**, which is a
renewal-equation model with an explicit observation layer rather than a
compartmental one; where a choice below cannot be expressed in EpiNow2, that
is said explicitly and the alternative is named.

## Summary

| Decision | Recommendation | Reason |
|---|---|---|
| Compartments | SEIR with an isolation/hospital compartment and a funeral/post-mortem transmission route; EpiNow2's renewal formulation is an acceptable reduced form | Filovirus transmission is split between community, health facility and funeral settings, with materially different reproduction numbers |
| Asymptomatic compartment | Not needed as a transmitting compartment; carry subclinical infection in the observation model instead | The literature disagrees by an order of magnitude on the asymptomatic fraction, and the best-specificity study finds asymptomatic infection uncommon and unlikely to transmit |
| Spatial structure | 5 sub-county patches coupled by the Mixing matrix | A 5×5 mixing table and sub-county populations exist; district-level Rt masks the heterogeneity recent filovirus outbreaks show |
| Age structure | Not for transmission; use age groups for attack rates and severity | The Population sheet has age groups but there is no age-contact matrix, and cases span 15–39 years with no strong age signal |
| Stochastic vs deterministic | **Stochastic** at sub-county level; deterministic acceptable district-wide | Weekly sub-county counts are in single and low double digits and *k* ≈ 0.21 means strong overdispersion |
| Interventions | A change in transmission from 2026-12-02, with a traced-and-isolated fraction of ~0.54, not 1.0 | Contact tracing began then, but only 54% of eligible contacts were reached |
| Observation model | Reporting delay (onset→report, mean 6.8 d), right truncation, under-ascertainment, negative-binomial observation | 22% of outcomes pending, a growing epidemic at the extract, and 954 "not a case" rows showing an alert-driven surveillance funnel |

## 1. Compartments

**Recommended: SEIR with an isolation compartment and a funeral route.**

- **E (exposed, not infectious).** Required. The incubation period is ~11.7
  days, long relative to the serial interval, so a model without a latent
  compartment will misstate the speed of spread. WHO states for Ebola that
  "people cannot transmit the disease before they have symptoms"
  ([WHO Ebola fact sheet, 2025](https://www.who.int/news-room/fact-sheets/detail/ebola-disease)),
  and this outbreak's data agree: **none of the 272 observed serial intervals
  was zero or negative**. That justifies treating the latent and incubation
  periods as coincident, which is the usual filovirus simplification.
- **An isolation / hospital compartment with reduced infectiousness.**
  Essential, because it is where the intervention acts. Faye et al. (2015)
  found that after infection control was introduced in Conakry the reproduction
  number in hospitals fell below 0.1, and the community reproduction number
  halved for patients who were admitted while staying unchanged for those who
  were not
  ([Lancet Infect Dis 2015;15:320–326](https://doi.org/10.1016/S1473-3099(14)71075-8)).
  59.5% of confirmed cases here have an admission date, so the compartment is
  well populated and identifiable from the data.
- **A funeral / post-mortem transmission route.** Filovirus models that omit it
  underestimate control effort. Faye et al. decomposed Conakry's reproduction
  number into community 1.4 (95% CI 0.9–2.2), hospital 0.4 (0.1–0.9) and
  funeral 0.5 (0.2–1.0) — about a fifth of transmission. Van Kerkhove et al.
  (2015) report the same three-way split from the Legrand et al. model applied
  to West Africa (community 0.8, hospital 0.4, funeral 0.6)
  ([Sci Data 2015;2:150019](https://doi.org/10.1038/sdata.2015.19)).
  *Caveat:* this dataset records no burial or funeral-exposure variable, so the
  route is not identifiable here. Include it only as a fixed-fraction
  sensitivity analysis, not as a fitted compartment.
- **No separate asymptomatic transmitting compartment.** The literature is
  genuinely split — Dean et al. (2016) estimate 27.1% of infections asymptomatic
  (95% CI 14.5–39.6)
  ([Clin Infect Dis 2016;62:1277–1286](https://doi.org/10.1093/cid/ciw114)),
  while Glynn et al. (2017), using a 100%-specific assay, found only 2.6%
  (95% CI 1.2–4.7) of asymptomatic household contacts seropositive and concluded
  asymptomatic infection "contributes little to herd immunity … and even if
  infectious, would account for few transmissions"
  ([Lancet Infect Dis 2017;17:645–653](https://doi.org/10.1016/S1473-3099(17)30111-1)).
  This outbreak's corrected seroprevalence among contacts (7.3%) sits between
  them. The pragmatic choice is to carry subclinical infection as an
  ascertainment parameter in the observation model, where the serosurvey can
  inform it, rather than as a transmitting compartment the data cannot identify.
- **Susceptible depletion is negligible.** About 700 confirmed cases in 350,000
  people is 0.2% of the population; even at tenfold under-ascertainment it is
  2%. A renewal-equation model without explicit depletion is therefore adequate
  for the district, which is what EpiNow2 assumes.

**EpiNow2 equivalence.** EpiNow2 does not have compartments; it uses a renewal
equation with a generation-interval distribution. That is a valid reduced form
of the SEIR above when susceptible depletion is negligible (it is) and the
generation interval is correctly specified (use the `generation_time` row of
`recommended_priors.csv`). Use EpiNow2 for Rt, growth rate and forecasting. If
the taskforce later asks a *mechanistic* question — "what if we doubled
isolation beds?" — EpiNow2 cannot answer it and an explicit SEIR with an
isolation compartment is needed. Lekone & Finkenstädt (2006) give a
well-specified stochastic discrete-time SEIR for Ebola with a time-varying
transmission rate representing control
([Biometrics 2006;62:1170–1177](https://doi.org/10.1111/j.1541-0420.2006.00609.x)),
and Kucharski et al. (2015) extended that idea to measure an intervention
effect district by district
([PNAS 2015;112:14366–14371](https://doi.org/10.1073/pnas.1508814112)).

## 2. Spatial and group structure

**Recommended: 5 sub-county patches, coupled by the Mixing matrix.**

The data support it directly: the cleaned workbook contains a `Population`
sheet (5 sub-counties × 4 age groups, summing to 350,000) and a `Mixing` sheet
giving, for each ordered pair of sub-counties, the share of out-of-household
contacts. Place names reconcile to the boundary file at 100% after cleaning.

The reason to use it is that district-level Rt hides what matters
operationally. Marziano et al. (2023) estimated Rt separately for three Ugandan
districts in the 2022 Sudan virus outbreak and found "marked spatial
heterogeneity": while Mubende's Rt had fallen to 0.71 (95% CI 0.50–0.91),
Kassanda's peaked at 3.5 (2.5–4.9) and Kampala's at 2.0 (1.3–3.2)
([Emerg Infect Dis 2023;29:1429–1432](https://doi.org/10.3201/eid2907.221718)).
Kucharski et al. (2015) likewise measured transmission separately in each of 12
Sierra Leonean districts and found the effect of treatment beds "varied
considerably between districts".

**Practical note.** With 694 confirmed cases over 27 weeks split five ways, some
sub-county–week cells will be zero or near-zero. Fit district-wide Rt as the
headline and sub-county Rt as a stratified secondary analysis with explicitly
wider credible intervals; do not report a sub-county Rt from a week with fewer
than ~5 cases.

**Age structure: not for transmission.** The Population sheet has age groups,
but there is no age-contact matrix, and the case age distribution (median 25,
IQR 15–39) matches the published Ebola pattern of "the majority of patients
15 to 44 years of age"
([WHO Ebola Response Team, NEJM 2014](https://doi.org/10.1056/NEJMoa1411100))
without showing a risk signal strong enough to justify the extra parameters.
Use age groups in `descriptive-aggregates` for attack rates and in
`estimate-severity` for stratified CFR instead.

## 3. Stochastic vs deterministic

**Recommended: stochastic, with a negative-binomial offspring distribution, at
sub-county level. Deterministic or renewal-equation is acceptable district-wide.**

Two reasons:

1. **Small numbers.** Weekly confirmed onsets were in single figures until
   late September and only reached 85–90 in mid-December. Split across five
   sub-counties, most cells are small enough that chance matters.
2. **Strong overdispersion.** Althaus (2015) fitted a negative binomial to the
   Conakry transmission trees and obtained *k* = 0.18 (95% CI 0.10–0.26), noting
   this is similar to SARS and means "superspreading events … are an expected
   feature"
   ([Lancet Infect Dis 2015;15:507–508](https://doi.org/10.1016/S1473-3099(15)70135-0)).
   This outbreak's own data give a method-of-moments *k* = 0.21 — inside that
   confidence interval. Komakech et al. (2024) show what that means in practice:
   in Uganda 2022 two individuals accounted for 51 of the outbreak's cases
   against an outbreak-wide R of 1.25
   ([BMC Infect Dis 2024;24:520](https://doi.org/10.1186/s12879-024-09391-0)).

A deterministic model will understate the probability of both local extinction
and explosive sub-county clusters. EpiNow2's negative-binomial observation
model handles *observation* overdispersion but not *transmission*
overdispersion; if the taskforce asks about the probability of elimination or
about superspreading risk, use a branching-process model with
NegBin(R, k = 0.2) offspring rather than EpiNow2.

## 4. Interventions

**Recommended: a change in transmission from 2026-12-02, with a traced-and-isolated
fraction near 0.54 rather than 1.0.**

- **Timing.** Contact tracing began 2026-12-02; trace dates in the data run
  2026-12-03 to 2027-01-08. That is 37 days, roughly three generation
  intervals, before the extract.
- **Mechanism — isolation, not tracing alone.** This is the single most
  important structural point. Keita et al. (2023) compared 585 contacts isolated
  in community sites against 26,739 contacts traced without isolation in the DRC
  2018–2020 outbreak: cases arising from the isolated group generated **R = 0.00**,
  while cases from the comparison group generated **R = 1.14**. Onset-to-isolation
  was 1.3 vs 4.8 days (p < 0.0001)
  ([BMJ Glob Health 2023;8:e011907](https://doi.org/10.1136/bmjgh-2023-011907)).
  Model the intervention as *tracing × isolation*, not as tracing alone.
- **Coverage.** Only 53.9% of contacts whose last exposure fell on or after
  2026-12-02 have a trace date. Set the traced fraction near 0.5. For context,
  Senga et al. (2017) found 89% of *registered* contacts completed 21-day
  monitoring in Kenema, but only 44% of cases had any contacts registered at all
  ([Philos Trans R Soc Lond B 2017;372:20160300](https://doi.org/10.1098/rstb.2016.0300)) —
  the binding constraint is usually enrolment, not follow-up.
- **Speed.** The median delay from a contact's last exposure to being traced is
  6 days (IQR 2–10). That exceeds the shortest plausible incubation period, so a
  model that assumes traced contacts are isolated before becoming infectious
  will overstate the effect. Vossler et al. (2022) found that shortening the
  infectious period by about **one day** was enough to end the third wave in the
  DRC
  ([Sci Rep 2022;12:5534](https://doi.org/10.1038/s41598-022-09564-4)) — the
  effect is very sensitive to this delay.
- **Expected effect size.** Combining a 50–100% reduction in onward transmission
  among contacts reached and isolated with 54% coverage gives a central
  expectation of roughly a **30–50% reduction in Rt**. Use that as the prior
  against which to judge the EpiNow2 posterior, not as a result.
- **Structural form.** Prefer a smooth time-varying Rt (EpiNow2's default
  Gaussian-process or random-walk) over a hard breakpoint. Marziano et al.
  observed Rt in Mubende move 2.4 → 0.71 → 1.34 within six weeks: filovirus Rt
  is volatile, and a single step function will attribute ordinary volatility to
  the intervention. Fit the breakpoint model as a **secondary** specification
  and report both.
- **Critical-coverage theory.** Browne, Gulbudak & Webb (2015) derive the
  critical proportion of contacts that must be traced to bring Re below 1,
  expressing Re = k((1−q)/q) + k\_m purely in terms of observable tracing
  quantities
  ([J Theor Biol 2015;384:33–49](https://doi.org/10.1016/j.jtbi.2015.08.004)).
  Worth applying once tracing coverage stabilises; it gives an operational
  target rather than a retrospective effect.

## 5. Observation model

**Recommended: reporting delay + right truncation + under-ascertainment +
negative-binomial observation. All four are needed.**

1. **Reporting delay.** Onset→report has mean 6.8 days, SD 6.8 (gamma shape
   1.00, rate 0.15) — nearly exponential, so a long tail. Pass this to
   EpiNow2's `delay_opts()`. The published comparator, the WHO Ebola Response
   Team's onset-to-WHO-notification delay of mean 6.1 days (SD 8.5), is within
   0.7 days.
2. **Right truncation.** Non-negotiable. The extract is 2027-01-09 with data
   through 2027-01-08, and the epidemic was **still growing** — weekly confirmed
   onsets rose from ~25 in early November to 85–90 in mid-December before
   dropping to 46 and 17 in the final two weeks, which is truncation, not
   decline. Any analysis that reads the last two weeks at face value will
   report a spurious turnaround. EpiNow2 handles this natively; make sure it is
   switched on and that `project-incidence` nowcasts rather than plots raw
   recent counts.
3. **Under-ascertainment.** The line list is a funnel: 1,778 validated alerts →
   694 confirmed, 130 suspected, 954 "not a case". Model confirmed cases with a
   constant or slowly-varying ascertainment fraction. The serosurvey is the only
   external handle on it (7.3% corrected positivity among contacts against 12.0%
   of contacts becoming notified cases), but see the caveat in `disease_facts.md`
   §6.4 before using it — the two figures are in the wrong order and the name
   linkage needs resolving first.
4. **Test characteristics.** Where serology enters, apply the Rogan–Gladen
   correction with the sensitivity (92.7%) and specificity (98.5%) given in the
   data dictionary. At 8% raw positivity, a 1.5% false-positive rate moves the
   estimate by about 0.9 percentage points — not negligible.
5. **Negative-binomial observation.** Day-of-week and investigation-team effects
   make reported counts more variable than Poisson. This is EpiNow2's default
   (`obs_opts(family = "negbin")`); keep it.
6. **Date to model.** Use **date of onset** as the primary time axis, as
   Marziano et al. did, with the reporting delay mapping onsets to
   notifications. 10% of rows are missing an onset date; impute or exclude
   explicitly and state which.

## 6. What this structure cannot answer

- **Funeral and health-facility transmission shares.** No burial or
  exposure-setting variable exists. Faye et al.'s three-way decomposition is not
  reproducible here; it can only be imposed as an assumption.
- **The true asymptomatic fraction.** The literature spans 2.6% to 27.1% and the
  serosurvey linkage is unresolved. Carry 0.03–0.30 as a sensitivity range.
- **A clean intervention effect.** 37 days of post-intervention data, heavily
  right-truncated, is not enough. Report provisionally and revisit at the next
  extract.
- **Age-specific severity against the literature.** No age-stratified filovirus
  CFR meta-analysis was found, so the data-based age breakdown will have no
  external comparator.
