---
name: workflow-run-review
description: "Closes an end-to-end outbreak analysis with a succinct, human-digestible, self-contained HTML review of the run itself: metadata (date, time, duration, model used, tokens, agents involved — recorded values only, never invented), the key assumptions each stage made, the prior knowledge that fed the analyses and where each value came from, and feedback on how the run went (which skills triggered in what order, what each produced and consumed, what was skipped, stale or orphaned), linking the workflow flowmap when one exists. Use when the user asks to review, audit, summarise or debrief an analysis run, asks what assumptions or priors were used, asks for run metadata or provenance, or at the end of a full pipeline run. For reviewing the skill library itself rather than one run, use e2e-workflow-review (composition) or skill-quality-review (per-skill quality)."
compatibility: any (reads project files; optional Python for scanning; the report is hand-assembled HTML)
---

# Workflow run review

The final step of the pipeline (stage 7). It reviews **one executed analysis
run**, not the skill library: what ran, under which assumptions, on which
prior knowledge, and how well the chain held together. The product is one
short, self-contained HTML page a decision-maker or reviewer can open
offline and read in a few minutes.

## Inputs
All optional except the outputs tree; every section degrades gracefully and
says what was missing:
- The `outputs/` tree (timestamped run folders, reports, `run_command.txt`
  files, `cleaning_state.json`, cache `metadata.json` files).
- `run_config.yaml` (contract C1) from the latest intake run.
- `outputs/review/workflow_run_*.md` — `outbreak-workflow`'s run log, the
  primary source of run metadata when the run went through the router.
- `outputs/modelling/priors/` (contract C4): `recommended_priors.csv`,
  `disease_facts.md`.
- The latest `e2e-workflow-review` flowmap HTML under `outputs/review/`,
  if one exists.
- Git history of the analysis branch (commit times bound the run window).
- What the executing session itself knows (today's date, its own model
  name, agents it spawned). Token counts and agent lists only if the
  harness or run log recorded them.

## Instructions

### 1. Collect run metadata — recorded values only
Build the metadata table from evidence, never from guesswork:
- **Date and time window**: earliest and latest timestamps across the run's
  output folders and git commits; state the span as the run duration.
- **Model(s) used**: from the run log or transcripts if recorded; else the
  reviewing session's own model with the label "(reviewing session;
  executing model not recorded)".
- **Tokens**: only if a run log, harness report or test-run folder recorded
  them; otherwise the literal value "not recorded".
- **Agents involved**: from the run log (subagents, test-run worktrees);
  otherwise "not recorded".
- **Data**: input file names and their SHA-256 fingerprints from C1, the
  extract date, row counts from the intake profile.
Every cell is either a sourced value (file it came from) or "not recorded".
**Never invent a number for this table.**

### 2. Inventory the key assumptions
Walk the stages in order and pull the assumptions each stated, from its
config and report — not from memory of what the skill usually does:
- intake/cleaning: study period, admin levels, languages, cleaning rules
  applied, what was flagged but not fixed, imputation on/off.
- descriptive: date variable used for the epicurve, strata, small-cell
  disclosure threshold.
- delays: engine(s), censoring and truncation choices, delays taken from
  priors instead of data.
- transmission/incidence/intervention: generation-interval source,
  rt_reference, future-Rt setting, forecast horizon, breakpoint dates.
- severity/hospital: which estimator is the headline, outcome window,
  capacity assumptions.
Keep the **key** assumptions — the ones a reviewer would challenge or a
different analyst might set differently — to roughly a dozen, each with the
file it came from. Flag any assumption found in a report but confirmed by
no config as "implicit".

### 3. Trace the prior knowledge
From `recommended_priors.csv` and the consumers' own records (delay-fit
metadata `prior_source`, calibration metadata, severity reports): which
priors were actually **used** in this run, by which skill, with the value,
the basis (data / literature / both), the confidence level and the citation
(author, year, DOI/URL) from `priors.csv`. Priors recommended but consumed
by nothing are listed separately as unused. If no C4 exists, say the run
used no recorded prior knowledge and flag it.

### 4. Review how the run went
Reconstruct the chain from artefacts (timestamps, `cleaning_state.json`,
cache metadata, the run log): which skills triggered, in what order, and
what each read and wrote. Then assess against the contracts (C1–C8):
- stages skipped or missing, and whether anything downstream suffered;
- artefacts produced that nothing consumed (orphans);
- artefacts consumed that were stale (fingerprint mismatches) or
  improvised (numbers in a report traceable to no table);
- re-runs and cache hits (was anything refitted that the cache held?);
- stop conditions or warnings raised by skills, and whether they were
  resolved or carried forward.
If an `e2e-workflow-review` flowmap exists, link it as the detailed map and
keep this section to the findings; if none exists, recommend producing one
rather than rebuilding it here.

### 5. Compose the HTML
One self-contained file: inline CSS, no external fonts/scripts/images
(an SVG chain diagram drawn inline is fine). Four sections in this order,
each fitting on roughly one screen:
1. **Run at a glance** — the metadata table from step 1.
2. **Key assumptions** — the step 2 list, grouped by stage.
3. **Prior knowledge** — the step 3 table (parameter, value, used by,
   basis, confidence, source), unused priors in a footnote.
4. **Run feedback** — the chain as skill → artefact flow, findings as a
   short prioritised list, link to the flowmap.
Succinct is a requirement: target under ~150 lines of rendered content;
detail lives in the linked files, not here. Plain language in headings;
exact skill and file names in the body so everything is traceable.

## Outputs
- `outputs/review/run_review_{YYYY-MM-DD}.html` — the report.
- `outputs/review/run_review_{YYYY-MM-DD}.json` — the same facts
  machine-readable (metadata, assumptions, priors-used, findings), for
  comparing runs over time.

## Success criteria
- Every metadata cell is a sourced value or the literal "not recorded" —
  zero invented numbers.
- Every assumption and prior names the file it was read from; implicit
  assumptions are flagged as such.
- The chain section names skills by their exact names and matches the
  artefacts actually on disk.
- The HTML opens offline in a plain browser, with no external requests,
  and reads in under five minutes.

## Limitations and human review
- This skill audits provenance and flow, not analytical quality: whether an
  estimate is *right* is for domain experts, `skill-quality-review` (skill
  quality) and `e2e-workflow-review` (library composition).
- Model and token metadata exist only where the harness or
  `outbreak-workflow`'s run log recorded them; older runs will show "not
  recorded" — that is correct behaviour, not a failure.
- Assumptions are collected from what skills wrote down; an assumption a
  skill never stated cannot be recovered here.
