---
name: daily-sitrep
description: >
  Produce a daily situation report (sitrep) PDF for an outbreak from line-list,
  lab, alert and contact data, in R and Quarto, styled to WHO branding with
  minimal, consistent graphics. Use when the user asks for a daily sitrep,
  situation report, or outbreak daily update. Reports by place at every
  administrative level the data hold (admin 1, 2, 3), with tables written for
  senior decision makers.
---

# Outbreak sitrep

Produce the report in Quarto and render it to PDF. Use R.

Under each main header, write one or two sentences on the main takeaways.

## Title and header

- Make the title specific: **pathogen/disease, place, and report type**. For
  example: "Kentrovirus disease outbreak, Ante District: daily situation
  report".
- Use a subtitle for the reporting period and data extract date, plus the
  sitrep number if one is known. For example: "Sitrep no. 12 · data to
  23:59 on 8 January 2027".
- Never put the file name, the script name or "Untitled" in the title.
- Put the **WHO logo** at the top left of page 1, in line with the title block,
  about 3.5 cm wide. Use the official logo shipped with this skill at
  `.agents/skills/daily-sitrep/assets/who-logo.jpg`. Don't replace, recolour,
  crop or stretch it, and never download a logo from a third-party site. The
  WHO emblem is reserved for official WHO products. If the file is missing,
  render without the logo and tell the user to restore it.
- Leave **no large gap** between the document title block and the first
  content on page 1: the value boxes start just below the subtitle (a small
  `#v(0.3em)` only). Don't use a title page, a page break before the first
  section, or Quarto's default large title margins. This tight spacing
  applies **only** to the title block → first figure/value boxes. Everywhere
  else the page needs breathing room (see "Spacing and page breaks").

## Rendering and layout

Render with Quarto's built-in **Typst** engine (`format: typst`). It needs no
LaTeX, gives clean sans-serif typography, and makes tight layouts easy:

```yaml
---
# No `title:`/`subtitle:` here: the default Quarto title block is centred
# and leaves a large gap. Build the title block yourself (below).
format:
  typst:
    papersize: a4
    margin: {x: 1.6cm, y: 1.4cm}
    fontsize: 9.5pt
    mainfont: "Arial"        # or "Noto Sans" / "Source Sans 3" if installed
    fig-width: 7
    fig-height: 3.2
    fig-dpi: 300
    include-in-header:
      text: |
        #set block(spacing: 1em)
        #set par(spacing: 0.9em, leading: 0.6em)
        #show figure: set block(above: 1em, below: 1.2em)
        #show heading: set text(fill: rgb("#008DC9"), size: 11pt)
        #show heading: it => block(above: 1.8em, below: 0.8em, width: 100%,
          sticky: true,
          stroke: (bottom: 0.5pt + rgb("#008DC9")), inset: (bottom: 3pt), it.body)
execute: {echo: false, warning: false, message: false}
---
```

Make the first thing in the body a raw Typst title block, with the logo on
the left and the title and subtitle left-aligned beside it. Don't put the
image in `include-in-header`, because it renders on a page of its own. Build
the strings in R if they are dynamic (`` `r title` ``).

````markdown
```{=typst}
#grid(columns: (3.5cm, 1fr), column-gutter: 0.6cm, align: horizon,
  image("assets/who-logo.jpg", width: 3.5cm),
  [#text(size: 15pt, weight: "bold", fill: rgb("#0F2D5B"))[Kentrovirus disease outbreak, Ante District] \
   #text(size: 10pt, fill: rgb("#595959"))[Daily situation report no. 12 · data to 23:59, 8 January 2027]])
#v(0.3em)
```
````

Typst can't read files outside the project folder, so in the setup chunk copy
the logo next to the `.qmd` (into `outputs/<report>/assets/`) so that the
relative path resolves. Build the source path from the project root rather
than a fragile relative path:

```r
logo_src <- file.path(here::here(), ".agents/skills/daily-sitrep/assets/who-logo.jpg")
has_logo <- file.exists(logo_src)
if (has_logo) {
  dir.create("assets", showWarnings = FALSE)
  file.copy(logo_src, "assets/who-logo.jpg", overwrite = TRUE)
}
```

Emit the grid with the image only when `has_logo` is `TRUE`; otherwise emit
the title and subtitle alone. Set the PDF metadata title with
`#set document(title: "...")` in the header include.

