---
name: literature-priors
description: Reviews published literature and recent related outbreak reports to extract prior knowledge for modelling infectious disease outbreak — the disease itself or analogous diseases, epidemiological parameters (incubation period, serial interval, R0, severity, delays), and intervention effects — then compares those priors with what the outbreak data shows. Works for any disease and dataset. Use when the user asks for a literature review, priors, parameter values from the literature, analogous outbreaks, or context for outbreak data before modelling.
---

# Literature priors and data context

## Inputs
- Required: a description of the outbreak — the disease name (or
  "unknown/novel"), symptoms, location, population, timeline and
  interventions. Take it from the user, a briefing or README in the
  workspace, or ask if none exists.
- Required: the outbreak data — a file or a folder. In order:
  1. Use the path the user gives, if any.
  2. Otherwise use the default processed data folder `data-scenario-A/processed/`
     (relative to the repository root), if it exists.
  3. Otherwise find data files in the workspace and ask the user which
     to use if more than one candidate exists.
  State which path was used in `literature_summary.md`.
- Optional: a data dictionary, and the output of the `data-exploration`
  skill if it has been run (its `report.md` lists data quality issues).

## Tools
- Web search and web fetch, to find and read sources.
- Python with `pandas` (and `openpyxl` for Excel) for the data comparison.
- Preferred sources, in order: WHO Disease Outbreak News and situation
  reports, systematic reviews and meta-analyses, peer-reviewed papers
  (PubMed, PMC), national and regional public health agency reports
  (e.g. CDC, ECDC, Africa CDC), then preprints. Do not use blogs or news
  stories as a source of numbers.

## Instructions

### 1. Profile the outbreak
From the description and the data, write a short profile: pathogen (if
known), symptoms and severity, setting and population, timeline (first
case, start of interventions, data cut-off), how cases are detected and
classified, and the interventions in place. Note which of these facts came
from the description and which from the data.

### 2. Decide what literature to search
- **Known pathogen:** search for that disease directly, and prefer
  estimates from settings similar to this one.
- **Novel or fictional pathogen, or too little published:** choose 2–4
  real analogous diseases that match on clinical picture, transmission
  route and severity. Give one line on why each was kept or dropped.

### 3. List the parameters needed
Start from what a transmission or severity model needs, and keep only those
the data or the user's task makes relevant:
- incubation period; serial interval or generation time
- delays between events recorded in the data (e.g. onset → report,
  onset → admission, onset → outcome)
- basic reproduction number R0, and effective R under control
- severity: case fatality ratio, hospitalisation ratio, and how they vary by age or sex
- proportion of mild or asymptomatic infections
- effect of the interventions in place (e.g. isolation, contact tracing,
  quarantine, vaccination)
- age, sex or setting patterns of infection
Also find recent (last 5 years) outbreak reports and modelling studies of
the chosen disease(s), and note their methods.

### 4. Record every value with its source
- Every number must come from a source you actually opened. Give author,
  year, title, and a DOI or URL. Never invent or guess a citation.
- If no source is found for a parameter, write "not found".
- Record the setting, population and sample size of each estimate.
- Prefer systematic reviews and meta-analyses over single studies.
- For each key parameter (incubation period, serial interval, R0,
  severity), confirm the value with a second independent source where
  possible. If only one source is found, say so in `priors.csv`.

### 5. Compare the priors with the data
Find the columns in the data that measure each parameter (using the
dictionary if present), and compute the data-based value: e.g. median and
IQR of delays between recorded dates, a rough incubation period from
exposure and onset dates, a CFR among cases with a known outcome, age and
sex distributions, positivity in any serology or testing data. If the data
gives a diagnostic test's sensitivity and specificity, adjust positivity
for them; if not, report it unadjusted and say so. Skip parameters the data
cannot measure, and say which.

Before using serology or antibody results, check how long after exposure
or onset each sample was taken. Samples taken before antibodies are
expected to appear (use the time stated in the dictionary or literature)
will read negative even when the person was infected. Exclude or adjust
those samples, and report both the raw and the adjusted value.

For each parameter, state whether the data is **consistent with**,
**higher than** or **lower than** the literature, and suggest why (e.g.
reporting delays, under-ascertainment of mild cases, right-censoring of
recent outcomes, a different population or health system).

### 6. Recommend priors for modelling
For each needed parameter, recommend a value or distribution (e.g. gamma
with mean and SD), say whether it comes from the data, the literature, or
both, and give a confidence level (high / medium / low). If the briefing or
user says how to choose (e.g. "estimate delays from the data"), follow that.

Estimate from the data any parameter it can measure, for example
overdispersion (k) from the number of secondary cases per case in contact
or transmission data, or the hospitalisation ratio from admissions. Use
the literature value only when the data cannot measure the parameter, or
as a check and a range for sensitivity analysis.

### 7. Advise on model structure
Recommend a model structure that fits the disease and the data available,
and give the reason for each choice:
- **Compartments:** e.g. SEIR, and whether extra compartments are needed for
  settings the literature shows drive transmission (e.g. hospital, funeral,
  household), or for asymptomatic infection.
- **Spatial or group structure:** e.g. patches by area or age groups, if
  the data has population, mixing or contact-matrix tables.
- **Stochastic or deterministic:** stochastic (e.g. branching process with
  negative-binomial offspring) when case numbers are small or transmission
  is overdispersed; deterministic when numbers are large.
- **Interventions:** how to represent those in place (e.g. a change in R
  after a start date, a fraction of contacts traced and isolated).
- **Observation model:** how to link the model to the data, including
  reporting delays, right-truncation of recent cases, under-ascertainment,
  and test positivity among suspected cases.
Name the modelling studies from step 3 that used a similar structure, with
their sources.

### 8. When to stop and ask
Stop and tell the user if web search is unavailable, if the disease and
outbreak description cannot be found, or if no usable source is found for
the incubation period, serial interval or severity.

## Outputs
Save in an output folder the user names, or `outputs/literature-priors/` by default:
- `priors.csv` — parameter, disease, value, uncertainty (range or CI),
  setting, sample size, source (author, year), DOI/URL
- `data_vs_literature.csv` — parameter, data value, literature range,
  verdict (consistent / higher / lower), likely reason
- `recommended_priors.csv` — parameter, recommended distribution or value,
  basis (data / literature / both), confidence
- `model_structure.md` — the recommended model structure from step 7, with
  the reason and source for each choice
- `compare.py` — the script that computes the data-based values
- `literature_summary.md` — outbreak profile, disease(s) searched
  and why, key priors, how the data compares, recommendations for the
  modelling team, and a reference list

## Success criteria
1. The disease(s) searched are stated with a reason; for a novel or
   fictional pathogen, at least 2 analogous diseases are used.
2. Incubation period, serial interval, R0 and severity each have at least
   one sourced value, or are clearly marked "not found".
3. Every number in `priors.csv` has a source that can be opened (DOI or URL),
   and no citation is invented.
4. Every parameter the data can measure is compared with the literature,
   with a verdict and a likely reason.
5. `recommended_priors.csv` covers each needed parameter, marked
   data / literature / both with a confidence level, and every parameter
   the data can measure is estimated from the data.
6. Each key parameter has a second independent source, or is marked as
   resting on a single source.
7. If serology data exists, sampling time is checked and both raw and
   timing-adjusted values are reported.
8. `model_structure.md` recommends compartments, spatial or group
   structure, stochastic vs deterministic, interventions and an observation
   model, each with a reason.
