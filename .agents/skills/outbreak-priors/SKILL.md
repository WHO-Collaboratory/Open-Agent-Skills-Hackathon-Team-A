---
name: outbreak-priors
description: Contextualises an outbreak and extracts prior knowledge for analysis — reviews published literature and recent related outbreak reports for the disease (or analogous diseases), epidemiological parameters (incubation period, serial interval or generation time, R0, severity, delays) and intervention effects, then compares those priors with what the outbreak data shows and publishes a disease-facts summary and a recommended-priors table that the modelling skills consume. Works for any disease and dataset. Use when the user asks for a literature review, priors, parameter values from the literature, disease background or facts, analogous outbreaks, or context for outbreak data before modelling — or when estimate-delays or model-transmission needs a literature value.
compatibility: Python (pandas, openpyxl) + web search
---

# Outbreak priors and disease context

Stage 2 of the analysis workflow. Runs as soon as the run config exists —
in parallel with data cleaning — so priors are ready when modelling starts.
Publishes contract **C4**: `disease_facts.md` and `recommended_priors.csv`,
the named literature fallback for `estimate-delays` and `model-transmission`.

## Inputs
- Required: a description of the outbreak — the disease name (or
  "unknown/novel"), symptoms, location, population, timeline and
  interventions. Take it, in order, from: the run config written by
  `data-intake` (`run_config.yaml`, contract C1), a briefing or README in
  the workspace, the user. Ask only if none of these exists.
- Required: the outbreak data — the cleaned dataset from `clean-linelist`
  (contract C3) when it exists; otherwise the path the user gives;
  otherwise find candidate data files in the workspace and ask which to
  use if more than one exists. State which path was used in
  `disease_facts.md`.
- Optional: a data dictionary, and `data-intake`'s profiling report (its
  issue list qualifies what the data can measure).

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
- severity: case fatality ratio, hospitalisation ratio, and how they vary
  by age or sex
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
user says how to choose (e.g. "estimate delays from the data"), follow
that.

Estimate from the data any parameter it can measure, for example
overdispersion (k) from the number of secondary cases per case in contact
or transmission data, or the hospitalisation ratio from admissions. Use
the literature value only when the data cannot measure the parameter, or
as a check and a range for sensitivity analysis.

**How consumers read `recommended_priors.csv`** (state this mapping in the
file's header comment and keep the parameter names exact):
- `estimate-delays` uses the rows whose `parameter` is a delay
  (incubation_period, onset_to_report, onset_to_admission, onset_to_death,
  onset_to_recovery, serial_interval) as priors when the data are too thin
  to fit, and says in its report which priors it used.
- `model-transmission` uses `generation_time` (or `serial_interval` as its
  stated proxy) for `gt_opts()` and the reporting delays for
  `delay_opts()`; it must never improvise its own web search while this
  file exists — if a parameter is missing here, it asks for this skill to
  be extended instead.
- `estimate-severity` uses the severity rows only as external comparison
  values, never as a substitute for the data-based estimate.

### 7. Advise on model structure
Recommend a model structure that fits the disease and the data available,
and give the reason for each choice: compartments (e.g. SEIR, extra
compartments for settings the literature shows drive transmission, or for
asymptomatic infection); spatial or group structure (patches by area or
age groups, if population, mixing or contact-matrix tables exist);
stochastic vs deterministic (stochastic, e.g. a branching process with
negative-binomial offspring, when case numbers are small or transmission
is overdispersed); interventions (e.g. a change in R after a start date, a
fraction of contacts traced and isolated); observation model (reporting
delays, right-truncation of recent cases, under-ascertainment, test
positivity among suspected cases). Name the modelling studies from step 3
that used a similar structure, with their sources.

### 8. When to stop and ask
Stop and tell the user if web search is unavailable, if the disease and
outbreak description cannot be found, or if no usable source is found for
the incubation period, serial interval or severity.

## Outputs
All results to `outputs/modelling/priors/` (contract C4); the comparison
script to `scripts/modelling/` per `project-organisation`:
- `disease_facts.md` — outbreak profile, latest situation reports found,
  disease(s) searched and why, key priors, how the data compares,
  recommendations for the modelling team, and a reference list. Consumed
  as background by `daily-sitrep` and `outbreak-presentation`.
- `priors.csv` — parameter, disease, value, uncertainty (range or CI),
  setting, sample size, source (author, year), DOI/URL
- `data_vs_literature.csv` — parameter, data value, literature range,
  verdict (consistent / higher / lower), likely reason
- `recommended_priors.csv` — parameter, recommended distribution or value,
  uncertainty, basis (data / literature / both), confidence, source.
  Consumed by `estimate-delays` and `model-transmission` as in step 6.
- `model_structure.md` — the recommended model structure from step 7, with
  the reason and source for each choice
- `scripts/modelling/compare_priors.py` — the script that computes the
  data-based values

## Success criteria
1. The disease(s) searched are stated with a reason; for a novel or
   fictional pathogen, at least 2 analogous diseases are used.
2. Incubation period, serial interval, R0 and severity each have at least
   one sourced value, or are clearly marked "not found".
3. Every number in `priors.csv` has a source that can be opened (DOI or
   URL), and no citation is invented.
4. Every parameter the data can measure is compared with the literature,
   with a verdict and a likely reason.
5. `recommended_priors.csv` covers each needed parameter, marked
   data / literature / both with a confidence level, uses the exact
   parameter names of step 6, and every parameter the data can measure is
   estimated from the data.
6. Each key parameter has a second independent source, or is marked as
   resting on a single source.
7. If serology data exists, sampling time is checked and both raw and
   timing-adjusted values are reported.
8. `model_structure.md` recommends compartments, spatial or group
   structure, stochastic vs deterministic, interventions and an
   observation model, each with a reason.

## Limitations and human review
- Literature values are setting-dependent; a domain expert should review
  `recommended_priors.csv` before high-stakes use.
- Web search coverage varies; "not found" means not found by this run, not
  that no estimate exists.
- For a novel pathogen, analogous-disease priors can be badly wrong — the
  confidence column exists so downstream skills surface that.
