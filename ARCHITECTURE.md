# Skill architecture — end-to-end epidemiological workflow

**Status:** IMPLEMENTED on branch `new-architecture` (2026-12-11): the 22
target folders exist under `.agents/skills/` and the 25 superseded folders
are removed — see §9 for implementation notes and open items. Supersedes the
v1 draft (commit 74cd726), which migrated the existing folders one-to-one;
v2 is designed from first principles — skills are merged, renamed, retired
and added freely, and the existing library is treated as raw material (its
scripts, references and safety rails are re-housed inside the new skills).
**Sources:** the four SME flipcharts in `flipcharts-A/`, the README scenario
briefing, the skill quality review of 2026-12-11
(`outputs/review/skill_quality_review_2026-12-11.md`), and the 31 skill
folders on `main`.

---

## 1. Design principles

1. **A skill per question or per gate, not per technique.** Downstream of
   cleaning, every skill answers one question a decision-maker asks (how fast
   is it spreading? how deadly? can hospitals cope? is the intervention
   working?). Upstream, every skill is one gate in the data chain (intake →
   clean → share). Techniques (censoring corrections, zero-filling, fuzzy
   matching) are modules *inside* skills, never skills of their own.
2. **Contracts first.** Skills communicate only through the named artefacts in
   §3. A skill never recomputes what an upstream contract provides, and every
   artefact has exactly one producing skill.
3. **Merge where the seams caused the bugs.** The quality review's worst
   findings were *seam* failures between fine-grained skills (naming splits
   breaking stage routing, enum drift in change logs, caches written by one
   skill and misread by another, four re-implementations of dedupe). Where a
   seam exists only for historical authorship, the skills are fused and the
   seam becomes an internal module boundary with one config and one confirm
   gate.
4. **`project-organisation` is the path authority.** All paths follow its
   layout; one modelling cache; raw data read-only.
5. **Sequential but resumable.** Every skill checks its upstream artefacts
   (existence + SHA-256 fingerprint match) before recomputing. Caches make
   re-runs incremental.
6. **Safety rails are library-wide.** Config + single consolidated
   `confirmed_by_user` gate, fingerprints, timestamped outputs, verification
   re-reads, no silent statistical defaults, honest limitations. The strongest
   existing skills define the house style; the new skills inherit their text
   and scripts.
7. **Portable by default.** No scenario residue (dataset names, diseases,
   places, dates, sheet/column names) anywhere in normative text, defaults or
   scripts; everything dataset-specific enters through a confirmed config.

---

## 2. The proposal at a glance

**19 pipeline skills** (down from 29 analysis skills on `main`) **+ 4 meta
skills** = 23 folders (down from 31). Seven sequential stages over eight
contracts.

```mermaid
flowchart TD
    OW[outbreak-workflow] -. routes & checks prerequisites .-> S1 & S3 & S5 & S6

    subgraph S1 [Stage 1 — Data management]
        DI[data-intake] --> CL[clean-linelist] --> ADX[anonymise-data]
    end

    subgraph S2 [Stage 2 — Context and priors]
        OP[outbreak-priors]
    end

    subgraph S3 [Stage 3 — Descriptive epidemiology]
        DA[descriptive-aggregates] --> SI[surveillance-indicators]
    end

    subgraph S4 [Stage 4 — Delay estimation]
        ED[estimate-delays]
    end

    subgraph S5 [Stage 5 — Modelling]
        MT[model-transmission]
        PI[project-incidence]
        IM[intervention-impact]
        ES[estimate-severity]
        HB[hospital-burden]
    end

    subgraph S6 [Stage 6 — Reporting and visualisation]
        FIG[epi-figures] --> SIT[daily-sitrep]
        FIG --> DASH[outbreak-dashboard]
        FIG --> PRES[outbreak-presentation]
    end

    DI -- C1 run config --> OP
    CL -- C3 analysis-ready data --> DA & ED & ES & HB
    OP -- C4 priors --> ED & MT & ES
    DA -- C5 count tables --> MT & FIG
    SI -- C5 --> FIG
    ED -- C6 delay cache --> MT & ES & HB
    MT -- C6 fit cache --> PI & IM
    MT & PI & IM & ES & HB -- C7 tidy summaries --> FIG
    OP -- C4 disease facts --> SIT & PRES

    S6 -- finished run + OW's run log --> RR[workflow-run-review]
```

