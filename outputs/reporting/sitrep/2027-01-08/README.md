# Daily situation report — 8 January 2027

| file | what it is |
| --- | --- |
| `sitrep_2027-01-08.pdf` | the rendered report (6 pages, A4, Typst) |

**Path mapping (project-organisation rule 1).** The `daily-sitrep` skill names
`outputs/reporting/sitrep/<date>/sitrep_<date>.qmd` for the source document;
`project-organisation` puts all code — `.qmd` included — under `scripts/`, so
the source lives at **`scripts/reporting/sitrep_2027-01-08.qmd`** and only the
rendered PDF is written here. The file name is unchanged.

**Rendering.** From the project root:

```bash
quarto render scripts/reporting/sitrep_2027-01-08.qmd
mv scripts/reporting/sitrep_2027-01-08.pdf outputs/reporting/sitrep/2027-01-08/
```

`_quarto.yml` at the repository root exists only so that the repository root is
the Quarto/Typst sandbox root: without it Typst refuses to read the figures in
`outputs/reporting/figures/` from a document in `scripts/reporting/`.

**Branding.** Neutral — no organisation name, no logo (explicitly requested).

**Inputs.** C5 count tables (`outputs/descriptive/`), C7 modelling summaries
(`outputs/modelling/`) and the C8 figure library
(`outputs/reporting/figures/figures_manifest.json`). The report reads those
tables; it never reads the line list and never re-renders a figure. The config
chunk at the top of the `.qmd` is the full role mapping (which table feeds
which block) and is the audit trail for every number.
