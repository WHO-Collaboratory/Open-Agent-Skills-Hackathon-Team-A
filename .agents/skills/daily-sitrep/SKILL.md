---
name: daily-sitrep
description: "Assembles and renders a daily outbreak situation report (sitrep) PDF in R and Quarto/Typst from the project's descriptive count tables, modelling summaries, figure library and disease background, with minimal consistent graphics and neutral styling by default. Use when the user asks for a daily sitrep, a situation report, or an outbreak daily update."
compatibility: R
---

# Daily sitrep

Thin assembly: layout and narrative over numbers and figures that already
exist. The sitrep **reads** the C5 descriptive tables, C7 modelling
summaries, C8 figure library and C4 disease background — it never
re-aggregates the line list and never re-derives an estimate.

## Inputs

- **C5** tables under `outputs/descriptive/` (`time/`, `place/`, `person/`,
  `indicators/`) from `descriptive-aggregates` and `surveillance-indicators`.
- **C7** summaries under `outputs/modelling/` — at minimum
  `severity/` from `estimate-severity` for the headline CFR; `transmission/`,
  `incidence/`, `hospital/` when trend, forecast or capacity sections are
  wanted.
- **C8** figures: `outputs/reporting/figures/` + `figures_manifest.json`
  from `epi-figures`. Reuse manifest figures whose source fingerprints are
  current; request missing or stale ones **from `epi-figures`** rather than
  plotting here.
- **C4** background: `outputs/modelling/priors/disease_facts.md` from
  `outbreak-priors`, for the one-paragraph disease background if the report
  carries one.

## Tools and resources

- R + Quarto with the built-in **Typst** engine (no LaTeX). Find Quarto via
  `quarto` on PATH or `quarto::quarto_path()` — never an OS-specific
  hard-coded install path.
- `templates/sitrep.qmd` — the skeleton document, parameterised by a config
  chunk (copy it; don't write a report from scratch).
- `references/sitrep-spec.md` — the detailed layout and indicator
  definitions (title block, spacing, value boxes, tables, charts, footer,
  final checks).
- Styling comes from `epi-figures`' `references/style-guide.md` (palette,
  `theme_epi()`, typography, minimal-ink rules). **Branding is neutral by
  default**; organisation branding (logo, name) is opt-in via the config.
  The WHO emblem in `assets/` is reserved for official WHO products — see
  `assets/README.md` before using it.

## Instructions

1. **Collect and confirm the config** (one consolidated message): disease,
   area, sitrep number, reporting period and extract date; the **role
   mapping** — which C5/C7 table and columns feed each block (time series,
   place counts, age-sex, alerts, testing, contacts, response indicators,
   severity); the figure ids to use from the manifest; and the branding
   block (default neutral — only fill it on explicit opt-in).
2. **Check the inputs exist and are current.** If a required table is
   missing, stop and name the producing skill (`descriptive-aggregates`,
   `surveillance-indicators`, `estimate-severity`); if a figure is missing
   or its source fingerprint is stale, request it from `epi-figures`. Do not
   improvise replacements.
3. **Assemble**: copy `templates/sitrep.qmd` to
   `outputs/reporting/sitrep/<date>/sitrep_<date>.qmd`, fill the config
   chunk from step 1, and write the short takeaway sentences under each
   header (one or two per section, claims supported by the tables).
4. **Render** to PDF with Quarto/Typst from the report folder. Fix render
   errors until clean.
5. **Run the final checks** in `references/sitrep-spec.md` (fonts, colours,
   consistent numbers, page breaks) against the rendered PDF, then report:
   the output paths, which tables fed which blocks, figures reused vs newly
   requested, and every indicator that could not be filled.

### Severity rule (non-negotiable)

The headline CFR (value box and severity paragraph) is **`estimate-severity`'s
competing-outcomes estimate, with its caveat**, read from
`outputs/modelling/severity/`. Never present the naive CFR alone: it is
biased low during a growing outbreak. If no severity table exists, run or
request `estimate-severity` first, or omit the CFR box and say so in the
"Data notes and gaps" footer.

### Consistent-numbers rule

Every number in the report traces to a named C5/C7 table (the config's role
mapping is that trace). The same quantity shows the same value in the value
boxes, summary table and area tables; the same metric keeps the same colour
everywhere (style guide). Minimal graphics: only the figures the spec names,
all from the manifest.

## Outputs

Everything under `outputs/reporting/sitrep/<date>/`:

- `sitrep_<date>.qmd` — the filled document (config chunk = the audit trail).
- `sitrep_<date>.pdf` — the rendered report.
- `assets/` — the copied logo, only when branding was opted in.

Figures stay in `outputs/reporting/figures/` (owned by `epi-figures`); the
report references them, it does not copy or re-render them.

## Success criteria

- The PDF renders cleanly; title names the disease and place; no scenario
  or placeholder text remains.
- Every number traces to a configured table; value boxes, summary table and
  area tables agree.
- The CFR shown is the competing-outcomes estimate with its caveat.
- Case value boxes count confirmed cases only, with the note; branding is
  neutral unless explicitly opted in.
- The "Data notes and gaps" footer lists sources, extract date and every
  unfilled indicator.

## Limitations and human review

- The sitrep is only as current as its upstream tables: it reports their
  extract date, it does not refresh them.
- Typst needs the document font installed; the style guide's font stack
  falls back gracefully, but check the rendered PDF's fonts.
- Takeaway sentences are editorial: a person must review them, the severity
  caveat wording and any opted-in branding before the sitrep is circulated.
- Restricted emblems (e.g. WHO) may only appear on official products of that
  organisation; this skill asks, it cannot verify.
