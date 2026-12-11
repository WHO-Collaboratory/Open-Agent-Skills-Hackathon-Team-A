---
name: skill-quality-review
description: Qualitative review of each agent skill in the library, one by
  one, against known good practices for skill authoring. Assesses every
  skill's trigger (description quality and firing accuracy), instruction
  quality, operability (can an agent actually execute it), software
  libraries, context dependencies (disease, dataset, community or scenario
  assumptions baked in), and redundancies with other skills, then gives each
  an overall grade and concrete fixes. Use when the user asks to review,
  audit, critique, grade or improve the skills themselves — their quality,
  triggers, descriptions, libraries, portability or overlap — rather than
  the end-to-end workflow they form (for that, use e2e-workflow-review).
---

# Skill quality review

Reviews every skill in the library individually and qualitatively: is it
well written, will it trigger at the right moment, can an agent actually run
it, what does it depend on, and would it still work outside the context it
was built in. Grades each skill against known good practices for agent
skills. The companion skill `e2e-workflow-review` covers how the skills
chain together; this one covers each skill on its own merits.

## Inputs

- Required: the skills folder (default `.agents/skills/`; each skill is a
  folder with a `SKILL.md`, possibly `scripts/` and `references/`).
- Optional: a target context to review portability against (for example
  "MSF field team, cholera, DHIS2 exports, French-speaking"). Without one,
  review against the generic contexts in the rubric.
- Optional: past run outputs (`runs/`, `outputs/`) as evidence of real
  behaviour; use when present, never require.

## Tools and resources

- Read every `SKILL.md` in full and every bundled script and reference.
  This is a document review: execute no skill code. Do not modify any
  skill.
- Good-practice baseline (grade against these; cite which one a finding
  violates):
  1. Trigger: the description says what the skill does AND when to use it,
     in the third person, with concrete trigger phrases; it fires on the
     right requests and not on neighbouring ones.
  2. Scope: one skill, one job; it does not quietly duplicate another
     skill's job.
  3. Progressive disclosure: the SKILL.md body stays lean; long reference
     material and code live in `references/` and `scripts/`, loaded only
     when needed.
  4. Operability: instructions are executable steps, not essays — explicit
     inputs with formats, defaults for everything optional, deterministic
     output paths, and stop conditions ("stop and tell the user when ...").
  5. Portability: required fields named as concepts with a mapping/config
     step, not hard-coded column names; no scenario residue (place names,
     sheet names, file names, dates from the build scenario) in
     instructions or scripts.
  6. Honesty: stated assumptions, checks on its own output, small-number
     and truncation caveats where relevant, and what a human must review.
- Exclude meta/tooling skills (for example `skill-template`,
  `ai-hackathon-testing`) from grading, but note their quality briefly.

## Instructions

1. Inventory the folder: list every skill, its one-line purpose, and
   whether it bundles scripts or references.
2. Review each skill on these dimensions, recording strengths, weaknesses
   and a grade (Strong / Adequate / Weak) per dimension:
   - Trigger quality: judge the description against practice 1; test it
     mentally against three realistic user requests the skill should catch
     and one it should not.
   - Instruction quality: clarity, ordering, stop conditions, success
     criteria that are actually checkable (practices 3-4).
   - Operability: could an agent with standard tools run this end to end
     today? Missing defaults, unstated configs, outputs without paths,
     scripts that are referenced but absent, or absent error handling all
     grade this down (practice 4).
   - Libraries: the stack it assumes (languages, packages, system
     requirements such as Stan or pandoc); flag heavyweight, unmaintained
     or hard-to-install-offline dependencies, and licence problems.
   - Context dependencies: disease, dataset, admin-structure, language,
     calendar or community assumptions baked in; scenario residue; whether
     a config step makes them swappable (practice 5).
   - Statistical safety where applicable: assumptions, checks, caveats,
     human-review guidance (practice 6).
3. Review redundancy across the library: pairs or groups of skills whose
   descriptions compete for the same request or whose functionality
   overlaps; for each, say which should be canonical, or how to redraw the
   boundary (practice 2).
4. Give each skill an overall grade and a short verdict (keep as is /
   quick fixes / rework), with the two or three highest-impact fixes named
   per skill.
5. Every Weak grade and every finding must cite the file and the text that
   shows it; do not grade Strong without evidence in the file.
6. Synthesise library-wide patterns: recurring weaknesses, the best skill
   to copy conventions from, and a prioritised fix list separating
   quick wording/config fixes from structural rework.
7. Stop and tell the user if the skills folder cannot be found; if a
   single SKILL.md is unreadable, review the rest and list what was
   skipped.

## Outputs

- A review report in Markdown at
  `outputs/skill-quality-review/skill_quality_review_{YYYY-MM-DD}.md`
  containing: the inventory; a skill x dimension grade table; per-skill
  notes (strengths, weaknesses with citations, verdict, top fixes); the
  redundancy findings; the library-wide synthesis and prioritised fix
  list.
- A machine-readable scorecard at
  `outputs/skill-quality-review/skill_scores_{YYYY-MM-DD}.csv`
  (skill, dimension, grade, evidence).
- Report in the document: the review date, skills excluded and why, the
  good-practice baseline used, and the target context (if any).

## Success criteria

- Every skill folder is reviewed or explicitly excluded with a reason.
- Every dimension is graded for every reviewed skill; every Weak grade
  cites file and text.
- Each redundancy finding names the competing skills and a resolution.
- Each recommendation names a file and a specific change.
- The CSV rows reconcile with the grade table in the report.

## Limitations and human review

- A static review: a skill can read well and still fail on real data.
  Pair with `ai-hackathon-testing` runs for behavioural evidence, and with
  `e2e-workflow-review` for how the skills compose.
- Grades are expert judgement, not measurement; have a domain expert from
  the target community confirm Weak grades before re-prioritising work.
