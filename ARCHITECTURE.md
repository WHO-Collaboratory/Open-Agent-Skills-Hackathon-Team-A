# Skill architecture — end-to-end epidemiological workflow

**Status:** proposal for fine-tuning (branch `new-architecture`, 2026-12-11).
**Sources:** the four SME flipcharts in `flipcharts-A/` (data cleaning, descriptive
epi, modelling, presentations), the README scenario briefing, the skill quality
review of 2026-12-11 (`outputs/review/skill_quality_review_2026-12-11.md`), and
the current 31 skill folders on `main`.

This document defines **one cohesive, incremental pipeline**: six sequential
stages, each skill consuming artefacts published by earlier skills through a
small set of named contracts. It replaces overlap with ownership — every
artefact has exactly one producing skill, and every skill that needs it reads
that copy.

---

## 1. Design principles

1. **Contracts first.** Skills communicate only through the shared artefacts in
   §3 (a run config, a cleaned workbook + change log, a priors file, tidy
   descriptive tables, one modelling cache, tidy modelling summaries, a figure
   library). A skill never recomputes what an upstream contract already
   provides; it states which contracts it consumes and which it publishes.
2. **One artefact, one owner.** Each job (deduplication, pseudonymisation, date
   repair, delay fitting, counting by time/place/person, figure styling) is done
   by exactly one skill. Everyone else routes to it by name.
3. **`project-organisation` is the path authority.** All paths below follow its
   layout (`scripts/<domain>/`, `outputs/<domain>/`, raw data read-only, one
   modelling cache). No skill keeps a private copy of a shared intermediate.
4. **Sequential but resumable.** Every stage checks whether its upstream
   artefacts exist (and match the input fingerprints in the run config) before
   recomputing. Caches (delay fits, EpiNow2 calibration, figure library) make
   re-runs incremental.
5. **Safety rails stay.** The conventions the strongest skills already share are
   made library-wide: config template + `confirmed_by_user` gate before any
   change, SHA-256 input fingerprints, timestamped outputs, verification
   re-reads, honest limitation sections, no silent statistical defaults.
6. **Portable by default.** No skill hard-codes `data-scenario-A`, Kentrovirus,
   Ante District, scenario dates, sheet names or column names. Everything
   dataset-specific enters through the run config or a skill config the user
   confirms.

---

## 2. The pipeline at a glance

```mermaid
flowchart TD
    subgraph S1 [Stage 1 — Data management]
        IV[input-validation] --> DP[data-profiling]
        DP --> SS[schema-standardization]
        SS --> GV[geolocation-validation]
        GV --> DC[date-cleaning]
        DC --> DD[linelist-deduplication]
        DD --> MI[missing-value-imputation]
        MI --> AN[data-anonymisation]
        PIPE[linelist-cleaning-pipeline] -. orchestrates .-> IV
    end

    subgraph S2 [Stage 2 — Context and priors]
        LP[literature-priors]
    end

    subgraph S3 [Stage 3 — Descriptive epidemiology]
        TS[temporal-date-series]
        SC[spatial-counts]
        PA[person-aggregates]
        SI[surveillance-indicators]
    end

    subgraph S4 [Stage 4 — Delay estimation]
        ED[estimate-delays]
    end

    subgraph S5 [Stage 5 — Modelling]
        CAL[calibrate-epinow2]
        ET[estimate-transmission]
        NC[nowcast-cases]
        FC[forecast-cases]
        II[estimate-intervention-impact]
        CFR[severity-cfr]
        HSB[hospital-severity-burden]
        SERO[infection-severity-serosurvey]
    end

    subgraph S6 [Stage 6 — Reporting and visualisation]
        FIG[epi-figures]
        SIT[daily-sitrep]
        DASH[build-epi-dashboard]
        PRES[outbreak-presentation]
    end

    AN -- C3 analysis-ready data --> S3
    AN -- C3 --> S4
    IV -- C1 run_config.yaml --> S2
    LP -- C4 priors --> CAL
    LP -- C4 priors --> ED
    S3 -- C5 tidy tables --> FIG
    TS -- C5 counts --> CAL
    ED -- C6 delay cache --> CAL
    ED -- C6 --> CFR
    ED -- C6 --> HSB
    CAL -- C6 fit cache --> ET
    CAL -- C6 --> FC
    CAL -- C6 --> II
    CAL -- C6 --> NC
    CFR -- C7 --> SERO
    S5 -- C7 tidy summaries --> FIG
    FIG -- C8 figure library --> SIT
    FIG -- C8 --> DASH
    FIG -- C8 --> PRES
    LP -- C4 disease facts --> SIT
```

