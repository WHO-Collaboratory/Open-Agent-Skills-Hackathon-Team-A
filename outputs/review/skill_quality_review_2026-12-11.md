# Skill quality review — 2026-12-11

**Scope:** every skill in `.agents/skills/` on `main` (31 folders; 27 graded, 4 meta/tooling skills excluded and noted below, plus this skill itself).
**Baseline used:** the six good practices in `skill-quality-review/SKILL.md` (trigger, scope, progressive disclosure, operability, portability, honesty).
**Target context:** none supplied — reviewed against the rubric's generic contexts.
**Method:** static document review of every `SKILL.md`, bundled script, reference, template and asset; no skill code executed, no skill modified. Four parallel reviewers covered the cleaning stages, the pipeline/descriptive set, the EpiNow2 family and the severity/reporting set; redundancy and synthesis were done across all four.
**Path note:** `skill-quality-review` names `outputs/skill-quality-review/` as its output folder; per `project-organisation`'s precedence rule, review reports live in `outputs/review/`, so this report and its CSV were written there (file names kept).

---

## 1. Inventory

| Skill | Purpose (one line) | scripts/ | references/ |
|---|---|---|---|
| aggregate | Generic aggregation of line-item tables into summary CSVs + charts | – | – |
| build-epi-dashboard | epishiny (R Shiny) time/place/person dashboard from a linelist | – (templates/) | yes |
| calibrate-epinow2 | Fit, validate and cache an EpiNow2 model; shared hub for downstream skills | – | – |
| daily-sitrep | WHO-branded daily sitrep PDF via R + Quarto/Typst | – (assets/) | – |
| data-anonymisation | Shareable dataset: drop/pseudonymise identifiers, k-anonymity, key kept separate | yes | yes |
| data-exploration | Pre-analysis exploration of any tabular dataset | – | – |
| data-profiling | Read-only profile of every table/column; issues routed to cleaning skills | yes | – |
| date-cleaning | Audit/clean date columns (formats, year typos, certain swaps, flags) | yes | yes |
| delay-distributions | Frequentist delay fits (gamma/lognormal/Weibull, censoring + truncation) | yes | yes |
| estimate-delays | Bayesian delay fits (`EpiNow2::estimate_dist()`), `<dist_spec>` output | – | – |
| estimate-intervention-impact | Did a past intervention reduce transmission; paired posterior pre/post | – | – |
| estimate-transmission | Rt, growth rate, doubling time, P(growth) from a calibrated fit | – | – |
| forecast-cases | Project daily/weekly infections and reported cases forward | – | – |
| geolocation-validation | Place names vs boundary GeoJSON; coordinate and boundary checks | yes | yes |
| hospital-severity-burden | CHR, HFR (4 methods), onset-to-admission, LOS, bed occupancy | yes | yes |
| indicators | Composite indicators (risks, rates, delays, response performance) | – | – |
| infection-severity-serosurvey | Seroprevalence, ascertainment, IFR with cluster bootstrap | yes | yes |
| input-validation | Pre-flight check of pipeline inputs; writes run_config.yaml + manifest | yes | yes |
| linelist-cleaning-pipeline | Orchestrates the cleaning skills in order; consistency + reconciliation | yes | yes |
| linelist-deduplication | Exact-duplicate removal; ID conflicts flagged for a person | yes | yes |
| literature-priors | Literature review → parameters, priors, intervention effects vs data | – | – |
| missing-value-imputation | Fill missing values only by copying from agreeing rows of same entity | yes | yes |
| nowcast-cases | Adjust right-truncated recent counts for reporting delay | – | – |
| schema-standardization | Standardise schemas/vocabularies/dates/IDs to Go.Data + standards | yes | yes |
| severity-cfr | CFR: competing-outcomes headline + naive/resolved/Nishiura | yes | yes |
| spatial-counts | Checked, zero-filled counts and rates by geographic unit + GeoJSON | – | – |
| temporal-date-series | Complete, zero-filled daily/weekly count tables via incidence2 | – | – |

