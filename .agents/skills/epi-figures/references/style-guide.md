# Style guide for all reporting products

The single styling source for every figure, table, map, report, slide deck
and dashboard this library produces. `epi-figures` implements it
(`templates/make_figure.R`); `daily-sitrep`, `outbreak-presentation` and
`outbreak-dashboard` inherit it. Change styling here, nowhere else.

## Branding: neutral by default

Every product renders **unbranded** unless the user opts in. No logo, no
organisation name, no organisation-specific colour language in defaults.
Branding enters only through the config block every reporting skill collects:

```r
branding <- list(
  organisation = NULL,   # e.g. "WHO", "Ministry of Health" — NULL = neutral
  logo_path    = NULL,   # absolute or project-relative path to a logo file
  logo_width   = "3.5cm",
  primary      = NULL,   # override pal$primary with a brand colour (hex)
  font         = NULL    # override the default font stack
)
```

Rules:

- Render the logo and organisation name only when the user supplies them and
  confirms the product is issued by that organisation. Never download a logo.
- Some emblems are legally restricted (the WHO emblem is reserved for
  official WHO products). If a restricted logo is requested, state the
  restriction and require explicit confirmation that the product is official.
- A brand `primary` colour replaces `pal$primary` everywhere at once (headers,
  rules, main series); nothing else changes, so the minimal-ink rules and
  semantic colour assignments below survive rebranding.

## Palette

Colour-blind safe when used as below. Define once, reuse everywhere.

```r
pal <- list(
  primary    = "#0072B2",  # headers, rules, main series (confirmed cases)
  dark       = "#1A2E4A",  # strong text accent, highest sequential stop
  light      = "#9BCDEE",  # secondary series (e.g. the "not done" remainder)
  text       = "#000000",
  text_weak  = "#595959",  # axis text and titles
  grid       = "#CCCCCC",  # ticks and gridlines
  bg_card    = "#F7F7F7",  # value-box / card background
  na         = "#B2B2B2",  # missing data (e.g. map areas with no data)
  accent     = "#E6A817"   # use sparingly, one highlight per page
)
# Categorical, in assignment order (first = confirmed, second = suspected, ...):
pal_cat <- c("#0072B2", "#E69F00", "#6363C0", "#D55E00", "#009E73", "#CC79A7")
# Sequential, for counts and attack rates on maps
pal_seq <- c("#D7E6F3", "#75B6D6", "#0582BB", "#1A2E4A")
# Deaths and severity (complementary sequential)
pal_red <- c("#F5DBD9", "#F8908B", "#DA484A", "#A00016")
# Diverging, for percent change (centre = no change)
pal_div <- c("#A00016", "#D9777D", "#D6DAE5", "#53ABD0", "#1A2E4A")
```

### Semantic colour assignments (never vary across products)

- **Confirmed cases** are always `pal$primary`. **Suspected cases** are
  always the categorical orange (`pal_cat[2]`). **Deaths** are always in the
  red family (`pal_red`).
- In every stacked "done / not done" bar (alerts validated, tests positive,
  contacts followed up), the "done" part is `pal$primary` at the bottom and
  the remainder is `pal$light` on top.
- Show the same metric in the same colour in every chart, map, table and
  value box within a product, and across products of the same run.
- `pal$na` grey marks missing data everywhere (map areas with no data,
  "(missing)" bars).

### Accessibility

- Never use colour as the only way to tell values apart — pair colour with a
  label, position or symbol. Never rely on red/green contrast.
- Text on coloured fills must reach at least 4.5:1 contrast: white text on
  `primary`/`dark`, black text on light fills.
- The categorical and sequential ramps above are safe for the common
  dichromacies at up to six classes; do not extend them with ad-hoc hues.

## Typography

- **Sans serif everywhere**: body, headers, value boxes, tables, figure text,
  captions, footnotes. Default stack: whatever of "Source Sans 3",
  "Noto Sans", "Arial", "Helvetica" is installed (check with
  `systemfonts::system_fonts()`); a branding `font` override wins.
- In ggplot, set `base_family` to the document font and render with `ragg`
  or `svglite` so the font embeds correctly.
- In tables, set the font explicitly (`gt::opt_table_font()`, or
  `kableExtra::kable_styling(font_size = 8)` plus the document font).
- Right-align numbers; thousands separators (`1,234`); percentages with 0
  decimal places (1 if below 10%); "–" for not applicable, "n/a" for missing.

