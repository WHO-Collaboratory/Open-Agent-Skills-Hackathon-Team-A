# Sitrep layout and indicator specification

The detailed layout rules and indicator definitions for the daily situation
report. `templates/sitrep.qmd` implements this structure; the SKILL.md
workflow decides what feeds it. **All styling (palette, theme, typography,
figure rules) comes from `epi-figures`' `references/style-guide.md`** — this
spec only says what goes where. Placeholders in angle brackets
(`<Disease>`, `<Area>`, `<date>`, `<N>`) come from the confirmed config.

## Title and header

- Make the title specific: **disease, place, and report type**. Pattern:
  "`<Disease>` outbreak, `<Area>`: daily situation report".
- Use a subtitle for the reporting period and data extract date, plus the
  sitrep number if one is known. Pattern: "Sitrep no. `<N>` · data to
  23:59 on `<extract date>`".
- Never put the file name, the script name or "Untitled" in the title.
- **Branding is neutral by default**: no logo, no organisation name. If the
  user opts in through the branding config, place the supplied logo at the
  top left of page 1, in line with the title block, about 3.5 cm wide, and
  follow the style guide's restriction rules (the WHO emblem in this skill's
  `assets/` is reserved for official WHO products — see `assets/README.md`).
  If a configured logo file is missing, render without it and tell the user.
- Leave **no large gap** between the title block and the first content on
  page 1: the value boxes start just below the subtitle (a small `#v(0.3em)`
  only). No title page, no page break before the first section, no default
  Quarto title margins. This tight spacing applies **only** to the title
  block → first value boxes; everywhere else the page needs breathing room
  (see "Spacing and page breaks").

## Rendering and layout

Render with Quarto's built-in **Typst** engine (`format: typst`). It needs no
LaTeX, gives clean sans-serif typography, and makes tight layouts easy. The
template's YAML header carries the working setup:

```yaml
---
# No `title:`/`subtitle:` here: the default Quarto title block is centred
# and leaves a large gap. Build the title block yourself (see the template).
format:
  typst:
    papersize: a4
    margin: {x: 1.6cm, y: 1.4cm}
    fontsize: 9.5pt
    mainfont: "<document font from the style guide / branding config>"
    fig-width: 7
    fig-height: 3.2
    fig-dpi: 300
    include-in-header:
      text: |
        #set block(spacing: 1em)
        #set par(spacing: 0.9em, leading: 0.6em)
        #show figure: set block(above: 1em, below: 1.2em)
        #show heading: set text(fill: rgb("<primary colour>"), size: 11pt)
        #show heading: it => block(above: 1.8em, below: 0.8em, width: 100%,
          sticky: true,
          stroke: (bottom: 0.5pt + rgb("<primary colour>")), inset: (bottom: 3pt), it.body)
execute: {echo: false, warning: false, message: false}
---
```

Make the first thing in the body a raw Typst title block — the title and
subtitle left-aligned, with the logo on the left only when branding is
opted in. Don't put a logo image in `include-in-header` (it renders on a
page of its own). Build dynamic strings in R (`` `r title` ``).

Typst can't read files outside the project folder, so when a logo is
configured, copy it in the setup chunk into the report folder
(`outputs/reporting/sitrep/<date>/assets/`) so the relative path resolves;
emit the logo grid only when the copy succeeded. Set the PDF metadata title
with `#set document(title: "...")` in the header include.

Locate Quarto with `quarto` on PATH; otherwise use the bundle shipped with
the user's IDE if one exists (e.g. `rstudioapi::executableCommand()` or
`quarto::quarto_path()` finds it on any OS). Never hard-code an
OS-specific install path.

## Spacing and page breaks

The report must be compact but **not squished**. Only the title block sits
tight against the first content; every other element gets clear space.

- **Between sections:** about 1.8em above each header and 0.8em below it
  (set in the header include), so sections are visibly separated.
