# Daily situation report — scenario B

Daily sitrep produced by the `daily-sitrep` skill for the influenza A(H5N12)
outbreak in Kirmi City (data to 2026-04-28, extract morning 2026-04-29).

Regenerate from the repository root with:

```
/Applications/Positron.app/Contents/Resources/app/quarto/bin/quarto render \
  scripts/reporting/daily_sitrep.qmd --output-dir ../../outputs/reporting/sitrep
```

(Any Quarto >= 1.4 with the Typst engine works; R packages: tidyverse, readxl,
sf, ragg, gridExtra. The knitr device is `ragg_png` because the system cairo
library is unavailable.)

## Path mapping (project-layout override)

The skill writes the `.qmd` and renders next to it by default; per the
project layout, paths map as follows (file names are the skill's own):

| Skill default location | Actual location |
|---|---|
| `daily_sitrep.qmd` (working dir) | `scripts/reporting/daily_sitrep.qmd` |
| `daily_sitrep.pdf` (next to the `.qmd`) | `outputs/reporting/sitrep/daily_sitrep.pdf` |
| figure assets (`daily_sitrep_files/`) | `outputs/reporting/sitrep/daily_sitrep_files/` |

## Branding override

The report uses **neutral taskforce branding** ("Kirmi City Influenza
A(H5N12) Taskforce — Daily Situation Report"), not WHO branding: the skill's
WHO logo asset is deliberately **not** used and no WHO name or brand colours
appear, so the report does not imply WHO authorship. The skill's minimal,
consistent graphic style (shared ggplot theme, fixed metric colours:
confirmed = teal-blue `#1F5C77`, suspected = amber `#E8A33D`, deaths = red
family) is kept.

## Inputs

Cleaned, anonymised workbook `data-scenario-B/processed/outbreak_data_2026-04-29_clean_anon.xlsx`
(linelist, alerts, contacts sheets), boundary files in `data-scenario-B/raw/`,
descriptive outputs in `outputs/descriptive/` and model outputs in
`outputs/modelling/` (nowcast, transmission, forecast, severity, sero,
hospital, intervention).