**Excluded from grading (meta/tooling), with brief notes:**

- `skill-template` — a clean, minimal authoring scaffold; its Inputs/Instructions/Outputs/Success-criteria/Limitations sections are exactly the house style the strongest skills follow. Fine as is.
- `ai-hackathon-testing` — well-specified worktree-based test harness with an unusual but deliberate "stay invisible" design; triggers are concrete. Fine as is.
- `project-organisation` — newly on main; a clear, load-bearing path authority (its precedence rule was applied to this very report). Note: other skills' stated output paths (e.g. `outputs/severity_cfr/`, `outputs/epinow2/`, `dashboard/`) predate it and don't match its domain layout — each run must map paths, as rule 1 requires.
- `e2e-workflow-review` — newly on main; companion skill covering skill composition (not reviewed here; it reviews, it is not reviewed).

---

## 2. Grade table

Dimensions: **T**rigger, **I**nstructions, **O**perability, **L**ibraries, **C**ontext dependencies (portability), **S**tatistical safety. Grades: **S**trong / **A**dequate / **W**eak / n/a.

| Skill | T | I | O | L | C | S | Overall | Verdict |
|---|---|---|---|---|---|---|---|---|
| input-validation | S | S | S | S | A | n/a | **Strong** | keep as is |
| data-profiling | A | S | W | S | A | S | **Adequate** | quick fixes |
| schema-standardization | A | A | W | A | W | A | **Weak** | rework |
| geolocation-validation | S | S | S | S | A | S | **Strong** | keep as is |
| date-cleaning | S | S | S | S | A | S | **Strong** | keep as is |
| linelist-deduplication | S | S | S | S | A | n/a | **Strong** | keep as is |
| missing-value-imputation | S | S | S | S | A | S | **Strong** | keep as is |
| data-anonymisation | S | S | A | S | S | S | **Strong** | quick fixes |
| linelist-cleaning-pipeline | S | S | W | S | A | n/a | **Adequate** | quick fixes |
| data-exploration | W | A | W | S | W | A | **Weak** | rework |
| aggregate | W | W | W | S | S | W | **Weak** | rework or retire |
| indicators | W | A | A | W | S | S | **Adequate** | quick fixes |
| spatial-counts | S | S | S | A | S | S | **Strong** | keep as is |
| temporal-date-series | A | S | A | A | S | S | **Strong** | quick fixes |
| calibrate-epinow2 | A | S | A | A | A | S | **Strong** | quick fixes |
| estimate-delays | W | S | A | A | S | S | **Adequate** | quick fixes |
| estimate-transmission | A | S | A | A | S | S | **Strong** | keep as is |
| forecast-cases | A | S | A | A | S | S | **Strong** | quick fixes |
| nowcast-cases | W | S | A | A | S | S | **Adequate** | quick fixes (one urgent) |
| estimate-intervention-impact | S | S | A | A | S | S | **Strong** | quick fixes |
| literature-priors | S | S | A | S | W | S | **Strong** | quick fixes |
| severity-cfr | S | S | S | S | A | S | **Strong** | keep as is |
| delay-distributions | A | S | S | S | S | S | **Strong** | quick fixes |
| hospital-severity-burden | S | S | S | S | S | S | **Strong** | keep as is |
| infection-severity-serosurvey | S | S | A | S | S | S | **Strong** | quick fixes |
| build-epi-dashboard | S | S | A | W | W | A | **Adequate** | quick fixes |
| daily-sitrep | S | A | W | W | W | W | **Weak** | rework |

Tally: 17 Strong, 6 Adequate, 4 Weak.

---

## 3. Per-skill notes

### Cleaning stages

**input-validation — Strong, keep as is.** Eleven numbered steps with STOP/WARN/PASS rules, a one-question budget, checkable success criteria, light stack (pandas/openpyxl/pyyaml). Weak spots: `scripts/validate_inputs.py:403` sets `admin_level` from the boundary file's *name attribute* (copy-paste error), and SKILL.md:59-61 uses `data-scenario-A` as the worked example (practice 5). Fixes: correct the admin_level assignment; neutralise the example path.