Locate Quarto with `quarto` on PATH or the RStudio bundle
(`C:/Program Files/RStudio/resources/app/bin/quarto/bin/quarto.exe`).

### Spacing and page breaks

The report must be compact but **not squished**. Only the title block sits
tight against the first content; every other element gets clear space.

- **Between sections:** about 1.8em above each header and 0.8em below it
  (set in the header include above), so sections are visibly separated.
- **Between text and graphics:** about 1em above and 1.2em below every
  figure, table and value-box row. Never let a caption, paragraph or the
  next header touch a figure. Add `#v(0.6em)` in a raw Typst block if a
  layout grid (side-by-side figures) needs extra separation.
- **Between paragraphs and bullets:** normal paragraph spacing (~0.9em);
  don't shrink `par` or `block` spacing below this to squeeze content onto a
  page. If content doesn't fit, shorten text or reduce figure height instead.
- Put the value boxes in a single row across the page width.
- Place small figures side by side (for example, the epicurve with the
  takeaway text, or two maps per row) rather than stacking them full-width
  with empty margins, leaving a ~0.6cm gutter between them.
- **Page breaks at sensible places:**
  - Break only between sections, never inside a section, between a header
    and its content, or between a figure and its caption. `sticky: true` on
    headers keeps each header with what follows it.
  - If a section (header + figure/table) won't fit in the remaining space,
    start it on the next page with `{{< pagebreak >}}` rather than splitting
    it. Wrap a figure with its short text in `#block(breakable: false)[...]`
    when they must stay together.
  - Avoid leaving more than about a third of a page empty; if a break would,
    reorder sections or adjust figure heights first.
  - Don't let a long table start in the last few lines of a page; break
    before it. Repeat table header rows if a table does span pages.
  - Check the rendered PDF page by page and move breaks that fall badly.
- Don't number sections. Use short headers in WHO blue with a thin rule
  underneath.

## Typography

- Use **sans serif everywhere**: body, headers, value boxes, tables, figure
  text, captions and footnotes. Prefer Arial (WHO house font). Use Noto Sans
  or Source Sans 3 if Arial is unavailable. Check with
  `systemfonts::system_fonts()`.
- In ggplot, set `base_family` to the same font, and render with `ragg` or
  `svglite` devices so the font embeds correctly.
- In tables, set the font explicitly: `kableExtra::kable_styling(font_size = 8)`
  plus the document font, or `gt::opt_table_font()`. Typst tables inherit
  `mainfont`, so don't override it with a serif or monospace font.
- Right-align numbers and use thousands separators (`1,234`). Show
  percentages with 0 decimal places (1 if below 10%). Use "–" for not
  applicable and "n/a" for missing.

## Colour palette

Use the WHO Global Health Observatory data-visualisation palette. It is
colour-blind safe when used as below. Define it once in the setup chunk and
reuse it for every figure, table and map.

```r
who <- list(
  blue       = "#008DC9",  # WHO brand: headers, rules, main series
  navy       = "#0F2D5B",  # strong text accent, highest sequential stop
  blue_light = "#90D3FB",  # secondary series (e.g. contacts listed)
  text       = "#000000",
  text_weak  = "#595959",  # axis text and titles
  grid       = "#CCCCCC",  # ticks and gridlines
  bg_card    = "#F7F7F7",  # value-box background
  na         = "#B2B2B2",  # missing data (e.g. map areas with no data)
  accent     = "#FFCB01"   # use sparingly, one highlight per page
)
# Categorical (in this order): confirmed, suspected, probable, ... ; "other" = grey
who_cat <- c("#008DC9", "#F4A81D", "#6363C0", "#F26829", "#40BF73", "#BD53BD")
# Sequential, for counts and attack rates on maps
who_seq <- c("#D7E6F3", "#75B6D6", "#0582BB", "#0F2D5B")
# Deaths and severity (complementary sequential)
who_red <- c("#F5DBD9", "#F8908B", "#DA484A", "#A00016")
# Diverging, for percent change (centre = no change)
who_div <- c("#A00016", "#D9777D", "#D6DAE5", "#53ABD0", "#0F2D5B")
```

Apply the colours consistently:

- **Confirmed cases** are always WHO blue. **Suspected cases** are always
  orange `#F4A81D`. **Deaths** are always in the red family. In every stacked
  "done / not done" bar (alerts validated, tests positive, contacts followed),
  the "done" part is WHO blue at the bottom and the remainder is light on top.
