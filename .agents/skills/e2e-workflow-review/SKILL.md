---
name: e2e-workflow-review
description: Evaluates the end-to-end analysis workflow that the skill
  library forms as a system. Collects workflow metadata (number of skills,
  stages, pipeline length and depth, scripts, outputs produced), maps how
  each skill ties to the others through the data artefacts they read and
  write, checks whether each skill's outputs are actually compatible with
  what downstream skills expect (formats, names, locations), identifies
  orphaned outputs that no skill ever consumes, and finds gaps,
  bottlenecks and caching problems. Produces a
  self-contained HTML document mapping the whole workflow with every
  input/output flow. Use when the user asks to evaluate, map, visualise or
  audit the end-to-end workflow, the pipeline, how skills connect, chain,
  integrate or hand off data — not the quality of individual skills (for
  that, use skill-quality-review).
---

# End-to-end workflow review

Evaluates the skill library as one pipeline: what the chain looks like,
how skills tie to each other through the files they exchange, and whether
the hand-offs actually work. The companion skill `skill-quality-review`
judges each skill on its own merits; this one judges the system.

## Inputs

- Required: the skills folder (default `.agents/skills/`; each skill is a
  folder with a `SKILL.md`, possibly `scripts/` and `references/`).
- Optional: the scenario data the skills were built against and past run
  outputs (`runs/`, `outputs/`) — real outputs are the best evidence of
  what a skill writes; use when present, never require.

## Tools and resources

- Read every `SKILL.md` and skim every bundled script for what it reads
  and writes. Execute no skill code; code is only run, if at all, to
  render the HTML report (for example pre-rendering the diagram to SVG).
  Do not modify any skill.
- Exclude meta/tooling skills (for example `skill-template`,
  `ai-hackathon-testing`) from the pipeline; list them as excluded.

## Instructions

1. Metadata. Collect for the library and per skill: number of skills and
   pipeline stages; SKILL.md length (lines) and bundled script count per
   skill; the longest dependency chain (pipeline depth, in skills, from
   raw data to final report); entry-point skills (consume only external
   data), terminal skills (feed no other skill), and hub skills (most
   connections); declared outputs per skill. Summarise in one table.
2. Artefact-level flow map. For every skill, list every input and every
   output as an artefact (source files, configs, intermediate tables,
   fitted/cached objects, reports) with its name or naming pattern,
   format and location. Where a skill bundles scripts, take the artefacts
   from what the scripts actually read and write and note which script
   produces what; where SKILL.md and scripts disagree, record the
   scripts' behaviour and flag the mismatch. An artefact written by one
   skill and read by another connects the two: that is an edge of the
   workflow.
3. Compatibility of hand-offs. For every edge, check that the producer's
   output actually matches the consumer's expectation: format (CSV vs RDS
   vs Excel), column names and types, file naming pattern and folder,
   date conventions, and the config each side assumes. Classify each edge
   as verified-compatible, assumed (declared but unverifiable from the
   documents), or broken (stated expectations conflict), with evidence.
4. System findings, citing specific skills and edges:
   - Coverage and gaps: stages of an outbreak analytics workflow with no
     skill, or thin coverage.
   - Orphaned outputs: run a dedicated check — for every output artefact
     in the step 2 inventory, search all other skills' declared inputs
     and scripts for a consumer; an output with none is orphaned.
     Classify each orphan: terminal deliverable (made for humans — a
     report, a sitrep, a figure), audit trail (change logs, archives,
     kept on purpose), or dead end (an intermediate nothing reads —
     wasted work or a missing downstream connection). For dead ends, say
     which skill should consume it or whether the producer should stop
     writing it. List every orphan in one table: artefact, producer,
     classification, recommended action.
   - Missing inputs: the mirror check — expected inputs no skill in the
     library produces (they must come from outside; say so explicitly).
   - Shared steps and caching: are expensive intermediates (for example a
     calibrated transmission model, fitted delay distributions) produced
     once, cached and reused, or refitted per skill?
   - Bottlenecks and robustness: single skills or artefacts the whole
     chain depends on; what happens downstream when a step fails or its
     data is absent — graceful degradation or silent assumption?
   - Ordering: is a valid execution order derivable, and are there
     circular or hidden dependencies?