## theme_epi(): the shared ggplot theme

```r
theme_epi <- function(base_size = 8.5, base_family = "") {
  ggplot2::theme_minimal(base_size = base_size, base_family = base_family) +
    ggplot2::theme(
      plot.title.position = "plot",
      plot.title    = ggplot2::element_text(size = ggplot2::rel(1.1),
                                            face = "bold", colour = pal$text),
      plot.subtitle = ggplot2::element_text(colour = pal$text_weak),
      axis.title    = ggplot2::element_text(size = ggplot2::rel(0.95),
                                            colour = pal$text_weak),
      axis.text     = ggplot2::element_text(colour = pal$text_weak),
      panel.grid.major.x = ggplot2::element_blank(),
      panel.grid.minor   = ggplot2::element_blank(),
      panel.grid.major.y = ggplot2::element_line(colour = pal$grid,
                                                 linewidth = 0.25),
      strip.text    = ggplot2::element_text(face = "bold", hjust = 0),
      legend.position = "top", legend.justification = "left",
      legend.title  = ggplot2::element_blank(),
      plot.caption  = ggplot2::element_text(colour = pal$text_weak,
                                            hjust = 0, size = ggplot2::rel(0.85)),
      plot.margin   = ggplot2::margin(2, 4, 2, 2)
    )
}
```

Every static figure uses `theme_epi()`; per-figure theme tweaks are limited
to element removal (e.g. dropping axes on maps), never new decoration.

## Minimal-ink rules (every figure)

- **Remove clutter.** No chart borders, no background fill, no vertical
  gridlines, no 3D effects or shadows. One light horizontal grid.
- **Name axes consistently**, sentence case with units: "Date of symptom
  onset" or "Date of report" (every epicurve must say which date it uses);
  "Number of cases", "Number of contacts", "Age group (years)". Same wording
  for the same quantity everywhere.
- **Format dates the same way on every time axis**: same date range, same
  breaks (weekly, `%d %b` labels) across figures of one product. Bars are
  per-interval; add a rolling-average line only if it helps.
- **Prefer direct labels** to legends when there are four or fewer series;
  drop the legend when the title already names the series.
- **Titles state the takeaway** ("Confirmed cases fell for the third
  consecutive day"), not the chart type. Data source and extract date go in
  the caption.
- **Shade the incomplete recent period** on onset epicurves (the onset-to-
  report delay window, from the delay tables when available) in light grey,
  labelled "Data may be incomplete".
- **Uncertainty is never dropped**: Rt ribbons and forecast fans always show
  their credible intervals; a central line alone is not an acceptable render.
- **Maps**: one consistent style — same projection, white outlines
  (0.2 linewidth), `pal$na` for no-data areas, binned legends with meaningful
  breaks, no axes/graticule/north arrow unless needed. Label areas directly
  when there are fewer than about 15.
- **Facets** share a y-axis unless scales differ by more than 10×; at most
  three panels per row.
- **Stacked, never dodged**, for "done / not done" time series (alerts
  validated, test positivity, contact follow-up), with the percentage
  labelled above the bars or in a thin panel underneath.

## Static and interactive variants

- **Static (default)**: ggplot2 + `theme_epi()`, written as PNG (300 dpi)
  and, where the consumer supports it, SVG.
- **Interactive** (dashboards, HTML reports): build the same ggplot and wrap
  it — `ggiraph::girafe()` (preferred: keeps the theme and fonts) or
  `plotly::ggplotly()`. Tooltips carry the exact values and the source-table
  name. Palette, semantic assignments and axis wording are identical to the
  static variant; interactivity adds information, never replaces labels.
- Dashboards whose framework draws its own charts (e.g. epishiny modules)
  apply what the framework exposes: `pal`-based palettes, the count/NA
  labels, and the typography via the page theme (`bslib::bs_theme()`).

## Figure sizing

| Target | Width × height (in) | dpi | Base font (pt) | Notes |
|---|---|---|---|---|
| `page` full-width | 7 × 3.2 | 300 | 8.5 | A4 report body |
| `page` half-width | 3.4 × 2.8 | 300 | 8.5 | side-by-side pairs |
| `slide` | 9 × 4.5 | 300 | 14 | 16:9 deck, text readable from the back |
| `dashboard` | container-sized | — | 11 | interactive HTML widget |

Figures in the same row share a height; no figure rescales its own text —
set `base_size` per target, never stretch a rendered image.
