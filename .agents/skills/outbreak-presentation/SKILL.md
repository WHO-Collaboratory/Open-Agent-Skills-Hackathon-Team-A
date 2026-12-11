---
name: outbreak-presentation
description: "Assembles and renders a slide deck about the outbreak for a named audience (national taskforce, health-facility partners, community leaders) from the project's figure library, descriptive count tables, modelling summaries and disease background, in Quarto reveal.js with an optional PowerPoint export. Use when the user asks for a presentation, slides, a slide deck, to brief the taskforce or partners, or to present the outbreak situation."
compatibility: R
---

# Outbreak presentation

A slide deck is the sitrep's content selected and re-paced for a **named
audience**. This skill assembles slides from figures and numbers that
already exist — C8 figures, C5/C7 key numbers, C4 background — it never
re-plots and never re-derives an estimate.

## Inputs

- **C8**: `outputs/reporting/figures/` + `figures_manifest.json` from
  `epi-figures` (slide-sized figures, `target = "slide"`).
- **C5** tables under `outputs/descriptive/` and **C7** summaries under
  `outputs/modelling/` for the key numbers.
- **C4**: `outputs/modelling/priors/disease_facts.md` from `outbreak-priors`
  for the disease background line.
- Missing or stale figures are **requested from `epi-figures`**; missing
  tables stop the run with the producing skill named
  (`descriptive-aggregates`, `surveillance-indicators`, `model-transmission`,
  `project-incidence`, `intervention-impact`, `estimate-severity`,
  `hospital-burden`).

## Tools and resources

- R + Quarto, **reveal.js** by default (matches the project's R/Quarto
  stack). A `.pptx` export can be produced via Quarto's `pptx` target when
  the user asks (`quarto render ... --to pptx`; expect simpler layout).
- `templates/presentation.qmd` — the skeleton with the section structure,
  placeholder slides and speaker-note citation pattern. Copy it; keep or
  drop sections per the audience rule below.
- Styling from `epi-figures`' `references/style-guide.md`; neutral branding
  by default, organisation branding opt-in via config.

## Instructions

1. **Ask ONE consolidated question** if not already given: audience (e.g.
   national taskforce / health-facility partners / community leaders),
   occasion, length (minutes or slide count) and language. Do not start
   without a named audience.
2. **Select content by audience** — the rule is fixed:

   | Audience | Content | Bound |
   |---|---|---|
   | Decision-makers (taskforce, ministry) | situation, trend, Rt, forecast, severity, hospital capacity, intervention status, concrete asks | ≤ 12 slides |
   | Technical partners (facilities, labs, agencies) | the decision-maker set **plus** methods and uncertainty (models, assumptions, delays, what the intervals mean) | ≤ 16 slides |
   | Community (leaders, public meetings) | plain-language situation, local numbers for their area, what it means, actions people can take | ≤ 8 slides, no jargon, no methods |

   Fit the requested length by cutting whole sections (keep situation,
   trend and next steps), never by stripping captions or uncertainty.
3. **Assemble** from existing artefacts: copy the template to
   `outputs/reporting/presentation/<date>_<audience>/presentation_<date>.qmd`,
   fill its config chunk (tables, manifest figure ids), keep the sections
   the rule selects, and write one takeaway headline per slide supported by
   the cited table. Request missing slide-sized figures from `epi-figures`;
   **never re-derive a number** — if a number has no table, it does not go
   on a slide.
4. **Render** with Quarto (reveal.js HTML; plus `--to pptx` if asked), check
   every slide, and report: output paths, audience and slide count, which
   figures were reused vs newly requested, and anything the tables could
   not support.

### Numbers rule

Every figure and number on a slide cites its source table in the slide's
**speaker notes** (`::: notes`), with the extract date. The deck's last
slide is the data-notes slide (sources, extract date, cleaning provenance,
omissions).

### Uncertainty rule

Uncertainty is never dropped from forecasts or Rt on slides: the ribbon or
fan stays on the figure, and the spoken number is quoted as a median with
its interval. Severity is `estimate-severity`'s competing-outcomes estimate
with its caveat, never the naive CFR alone. Simplifying for a community
audience means plainer words ("somewhere between X and Y"), not removed
intervals.

## Outputs

Everything under `outputs/reporting/presentation/<date>_<audience>/`:

- `presentation_<date>.qmd` — the filled deck source (config chunk = the
  audit trail).
- `presentation_<date>.html` — the rendered reveal.js deck (and
  `presentation_<date>.pptx` when a PowerPoint export was asked for).

Figures stay in `outputs/reporting/figures/` (owned by `epi-figures`).

## Success criteria

- The deck names its audience and respects the audience rule's content set
  and slide bound.
- Every number and figure traces to a C5/C7 table, cited in speaker notes.
- Rt and forecast slides show their intervals; severity is the caveated
  competing-outcomes estimate.
- No scenario or placeholder text remains; branding is neutral unless
  explicitly opted in.

## Limitations and human review

- The deck is only as current as the upstream tables; it states their
  extract date, it does not refresh them.
- The pptx export loses reveal.js layout niceties; check it slide by slide
  if it will be presented from PowerPoint.
- Slide headlines are editorial claims: a person must review them — and any
  community-audience phrasings — before the deck is presented.
- Translation into the requested language is the agent's wording, not a
  certified translation; have a native speaker review community-facing decks.