| Stage | Domain | Skills | Consumes | Publishes |
|---|---|---|---|---|
| 0. Glue | — | `project-organisation`, `outbreak-workflow` | — | paths, routing |
| 1. Data management | 1 | `data-intake`, `clean-linelist`, `anonymise-data` | raw export, dictionary, GeoJSON | C1, C2, C3 |
| 2. Context & priors | 2 | `outbreak-priors` | C1 | C4 |
| 3. Descriptive epi | 2 | `descriptive-aggregates`, `surveillance-indicators` | C3 | C5 |
| 4. Delay estimation | 3 | `estimate-delays` | C3, C4 | C6 (delays) |
| 5. Modelling | 3 | `model-transmission`, `project-incidence`, `intervention-impact`, `estimate-severity`, `hospital-burden` | C3, C4, C5, C6 | C6 (fits), C7 |
| 6. Reporting | 4 | `epi-figures`, `daily-sitrep`, `outbreak-dashboard`, `outbreak-presentation` | C4, C5, C7 | C8, rendered products |
| 7. Run review | — | `workflow-run-review` | outputs tree, run log, C1, C4, flowmap | `outputs/review/run_review_*.html/.json` |

Meta (outside the pipeline): `skill-template`, `ai-hackathon-testing`,
`skill-quality-review`, `e2e-workflow-review`.

---

## 3. Shared contracts

**C1 — Run config.** `run_config.yaml` from `data-intake`
(`outputs/data-management/intake/<timestamp>/`): context (disease,
country/admin levels, study period, extract date, languages), cleaning rules,
security settings, SHA-256 fingerprints of every input. Later skills read
context here instead of re-asking, and compare fingerprints before trusting
any cache.

**C2 — Change log.** One format for every change any skill makes to data:
`changes.csv` (`row_id`, table, column, old, new, `action` from a single
documented enum, personal values masked) plus a per-module report.
Owned by `clean-linelist`; `anonymise-data` writes the same format.

**C3 — Analysis-ready dataset.** In `data-scenario-*/processed/`: the
timestamped cleaned workbook (internal), the anonymised workbook (sharing),
the updated data dictionary, combined change log and unresolved-issues list
(`outputs/data-management/`). Stages 3–6 read the cleaned (or anonymised, per
C1 security settings) workbook and nothing earlier. **Downstream never
re-cleans** — no re-dedupe, date repair or place matching on C3 data.

**C4 — Disease facts and priors.** From `outbreak-priors`:
`outputs/modelling/priors/disease_facts.md` (pathogen, natural history,
latest reports, analogous outbreaks) and `recommended_priors.csv` (parameter,
value, uncertainty, source, confidence). The named literature fallback for
`estimate-delays` and `model-transmission` (`gt_opts`/`delay_opts`); external
comparison for `estimate-severity`; background text for reporting.

**C5 — Descriptive tables.** Fixed-schema, zero-filled CSVs under
`outputs/descriptive/`: time series (daily/weekly, overall + stratified),
place (counts/attack rates by admin unit + join-checked GeoJSON), person
(age × sex, status, outcome, crosstabs), surveillance performance tables.
The only count tables in the project: modelling reads its incidence here, and
every figure, dashboard, sitrep and slide is drawn from these files.

**C6 — Modelling cache.** `outputs/modelling/cache/`, the single shared
store. `delays/<delay_id>/`: each accepted delay fit in both formats —
`dist_spec.rds` (EpiNow2) and `delay_params.json` (severity family) — with
diagnostics and data fingerprint. `epinow2/<fit_id>/`: the calibrated fit
with complete `metadata.json` (`rt_reference`, `future_rt_setting`, `pop`,
settings, fingerprints). Fingerprint mismatch = recompute, never silent
reuse.

