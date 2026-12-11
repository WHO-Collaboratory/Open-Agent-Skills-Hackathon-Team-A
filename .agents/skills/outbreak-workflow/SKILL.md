---
name: outbreak-workflow
description: Routes any outbreak-analysis request through the skill pipeline — checks which shared artefacts (run config, cleaned data, priors, count tables, model caches, figure library) already exist and are current, states what is missing, and runs the minimal upstream chain before the requested analysis; also runs the whole pipeline end to end. Contains no analysis logic of its own. Use when the user asks to analyse an outbreak end to end, run the full workflow or pipeline, asks "what do I need to run first", asks for an analysis whose inputs may not exist yet, or asks what state the analysis project is in.
compatibility: any (reads files; delegates all work to the other skills)
---

# Outbreak workflow

The cohesion layer of the pipeline. Given any request, it answers three
questions — what does this need, what already exists, what must run first —
then runs (or proposes) the chain. All analysis is delegated to the owning
skill; this skill never computes anything itself.

## The pipeline and its contracts

| Stage | Skill(s) | Needs | Publishes |
|---|---|---|---|
| 1 Intake | `data-intake` | raw export, data dictionary, boundary file | **C1** `run_config.yaml` + profile + proposed cleaning config |
| 1 Cleaning | `clean-linelist` | C1 | **C2** change log, **C3** cleaned workbook in the data folder's `processed/` |
| 1 Sharing | `anonymise-data` | C3 | anonymised workbook (part of C3) |
| 2 Context | `outbreak-priors` | C1 (runs in parallel with cleaning) | **C4** `outputs/modelling/priors/` |
| 3 Descriptive | `descriptive-aggregates`, `surveillance-indicators` | C3 | **C5** `outputs/descriptive/` |
| 4 Delays | `estimate-delays` | C3 (+ C4) | **C6** `outputs/modelling/cache/delays/` |
| 5 Modelling | `model-transmission`; then `project-incidence`, `intervention-impact`; `estimate-severity`, `hospital-burden` | C5 counts, C6 delays, C4 priors (transmission family); C3 + C6 (severity family) | **C6** `outputs/modelling/cache/epinow2/`, **C7** `outputs/modelling/` |
| 6 Reporting | `epi-figures`; then `daily-sitrep`, `outbreak-dashboard`, `outbreak-presentation` | C5, C7 (+ C4) | **C8** `outputs/reporting/figures/`, rendered products |
| 7 Run review | `workflow-run-review` | the outputs tree + this skill's run log | `outputs/review/run_review_*.html/.json` |

Paths follow `project-organisation`, which supersedes any skill's own path.

## Instructions

### 1. Map the request to a target skill
Identify which skill answers the request (use the table; e.g. "how deadly"
→ `estimate-severity`, "sitrep" → `daily-sitrep`, "clean this" →
`clean-linelist`). If the request is the full analysis ("analyse this
outbreak"), the target is every stage in order, ending with the reporting
product the user names (default: `daily-sitrep`).

### 2. Audit what exists
Check, without modifying anything:
- C1: a `run_config.yaml` under `outputs/data-management/intake/`.
- C3: a timestamped cleaned workbook in the data folder's `processed/`.
- C4–C8: the folders in the table above, non-empty.
- Currency: recompute the SHA-256 of the raw inputs named in C1 and
  compare with its fingerprints; downstream caches record the fingerprint
  of the data they were built from. A mismatch marks that artefact and
  everything downstream of it as **stale**.

### 3. State the plan, confirm once
Report: the target, what exists and is current, what is missing or stale,
and the minimal ordered chain to run. One consolidated confirmation for
the whole chain — each skill then keeps its own safety gates (cleaning and
anonymisation confirmations are never skipped on this skill's authority).

### 4. Run the chain
Invoke each skill in order, letting it read its inputs from the contracts.
Rules:
- Never run a later stage on half-finished upstream output; a stage that
  stops (failed gate, unmet stop condition) stops the chain, and the
  report says where and why.
- Never re-run a stage whose artefact exists and is current, unless the
  user asks for a refresh.
- Stale artefacts are re-run oldest-first; say which re-runs were caused
  by which changed input.
- `outbreak-priors` can run in parallel with cleaning (both need only C1).

### 5. Close with a state summary
End with the pipeline state: one line per contract (present / stale /
missing), the artefacts produced this run with paths, and the natural next
step.

## Outputs
- No analysis outputs of its own. When run as the end-to-end pipeline, a
  run log at `outputs/review/workflow_run_{YYYY-MM-DD}.md` holding:
  - the chain executed, each stage's outcome, and the closing state
    summary;
  - **run metadata for `workflow-run-review`**: start and end time, the
    executing model's name, the agents or subagents used per stage, and
    token usage where the harness reports it — write "not recorded" rather
    than omitting or guessing a value.
- A full pipeline run ends by offering (or, if the user asked for the
  works, running) `workflow-run-review` on the finished run.

## Success criteria
- The stated chain is minimal: nothing current was re-run, nothing missing
  was skipped.
- Every number and file in the final answer was produced by the owning
  skill, not improvised here.
- Stage failures stop the chain and are reported with the owning skill's
  own message, not papered over.

## Limitations
- Artefact checks are file-level (existence + fingerprint); they cannot
  judge whether an upstream analysis was *good* — reviews stay with
  `skill-quality-review` / `e2e-workflow-review`.
- If two datasets coexist in the workspace, C1 disambiguates; without any
  C1 this skill must start at `data-intake`.