- Show the same metric in the same colour in every chart, map and value box.
- Never use red/green as the only way to tell values apart. Pair colour with
  a label, position or symbol.
- Text on coloured fills must reach at least 4.5:1 contrast. Use white text on
  blue or navy, and black text on light fills.
- In tables, colour a percent-change cell with `who_div` only when the change
  matters. Keep everything else black on white with light grey row rules.

## Graphics principles

Build every figure from one shared theme so that axes, sizes and spacing
match across the report:

```r
theme_sitrep <- function(base_size = 8.5, base_family = "Arial") {
  theme_minimal(base_size = base_size, base_family = base_family) +
    theme(
      plot.title.position = "plot",
      plot.title    = element_text(size = rel(1.1), face = "bold", colour = who$text),
      plot.subtitle = element_text(colour = who$text_weak),
      axis.title    = element_text(size = rel(0.95), colour = who$text_weak),
      axis.text     = element_text(colour = who$text_weak),
      panel.grid.major.x = element_blank(),
      panel.grid.minor   = element_blank(),
      panel.grid.major.y = element_line(colour = who$grid, linewidth = 0.25),
      strip.text    = element_text(face = "bold", hjust = 0),
      legend.position = "top", legend.justification = "left",
      legend.title  = element_blank(),
      plot.caption  = element_text(colour = who$text_weak, hjust = 0, size = rel(0.85)),
      plot.margin   = margin(2, 4, 2, 2)
    )
}
theme_set(theme_sitrep())
```

Follow these rules for every figure:

- **Remove clutter.** Use no chart borders, no background fill, no vertical
  gridlines, and no 3D effects or shadows. Leave one light horizontal grid.
- **Name axes consistently** in sentence case with units:
  - "Date of symptom onset" or "Date of report". State which one you use,
    because epicurves must say which date they use.
  - "Number of cases", "Number of contacts", "Age group (years)".
  - Use the same wording for the same quantity everywhere.
- **Format dates the same way on every time axis.** Use the same date range
  and the same breaks, weekly with `%d %b` labels. Bars are daily; add a
  7-day rolling average line only if it helps.
- **Size figures consistently.** Use the same width for full-width figures
  and the same height for figures in the same row. Use the same base font
  size everywhere; don't let a figure rescale its text.
- **Prefer direct labels** to legends wherever there are four or fewer
  series. Drop the legend when the title already names the series.
- **Write titles that state the takeaway.** For example: "Confirmed cases
  fell for the third consecutive day". Put the data source and extract date
  in the caption.
- **Shade the most recent days** (onset to report delay, usually 3 to 7 days)
  in light grey on onset epicurves. Label the shading "Data may be
  incomplete".
- **Style maps the same way.** Use the same projection, outline colour
  (white, 0.2 linewidth), `na` grey for no data, binned legends with
  meaningful breaks, and no axes, graticule or north arrow unless needed.
  Label areas directly when there are fewer than about 15.
- **Facets** share a y-axis unless the scales differ by more than 10 times.
  Put no more than three panels per row.

## Value boxes

Open with indicator callouts, in a single row of equal-width cards on the
`bg_card` background. Each card shows a large number in navy, a short label,
and the 24-hour change in small text where it makes sense:

- Total cases
- New cases (last 24 hr)
- Total deaths
- New deaths
- CFR (all time)

**Case counts are confirmed cases only.** Never add suspected or probable
cases into the total or new case counts. Under each case card, write
"Confirmed cases only" in small grey text (`text_weak`, about 7 pt). Use the
same definition for deaths and CFR (deaths among confirmed cases ÷ confirmed
cases) and note that on the CFR card. Suspected cases appear in the
situation summary table instead.

## Geographic levels (admin 1, 2, 3)

Report each place at the level a decision maker acts on. Before writing any
place section, work out which administrative levels the data hold.

**1. Detect the levels.** Look in the line list and the other tables for
place columns, and in the boundary files for nested areas:

| Level | Typical column names |
| --- | --- |
| Admin 1 | region, province, state, governorate |
| Admin 2 | district, county, health zone, department |
| Admin 3 | sub-county, ward, commune, health area, chiefdom |