5. Build the HTML report described under Outputs. The workflow map is the
   centrepiece: a bipartite flow of skills and artefacts. Skill nodes
   grouped by pipeline stage (cleaning → descriptive →
   parameters/severity → transmission/forecasting → reporting); every
   artefact from step 2 as its own node, visually distinct, labelled with
   name/pattern and format; directed edges artefact → skill for reads and
   skill → artefact for writes, so each hand-off passes visibly through
   the artefact that carries it. Colour edges by the step 3 verdict
   (verified / assumed / broken); mark shared/cached artefacts, dead
   ends, and gaps (as placeholder nodes); include a legend for every
   encoding.
6. Synthesise: the pipeline's strengths, its main risks, and a
   prioritised list of fixes — each naming the file to change and the
   change — separating quick fixes (a path, a format, a naming pattern)
   from structural work (a shared output contract or schema for the whole
   library).
7. Stop and tell the user if the skills folder cannot be found; if a
   single SKILL.md is unreadable, review the rest and list what was
   skipped.

## Outputs

- A single self-contained HTML document at
  `outputs/e2e-workflow-review/e2e_workflow_review_{YYYY-MM-DD}.html`.
  It must open offline from the file system: inline all CSS and
  JavaScript; if a diagram library (for example Mermaid or D3) is used,
  embed it or render to inline SVG — no CDN or network requests.
  Sections, in order:
  1. Summary: headline findings and top five recommendations.
  2. Workflow metadata table (step 1).
  3. The end-to-end workflow map (step 5). Clicking or hovering a skill
     node should show its purpose, inputs, outputs, scripts; an artefact
     node its producer, consumers and format (plain anchors to the
     tables are an acceptable fallback).
  4. Hand-off compatibility table: every edge with its verdict and
     evidence.
  5. Orphaned-outputs table: every output with no consumer, its
     producer, its classification (terminal deliverable / audit trail /
     dead end) and the recommended action; orphans must also be visually
     marked on the map.
  6. System findings (step 4).
  7. Recommendations (step 6).
- The map's underlying edge list at
  `outputs/e2e-workflow-review/workflow_edges_{YYYY-MM-DD}.csv`, one row
  per read or write: skill, direction (in/out), artefact, format,
  producing_script (when a bundled script is responsible), verdict
  (verified/assumed/broken; outputs blank), evidence (the SKILL.md line
  or script that states it) — so the map can be regenerated or audited
  without parsing the HTML.
- Report in the document: the review date and the skills excluded and
  why.

## Success criteria

- Every non-excluded skill appears as a node on the map, and every input
  and output stated in its SKILL.md or read/written by its scripts
  appears as an artefact node; no skill node has zero inputs or zero
  outputs unless the review states why.
- The HTML renders correctly opened directly in a browser with no
  network connection.
- Every edge on the map appears in the CSV and vice versa; spot-check at
  least three hand-offs against the SKILL.md texts and scripts.
- Every hand-off edge carries a compatibility verdict with evidence.
- Every output artefact either has at least one consumer on the map or
  appears in the orphaned-outputs table with a classification and a
  recommended action.
- Each recommendation names a file and a specific change.

## Limitations and human review

- A static review of documents and scripts, not an execution test: an
  edge graded verified-compatible can still break on real data. Pair
  with `ai-hackathon-testing` runs, and with `skill-quality-review` for
  per-skill quality.
- Compatibility verdicts for skills without scripts rest on SKILL.md
  prose alone and default to "assumed" at best.
- Stage grouping is a judgement; a reviewer should confirm the map
  reflects how the team actually intends the pipeline to run.