**data-profiling — Adequate, quick fixes.** Strong instructions (stop condition "Stop. Do not clean…", small-table reliability caveat) but three operability breaks: `scripts/profile_data.py:69` reads every table with `pd.read_excel`, crashing on the CSV/TSV inputs SKILL.md:16 promises; SKILL.md:25-26 says to proceed without a manifest while `profile_data.py:40-41` hard-exits without one; and it routes issues to `schema-standardisation` (s) when the installed skill is `schema-standardization` (z). Trigger collides with data-exploration ("profile, explore, describe" vs "explore, profile, check"). Fixes: branch on file extension; reconcile the no-manifest behaviour (the script's exit is safer — fix SKILL.md); correct the routed skill name.

**schema-standardization — Weak, rework.** The outlier on every axis. `scripts/standardize_outbreak.py` hard-codes the build scenario's sheet names (`read_sheet_dicts(wb, "Linelist")` line 320, likewise "Contacts", "Serosurvey", "Alerts", "Hospitals", "Population", "Mixing", "Dictionary") and column names (`"Age (years)"`, `"Sub-county"`, even `get_val(r, "Outcome ", …)` with a trailing space at line 383 — a fossil of one dirty file), with unguarded `int()`/`float()` casts that crash on dirty data; no config/mapping step exists, unlike every sibling. Hard-codes `sample_type="blood"`, `test_type="serology"`, an `ADM2_` prefix. Outputs ignore the pipeline contract (`standardized_output/`, `standardization_log.csv` instead of `changes.csv`/`row_id`/timestamped run folder). Step 4 quietly duplicates four siblings' jobs — dedup (and it *merges* ID duplicates, contradicting linelist-deduplication's "never merge"), pseudonymisation with a weaker, HMAC-less crosswalk than data-anonymisation's, date chronology checks, admin-typo fixing — with auto-applied fuzzy matches (cutoff 0.78/0.72) and no confirmation loop. Fixes: add a sheet/column mapping config and guard every access; adopt the pipeline contract or declare the skill a standalone alternative; carve dedup/pseudonymisation out of step 4; drop the "Explore…" opener from the description.

**geolocation-validation — Strong, keep as is.** Exemplary confirm-first loop ("Never confirm it yourself"), rules table with per-rule action/confidence, `confirmed_by_user` gate enforced in the script, exit 2 on input-hash change, pure-python point-in-polygon (no GDAL). Residue: the `data-scenario` folder probe in `scripts/validate_geolocation.py:66-67`. Minor: state that computed km² is a planar approximation.

**date-cleaning — Strong, keep as is.** Best-specified rules in the library (R1-R4 with evidence standards: "Day/month order is **proven** from values above 12; the run stops if both orders are proven"; spike-date heuristic documented). Residue: the `data-scenario` probe (`clean_dates.py:52-53`); month names English-only (`clean_dates.py:39-40`) although the pipeline tracks `data_languages` — French "05 juin 2026" would silently be UNPARSEABLE. Fixes: add FR/ES/PT month names or state the limit; drop the probe.

**linelist-deduplication — Strong, keep as is.** Conservative by design ("Rows without an ID are never removed", "Never merge rows"), undo path via `removed_rows.csv`, three verification checks re-read from the saved file. Gap: data-profiling routes "near-duplicate names" here, which this skill explicitly does not search for — align one of the two SKILL.mds. Residue: the `data-scenario` probe.

**missing-value-imputation — Strong, keep as is.** The design is the safety feature ("Never estimate a value (no mean, mode, model or guess)"); `<column>_imputed` markers; verification proves no existing value was overwritten; personal values masked in the log. Minor: its `changes.csv` action value `imputed` is outside the enum the siblings use — document the allowed set once, in the pipeline skill. Residue: the `data-scenario` probe.

**data-anonymisation — Strong, quick fixes.** Mandatory leak-scan-to-zero verification, sound crypto (HMAC with secret), best caveats in the library ("Pseudonymised data is still personal data under most data-protection laws"; k-anonymity limits). Gap: the external level (generalisation/suppression) is unscripted — `scripts/anonymise.py:16` defers to SKILL.md steps 6 and 8 while the description promises it without qualification. Fixes: implement it or state "agent-implemented" in the description; neutralise the `data-scenario-A` example at SKILL.md:64-65.

### Pipeline and descriptive

**linelist-cleaning-pipeline — Adequate, quick fixes.** Strong orchestration (one consolidated confirmation message, "Do not run later stages on half-cleaned data", refuses to write a `_clean` file when nothing was cleaned). One naming bug breaks stage 3: `scripts/pipeline_checks.py:86` lists `schema-standardisation` while the folder is `schema-standardization`, so `installed()` (line 90) always reports the stage missing and line 271's expected `column_map.csv` can never exist. Also: `eval(raw, {}, {})` on values read from `value_variants.csv` at line 188 (use `ast.literal_eval`); unguarded `cfg[...]` chains (lines 58-59, 275) crash with raw KeyErrors. And even renamed, stage 3's documented outputs don't meet the pipeline's stage contract (see schema-standardization).

**data-exploration — Weak, rework.** ~80% restates data-profiling's job with the same trigger verbs ("explore, profile, check" vs "profile, explore, describe") but without its script or routing; outputs are "`explore.py`" and "summary csvs" with no filenames or directory; `report.md` is referenced twice but never an output; and `data-scenario-A/processed/` is hard-coded as the default input (SKILL.md:12-13) for a skill billed as "any tabular dataset". Fixes: merge into data-profiling or rewrite the trigger to own only analysis-readiness (whole-vs-subset decision, reference-fact checks); delete the scenario default; name every output.

**aggregate — Weak, rework or retire.** Its trigger ("counts, totals or rates by time, place, person, status or outcome") is a strict superset of spatial-counts, temporal-date-series and part of indicators. Steps are numbered 1, 2, 5, 6 (3-4 missing); "breifing" typo; the stop-and-ask sits *after* the aggregation it should gate; no output paths at all; "rates" promised with no denominator rule; no small-cell caveat; no guard against re-aggregating already-aggregated counts. Fixes: narrow the trigger and defer to the specialised three, or retire; fix numbering and add an Outputs section (`outputs/aggregate/`, `{table}_by_{dimension}.csv`).

**indicators — Adequate, quick fixes.** Best honesty of its group ("The true value lies between the naive and resolved estimates"; "which of these issues are supported… by data, and which are the AI's speculation") but **no Tools section at all** — language and packages are never stated; steps numbered 1, 2, 4, 6; and the trigger ("severity, case-fatality… delays") poaches from severity-cfr and the delay skills. Fixes: add a Tools section (mirror aggregate's R-or-Python wording); defer headline severity to severity-cfr and formal delay fitting to the delay skills; add a field-mapping step.

**spatial-counts — Strong, keep as is.** Checks precede counting with the rationale spelled out; pinned indicator-definition table; exact paths/filenames/schemas; defined NA behaviour ("never `0`, `Inf` or `NaN`"); join-loss verification. Watch: `sf` drags GDAL/GEOS/PROJ — state a fallback (CSVs only, skip the GeoJSON) if it won't install; add a small-cell disclosure line matching temporal-date-series'.

**temporal-date-series — Strong, quick fixes.** Ordered validation gates each with a stated reason; strata-sum verification; right-censoring and disclosure caveats. Gaps: no output *directory* is ever stated (filenames only); steps 1-5 define four separate ask-gates where one consolidated message would do; description opens "Use when…" without first saying what it does. Fixes: state `outputs/temporal-date-series/`; collapse the gates; swap the description's sentences.

### EpiNow2 family

*(Shared finding: none of the seven bundles any `scripts/` or `references/` — every "reproducible script" named in their Outputs is authored at runtime from prose against a version-moving API. This is the family's single biggest reliability and cost issue.)*

**calibrate-epinow2 — Strong, quick fixes.** Dense, precise hub skill: fail thresholds with a single-retry rule, idempotence in the success criteria, "**Never silently use `Fixed(1)`**", "Never pass an unconverged fit downstream", install discipline ("never install CmdStan silently"). Residue: example fit id `breakpoint-2026-12-02` (line 41) is the build scenario's intervention date. Contract gaps found by consumers: `rt_reference` is only written in the no-incubation branch though estimate-intervention-impact reads it unconditionally; forecast-cases matches on `future`/`pop` settings the metadata field list never names. Fixes: neutral placeholder id; always write `rt_reference`; add `future_rt_setting`/`pop` to metadata; add a "Use when" clause; bundle a template script.

**estimate-delays — Adequate, quick fixes.** Strong method content (interval table rules, hard stops, "**Never** call `fix_parameters()`") but the description has **no "Use when" clause at all** and collides head-on with delay-distributions, whose description claims the very "Rt" use case this skill exists for. Diagnostics are defined only by cross-reference to calibrate-epinow2 step 6, so the skill isn't readable standalone. Fixes: add a boundary-drawing trigger; remove "Rt" from delay-distributions' claim; inline the thresholds.

**estimate-transmission — Strong, keep as is.** Best output contract in the family (column-by-column schemas); mechanical edge-case rule for doubling time when r's CrI crosses zero. Minor: flat `outputs/transmission/` overwrites on re-run (vs the calibration cache's `<fit_id>` versioning); the fixed `lower_20…upper_90` columns assume default CrIs.

**forecast-cases — Strong, quick fixes.** Horizon default fully specified ("two mean generation times, rounded up to whole weeks"); "compute **from posterior predictive draws** (never by summing daily quantiles)". Gaps: "use `forecast_infections()` if applicable" leaves the test undefined; `scenario` appears in the output schemas but is never defined as an input.

**nowcast-cases — Adequate, one urgent fix.** The frontmatter is **invalid YAML** — the description line ends "…Not needed for Rt estimation:" and the colon breaks the plain scalar (parser-confirmed), so the description, including its scope guard, never loads; this session's own skill listing shows only the H1 fallback "Nowcast right-truncated cases". The body is strong (stop if right-truncation doesn't exist; `dist_has_uncertainty: false` recorded for the baselinenowcast path). Fixes: reword/quote the description (highest-impact one-line fix in the library); version the output folder; define reuse between `outputs/nowcast/truncation_dist.rds` and `outputs/delays/.../dist_spec.rds`.

**estimate-intervention-impact — Strong, quick fixes.** Best statistical safety in the family: infection-date alignment with a degraded-mode warning, "Association is not causation", the insight that contact tracing can *raise* ascertainment and inflate naive Rt. Gaps: reads `rt_reference` that calibrate-epinow2 may not have written (see above); the paired-draw extraction is non-trivial with no bundled sketch — the one step where improvisation could silently produce unpaired (wrong) intervals.

**literature-priors — Strong, quick fixes.** Excellent citation discipline ("Every number must come from a source you actually opened"); two-independent-source rule; confidence levels on every prior. Residue: `data-scenario-A/processed/` as a named default input (lines 15-16). Loop not closed: nothing says how `recommended_priors.csv` feeds calibrate-epinow2, which instead improvises its own web search for generation times — the two should reference each other. Longest body (163 lines); step 7 and the source hierarchy belong in `references/`.

### Severity and reporting

**severity-cfr — Strong, keep as is.** The best analytic skill: four estimators with stated biases, hard stop conditions ("fewer than 10 deaths and 10 recoveries"), 1,000-word report cap, light stack, graceful failure ("If writing the report file fails, put the whole report in your reply"). Minor: the shared `references/config.md` example is scenario-shaped (`"area": "sub_county"`, `"reference_date": "2027-01-08"`); add a dedupe-off note for pipeline-cleaned data.

**delay-distributions — Strong, quick fixes.** Mature frequentist counterpart to estimate-delays; honest about incubation periods ("exposure windows need a method… not provided here"). The fix is the boundary: delete "nowcasting, Rt" from its description and add routing (this skill = frequentist JSON for the severity family; EpiNow2-bound delays = estimate-delays); add a SKILL-level too-few-delays stop mirroring the script's.

**hospital-severity-burden — Strong, keep as is.** Clean sweep across dimensions; unusually good interpretive guardrails ("Do not describe a recent fall in admissions… as real if it falls in the incomplete period"). Minor: `hospital_burden.py`'s Nishiura HFR beta CI lacks the `d_ok == 0` guards that `cfr.py`'s `beta_ci` has — reuse `beta_ci`.

**infection-severity-serosurvey — Strong, quick fixes.** Timing-unbiased main estimator, specificity-dominance warning, impossible-deaths check ("Never claim survivor bias is limited without this table"). Gap: the sero config is documented only as a placeholder block — keys the script reads (`columns.case_flag` at `sero_ifr.py:162`, `serosurvey.dedupe_on`, `assay.grid`) are undocumented; the `--cfr-summary` handoff is mentioned but missing from the run command. *(Note: `sero_ifr.py` also has an uncommitted working-tree edit hardening the bootstrap group-cache key — review and commit or discard separately.)*

**build-epi-dashboard — Adequate, quick fixes.** Good instructions and a genuinely useful `references/epishiny.md` (pre-empts real package traps). But: `epishiny` is GitHub-only (`pak::pak("epicentre-msf/epishiny")`), `sf` needs system libs, tiles/export need internet — hard offline; and scenario residue sits in normative text: SKILL.md:24-27 "In this project: `data-scenario-A/processed/outbreak_data_processed_2027-01-09.xlsx`…", `templates/prepare_data.R:16` hard-codes that path plus scenario factor codes, `templates/app.R:76` hard-codes "Kentrovirus disease outbreak, Ante District". Fixes: delete the "In this project" block; pull every dataset-specific value into the templates' single CONFIGURATION block; add a non-interactive smoke-test fallback for step 6.

**daily-sitrep — Weak, rework (content good; packaging and safety rails not).** 414-line body violating progressive disclosure (palette, `theme_sitrep()`, indicator table all inline; no template `.qmd` shipped, so the agent reconstructs ~400 lines of spec from prose). No input/config step at all despite promising "line-list, lab, alert and contact data"; no stated output path; no stop conditions; a Windows-only Quarto path (lines 102-103) in a macOS-built repo. WHO branding is baked in with no swap step while its own assets README concedes the emblem is restricted — a non-WHO user is steered into a WHO-impersonating document. The mandated "CFR (all time)" value box is the naive CFR that severity-cfr's own methods.md labels "**Too low**", with no caveat and no pointer. Scenario residue throughout the normative examples ("Kentrovirus disease outbreak, Ante District", "Sitrep no. 12 · data to 23:59 on 8 January 2027", contact table fixed "by subcounty"). Fixes: split into SKILL.md + references/ + a skeleton `templates/sitrep.qmd`; add a role-mapping config step and output path; caveat or source the CFR box from severity-cfr; gate the WHO logo on an actual WHO product with a neutral-branding default.

---

## 4. Redundancy findings

1. **data-exploration vs data-profiling** — near-duplicate trigger space ("explore, profile, check" / "profile, explore, describe"); profiling is canonical (bundled script, issue routing). Resolution: merge, or re-scope data-exploration to analysis-readiness only and strip "profile" from its trigger.
2. **aggregate vs spatial-counts / temporal-date-series / indicators** — aggregate's trigger is a strict superset of all three specialised skills. Resolution: the specialised three are canonical; narrow aggregate to generic workbook-wide tabulation with explicit deferrals, or retire it.
3. **estimate-delays vs delay-distributions** — both claim censored, truncated delay fitting from a line list; delay-distributions' description even claims the "Rt" use case the EpiNow2 chain wires to estimate-delays. Resolution: delay-distributions = standalone/severity-family frequentist fits; estimate-delays = anything feeding EpiNow2; each description names the other.
4. **schema-standardization vs date-cleaning / geolocation-validation / linelist-deduplication / data-anonymisation** — its step 4 quietly re-does all four jobs with weaker safeguards (auto-applied fuzzy fixes, auto-merge of ID duplicates, HMAC-less pseudonym crosswalk). Resolution: the four dedicated skills are canonical; schema-standardization keeps schema/vocabulary mapping only.
5. **indicators vs severity-cfr / delay skills / hospital-severity-burden / infection-severity-serosurvey** — "severity, case-fatality, delays" in indicators' trigger poaches the specialised skills' requests and would answer "how deadly is this?" with an unadjusted CFR. Resolution: indicators owns surveillance/response performance (its genuinely unique part) and defers the rest by name.
6. **calibrate-epinow2 vs literature-priors** — the generation-time fallback ("check `epiparameter` → web search") re-implements literature-priors' core job without citing it; `recommended_priors.csv` is consumed by nothing. Resolution: calibrate offers literature-priors as the fallback; literature-priors states how its CSV feeds `gt_opts`/`delay_opts`.
7. **Deduplication re-implemented in four more places** (`epi_common.py`'s dedupe block, `prepare_data.R`, sero's `dedupe_on`, daily-sitrep's cleaning note) with no acknowledgement of linelist-deduplication — a correctness risk (double-removal of legitimate repeats) on pipeline-cleaned data. Resolution: each adds "dedupe off by default when data came from the cleaning pipeline".
8. **daily-sitrep vs the descriptive quartet** — recomputes daily/weekly counts, attack rates and response indicators that aggregate/temporal-date-series/spatial-counts/indicators exist to produce. Resolution: a routing note ("reuse their CSVs when present").
9. **nowcast-cases vs calibrate-epinow2** — truncation handled in both; the description's scope guard ("Not needed for Rt estimation") defuses it — but only once the broken YAML is fixed and the guard actually loads.
10. **Naming split: `schema-standardisation` vs `schema-standardization`** — the pipeline script, data-profiling's router and several SKILL.mds use the s-spelling; the folder uses z. Every exact-match check misses the real skill (pipeline stage 3 always "not installed"). One spelling, everywhere.

---

## 5. Library-wide synthesis

**What is working.** The library has a genuinely strong house style where it is applied: the cleaning stages' config-template + `confirmed_by_user` gate + SHA-256 input hashes + timestamped run folders + verification re-read; the severity family's shared config, required checks, capped reports and epistemic rails ("Never say 'no effect'"); the EpiNow2 family's statistical discipline (never fixed parameters, never unconverged fits downstream, posterior-draw arithmetic). Honesty/limitations sections are substantive nearly everywhere, not boilerplate.

**Skills to copy conventions from:** `date-cleaning` / `geolocation-validation` (cleaning-stage contract, evidence-graded rules), `severity-cfr` (analytic skill shape: config → run → required checks → capped report), `spatial-counts` (output contract and NA discipline), `estimate-intervention-impact` (statistical-safety writing).

**Recurring weaknesses, prioritised:**

### Quick fixes (wording/config; hours)
1. **Fix nowcast-cases' YAML frontmatter** (`.agents/skills/nowcast-cases/SKILL.md:3-7`) — the skill currently has no loaded description at all. One line.
2. **Unify the `schema-standardisation`/`schema-standardization` spelling** in `linelist-cleaning-pipeline/scripts/pipeline_checks.py:86,271`, `data-profiling/scripts/profile_data.py` and both SKILL.mds — repairs pipeline stage 3 routing outright.
3. **Scrub `data-scenario` residue** (practice 5): hard-coded defaults in data-exploration (SKILL.md:12-13) and literature-priors (SKILL.md:15-16); the `default_out_root` probe in the four cleaning-stage scripts; worked examples in input-validation, data-profiling, data-anonymisation; `breakpoint-2026-12-02` in calibrate-epinow2; the "In this project" block and template hard-codings in build-epi-dashboard; scenario-shaped examples in the shared `config.md` (x4).
4. **Draw the two delay boundaries** — remove "Rt" from delay-distributions' description; add a "Use when" + routing clause to estimate-delays.
5. **Routing paragraphs** for aggregate, indicators and daily-sitrep deferring to their specialised neighbours by name.
6. **Small script bugs**: `validate_inputs.py:403` admin_level; `pipeline_checks.py:188` `eval` → `ast.literal_eval` and unguarded `cfg[...]` lookups; `profile_data.py` CSV reading; `hospital_burden.py` beta-CI guards.
7. **State missing output directories** (data-exploration, aggregate, temporal-date-series, daily-sitrep) — `outputs/<skill>/` per project-organisation's layout.
8. **Close the calibrate-epinow2 contract gaps**: always write `rt_reference`; add `future_rt_setting`/`pop` to metadata.json; define truncation-artefact reuse with nowcast-cases.

### Structural rework (days)
1. **schema-standardization**: config-driven rewrite of both scripts, adopt the pipeline stage contract, carve out the four duplicated jobs.
2. **daily-sitrep**: split the 414-line body into SKILL.md + references/ + a skeleton `templates/sitrep.qmd`; add a config step; fix the naive-CFR box; make WHO branding opt-in.
3. **data-exploration**: merge into data-profiling or re-scope to analysis-readiness.
4. **aggregate**: narrow to generic tabulation with deferrals, or retire.
5. **Bundle template scripts for the EpiNow2 family** (calibration skeleton, paired-draw extraction) — the biggest reliability and token-cost win in the library.
6. **De-duplicate `epi_common.py`** (four byte-identical 376-line copies with only a comment enforcing sync) — add a drift check or a build step.

**Cross-cutting observations.** Stack fragmentation (R-only, Python-only, either, unstated) means the natural clean → counts → indicators chain needs both runtimes; only temporal-date-series declares its requirement in frontmatter — adopt `compatibility:` everywhere. English-only month parsing in date-cleaning sits oddly beside the pipeline's own language detection. Edited-down drafts left broken step numbering in aggregate (1,2,5,6) and indicators (1,2,4,6). Output-path discipline splits the library: the skills that specify every path (spatial-counts, severity family, cleaning stages) are templates for the ones that specify none.

---

## Addendum — findings overtaken by PR #13 (merged 2026-12-11, while this review ran)

PR #13 ("Add schema-standardization pipeline mode and fix full pipeline run") landed on main during the review, which graded the pre-PR state. It already addresses:

- **Quick fix 2 / redundancy 10 (naming split):** `pipeline_checks.py` now accepts both `-isation` and `-ization` spellings and finds stage 3's `column_map.csv` under either folder name — pipeline stage 3 routing is repaired.
- **Part of schema-standardization's rework (redundancy 4):** a new stage-3 `standardize_schema.py` runs in pipeline mode under a user-confirmed config, writes the shared contract (`column_map.csv`, `changes.csv`, `row_id`, timestamped output) and explicitly never removes/merges rows, drops or pseudonymises columns, or touches dates and place names. **Still open:** the standalone `standardize_outbreak.py` / `clean_outbreak_data.R` scripts are unchanged, so the hard-coded scenario sheets/columns, unguarded casts and step-4 scope findings stand for standalone use.
- **data-anonymisation operability:** default paths now work with timestamped stage outputs.
- **missing-value-imputation:** follows stage-3 renames so personal names are never written to `changes.csv`.

Everything else in sections 3–5 (including the urgent nowcast-cases YAML fix) remains open as written.

---

*Review date 2026-12-11 · static review, no skill code executed · grades are expert judgement, not measurement — pair with `ai-hackathon-testing` runs for behavioural evidence and `e2e-workflow-review` for composition; have a domain expert confirm Weak grades before re-prioritising work.*
