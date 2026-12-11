---
name: epi-figures
description: "Generates styled, parameterised outbreak figures (epicurve, maps, age-sex pyramid, indicator trends, heatmaps, Rt ribbon, forecast fan, severity over time) from the project's descriptive count tables and modelling summaries, maintains the shared figure library and manifest, and owns the style guide every report, slide deck and dashboard inherits. Use when asked to make or plot an epicurve, a map, an age-sex pyramid, an outbreak figure or chart from the outbreak tables, or styled figures for a report, slide deck or dashboard."
compatibility: R
---

# Epi figures — the figure library and style layer

Render every figure a reporting product needs from the project's **tables,
never the line list**, into one shared, incrementally updated figure library
(contract C8). `daily-sitrep`, `outbreak-presentation` and
`outbreak-dashboard` consume this library instead of plotting for themselves.

## Inputs

- **C5 descriptive tables** under `outputs/descriptive/` (`time/`, `place/`,
  `person/`, `indicators/`), produced by `descriptive-aggregates` and
  `surveillance-indicators` — the only source for counts, rates and
  performance indicators.
- **C7 modelling summaries** under `outputs/modelling/` (`transmission/`,
  `incidence/`, `intervention/`, `severity/`, `hospital/`) — the only source
  for Rt, forecasts, severity and burden estimates.
- Map figures also read the join-checked GeoJSON that `descriptive-aggregates`
  writes alongside its place tables.
- **Never** read `data-scenario-*/` data directly, re-aggregate counts, or
  re-derive an estimate. If a needed table is missing, stop and name the
  producing skill (`descriptive-aggregates`, `surveillance-indicators`,
  `model-transmission`, `project-incidence`, `intervention-impact`,
  `estimate-severity`, `hospital-burden`) instead of improvising.

## Tools and resources

- R: `ggplot2`, `dplyr`, `readr`, `jsonlite`; `sf` for maps; `ragg`/`svglite`
  for rendering; `ggiraph` (or `plotly`) for interactive variants;
  `digest` for fingerprints.
- `references/style-guide.md` — **the single styling source for all
  reporting products**: palette, semantic colour assignments, typography,
  `theme_epi()`, minimal-ink rules, accessibility, static/interactive
  variants, sizing, and the neutral-by-default branding rule.
- `templates/make_figure.R` — the dispatch skeleton (figure type → function),
  `theme_epi()`, and the manifest/reuse machinery. Copy it to
  `scripts/reporting/make_figure.R` and adapt the CONFIGURATION block and
  TODO markers; do not rebuild the plumbing.

## Figure types and parameters

| type | source | key parameters |
|---|---|---|
| `epicurve` | C5 time | date variable, grouping variable, time interval |
| `map_point` / `map_choropleth` / `map_attack_rate` | C5 place + GeoJSON | area variable, value/indicator, join column |
| `pyramid` | C5 person | age variable, sex variable |
| `indicator_time` | C5 indicators | indicator type, date variable, interval |
| `matrix` | C5 | x/y variables, value variable |
| `rt_ribbon` | C7 transmission | date, median, interval columns |
| `forecast_fan` | C7 incidence | date, interval columns, forecast start |
| `severity_time` | C7 severity | estimator, date, interval columns |

Every figure spec states: entity/table, date variable, grouping variable,
time interval and indicator type (where applicable), plus a takeaway title,
a caption naming the source and extract date, and a sizing target
(`page`, `page_half`, `slide`, `dashboard`).

## Instructions

1. **Collect the figure specs as a config** (one consolidated confirmation):
   for each requested figure, its stable `id`, type, source table path and
   parameters. Resolve ambiguity by listing the available C5/C7 tables, not
   by guessing. Branding is **neutral by default**; fill the branding block
   only if the user opts in (see the style guide's restriction rules).
2. **Check the manifest before rendering.** Read
   `outputs/reporting/figures/figures_manifest.json`; a figure whose
   parameters and source-table SHA-256 fingerprint are unchanged is
   **reused, not re-rendered** — report it as reused.
3. **Render** the remaining specs with the adapted `make_figure.R`, run from
   the project root. Fix errors until it runs cleanly.
4. **Update the manifest**: every rendered figure gets an entry with `id`,
   `type`, `parameters`, source table path(s), `source_sha256`, `caption`,
   `file` and `created`. Never leave a file in the figure folder that the
   manifest does not describe.
5. **Verify and report**: re-read the manifest, confirm every listed file
   exists, and reply with the figures rendered vs reused and their paths.

## Outputs

Everything under `outputs/reporting/figures/`:

- `<id>.png` per figure (plus `<id>.html` for interactive variants).
- `figures_manifest.json` — the C8 manifest consumed by `daily-sitrep`,
  `outbreak-presentation` and `outbreak-dashboard`.
- The adapted script at `scripts/reporting/make_figure.R`.

## Success criteria

- Every figure in the folder has a manifest entry whose `file` exists and
  whose `source` is a C5/C7 table path.
- Re-running with unchanged tables and parameters re-renders nothing.
- Every figure follows the style guide: `theme_epi()`, semantic colours
  (confirmed = primary, suspected = orange, deaths = red family), stated
  date type on epicurves, uncertainty ribbons never dropped.
- No figure was computed from the line list or from numbers not present in a
  named table.

## Limitations and human review

- Figure quality is bounded by the upstream tables: this skill does not
  validate counts or estimates, only draws them.
- Maps need `sf` (GDAL/GEOS/PROJ system libraries); if it will not install,
  produce the non-map figures and say the maps were skipped.
- The incomplete-recent-period shading on epicurves needs a delay estimate
  from `estimate-delays`; without one, state that the recent period is
  unshaded and why.
- A person should review takeaway titles (they are editorial claims) and any
  opt-in branding before a product built on these figures is circulated.