**C7 — Modelling summaries.** Fixed-schema tidy CSVs under
`outputs/modelling/<analysis>/`: transmission (Rt, growth, doubling time,
P(growth)), incidence (nowcast + forecast, daily and weekly), intervention
(pre/post + effect size), severity (all estimators labelled, IFR +
ascertainment), hospital burden. Reporting reads these; it never re-derives
an estimate.

**C8 — Figure library and style.** From `epi-figures`:
`outputs/reporting/figures/` + `figures_manifest.json` (id, type, parameters,
source table, caption, file), and `references/style-guide.md` + theme assets
(palette, `theme_epi()`, static and interactive variants, neutral branding by
default, WHO branding opt-in) — the single styling source for all products.

---

## 4. The 18 skills

### Stage 0 — Glue

**`project-organisation`** *(keep as is)*. Path authority; supersedes every
skill's file paths; one modelling cache; raw read-only.

**`outbreak-workflow`** *(new, thin)*. The cohesion layer: given any request
("estimate severity", "produce a sitrep"), it checks which contracts exist
and are current (fingerprints vs C1), states what is missing, and runs — or
proposes — the minimal upstream chain first. Also the full end-to-end runner
("analyse this outbreak"): stages 1→6 in order with one consolidated
confirmation per stage. Contains no analysis logic of its own.

### Stage 1 — Data management *(flipchart 1; 9 skills → 3)*