The boundary files may be one GeoJSON per level, or a single file whose
features carry a parent column (for example a ward with its `health_zone`).
Build a lookup table from area to parent to grandparent, using the boundary
file when there is one. Then check that every place in the line list
appears in it. Report the unmatched places in "Data notes and gaps"; don't
drop them silently. Find the population for each level from the boundary
file or a population table, and sum it up the hierarchy if only the finest
level has one.

**2. Name the levels in the data's own words.** In headings, tables and
captions, write "health zone" or "ward", never "admin 2". Treat the top
level with **two or more areas** as the reporting level. Skip any level
that has only one area, for example a single province covering the whole
outbreak.

**3. Use each level for a particular job:**

| Content | Level |
| --- | --- |
| Value boxes, situation summary | Whole outbreak |
| Faceted epicurves, the two regional tables | Top reporting level |
| Maps, "Areas to watch" table, affected-area and days-since-last-case indicators | Finest level with data |
| Contact-tracing table | Finest level the contact data hold |
| Full table at every level below the top | Annex at the end of the report |

Go down a level in the main body (not only in the annex) when it changes
the picture:

- the top level has fewer than three areas
- one top-level area holds more than half of the last 7 days' cases
- the user asks for it

Do it in one of two ways:

- **Group the finest-level rows under their parent.** Give each parent a
  bold subtotal row, and keep the rows sorted within each parent.
- **Show the top 10 areas by priority.** Add an "Other N areas" row and a
  total row, and keep the full list in the annex.

**4. Handle small numbers at fine levels:**

- Don't show a percent change when the previous week had fewer than 10
  events. Show the absolute change ("+3") instead, or "new" if the
  previous week had none.
- Don't show an attack rate for a population under 1,000; show "–".
- Flag areas whose first confirmed case came in the last 7 days as "new".

**5. If a level is only partly available**, use what there is and say what
is missing in "Data notes and gaps". If the data hold a level but there is
no boundary file for it, give tables but no map. If only one level is
available, say so.

## Tables for decision makers

Senior readers scan a table to answer one question: where is it getting
worse, and is the response keeping up? Build every table for that.

- **Give every table one question and a takeaway title**, like the figures
  ("Ostan and Renna doubled their cases in a week"). Put the definitions in a
  one-line note under the table.
- **Never put a number and a percentage in the same cell** ("970 (88%)").
  Pick the figure that drives the decision:
  - Use counts for burden: cases, deaths, contacts listed.
  - Use percentages for performance: % validated, % positive, % followed
    up.
  - If both are needed, give each its own column with a short header that
    names the denominator ("% of listed").
- **Show change as a symbol plus a number**: "▲ 93%", "▼ 12%", "● 0%". Add
  the `who_div` fill only when the change is 25% or more. Follow the
  small-number rules above. Write "▲ 12 (from 1)" instead of "+1200%".
- **Draw performance percentages as inline bars.** Draw a short bar
  (0–100%, in WHO blue) with the value beside it. If a target exists, put it
  in the header ("% followed up, target ≥ 90%"), and mark rows below target
  with a symbol as well as colour.
- **Keep to 7 columns or fewer in the main body.** Drop "Today" columns from
  place tables, because daily counts are too noisy at that level. Move
  extra metrics and full area lists to the annex.
- **Sort rows by priority, not alphabetically**: by last-7-day cases, attack
  rate or growth, and state the sort in the note. Put the total row
  directly under the header, bold on a `bg_card` fill, so the overall
  figure is read first.
- **Keep the main body to about 12 rows.** Show the top 10 rows plus an
  "Other N areas" row. Never split a main-body table across pages.
- **Keep the style plain**: font size 8 pt or more, numbers right-aligned,
  text left-aligned, a two-level header for grouped metrics, and light grey
  rules only.

Helpers for Typst tables, which you can emit from R as raw Typst cells:

```r
fp <- function(p) ifelse(p < 0.1 & p > 0, sprintf("%.1f%%", 100 * p), sprintf("%.0f%%", 100 * p))
# Change cell: symbol + number; absolute change when the baseline is small
chg_cell <- function(now, before, min_base = 10) {
  if (before == 0 && now == 0) return("–")
  if (before == 0) return("new")
  if (before < min_base) return(sprintf("%s %d (from %d)",
                                        ifelse(now >= before, "▲", "▼"), abs(now - before), before))
  p <- (now - before) / before
  sprintf("%s %s", ifelse(p > 0.005, "▲", ifelse(p < -0.005, "▼", "●")), fp(abs(p)))
}
# Percentage with an inline bar (p in 0–1)
pct_bar <- function(p, width_cm = 1.4, col = "#008DC9") {
  sprintf('[#box(width: %.2fcm, height: 5pt, fill: rgb("%s")) #box(width: %.2fcm, height: 5pt, fill: rgb("#E6E6E6")) #h(3pt) %s]',
          width_cm * p, col, width_cm * (1 - p), fp(p))
}
```