- **Between text and graphics:** about 1em above and 1.2em below every
  figure, table and value-box row. Never let a caption, paragraph or the
  next header touch a figure. Add `#v(0.6em)` in a raw Typst block if a
  layout grid (side-by-side figures) needs extra separation.
- **Between paragraphs and bullets:** normal paragraph spacing (~0.9em);
  don't shrink `par`/`block` spacing to squeeze content onto a page. If
  content doesn't fit, shorten text or reduce figure height instead.
- Put the value boxes in a single row across the page width.
- Place small figures side by side (the epicurve with its takeaway text, or
  two maps per row) rather than stacking them full-width with empty margins,
  with a ~0.6cm gutter.
- **Page breaks at sensible places:**
  - Break only between sections, never inside a section, between a header
    and its content, or between a figure and its caption (`sticky: true`
    keeps headers with what follows).
  - If a section won't fit in the remaining space, start it on the next page
    with `{{< pagebreak >}}` rather than splitting it. Wrap a figure with
    its short text in `#block(breakable: false)[...]` when they must stay
    together.
  - Avoid leaving more than about a third of a page empty; reorder sections
    or adjust figure heights first.
  - Don't let a long table start in the last few lines of a page; break
    before it. Repeat header rows if a table spans pages.
  - Check the rendered PDF page by page and move breaks that fall badly.
- Don't number sections. Short headers in the primary colour with a thin
  rule underneath (the header include does this).

Under each main header, write one or two sentences on the main takeaways.

## Value boxes

Open with indicator callouts, in a single row of equal-width cards on the
card background colour. Each card shows a large number in the dark accent
colour, a short label, and the 24-hour change in small text where it makes
sense:

- Total cases
- New cases (last 24 hr)
- Total deaths
- New deaths
- CFR — **sourced from `estimate-severity`'s competing-outcomes estimate**
  (see SKILL.md's severity rule), labelled with its caveat.

**Case counts are confirmed cases only.** Never add suspected or probable
cases into the total or new case counts. Under each case card, write
"Confirmed cases only" in small weak-grey text (about 7 pt). Use the same
definition for deaths and note the CFR definition on its card. Suspected
cases appear in the situation summary table instead.

## Situation summary

Use this row and column order:

|  | Today | Last 7 days | Percent change over previous week | Total |
| --- | --- | --- | --- | --- |
| Alerts |  |  |  |  |
| Samples tested |  |  |  |  |
| Suspected cases |  |  |  |  |
| Confirmed cases |  |  |  |  |
| Deaths |  |  |  |  |

## Alert validation and testing

Two separate stacked bar charts over time, side by side, same date axis as
the epicurves (figure ids from the `epi-figures` manifest, type
`indicator_time`):

- **Alerts validated:** each bar is the day's alerts, stacked validated
  (primary colour) on the bottom, not validated (light) on top. Label the
  % validated above each bar, or as a thin line in a small panel underneath
  if labels would crowd. Title with the takeaway, e.g. "82% of alerts
  validated in the last 7 days".
- **Test positivity:** each bar is the day's samples tested, stacked
  positive (primary) on the bottom, negative (grid grey) on top. Label the
  % positive the same way.

Weekly bars instead of daily if daily counts are too small to read. Never a
secondary y-axis.

## Epicurves

An epicurve of confirmed and, if available, suspected cases, stacked, in the
semantic palette (figure type `epicurve`). Then epicurves faceted by area,
with the overall curve behind in light grey (gghighlight style), at most
three panels per row. Every epicurve states which date it uses.

## Area distribution

**Tables** — split in two so each stays readable at full page width, one row
per area unit and a total row at the bottom in both:

1. **Alerts and testing by area:** alerts and samples tested, each with
   Today, Last 7 days, % change and Total columns. Add % validated and
   % positive (last 7 days) if space allows.
2. **Cases and deaths by area:** suspected cases, confirmed cases and
   deaths, each with Today, Last 7 days, % change and Total columns. Add
   attack rate per 100,000 (confirmed cases) if the C5 place tables carry a
   population denominator.

Two-level headers (metric over the period columns) rather than long column
names. Font at least 8 pt; if the table doesn't fit, drop the Today columns
before shrinking the font.

**Maps** — three choropleths side by side (manifest figure types
`map_choropleth` / `map_attack_rate`), one consistent style:

- Total case count by area (sequential palette)
- Death count (red sequential)
- Attack rate per 100,000 (sequential; state the population source)

## Demographics

An age-sex pyramid (manifest type `pyramid`): the two categorical sex
colours, symmetric x-axis, axis labelled "Number of cases".

## Contact tracing

A **stacked** bar chart time series of contacts (never dodged): each bar is
the contacts due for follow-up, stacked followed up (primary) on the bottom,
not followed up (light) on top; bar height = contacts listed or due. Label
the follow-up completion % as in the alert and testing charts.

An indicator table by area unit, one row per unit, with these columns
(numbers and percentages may be collapsed into one column):

| Column |
| --- |
| Active contacts |
| Number followed up |
| % follow-up completion |
| Number became cases |
| Percent became cases |
| Number lost to follow-up |
| Percent lost to follow-up |

## Additional key indicators

Outbreak sitreps routinely report the indicators below. Include each one the
C5 indicator tables support, in a "Key response indicators" table after
contact tracing:

| Indicator | Why it matters |
| --- | --- |
| Health workers among cases (n, % of cases) | Nosocomial transmission and IPC failures |
| Cases currently hospitalised or in isolation; recovered or discharged | Current care load and outcomes |
| % of new confirmed cases already on a contact list | Whether tracing captures the chains |
| % of new cases isolated within 24 hr / median onset-to-isolation delay | Response timeliness |
| Community deaths (outside a health facility) | Undetected transmission |
| Safe and dignified burials (where relevant to the pathogen) | A known transmission route for VHFs |
| Lab test positivity (7 days) and median sample-to-result turnaround | Testing adequacy and delays |
| Affected areas: total, active (case within 2 incubation periods), new this week | Geographic spread |
| Days since last confirmed case (overall and by area) | Countdown to end-of-outbreak declaration |
| Vaccination / prophylaxis coverage, if an intervention is deployed | Response coverage |

These come from `surveillance-indicators`' C5 tables; never compute them
from the line list here.

## Data notes and gaps footer

Finish with a short **"Data notes and gaps"** footer listing:

- the data sources (table paths) and extract date
- the cleaning provenance (one line: data cleaned by `clean-linelist`)
- any indicator in this spec that could not be filled, and the missing
  table or variable that prevented it

The reader should always know which indicators were missing, never just see
them silently omitted.

## Final checks before handing over

- The title names the disease and the place; the logo appears only when
  branding was opted in, with no blank band below the header.
- All text, including tables and figure text, is sans serif. Run `pdffonts`
  if poppler is installed; otherwise compile a preview with
  `quarto typst compile --format png <file>.typ "page-{p}.png"` (render with
  `-M keep-typ:true`) and look at the pages.
- Every figure comes from the `epi-figures` manifest and uses `theme_epi()`
  with the semantic colours (confirmed, suspected, deaths identical
  throughout).
- Axis titles are consistent, and every epicurve states its date type.
- Numbers agree across the value boxes, the summary table and both area
  tables — and each traces to a named C5/C7 table.
- Case value boxes count confirmed cases only and carry the "Confirmed cases
  only" note; suspected cases appear only as their own table row and
  epicurve series.
- The CFR shown is the competing-outcomes estimate with its caveat; the
  naive CFR appears nowhere alone.
- The alert-validation, test-positivity and contact follow-up charts are all
  stacked (none dodged) and show their percentage.
- The "Data notes and gaps" footer lists every indicator not computed.