| Stage | Hackathon domain | Skills | Entry condition | Exit artefacts |
|---|---|---|---|---|
| 1. Data management | 1 | 9 | raw export + data dictionary + boundary file | C1, C2, C3 |
| 2. Context and priors | 2 | 1 | C1 (disease, place, dates) | C4 |
| 3. Descriptive epi | 2 | 4 | C3 | C5 |
| 4. Delay estimation | 3 | 1 | C3 (+ C4 for priors) | C6 (delays) |
| 5. Modelling | 3 | 8 | C3, C5 counts, C6 delays | C6 (fits), C7 |
| 6. Reporting | 4 | 4 | any of C4–C7 | C8 + rendered products |

Meta skills sit outside the pipeline: `project-organisation` (path authority,
stage 0), `skill-template`, `ai-hackathon-testing`, `skill-quality-review`,
`e2e-workflow-review`.

---

## 3. Shared contracts

The architecture stands on eight named artefacts. Each lists its single owner;
consumers must read, never rewrite.

**C1 — Run config.** `run_config.yaml`, written by `input-validation` at
`outputs/data-management/input-validation/<timestamp>/`. Holds context
(disease, country/admin levels, study period, extract date, languages),
cleaning rules, security settings, and SHA-256 fingerprints of every input
file. Every later skill reads context from here instead of asking again, and
compares fingerprints before trusting a cache.

**C2 — Cleaning stage contract.** Each stage-1 skill writes a new timestamped
workbook (never edits in place), a `changes.csv` in the shared format
(`row_id`, column, old, new, `action` from the single enum defined in
`linelist-cleaning-pipeline/references/`, personal values masked), and a short
report. `linelist-cleaning-pipeline` owns the enum, the stage order and the
reconciliation of totals.

**C3 — Analysis-ready dataset.** The pipeline's final products in
`data-scenario-*/processed/`: the cleaned workbook (internal use), the
anonymised workbook (sharing), the updated data dictionary, the combined
cleaning log and the unresolved-issues list in
`outputs/data-management/`. Stages 3–6 read the cleaned (or anonymised,
per security settings in C1) workbook and nothing earlier. **Downstream skills
do not re-clean**: no re-deduplication, no date repair, no fuzzy place matching
on C3 data (dedupe steps in analysis scripts default to off when C3 exists).

**C4 — Disease facts and priors.** From `literature-priors`:
`outputs/modelling/priors/disease_facts.md` (contextualisation: pathogen,
natural history, latest situation reports, analogous outbreaks) and
`recommended_priors.csv` (parameter, value, uncertainty, source, confidence —
incubation, generation/serial interval, delays, R0, severity, intervention
effects). `calibrate-epinow2` and `estimate-delays` consume it as their
literature fallback instead of improvising web searches; `severity-*` skills
cite it for external comparison; `daily-sitrep` uses it for background text.

**C5 — Descriptive tidy tables.** Fixed-schema, zero-filled CSVs under
`outputs/descriptive/<analysis>/`: daily/weekly case series overall and
stratified (`temporal-date-series`), counts/attack rates by geographic unit
plus a join-checked GeoJSON (`spatial-counts`), person-level aggregates —
age-group × sex, status, outcome, matrix-ready crosstabs
(`person-aggregates`), surveillance performance tables
(`surveillance-indicators`). These are the only count tables in the project:
modelling reads its incidence series from here, and every figure, dashboard,
sitrep and slide is drawn from these files rather than re-aggregating the
line list.