Check that the font has the ▲▼● glyphs (Arial and Noto Sans do).

## Situation summary

Use this row and column order:

|  | Today | Last 7 days | Percent change over previous week | Total |
| --- | --- | --- | --- | --- |
| Alerts |  |  |  |  |
| Samples tested |  |  |  |  |
| Suspected cases |  |  |  |  |
| Confirmed cases |  |  |  |  |
| Deaths |  |  |  |  |

Show the change column with `chg_cell()` (a symbol and a %). Fill the cell
only for case and death rows where the change is 25% or more.

## Alert validation and testing

Plot two separate stacked bar charts over time, side by side, with the same
date axis as the epicurves:

- **Alerts validated:** each day's bar is the number of alerts, stacked as
  validated (WHO blue) on the bottom and not validated (`blue_light`) on top.
  Label the % validated above each bar, or as a thin line in a small panel
  underneath if the labels would crowd. Title it with the takeaway, for
  example: "82% of alerts validated in the last 7 days".
- **Test positivity:** each day's bar is the number of samples tested,
  stacked as positive (WHO blue) on the bottom and negative (`grid` grey) on
  top. Label the % positive the same way.

Use weekly bars instead of daily bars if the daily counts are too small to
read. Don't use a secondary y-axis.

## Epicurves

Plot an epicurve of confirmed cases and, if available, suspected cases,
stacked and using the palette above.

