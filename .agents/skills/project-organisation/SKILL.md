---
name: project-organisation
description: Defines where every file in this project lives and supersedes
  the file-path conventions of every other skill. Data stays in the data
  folder (raw never modified, cleaned alongside as processed), every script
  goes in scripts/ and every result in outputs/, both organised in
  subfolders by analysis domain (data-management, descriptive, modelling,
  reporting, review). Use at the start of ANY outbreak analysis, cleaning,
  modelling, reporting or review task in this repository — before running
  any other skill and whenever deciding where to read or write a file —
  and when the user asks to organise, tidy, restructure or standardise the
  project, its folders, outputs or scripts. When another skill names a
  different output or script path, this skill's layout wins: map the
  skill's files into it.
---

# Project organisation

The single source of truth for where files live in this repository. Every
other skill keeps its own analysis instructions, but its files land in the
layout below. If a skill's SKILL.md says to write somewhere else, write
here instead and keep the skill's file names; this skill supersedes paths,
never methods.

## The layout

```text
data-scenario-*/            Data only. No scripts, no results.
  raw/                      The export as received. NEVER modified.
  processed/                Cleaned, analysis-ready data (incl. timestamped
                            cleaned workbooks from cleaning skills).
scripts/                    All code, by domain:
  data-management/          Intake, validation and cleaning scripts.
  descriptive/              Time/place/person tables and indicator code.
  modelling/                Priors comparison, delays, transmission,
                            incidence, intervention, severity, hospital.
  reporting/                Figure, sitrep, dashboard and presentation
                            code (.qmd/.Rmd live here too).
  review/                   Skill-library and workflow review tooling.
outputs/                    All results, mirroring the same domains:
  data-management/          intake/ (run config + profiles), cleaning/
                            (change logs, reports), anonymisation/.
  descriptive/              time/, place/, person/, indicators/ — the
                            project's only count tables (contract C5).
  modelling/
    cache/                  The one shared store (contract C6):
      delays/<delay_id>/    dist_spec.rds + delay_params.json +
                            diagnostics + data fingerprint.
      epinow2/<fit_id>/     calibrated fit + metadata.json (settings,
                            fingerprints, rt_reference, future_rt_setting,
                            pop). No skill keeps a private copy elsewhere.
    priors/                 disease_facts.md + priors tables (contract C4).
    ...                     One subfolder per analysis (transmission/,
                            incidence/, intervention/, severity/,
                            hospital/), tidy summaries = contract C7.
  reporting/                figures/ (+ figures_manifest.json, contract
                            C8), sitrep/, presentation/ — rendered final
                            documents.
  review/                   skill-quality-review, e2e-workflow-review and
                            workflow run logs.
runs/                       Hackathon test runs only (ai-hackathon-testing
                            manages it; never write analysis output here).
.agents/skills/             The skills themselves.
```

## Rules

1. Precedence: when any skill names an output, script or cache path that
   differs from this layout, use this layout and record the mapping (what
   the skill asked for → where it was written) in that run's log or
   report. File NAMES and formats stay as the skill defines them,
   including its timestamping; only the location changes.
2. Raw data is read-only. Nothing may edit, overwrite or add files in
   `raw/`. Cleaned data goes to `processed/` next to it; everything about
   the cleaning (change logs, audit reports) goes to
   `outputs/data-management/`.
3. Separation: scripts never live in `outputs/` or the data folders;
   results never live in `scripts/`; nothing analysis-related lives at
   the repository root.
4. Domain assignment: intake, profiling, cleaning and anonymisation →
   `data-management`; time/place/person tables and indicators →
   `descriptive`; priors, delays, transmission, incidence
   (nowcast/forecast), intervention, severity (CFR/IFR, serosurvey) and
   hospital burden → `modelling`; figures, sitreps, dashboards,
   presentations and other products for decision-makers → `reporting`;
   library/workflow audits and workflow run logs → `review`. If an
   analysis fits no domain, add a sibling domain folder under both
   `scripts/` and `outputs/` rather than inventing a different hierarchy.
5. Within a domain, one subfolder per analysis (for example
   `outputs/modelling/transmission/`), holding that analysis's tables,
   figures and its own small README or log when the skill produces one.
6. Shared intermediates that more than one skill reads (cached model
   fits, fitted delay distributions) go in `outputs/modelling/cache/` so
   every skill finds one copy. Check the cache before refitting.
7. Naming: ISO dates (YYYY-MM-DD) in file names, snake_case, no spaces.
   Do not rename files a skill names itself; apply this to files the
   skills leave unnamed.
8. Moving existing strays: when asked to organise or tidy the project,
   move misplaced files into this layout with `git mv` where tracked,
   update any path references in scripts, and report every move. Never
   delete; if a file's domain is unclear, list it and ask.

## Outputs

- Files written where the layout says, nothing more. When applied as part
  of another skill's run, one line per file in that run's report: path
  written, and the mapping if the skill had asked for a different path.
- When run as a tidy-up: a move log at
  `outputs/review/project_organisation_{YYYY-MM-DD}.md` listing every
  file moved (from → to), every reference updated, and anything left
  unmoved with the reason.

## Success criteria

- No analysis file at the repository root; no script under `outputs/` or
  the data folders; no result under `scripts/`.
- `raw/` is byte-identical before and after any run.
- Every output sits under `outputs/<domain>/`, in the right domain per
  rule 4.
- Shared fits exist in exactly one place, `outputs/modelling/cache/`.
- After a tidy-up, scripts still run: no path reference points at a
  moved file's old location.

## Limitations and human review

- Skills only load when triggered: for this layout to bind every run,
  also state it in the repository's CLAUDE.md (a one-line pointer to
  this skill is enough). Until then, a prompt that never mentions
  organisation may let an agent follow a skill's own paths.
- Moving files breaks external references this skill cannot see
  (notebooks outside the repo, bookmarks); the move log is the recovery
  map.
- The domain list mirrors this hackathon's four domains plus review;
  other projects may need different domains — edit the layout block, not
  the rules.