**C6 — Modelling cache.** `outputs/modelling/cache/`, the one shared store
(project-organisation rule 6). `delays/<delay_id>/` holds each fitted delay
both ways: `dist_spec.rds` (EpiNow2 consumption) and `delay_params.json`
(frequentist parameters for the severity family), plus fit diagnostics and the
data fingerprint. `epinow2/<fit_id>/` holds the calibrated fit with a complete
`metadata.json` (including `rt_reference`, `future_rt_setting`, `pop`, data
fingerprint, settings) so consumers can match or extend it. Skills check the
cache before refitting; a fingerprint mismatch invalidates, never silently
reuses.

**C7 — Modelling summary tables.** Fixed-schema tidy CSVs under
`outputs/modelling/<analysis>/` (transmission: Rt/growth/doubling time;
nowcast; forecast daily + weekly; intervention: pre/post + effect; severity:
CFR table with all four estimators labelled, hospital burden, IFR +
ascertainment). Columns are specified in each skill's Outputs section
(`estimate-transmission`'s column-by-column contract is the template).
Reporting reads these; it never re-derives an estimate.

**C8 — Figure library and style.** `epi-figures` renders parameterised figures
from C5/C7 into `outputs/reporting/figures/` with a `figures_manifest.json`
(figure id, type, parameters, source table, caption, file). Its
`references/style-guide.md` + theme assets (palette, fonts, `theme_epi()`,
static and interactive variants, neutral branding by default) are the single
styling source for sitrep, dashboard and presentation.

---

## 4. Stage-by-stage skill set

Legend — **keep**: as on `main` (possibly with the review's quick fixes);
**rework**: same name, substantial change; **rescope**: narrowed/renamed;
**merge**: absorbed into another skill; **new**: to be authored.

### Stage 1 — Data management (flipchart 1)

| # | Skill | Fate | Role in the chain |
|---|---|---|---|
| 1.1 | `input-validation` | keep | Entry point. Collects context (disease, country, period — the flipchart's inputs), checks files vs the data dictionary both ways, fingerprints inputs, writes **C1**. |
| 1.2 | `data-profiling` | **rework (absorbs `data-exploration`)** | Read-only profile of every table/column *plus* the analysis-readiness verdict the SMEs asked for (flipchart 2 §I): summary, missingness **with explanations and implications**, and the explicit full-dataset-vs-subset decision. Routes each suspected issue to the owning cleaning skill. |
| 1.3 | `schema-standardization` | rework | Pipeline mode only (per PR #13): config-driven column/vocabulary/ID mapping to the data dictionary and standards. Dedup, pseudonymisation, date repair and place-name fixing are **carved out** to their owning skills (review redundancy 4). |
| 1.4 | `geolocation-validation` | keep | Place names vs boundary GeoJSON, coordinate checks, boundary checks. |
| 1.5 | `date-cleaning` | keep (+ multilingual month names per C1 `data_languages`) | All date repair. |
| 1.6 | `linelist-deduplication` | keep | The only skill that removes duplicates, anywhere. |
| 1.7 | `missing-value-imputation` | keep | Copy-only filling with `_imputed` markers; never estimates. |
| 1.8 | `data-anonymisation` | keep | The only pseudonymisation/sharing-prep skill; HMAC key kept separate. |
| 1.9 | `linelist-cleaning-pipeline` | keep | Orchestrates 1.1–1.8 in order, owns the C2 change-log enum, reconciles totals, writes C3. |

Retired: **`data-exploration`** (near-duplicate of data-profiling; its unique
part — the readiness verdict — moves into 1.2).

### Stage 2 — Context and priors (flipchart 2 §II)

| # | Skill | Fate | Role |
|---|---|---|---|
| 2.1 | `literature-priors` | keep (loop closed) | Contextualise the outbreak (latest updates/reports, analogous outbreaks) and extract parameter priors with sources and confidence. Publishes **C4**; SKILL.md states exactly how `recommended_priors.csv` feeds `calibrate-epinow2`'s `gt_opts`/`delay_opts` and `estimate-delays`' priors, and both consumers name it as their literature fallback. |

Runs as soon as C1 exists — in parallel with the rest of stage 1 — so priors
are ready when modelling starts.

### Stage 3 — Descriptive epidemiology (flipchart 2 §III)

Time, place, person, performance — four narrow skills over C3, each publishing
part of **C5**. All four decide what to tabulate from the data (the flipchart's
"needs to decide what to plot based on data"), with stratification options and
small-cell disclosure rules shared across them.

| # | Skill | Fate | Role |
|---|---|---|---|
| 3.1 | `temporal-date-series` | keep | Time: complete zero-filled daily/weekly series, overall + stratified; feeds the epicurve and EpiNow2's incidence input. |
| 3.2 | `spatial-counts` | keep | Place: counts/attack rates by admin unit, map-ready joins. |
| 3.3 | `person-aggregates` | **rescope of `aggregate`** | Person: age-group × sex (pyramid-ready), status, outcome, occupation/exposure strata, matrix-ready crosstabs. Narrow trigger; defers time to 3.1 and place to 3.2 by name. |
| 3.4 | `surveillance-indicators` | **rescope of `indicators`** | Surveillance-system performance (the domain-2 brief): timeliness (reporting delays over time, crude summary), completeness, investigation/testing coverage by area, response performance. Defers severity to `severity-cfr`, formal delay *fitting* to `estimate-delays`, hospital burden to `hospital-severity-burden` — composite indicators built *from C5 tables* stay here. |

Flagged gap, not built now: **contact structure** (network, phylogenetics) —
on the flipchart with a "?"; no data contract for it in the current scenario.
Reserve the name `contact-structure` and a C5 extension if contact-network
analysis becomes a requirement.

### Stage 4 — Delay estimation (bridge to modelling; flipchart 2 "delays", flipchart 3 inputs)

| # | Skill | Fate | Role |
|---|---|---|---|
| 4.1 | `estimate-delays` | **merge of `estimate-delays` + `delay-distributions`** | The single delay-fitting skill: incubation, onset→report/admission/death/recovery, serial interval, length of stay; double interval censoring + right truncation; gamma/lognormal/Weibull comparison, diagnostics, sensitivity analyses (the union of both parents' method content). Publishes every accepted fit to the **C6** delay cache in both formats — `dist_spec.rds` for EpiNow2 and `delay_params.json` for the severity family — so one fit serves both consumers and the frequentist/Bayesian split stops being a user-facing routing problem. Uses C4 priors where data are thin and says so. |

### Stage 5 — Modelling (flipchart 3)

The flipchart's four questions — level of transmission, severity, forecast,
intervention impact — map one-to-one onto the transmission family plus the
severity family. All transmission-family skills share the calibration hub.

| # | Skill | Fate | Flipchart question → role |
|---|---|---|---|
| 5.1 | `calibrate-epinow2` | keep (contract fixes + bundled template script) | Shared hub: fit/validate/cache the EpiNow2 model from C5 counts + C6 delays + C4 generation-interval priors. Always writes `rt_reference`; metadata lists `future_rt_setting` and `pop`. |
| 5.2 | `estimate-transmission` | keep | *Level of transmission*: Rt, growth rate, doubling time, P(growth). |
| 5.3 | `nowcast-cases` | keep (YAML frontmatter fixed) | Right-truncation-adjusted recent counts; shares truncation artefacts with the C6 cache instead of refitting. |
| 5.4 | `forecast-cases` | keep | *Forecast*: projected incidence, daily + weekly. |
| 5.5 | `estimate-intervention-impact` | keep (+ bundled paired-draw extraction template) | *Intervention impact*: pre/post transmission by infection date, counterfactuals. |
| 5.6 | `severity-cfr` | keep | *Severity*: CFR — competing-outcomes headline + naive/resolved/delay-adjusted, using C6 delay fits. |
| 5.7 | `hospital-severity-burden` | keep | *Severity/burden*: CHR, HFR, length of stay, bed occupancy, using C6 delays. |
| 5.8 | `infection-severity-serosurvey` | keep | *Severity*: IFR = CFR × ascertainment from serosurvey data, consuming 5.6's summary via C7. |

### Stage 6 — Reporting and visualisation (flipchart 4)

The SMEs' three-layer design — figure generation, style guide, output products
— with the style guide folded into the figure skill so there is one styling
source, not a fourth skill.

| # | Skill | Fate | Role |
|---|---|---|---|
| 6.1 | `epi-figures` | **new** | Figure generation layer: parameterised figures (entity, date variable, grouping variable, time interval, indicator type — the flipchart's parameter list) rendered **from C5/C7 tables only**: epicurve, maps (point/choropleth/attack-rate), age–sex pyramid, indicator-over-time, matrix/heatmap, plus modelling panels (Rt ribbon, forecast fan, CFR over time). Ships `references/style-guide.md` + theme assets (static and interactive variants, neutral branding, WHO branding opt-in). Publishes **C8**. |
| 6.2 | `daily-sitrep` | rework | Thin assembly: layout + narrative over C5/C7 numbers and C8 figures (its 414-line inline spec moves to `templates/sitrep.qmd` + references). Headline severity comes from `severity-cfr`'s competing-outcomes estimate, properly caveated. Audience-aware; branding via 6.1's style guide. |
| 6.3 | `build-epi-dashboard` | keep (quick fixes) | Interactive (dynamic) product: epishiny time/place/person dashboard reading C3 + C5; shares the style guide. |
| 6.4 | `outbreak-presentation` | **new** | The flipchart's "create pres": a slide deck for a named audience (national taskforce, partners, community), assembled from C8 figures and C5/C7 key numbers, with an audience → content-selection rule (what decision-makers need first). |

### Meta (outside the pipeline)

`project-organisation` (path authority — every skill above defers to it),
`skill-template`, `ai-hackathon-testing`, `skill-quality-review`,
`e2e-workflow-review`: keep all five as they are.

---

## 5. Migration map (every current folder)

| Current skill | Fate in new architecture |
|---|---|
| aggregate | → rescoped as `person-aggregates` (3.3); generic "aggregate anything" trigger retired |
| build-epi-dashboard | keep (6.3), quick fixes (scenario residue out of templates, config block) |
| calibrate-epinow2 | keep (5.1), contract fixes + bundled calibration template |
| daily-sitrep | rework (6.2): split into SKILL.md + references + `templates/sitrep.qmd`; consume C5/C7/C8 |
| data-anonymisation | keep (1.8) |
| data-exploration | **retire**; readiness verdict absorbed by `data-profiling` (1.2) |
| data-profiling | rework (1.2): absorb exploration, fix CSV reading + routing names |
| date-cleaning | keep (1.5) + multilingual months |
| delay-distributions | **merge into `estimate-delays`** (4.1); frequentist methods + JSON output carried over |
| estimate-delays | merged skill (4.1), dual-format cache output |
| estimate-intervention-impact | keep (5.5) + paired-draw template |
| estimate-transmission | keep (5.2) |
| forecast-cases | keep (5.4) |
| geolocation-validation | keep (1.4) |
| hospital-severity-burden | keep (5.7) |
| indicators | → rescoped as `surveillance-indicators` (3.4) |
| infection-severity-serosurvey | keep (5.8) |
| input-validation | keep (1.1) |
| linelist-cleaning-pipeline | keep (1.9), owns C2 enum |
| linelist-deduplication | keep (1.6) |
| literature-priors | keep (2.1), priors loop closed into 5.1/4.1 |
| missing-value-imputation | keep (1.7) |
| nowcast-cases | keep (5.3), YAML frontmatter fix (urgent) |
| schema-standardization | rework (1.3): pipeline contract only, carve-outs |
| severity-cfr | keep (5.6) |
| spatial-counts | keep (3.1/3.2 family) |
| temporal-date-series | keep (3.1) |
| — (new) | `epi-figures` (6.1) |
| — (new) | `outbreak-presentation` (6.4) |
| skill-template, ai-hackathon-testing, skill-quality-review, e2e-workflow-review, project-organisation | keep (meta) |

Net: 27 pipeline skills + 5 meta (31 folders today → 31 after: −2 retired/merged,
+2 new), with every functional duplication removed.

---

## 6. How this resolves the review's redundancy findings

| Review finding | Resolution here |
|---|---|
| 1. data-exploration vs data-profiling | Merged (1.2); exploration retired |
| 2. aggregate vs spatial/temporal/indicators | aggregate rescoped to person-only (3.3); time/place canonical |
| 3. estimate-delays vs delay-distributions | Merged into one skill with dual-format cache output (4.1) |
| 4. schema-standardization re-doing four jobs | Carved out; pipeline-mode contract only (1.3) |
| 5. indicators poaching severity/delays | Rescoped to surveillance performance with named deferrals (3.4) |
| 6. calibrate-epinow2 vs literature-priors | C4 contract: priors CSV is the named fallback, loop closed (2.1/5.1) |
| 7. Dedupe re-implemented in 4+ places | C3 rule: downstream dedupe off by default on pipeline-cleaned data |
| 8. daily-sitrep recomputing descriptive tables | C5/C7/C8 rule: reporting reads tables and figures, never re-aggregates (6.2) |
| 9. nowcast vs calibrate truncation | Shared truncation artefact in the C6 cache; scope guard loads once YAML is fixed |
| 10. `-isation`/`-ization` naming split | One spelling (`schema-standardization`) everywhere; PR #13's dual-accept kept as a tolerance |

---

## 7. Library-wide conventions (every skill adopts)

1. **Frontmatter**: valid YAML (quote descriptions containing colons), a
   what-it-does sentence before "Use when…", `compatibility:` declaring the
   runtime (R, Python, either).
2. **Paths**: outputs under `outputs/<domain>/<analysis>/`, scripts under
   `scripts/<domain>/`, per `project-organisation`; every skill names its
   output directory and every file it writes.
3. **Config + confirm**: anything dataset-specific (column roles, sheet names,
   codes) enters through a config the user confirms; one consolidated
   confirmation message per skill, not per step.
4. **Fingerprints and caches**: SHA-256 of inputs recorded; caches keyed on
   fingerprint + settings; mismatch = recompute, never silent reuse.
5. **No scenario residue**: `data-scenario-A`, Kentrovirus, Ante District,
   scenario dates and sheet names appear nowhere in normative text, defaults or
   scripts — only generic placeholders.
6. **Bundled templates over improvised code**: skills whose output is a script
   ship a skeleton (`templates/`), especially the EpiNow2 family and reporting.
7. **One shared helper source**: `epi_common.py` (and any shared R helpers)
   exist once, with a drift check, not as synced copies.
8. **Honesty rails carried forward**: stop conditions, estimator-bias
   labelling, small-cell disclosure limits, "association is not causation",
   capped report lengths.

---

## 8. Fine-tuning backlog (suggested order)

1. **Urgent one-liners**: fix `nowcast-cases` YAML frontmatter; unify the
   standardization spelling in remaining references.
2. **Contracts**: write the C2 enum reference in `linelist-cleaning-pipeline`;
   add `rt_reference`/`future_rt_setting`/`pop` to `calibrate-epinow2`
   metadata; document the C6 cache layout in `project-organisation`.
3. **Merges/rescopes**: data-exploration → data-profiling;
   delay-distributions + estimate-delays → `estimate-delays`;
   aggregate → `person-aggregates`; indicators → `surveillance-indicators`.
4. **Reworks**: schema-standardization carve-out (standalone scripts);
   daily-sitrep split into template + references.
5. **New skills**: `epi-figures` (with the style guide extracted from
   daily-sitrep's inline spec), then `outbreak-presentation`.
6. **Residue sweep**: scenario defaults/examples out of all skills (review
   §5 quick fix 3).
7. **Templates for the EpiNow2 family**: calibration skeleton and paired-draw
   extraction.
8. Re-run `e2e-workflow-review` against this architecture to verify the
   contracts hold end to end, then `ai-hackathon-testing` runs per reworked
   skill.