Then plot epicurves faceted by the top reporting level (see "Geographic
levels"), with the overall chart behind in light grey (gghighlight style).
Put no more than three panels per row and no more than nine panels in all.
If there are more areas, show the eight with the most cases in the last 14
days and group the rest as "Other areas". Use fortnightly axis breaks in
facets if weekly labels overlap.

## Regional distribution

Name this section after the reporting level, for example "Distribution by
health zone".

**Tables**

Use two tables at the top reporting level, following "Tables for decision
makers". Put the total row first and sort the area rows by last-7-day
confirmed cases.

1. **Cases and deaths.** The question is where transmission is growing.

   | Column | Content |
   | --- | --- |
   | Area | Name, with "new" if its first case was in the last 7 days |
   | Confirmed, last 7 days | Count |
   | Change vs previous week | Symbol and %, or the absolute change |
   | Attack rate, last 7 days | Per 100,000 (omit if there is no population) |
   | Confirmed, total | Count |
   | Deaths, last 7 days | Count |
   | Deaths, total | Count |

2. **Surveillance and testing.** The question is whether detection is
   keeping up.

   | Column | Content |
   | --- | --- |
   | Area | Name |
   | Alerts, last 7 days | Count |
   | Change vs previous week | Symbol and % |
   | % validated, last 7 days | Inline bar |
   | Samples tested, last 7 days | Count |
   | % positive, last 7 days | Inline bar, with a ▲ marker if above 10% (or the programme's threshold) |
   | Suspected awaiting test | Count |

Then add **"Areas to watch"** at the finest level with data. It is a ranked
table of the 10 areas with the highest last-7-day attack rate or the
fastest growth. Give each area's name with its parent ("Feka, Lifelo"),
cases in the last 7 days, change, attack rate and days since first case,
and flag new areas. If the finest level is the top reporting level, merge
this table into table 1 instead of repeating it.

Put the full tables at every finer level in an **annex** at the end of the
report. Group the rows by parent, with parent subtotals.

**Maps**

Draw the maps at the finest level that has boundaries. Outline the parent
areas in `text_weak`, 0.3 linewidth, over the white child borders. If the
finest level has more than about 150 areas, map one level up instead.
Draw three choropleths side by side, with one consistent style:

- Confirmed cases in the last 7 days, or total cases (`who_seq`); say which
  in the title
- Death count (`who_red`)
- Attack rate per 100,000 (`who_seq`, state the population source)

Label the top three areas by attack rate directly on the map.

## Demographics

Plot an age-sex pyramid. Use WHO blue and orange for sex, keep the x-axis
symmetric, and label the axis "Number of cases".

Give figures readable labels where possible.

## Contact tracing

Plot a **stacked** bar chart time series of contacts (never side-by-side or
dodged bars). Each day's bar is the number of contacts due for follow-up,
stacked as followed up (WHO blue) on the bottom and not followed up
(`blue_light`) on top. The total bar height is the number listed or due.
Label the follow-up completion % above each bar, or in a thin panel
underneath, in the same style as the alert and testing charts.

Add a contact indicator table at the finest level the contact data hold.
Group its rows under their parent area, with a bold subtotal row for each
parent. If there are more than about 12 rows, show the parent level in the
main body and move the finest level to the annex. Keep counts and
percentages in separate columns:

| Column | Content |
| --- | --- |
| Area | Name |
| Contacts listed | Count |
| Active contacts | Count |
| % followed up | Inline bar; mark rows below target (default 90%) with ▼ |
| % lost to follow-up | Percentage; highlight values over 10% |
| Became cases | Count |

Sort by % followed up, ascending, so the weakest areas come first. Title the
table with the takeaway, for example "Follow-up is below 85% in 4 of 30
wards".

## Additional key indicators

WHO and Africa CDC outbreak sitreps routinely report the indicators below.
Compute each one the data supports and put it in the relevant section: a
"Key response indicators" table after contact tracing works well. Give that
table three columns: Indicator, Value (one figure, never "n (%)"), and a
short note with the denominator or target. Report the area-based indicators
(affected areas, days since last case) at the finest level, and name the
level ("30 of 30 wards").

| Indicator | Why it matters |
| --- | --- |
| Health workers among cases (n, % of cases) | Shows nosocomial transmission and IPC failures |
| Cases currently hospitalised or in isolation; recovered or discharged | Shows the current care load and outcomes |
| % of new confirmed cases already on a contact list | Tests whether contact tracing captures the chains |
| % of new cases isolated within 24 hr / median onset-to-isolation delay | Measures response timeliness |
| Community deaths (deaths outside a health facility) | Points to undetected transmission |
| Safe and dignified burials (where relevant to the pathogen) | Controls a known transmission route for VHFs |
| Lab test positivity (7 days) and median sample-to-result turnaround | Shows testing adequacy and delays |
| Affected areas: total, active (case in last 21 days or 2 incubation periods), and new this week | Shows geographic spread |
| Days since last confirmed case (overall and by area) | Counts down to declaring the outbreak over (42 days for Ebola) |
| Vaccination / prophylaxis coverage, if an intervention is deployed | Tracks response coverage |

Finish the report with a short **"Data notes and gaps"** footer that lists:

- the data sources and extract date
- the de-duplication and cleaning applied
- the administrative levels found, the level used for each section, and any
  places that didn't match the boundary file
- any indicator from this skill that could not be computed, and the missing
  variable that prevented it

The reader should always know which indicators were missing, never just see
them silently omitted.

## Final checks before handing over

- The title names the pathogen and the place, and the WHO logo shows at the
  top left with no blank band below the header.
- All text, including tables and figure text, is sans serif. Run
  `pdffonts` if poppler is installed. Otherwise compile a preview with
  `quarto typst compile --format png <file>.typ "page-{p}.png"` (render
  with `-M keep-typ:true`) and look at the pages.
- Every figure uses `theme_sitrep()` and the `who` palette. Confirmed,
  suspected and deaths keep the same colours throughout.
- Axis titles are consistent, and every epicurve states its date type.
- Numbers agree across the value boxes, the summary table, both regional
  tables and the annex. Totals at each level sum to the level above, apart
  from places that didn't match, which are reported.
- Places are reported at the levels the data hold. Levels are named in the
  data's own words, and maps are drawn at the finest level that has
  boundaries.
- No table cell combines a number and a percentage. Each table has a
  takeaway title, its total row first and its rows sorted by priority, has
  7 columns or fewer and about 12 rows or fewer in the main body, and is not
  split across pages.
- Changes show a ▲/▼ symbol. Small baselines show an absolute change, never
  a percentage like +1200%.
- The case value boxes count confirmed cases only and carry the "Confirmed
  cases only" note. Suspected cases appear only as their own table row and
  epicurve series.
- The alert-validation, test-positivity and contact follow-up charts are all
  stacked bars (none dodged) and show their percentage.
- The "Data notes and gaps" footer lists every indicator that was not
  computed.