**`data-intake`** *(merges `input-validation` + `data-profiling` +
`data-exploration`)*. One read-only pass over the delivered files:
collect context (disease, country, period — the flipchart's input list),
verify files against the data dictionary both ways, check the boundary file,
fingerprint everything, write **C1**; then profile every table/column
(types, missingness with explanations and implications, value variants,
identifier problems, cross-table links) and deliver the SMEs'
analysis-readiness verdict (full dataset vs subset, flipchart 2 §I). Ends by
**proposing the cleaning config** for `clean-linelist`, each suspected issue
routed to the module that would fix it. STOP/WARN/PASS gate semantics and the
one-question budget carry over from `input-validation`.

**`clean-linelist`** *(merges `schema-standardization` +
`geolocation-validation` + `date-cleaning` + `linelist-deduplication` +
`missing-value-imputation` + `linelist-cleaning-pipeline`)*. The cleaning
engine: five ordered modules behind one confirmed config, one C2 change log,
one timestamped output chain, one final reconciliation of totals:

1. *schema* — column/vocabulary/ID mapping to the dictionary and standards
   (pipeline-mode contract from PR #13; never removes rows or touches dates,
   places, identities);
2. *places* — names vs boundary GeoJSON, coordinate checks (confirm-first
   loop, `confirmed_by_user` gate);
3. *dates* — format repair, year typos, proven swaps, multilingual month
   names per C1 `data_languages`;
4. *duplicates* — exact removal only, undo file, conflicts flagged (never
   merged);
5. *missingness* — copy-only filling from agreeing rows, `_imputed` markers,
   never estimated.

Modules are individually invocable ("just fix the dates") but share the
config, log and verification re-reads. Each module's rules, scripts and
safety text come from its source skill — the merge removes the seams (one
config instead of five, one ask-gate instead of many, no inter-stage naming
or enum drift), not the rails. Publishes **C3** (with `anonymise-data`).

**`anonymise-data`** *(= `data-anonymisation`, kept separate deliberately)*.
The sharing gate: pseudonymisation (HMAC, key stored apart), generalisation
to the chosen sharing level, k-anonymity/small-cell checks,
leak-scan-to-zero. Separate from `clean-linelist` because it is a security
decision with its own reviewer and runs only when data leaves the team.

### Stage 2 — Context and priors *(flipchart 2 §II; 1 skill)*

**`outbreak-priors`** *(= `literature-priors`, loop closed)*. Contextualise
the outbreak (latest updates/reports, analogous outbreaks) and extract
parameter priors with citation discipline (two independent sources,
confidence levels). Publishes **C4**; states exactly how
`recommended_priors.csv` feeds `estimate-delays` and `model-transmission`.
Runs as soon as C1 exists, in parallel with cleaning.

### Stage 3 — Descriptive epidemiology *(flipchart 2 §III; 4–5 skills → 2)*

**`descriptive-aggregates`** *(merges `temporal-date-series` +
`spatial-counts` + `aggregate`)*. Time, place and person in one skill — the
flipchart's "DATA ANALYSIS" block (a) temporal series, (b) spatial counts,
(c) aggregated/stratified tables — because the three shared all their
machinery anyway (validation gates, zero-filling, stratification, small-cell
disclosure, NA discipline, join-loss checks) and reporting consumes them
together. Decides what to tabulate from the data; produces the complete **C5**
count layer: epicurve-ready series, map-ready area tables + GeoJSON,
pyramid-ready age×sex, status/outcome/crosstab tables.

**`surveillance-indicators`** *(rescope of `indicators`)*. The domain-2
evaluation brief: surveillance performance from C5 + C3 — timeliness
(reporting delays over time, crude summaries), completeness, investigation
and testing coverage by area, response performance (alert→isolation,
contact-tracing coverage), composite indicators. Defers severity to
`estimate-severity`, formal delay fitting to `estimate-delays`, burden to
`hospital-burden` — by name.

*Flagged gap, not built:* contact structure (network, phylogenetics) — "?" on
the flipchart, no data contract in the current scenario. Reserve
`contact-structure` and a C5 extension.

### Stage 4 — Delay estimation *(1 skill)*

**`estimate-delays`** *(merges `estimate-delays` + `delay-distributions`)*.
The single delay-fitting skill: incubation, onset→report/admission/death/
recovery, serial interval, length of stay; double interval censoring, right
truncation; gamma/lognormal/Weibull comparison, diagnostics, sensitivity
analyses — the union of both parents' methods. Every accepted fit lands in
the **C6** delay cache in both formats, so one fit serves EpiNow2 and the
severity family alike and the Bayesian/frequentist split stops being a
user-facing routing problem. Uses C4 priors where data are thin and says so.

### Stage 5 — Modelling *(flipchart 3; 8 skills → 5, one per question)*

**`model-transmission`** — *"How fast is it spreading?"* *(merges
`calibrate-epinow2` + `estimate-transmission`)*. Owns the EpiNow2
calibration: fit/validate/cache from C5 counts + C6 delays + C4
generation-interval priors (all of calibrate's rails: convergence thresholds,
single-retry, never `Fixed(1)`, never an unconverged fit downstream, install
discipline), publishing the **C6** fit cache with complete metadata; then
reports Rt, growth rate, doubling/halving time and P(growth) to **C7**.
Ships a calibration template script.

**`project-incidence`** — *"How many cases now, and in the coming weeks?"*
*(merges `nowcast-cases` + `forecast-cases`)*. Both halves correct/extend
the same incidence series from the same fit: the nowcast window (reporting
right-truncation adjustment of recent counts) and the forecast horizon
(posterior-predictive projections, daily + weekly, never summed quantiles).
Reads the C6 fit (extends or triggers `model-transmission` if absent/stale);
truncation artefacts live in the C6 cache, fitted once.

**`intervention-impact`** — *"Is the intervention working?"* *(=
`estimate-intervention-impact`)*. Pre/post transmission by infection date
with paired posterior draws (bundled extraction template), breakpoints,
counterfactuals; the association-not-causation and ascertainment-shift
warnings kept verbatim.

**`estimate-severity`** — *"How deadly is it?"* *(merges `severity-cfr` +
`infection-severity-serosurvey`)*. Module A (always): CFR — competing-
outcomes headline plus naive/resolved/delay-adjusted with stated biases,
C6 delay fits, stop conditions, subgroup/time breakdowns. Module B (when
serosurvey data exist): seroprevalence → ascertainment → IFR = CFR ×
ascertainment, test-performance corrections, cluster bootstrap. One skill
because B consumes A and the flipchart treats CFR/IFR as one question.

**`hospital-burden`** — *"Can hospitals cope?"* *(= 
`hospital-severity-burden`)*. CHR, HFR (four methods), onset-to-admission,
length of stay, bed occupancy vs capacity in scenarios, referral flows.
Kept separate: an operational-capacity question on hospital data, not a
severity re-estimate.

### Stage 6 — Reporting and visualisation *(flipchart 4; 3 layers, 4 skills)*

**`epi-figures`** *(new — the flipchart's figure-generation + style-guide
layers)*. Parameterised figure generation from **C5/C7 tables only** (entity,
date variable, grouping variable, time interval, indicator type): epicurve,
maps (point/choropleth/attack-rate), age–sex pyramid, indicator-over-time,
matrix/heatmap, Rt ribbon, forecast fan, severity-over-time. Ships the
style guide (`references/style-guide.md` + theme assets, static and
interactive, neutral branding default). Publishes **C8**.

**`daily-sitrep`** *(rework)*. Thin assembly: `templates/sitrep.qmd` + layout
and narrative over C5/C7 numbers and C8 figures; headline severity is
`estimate-severity`'s competing-outcomes estimate, caveated; audience-aware;
branding via the style guide (WHO opt-in only).

**`outbreak-dashboard`** *(= `build-epi-dashboard`)*. The dynamic product:
epishiny time/place/person dashboard on C3 + C5, styled by the style guide;
config block holds every dataset-specific value.

**`outbreak-presentation`** *(new — the flipchart's "create pres")*. Slide
deck for a named audience (taskforce, partners, community), assembled from
C8 figures and C5/C7 key numbers, with an explicit audience → content
selection rule.

### Stage 7 — Run review *(the closing step; 1 skill)*

**`workflow-run-review`** *(new)*. Audits **one executed analysis run** and
closes it with a succinct, self-contained HTML page (plus a machine-readable
JSON twin) at `outputs/review/run_review_<date>.html`: (1) run metadata —
date, time window, model used, tokens, agents involved — sourced from
`outbreak-workflow`'s run log and the artefact timestamps, with "not
recorded" rather than any invented value; (2) the key assumptions each stage
stated, each traced to its config or report; (3) the prior knowledge that
actually fed the analyses (which `recommended_priors.csv` rows were consumed,
by whom, with citation and confidence); (4) feedback on the run — skills
triggered and their order, artefacts produced vs consumed against C1–C8,
skipped stages, stale or orphaned artefacts — linking `e2e-workflow-review`'s
flowmap for the detailed map. Distinct from `e2e-workflow-review` (library
composition) and `skill-quality-review` (per-skill quality): this reviews a
run, not the library. `outbreak-workflow`'s run log records the metadata
this skill reads, and a full pipeline run ends by offering it.

### Meta *(4 skills, unchanged)*

`skill-template`, `ai-hackathon-testing`, `skill-quality-review`,
`e2e-workflow-review`. (`project-organisation` counted in stage 0.)

---

## 5. Migration map (all 31 current folders)

| Current folder | Fate |
|---|---|
| input-validation | → merged into **data-intake** (gate semantics, run config, manifest) |
| data-profiling | → merged into **data-intake** (profiling pass, issue routing) |
| data-exploration | → merged into **data-intake** (readiness verdict); folder retired |
| schema-standardization | → **clean-linelist** module 1 (pipeline-mode contract; standalone scripts retired) |
| geolocation-validation | → **clean-linelist** module 2 |
| date-cleaning | → **clean-linelist** module 3 (+ multilingual months) |
| linelist-deduplication | → **clean-linelist** module 4 |
| missing-value-imputation | → **clean-linelist** module 5 |
| linelist-cleaning-pipeline | → **clean-linelist** orchestration + C2 enum + reconciliation |
| data-anonymisation | → **anonymise-data** (rename only) |
| literature-priors | → **outbreak-priors** (rename; priors loop closed) |
| temporal-date-series | → **descriptive-aggregates** (time module) |
| spatial-counts | → **descriptive-aggregates** (place module) |
| aggregate | → **descriptive-aggregates** (person module); generic trigger retired |
| indicators | → **surveillance-indicators** (rescope to performance) |
| estimate-delays | → **estimate-delays** (absorbs delay-distributions) |
| delay-distributions | → merged into **estimate-delays**; folder retired |
| calibrate-epinow2 | → **model-transmission** (calibration module + C6 cache) |
| estimate-transmission | → **model-transmission** (reporting module) |
| nowcast-cases | → **project-incidence** (nowcast module; YAML fix moot) |
| forecast-cases | → **project-incidence** (forecast module) |
| estimate-intervention-impact | → **intervention-impact** (rename; + paired-draw template) |
| severity-cfr | → **estimate-severity** module A |
| infection-severity-serosurvey | → **estimate-severity** module B |
| hospital-severity-burden | → **hospital-burden** (rename) |
| build-epi-dashboard | → **outbreak-dashboard** (rename + quick fixes) |
| daily-sitrep | → **daily-sitrep** (rework: template + references + C8) |
| project-organisation | keep |
| skill-template, ai-hackathon-testing, skill-quality-review, e2e-workflow-review | keep (meta) |
| — | **outbreak-workflow** (new) |
| — | **epi-figures** (new) |
| — | **outbreak-presentation** (new) |
| — | **workflow-run-review** (new, stage 7) |

**29 analysis skills → 19** (11 merged away, 2 retired as folders, 4 new:
`outbreak-workflow`, `epi-figures`, `outbreak-presentation`,
`workflow-run-review`).
Every merge reuses the source skills' scripts, references and safety text;
nothing graded Strong in the review is discarded, only re-housed.

---

## 6. Why these merges (and why not more)

**Merged** where skills shared a config, a consumer, or caused seam bugs:
intake (validation/profiling/exploration were one read-only pass split three
ways), cleaning (the stage contract was violated *between* skills — naming
splits, enum drift — and five ask-gates annoyed users where one suffices),
descriptive counts (identical machinery, consumed together), delays (two
skills fitting the same distributions for different consumers), calibration +
Rt (Rt is free once calibrated; the hub's consumers now read a contract, not
a sibling's internals), nowcast + forecast (same fit, same series, adjacent
horizons), CFR + IFR (B consumes A; one SME question).

**Kept separate** where the boundary is real: `anonymise-data` (security
gate, own reviewer, optional), `hospital-burden` (operational question,
distinct data), `intervention-impact` (distinct causal method and warnings),
`surveillance-indicators` (evaluation brief, not counting), the four
reporting products (different tech stacks and audiences), `outbreak-priors`
(no data needed, runs in parallel), `estimate-delays` (parameter estimation
used by two families).

**Risks to watch in fine-tuning:** merged skills must keep SKILL.md thin
(progressive disclosure: module docs in `references/`, code in `scripts/`,
skeletons in `templates/`); individually-invocable modules need the trigger
description to name them ("fix the dates", "deduplicate") so routing still
works; `model-transmission` owning the shared fit cache means
`project-incidence`/`intervention-impact` must fail loudly when the cache is
missing or stale rather than refitting divergently.

---

## 7. Library-wide conventions

1. Valid YAML frontmatter; what-it-does sentence before "Use when…";
   `compatibility:` declares the runtime (R, Python, either).
2. Paths per `project-organisation`; every skill names its output directory
   and files.
3. One confirmed config per skill run; one consolidated confirmation message.
4. SHA-256 fingerprints recorded; caches keyed on fingerprint + settings;
   mismatch = recompute.
5. No scenario residue anywhere (names, places, dates, sheets, columns).
6. Bundled `templates/` skeletons wherever the output is a script (EpiNow2,
   reporting) — no improvising 400 lines against a moving API.
7. Shared helpers (`epi_common.py`, R equivalents) exist once with a drift
   check, not as synced copies.
8. Honesty rails: stop conditions, estimator-bias labels, small-cell
   disclosure limits, "association is not causation", capped report lengths.

---

## 8. Build order

1. **Contracts first:** C2 enum + C6 cache layout written down (in
   `clean-linelist/references/` and `project-organisation`).
2. **`data-intake`** and **`clean-linelist`** (the pipeline's foundation;
   mostly re-housing Strong-graded material, deleting the seams).
3. **`descriptive-aggregates`** + **`surveillance-indicators`** (unblocks
   reporting and modelling inputs).
4. **`estimate-delays`**, then **`model-transmission`** (cache + template),
   then **`project-incidence`**, **`intervention-impact`**,
   **`estimate-severity`**, **`hospital-burden`**.
5. **`epi-figures`** (extract the style guide from daily-sitrep), then the
   three products, then **`outbreak-workflow`** last (it routes to what by
   then exists).
6. Scenario-residue sweep across everything; re-run `e2e-workflow-review`
   against the new library; `ai-hackathon-testing` runs per new skill.

---

## 9. Implementation notes (2026-12-11)

All 19 pipeline skills + 4 meta skills are built; the 25 superseded folders
are removed. Every SKILL.md frontmatter parses; all bundled Python compiles
and R templates parse; scenario-residue and old-name sweeps are clean.
Decisions taken during implementation (within the architecture's room):

- **C2 details:** eleven required columns with `module` (not `skill`) and
  `cleaned_at` as the timestamp; enum {fixed, flagged, removed, imputed,
  pseudonymised, suppressed, generalised}, defined in
  `clean-linelist/references/change-log.md`. `anonymise-data` logs per
  column with the same vocabulary and no cell values — the one sanctioned
  deviation (row-level old/new logging of identifiers would itself leak).
- **Cleaning chain state:** `clean-linelist` records each module's
  input/output SHA-256 in `cleaning_state.json` per run; modules verify the
  chain before running. `removed_rows.csv` lives in the data folder's
  `processed/` (personal data never under `outputs/`).
- **Intake handoff:** `data-intake` writes `proposed_cleaning_config.yaml`
  routed to `clean-linelist:<module>` names; its profiling phase writes
  into the same intake run folder as the C1 config.
- **Delays:** two engines (EpiNow2 Bayesian + bundled frequentist) with a
  cross-engine agreement stop; `delay_params.json` is derived from the
  Bayesian posterior when only that engine ran, so C6 always carries both
  formats. Canonical `epi_common.py` lives in `estimate-severity/scripts/`;
  `estimate-delays/` and `hospital-burden/` carry byte-synced copies whose
  headers say so.
- **Fit cache:** `cache/epinow2/<fit_id>/metadata.json` always includes
  `rt_reference`, `future_rt_setting`, `pop`; neutral fit ids (`main`,
  `breakpoint-<date>`, `horizon-<days>`). Forecast tables keep a defined
  `scenario` column (constant `central` unless scenarios were requested).
- **Style:** the shared palette uses neutral colour-blind-safe hexes
  (Okabe-Ito-leaning), with organisation branding (incl. WHO) strictly
  opt-in via config.
- **Run review (added same day):** stage 7's `workflow-run-review` closes a
  run with a self-contained HTML + JSON review (metadata, assumptions,
  priors provenance, chain feedback); `outbreak-workflow`'s run log now
  records start/end time, model, agents and tokens ("not recorded" when the
  harness doesn't report them) so the review has a source, and a full
  pipeline run ends by offering the review.

Open items for fine-tuning:
1. `hospital_burden.py` still fits its delays internally; SKILL.md mandates
   comparing against matching C6 fits — a `--delay-json` input hook is the
   clean follow-up.
2. Four of ten `epi-figures` figure functions are explicit TODO stubs
   (map_point, indicator_time, forecast_fan, severity_time); the dispatch,
   theme, manifest and sizing plumbing are complete.
3. No runtime end-to-end test yet: scripts are compile/parse-checked only.
   Next step: an `ai-hackathon-testing` smoke run of the stage-1 chain on
   scenario data, then `e2e-workflow-review` against the new library.
4. Per `project-organisation`'s own limitation, add a one-line pointer to
   it in a repository CLAUDE.md so the layout binds every run.
