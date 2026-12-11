// Simple numbering for non-book documents
#let equation-numbering = "(1)"
#let callout-numbering = "1"
#let subfloat-numbering(n-super, subfloat-idx) = {
  numbering("1a", n-super, subfloat-idx)
}

// Theorem configuration for theorion
// Simple numbering for non-book documents (no heading inheritance)
#let theorem-inherited-levels = 0

// Theorem numbering format (can be overridden by extensions for appendix support)
// This function returns the numbering pattern to use
#let theorem-numbering(loc) = "1.1"

// Default theorem render function
#let theorem-render(prefix: none, title: "", full-title: auto, body) = {
  if full-title != "" and full-title != auto and full-title != none {
    strong[#full-title.]
    h(0.5em)
  }
  body
}
// Some definitions presupposed by pandoc's typst output.
#let content-to-string(content) = {
  if content.has("text") {
    content.text
  } else if content.has("children") {
    content.children.map(content-to-string).join("")
  } else if content.has("body") {
    content-to-string(content.body)
  } else if content == [ ] {
    " "
  }
}

#let horizontalrule = line(start: (25%,0%), end: (75%,0%))

#let endnote(num, contents) = [
  #stack(dir: ltr, spacing: 3pt, super[#num], contents)
]

#show terms.item: it => block(breakable: false)[
  #text(weight: "bold")[#it.term]
  #block(inset: (left: 1.5em, top: -0.4em))[#it.description]
]

// Some quarto-specific definitions.

#show raw.where(block: true): set block(
    fill: luma(230),
    width: 100%,
    inset: 8pt,
    radius: 2pt
  )

#let block_with_new_content(old_block, new_content) = {
  let fields = old_block.fields()
  let _ = fields.remove("body")
  if fields.at("below", default: none) != none {
    // TODO: this is a hack because below is a "synthesized element"
    // according to the experts in the typst discord...
    fields.below = fields.below.abs
  }
  block.with(..fields)(new_content)
}

#let empty(v) = {
  if type(v) == str {
    // two dollar signs here because we're technically inside
    // a Pandoc template :grimace:
    v.matches(regex("^\\s*$")).at(0, default: none) != none
  } else if type(v) == content {
    if v.at("text", default: none) != none {
      return empty(v.text)
    }
    for child in v.at("children", default: ()) {
      if not empty(child) {
        return false
      }
    }
    return true
  }

}

// Subfloats
// This is a technique that we adapted from https://github.com/tingerrr/subpar/
#let quartosubfloatcounter = counter("quartosubfloatcounter")

#let quarto_super(
  kind: str,
  caption: none,
  label: none,
  supplement: str,
  position: none,
  subcapnumbering: "(a)",
  body,
) = {
  context {
    let figcounter = counter(figure.where(kind: kind))
    let n-super = figcounter.get().first() + 1
    set figure.caption(position: position)
    [#figure(
      kind: kind,
      supplement: supplement,
      caption: caption,
      {
        show figure.where(kind: kind): set figure(numbering: _ => {
          let subfloat-idx = quartosubfloatcounter.get().first() + 1
          subfloat-numbering(n-super, subfloat-idx)
        })
        show figure.where(kind: kind): set figure.caption(position: position)

        show figure: it => {
          let num = numbering(subcapnumbering, n-super, quartosubfloatcounter.get().first() + 1)
          show figure.caption: it => block({
            num.slice(2) // I don't understand why the numbering contains output that it really shouldn't, but this fixes it shrug?
            [ ]
            it.body
          })

          quartosubfloatcounter.step()
          it
          counter(figure.where(kind: it.kind)).update(n => n - 1)
        }

        quartosubfloatcounter.update(0)
        body
      }
    )#label]
  }
}

// callout rendering
// this is a figure show rule because callouts are crossreferenceable
#show figure: it => {
  if type(it.kind) != str {
    return it
  }
  let kind_match = it.kind.matches(regex("^quarto-callout-(.*)")).at(0, default: none)
  if kind_match == none {
    return it
  }
  let kind = kind_match.captures.at(0, default: "other")
  kind = upper(kind.first()) + kind.slice(1)
  // now we pull apart the callout and reassemble it with the crossref name and counter

  // when we cleanup pandoc's emitted code to avoid spaces this will have to change
  let old_callout = it.body.children.at(1).body.children.at(1)
  let old_title_block = old_callout.body.children.at(0)
  let children = old_title_block.body.body.children
  let old_title = if children.len() == 1 {
    children.at(0)  // no icon: title at index 0
  } else {
    children.at(1)  // with icon: title at index 1
  }

  // TODO use custom separator if available
  // Use the figure's counter display which handles chapter-based numbering
  // (when numbering is a function that includes the heading counter)
  let callout_num = it.counter.display(it.numbering)
  let new_title = if empty(old_title) {
    [#kind #callout_num]
  } else {
    [#kind #callout_num: #old_title]
  }

  let new_title_block = block_with_new_content(
    old_title_block,
    block_with_new_content(
      old_title_block.body,
      if children.len() == 1 {
        new_title  // no icon: just the title
      } else {
        children.at(0) + new_title  // with icon: preserve icon block + new title
      }))

  align(left, block_with_new_content(old_callout,
    block(below: 0pt, new_title_block) +
    old_callout.body.children.at(1)))
}

// 2023-10-09: #fa-icon("fa-info") is not working, so we'll eval "#fa-info()" instead
#let callout(body: [], title: "Callout", background_color: rgb("#dddddd"), icon: none, icon_color: black, body_background_color: white) = {
  block(
    breakable: false, 
    fill: background_color, 
    stroke: (paint: icon_color, thickness: 0.5pt, cap: "round"), 
    width: 100%, 
    radius: 2pt,
    block(
      inset: 1pt,
      width: 100%, 
      below: 0pt, 
      block(
        fill: background_color,
        width: 100%,
        inset: 8pt)[#if icon != none [#text(icon_color, weight: 900)[#icon] ]#title]) +
      if(body != []){
        block(
          inset: 1pt, 
          width: 100%, 
          block(fill: body_background_color, width: 100%, inset: 8pt, body))
      }
    )
}




#let article(
  title: none,
  subtitle: none,
  authors: none,
  keywords: (),
  date: none,
  abstract-title: none,
  abstract: none,
  thanks: none,
  cols: 1,
  lang: "en",
  region: "US",
  font: none,
  fontsize: 11pt,
  title-size: 1.5em,
  subtitle-size: 1.25em,
  heading-family: none,
  heading-weight: "bold",
  heading-style: "normal",
  heading-color: black,
  heading-line-height: 0.65em,
  mathfont: none,
  codefont: none,
  linestretch: 1,
  sectionnumbering: none,
  linkcolor: none,
  citecolor: none,
  filecolor: none,
  toc: false,
  toc_title: none,
  toc_depth: none,
  toc_indent: 1.5em,
  doc,
) = {
  // Set document metadata for PDF accessibility
  set document(title: title, keywords: keywords)
  set document(
    author: authors.map(author => content-to-string(author.name)).join(", ", last: " & "),
  ) if authors != none and authors != ()
  set par(
    justify: true,
    leading: linestretch * 0.65em
  )
  set text(lang: lang,
           region: region,
           size: fontsize)
  set text(font: font) if font != none
  show math.equation: set text(font: mathfont) if mathfont != none
  show raw: set text(font: codefont) if codefont != none

  set heading(numbering: sectionnumbering)

  show link: set text(fill: rgb(content-to-string(linkcolor))) if linkcolor != none
  show ref: set text(fill: rgb(content-to-string(citecolor))) if citecolor != none
  show link: this => {
    if filecolor != none and type(this.dest) == label {
      text(this, fill: rgb(content-to-string(filecolor)))
    } else {
      text(this)
    }
   }

  let has-title-block = title != none or (authors != none and authors != ()) or date != none or abstract != none
  if has-title-block {
    place(
      top,
      float: true,
      scope: "parent",
      clearance: 4mm,
      block(below: 1em, width: 100%)[

        #if title != none {
          align(center, block(inset: 2em)[
            #set par(leading: heading-line-height) if heading-line-height != none
            #set text(font: heading-family) if heading-family != none
            #set text(weight: heading-weight)
            #set text(style: heading-style) if heading-style != "normal"
            #set text(fill: heading-color) if heading-color != black

            #text(size: title-size)[#title #if thanks != none {
              footnote(thanks, numbering: "*")
              counter(footnote).update(n => n - 1)
            }]
            #(if subtitle != none {
              parbreak()
              text(size: subtitle-size)[#subtitle]
            })
          ])
        }

        #if authors != none and authors != () {
          let count = authors.len()
          let ncols = calc.min(count, 3)
          grid(
            columns: (1fr,) * ncols,
            row-gutter: 1.5em,
            ..authors.map(author =>
                align(center)[
                  #author.name \
                  #author.affiliation \
                  #author.email
                ]
            )
          )
        }

        #if date != none {
          align(center)[#block(inset: 1em)[
            #date
          ]]
        }

        #if abstract != none {
          block(inset: 2em)[
          #text(weight: "semibold")[#abstract-title] #h(1em) #abstract
          ]
        }
      ]
    )
  }

  if toc {
    let title = if toc_title == none {
      auto
    } else {
      toc_title
    }
    block(above: 0em, below: 2em)[
    #outline(
      title: toc_title,
      depth: toc_depth,
      indent: toc_indent
    );
    ]
  }

  doc
}

#set table(
  inset: 6pt,
  stroke: none
)
#set document(title: "Pandemic influenza A(H5N12) outbreak, Kirmi City: daily situation report, 28 April 2026")
#set block(spacing: 0.7em)
#set par(spacing: 0.7em, justify: false)
#show heading: set text(fill: rgb("#008DC9"), size: 11pt)
#show heading: it => block(above: 0.9em, below: 0.4em, width: 100%,
  stroke: (bottom: 0.5pt + rgb("#008DC9")), inset: (bottom: 2pt), it.body)
#let brand-color = (:)
#let brand-color-background = (:)
#let brand-logo = (:)

#set page(
  paper: "a4",
  margin: (x: 1.6cm,y: 1.4cm,),
  numbering: "1",
  columns: 1,
)

#show: doc => article(
  font: ("Arial",),
  fontsize: 9.5pt,
  toc_title: [Table of contents],
  toc_depth: 3,
  doc,
)

#set par(justify: false)
#block(below: 0.6em)[#text(size: 14pt, weight: "bold", fill: rgb("#0F2D5B"))[Pandemic influenza A(H5N12) outbreak, Kirmi City: daily situation report] \
 #text(size: 10pt, fill: rgb("#595959"))[Data to 23:59 on 28 April 2026 · extract taken 29 April 2026 · Ministry of Health, Ostloora]]
#grid(columns: (1fr, 1fr, 1fr, 1fr, 1fr), column-gutter: 2.5mm,
block(fill: rgb("#F7F7F7"), inset: (x: 7pt, y: 6pt), radius: 2pt, width: 100%, height: 1.95cm)[#text(size: 18pt, weight: "bold", fill: rgb("#0F2D5B"))[8,646] \
#text(size: 8.5pt, weight: "bold")[Total cases] \
#text(size: 7.5pt, fill: rgb("#595959"))[+1,063 in last 24 hr] \
#text(size: 7pt, fill: rgb("#595959"))[Confirmed cases only]],
block(fill: rgb("#F7F7F7"), inset: (x: 7pt, y: 6pt), radius: 2pt, width: 100%, height: 1.95cm)[#text(size: 18pt, weight: "bold", fill: rgb("#0F2D5B"))[1,063] \
#text(size: 8.5pt, weight: "bold")[New cases (24 hr)] \
#text(size: 7.5pt, fill: rgb("#595959"))[+206 vs previous day] \
#text(size: 7pt, fill: rgb("#595959"))[Confirmed cases only]],
block(fill: rgb("#F7F7F7"), inset: (x: 7pt, y: 6pt), radius: 2pt, width: 100%, height: 1.95cm)[#text(size: 18pt, weight: "bold", fill: rgb("#0F2D5B"))[116] \
#text(size: 8.5pt, weight: "bold")[Total deaths] \
#text(size: 7.5pt, fill: rgb("#595959"))[+12 in last 24 hr] \
#text(size: 7pt, fill: rgb("#595959"))[Among confirmed cases]],
block(fill: rgb("#F7F7F7"), inset: (x: 7pt, y: 6pt), radius: 2pt, width: 100%, height: 1.95cm)[#text(size: 18pt, weight: "bold", fill: rgb("#0F2D5B"))[12] \
#text(size: 8.5pt, weight: "bold")[New deaths (24 hr)] \
#text(size: 7.5pt, fill: rgb("#595959"))[+1 vs previous day] \
#text(size: 7pt, fill: rgb("#595959"))[Among confirmed cases]],
block(fill: rgb("#F7F7F7"), inset: (x: 7pt, y: 6pt), radius: 2pt, width: 100%, height: 1.95cm)[#text(size: 18pt, weight: "bold", fill: rgb("#0F2D5B"))[1.3%] \
#text(size: 8.5pt, weight: "bold")[CFR (all time)] \
#text(size: 7.5pt, fill: rgb("#595959"))[−0.03 pp vs yesterday] \
#text(size: 7pt, fill: rgb("#595959"))[Deaths ÷ confirmed cases]])
#v(0.4em)
= Situation summary
<situation-summary>
Confirmed cases rose by 132% in the last 7 days (5,120 against 2,209 the week before) and alerts rose by 36%, so transmission is still increasing. 1,928 suspected cases are waiting for a test and are not counted in the case totals.

#block(breakable: false, width: 100%)[
#set text(size: 8pt)
#table(columns: (auto, 1fr, 1fr, 1.6fr, 1fr),
  align: (left, right, right, right, right), stroke: none, inset: (x: 4pt, y: 2.6pt),
  table.hline(stroke: 0.8pt + rgb("#0F2D5B")),
  table.header(table.cell(align: left + bottom)[#text(fill: rgb("#595959"))[ ]], table.cell(align: right + bottom)[#text(fill: rgb("#595959"))[Today]], table.cell(align: right + bottom)[#text(fill: rgb("#595959"))[Last 7 days]], table.cell(align: right + bottom)[#text(fill: rgb("#595959"))[Percent change over previous week]], table.cell(align: right + bottom)[#text(fill: rgb("#595959"))[Total]]),
  table.hline(stroke: 0.6pt + rgb("#595959")),
  [Alerts], [3,854], [23,030], [▲ 36%], [118,543],
  table.hline(stroke: 0.25pt + rgb("#CCCCCC")),
  [Samples tested], [1,872], [10,827], [▲ 38%], [49,783],
  table.hline(stroke: 0.25pt + rgb("#CCCCCC")),
  [Suspected cases], [1,235], [1,825], [new], [1,928],
  table.hline(stroke: 0.25pt + rgb("#CCCCCC")),
  [Confirmed cases], [1,063], [5,120], table.cell(fill: rgb("#D9777D"))[▲ 132%], [8,646],
  table.hline(stroke: 0.25pt + rgb("#CCCCCC")),
  [Deaths], [12], [65], table.cell(fill: rgb("#D9777D"))[▲ 117%], [116],
  table.hline(stroke: 0.8pt + rgb("#0F2D5B")))
#v(-0.35em)
#text(size: 7pt, fill: rgb("#595959"))[Alerts by date of alert, samples and confirmed cases by date of test, suspected cases by date of report, deaths among confirmed cases by date of death.]
]
= Alert validation and testing
<alert-validation-and-testing>
69% of alerts raised in the last 7 days have been validated (60% the week before); the most recent days are lower because many of those alerts are not yet investigated. Test positivity was 47% in the last 7 days against 28% the week before.

#box(image("sitrep_2026-04-28_files/figure-typst/alerts-testing-1.png"))

= Epicurves
<epicurves>
By date of symptom onset, confirmed cases rose by 60% in the latest complete week (17 April--23 April) compared with the week before. The last 5 days are shaded because 75% of cases are reported within 5 days of onset, so recent counts are incomplete.

#box(image("sitrep_2026-04-28_files/figure-typst/epicurve-1.png"))

#box(image("sitrep_2026-04-28_files/figure-typst/epicurve-zone-1.png"))

= Distribution by health zone
<distribution-by-health-zone>
Mita has the highest attack rate in the last 7 days (736 confirmed cases per 100,000), and confirmed cases rose week on week in 5 of 5 health zones. The largest zone holds 27% of the last 7 days' cases, so health zones remain the right level for the tables below, with wards in "Areas to watch" and the annex.

#block(breakable: false, width: 100%)[
#text(size: 9pt, weight: "bold")[Renna and Ostan had the fastest growth in confirmed cases this week]
#v(-0.3em)
#set text(size: 8pt)
#table(columns: (auto, 1fr, 1.3fr, 1.4fr, 1fr, 1fr, 1fr),
  align: (left, right, right, right, right, right, right), stroke: none, inset: (x: 4pt, y: 2.6pt),
  table.hline(stroke: 0.8pt + rgb("#0F2D5B")),
  table.header(table.cell(colspan: 1)[], table.cell(colspan: 4, align: center, stroke: (bottom: 0.4pt + rgb("#595959")))[*Confirmed cases*], table.cell(colspan: 2, align: center, stroke: (bottom: 0.4pt + rgb("#595959")))[*Deaths*], table.cell(align: left + bottom)[#text(fill: rgb("#595959"))[Health zone]], table.cell(align: right + bottom)[#text(fill: rgb("#595959"))[Last 7 days]], table.cell(align: right + bottom)[#text(fill: rgb("#595959"))[Change vs previous week]], table.cell(align: right + bottom)[#text(fill: rgb("#595959"))[Attack rate per 100,000, last 7 days]], table.cell(align: right + bottom)[#text(fill: rgb("#595959"))[Total]], table.cell(align: right + bottom)[#text(fill: rgb("#595959"))[Last 7 days]], table.cell(align: right + bottom)[#text(fill: rgb("#595959"))[Total]]),
  table.hline(stroke: 0.6pt + rgb("#595959")),
  table.cell(fill: rgb("#F7F7F7"))[*Kirmi City (total)*], table.cell(fill: rgb("#F7F7F7"))[*5,120*], table.cell(fill: rgb("#D9777D"))[*▲ 132%*], table.cell(fill: rgb("#F7F7F7"))[*597*], table.cell(fill: rgb("#F7F7F7"))[*8,646*], table.cell(fill: rgb("#F7F7F7"))[*65*], table.cell(fill: rgb("#F7F7F7"))[*116*],
  table.hline(stroke: 0.6pt + rgb("#595959")),
  [Mita], [1,360], table.cell(fill: rgb("#D9777D"))[▲ 119%], [736], [2,315], [13], [21],
  table.hline(stroke: 0.25pt + rgb("#CCCCCC")),
  [Lifelo], [1,331], table.cell(fill: rgb("#D9777D"))[▲ 93%], [722], [2,616], [23], [47],
  table.hline(stroke: 0.25pt + rgb("#CCCCCC")),
  [Renren], [874], table.cell(fill: rgb("#D9777D"))[▲ 157%], [519], [1,377], [8], [20],
  table.hline(stroke: 0.25pt + rgb("#CCCCCC")),
  [Renna], [850], table.cell(fill: rgb("#D9777D"))[▲ 188%], [631], [1,272], [13], [15],
  table.hline(stroke: 0.25pt + rgb("#CCCCCC")),
  [Ostan], [705], table.cell(fill: rgb("#D9777D"))[▲ 166%], [379], [1,066], [8], [13],
  table.hline(stroke: 0.8pt + rgb("#0F2D5B")))
#v(-0.35em)
#text(size: 7pt, fill: rgb("#595959"))[Sorted by confirmed cases in the last 7 days. Confirmed cases by date of test; deaths among confirmed cases by date of death. Population: ward census (areas.geojson) summed to health zone.]
]
#block(breakable: false, width: 100%)[
#text(size: 9pt, weight: "bold")[Positivity is above 10% in 5 of 5 health zones; Ostan validates the fewest alerts]
#v(-0.3em)
#set text(size: 8pt)
#table(columns: (auto, 0.8fr, 1.1fr, 1.7fr, 0.9fr, 1.8fr, 0.9fr),
  align: (left, right, right, right, right, right, right), stroke: none, inset: (x: 4pt, y: 2.6pt),
  table.hline(stroke: 0.8pt + rgb("#0F2D5B")),
  table.header(table.cell(colspan: 1)[], table.cell(colspan: 3, align: center, stroke: (bottom: 0.4pt + rgb("#595959")))[*Alerts*], table.cell(colspan: 3, align: center, stroke: (bottom: 0.4pt + rgb("#595959")))[*Testing*], table.cell(align: left + bottom)[#text(fill: rgb("#595959"))[Health zone]], table.cell(align: right + bottom)[#text(fill: rgb("#595959"))[Last 7 days]], table.cell(align: right + bottom)[#text(fill: rgb("#595959"))[Change vs previous week]], table.cell(align: right + bottom)[#text(fill: rgb("#595959"))[% validated, last 7 days]], table.cell(align: right + bottom)[#text(fill: rgb("#595959"))[Samples tested, last 7 days]], table.cell(align: right + bottom)[#text(fill: rgb("#595959"))[% positive, last 7 days]], table.cell(align: right + bottom)[#text(fill: rgb("#595959"))[Suspected awaiting test]]),
  table.hline(stroke: 0.6pt + rgb("#595959")),
  table.cell(fill: rgb("#F7F7F7"))[*Kirmi City (total)*], table.cell(fill: rgb("#F7F7F7"))[*23,030*], table.cell(fill: rgb("#F7F7F7"))[*▲ 36%*], table.cell(fill: rgb("#F7F7F7"))[#strong[#box(width: 0.89cm, height: 5pt, fill: rgb("#008DC9"))#box(width: 0.41cm, height: 5pt, fill: rgb("#E6E6E6")) #h(3pt) #box(width: 2.6em)[#align(right)[69%]]#h(2pt)#box(width: 0.9em)[]]], table.cell(fill: rgb("#F7F7F7"))[*10,827*], table.cell(fill: rgb("#F7F7F7"))[#strong[#box(width: 0.61cm, height: 5pt, fill: rgb("#008DC9"))#box(width: 0.69cm, height: 5pt, fill: rgb("#E6E6E6")) #h(3pt) #box(width: 2.6em)[#align(right)[47%]]#h(2pt)#box(width: 0.9em)[▲]]], table.cell(fill: rgb("#F7F7F7"))[*1,928*],
  table.hline(stroke: 0.6pt + rgb("#595959")),
  [Mita], [5,006], [▲ 37%], [#box(width: 0.94cm, height: 5pt, fill: rgb("#008DC9"))#box(width: 0.36cm, height: 5pt, fill: rgb("#E6E6E6")) #h(3pt) #box(width: 2.6em)[#align(right)[73%]]#h(2pt)#box(width: 0.9em)[]], [2,619], [#box(width: 0.68cm, height: 5pt, fill: rgb("#008DC9"))#box(width: 0.62cm, height: 5pt, fill: rgb("#E6E6E6")) #h(3pt) #box(width: 2.6em)[#align(right)[52%]]#h(2pt)#box(width: 0.9em)[▲]], [446],
  table.hline(stroke: 0.25pt + rgb("#CCCCCC")),
  [Lifelo], [5,634], [▲ 37%], [#box(width: 0.89cm, height: 5pt, fill: rgb("#008DC9"))#box(width: 0.41cm, height: 5pt, fill: rgb("#E6E6E6")) #h(3pt) #box(width: 2.6em)[#align(right)[68%]]#h(2pt)#box(width: 0.9em)[]], [2,533], [#box(width: 0.68cm, height: 5pt, fill: rgb("#008DC9"))#box(width: 0.62cm, height: 5pt, fill: rgb("#E6E6E6")) #h(3pt) #box(width: 2.6em)[#align(right)[53%]]#h(2pt)#box(width: 0.9em)[▲]], [441],
  table.hline(stroke: 0.25pt + rgb("#CCCCCC")),
  [Renren], [4,149], [▲ 30%], [#box(width: 0.87cm, height: 5pt, fill: rgb("#008DC9"))#box(width: 0.43cm, height: 5pt, fill: rgb("#E6E6E6")) #h(3pt) #box(width: 2.6em)[#align(right)[67%]]#h(2pt)#box(width: 0.9em)[]], [1,983], [#box(width: 0.57cm, height: 5pt, fill: rgb("#008DC9"))#box(width: 0.73cm, height: 5pt, fill: rgb("#E6E6E6")) #h(3pt) #box(width: 2.6em)[#align(right)[44%]]#h(2pt)#box(width: 0.9em)[▲]], [359],
  table.hline(stroke: 0.25pt + rgb("#CCCCCC")),
  [Renna], [3,691], [▲ 39%], [#box(width: 0.94cm, height: 5pt, fill: rgb("#008DC9"))#box(width: 0.36cm, height: 5pt, fill: rgb("#E6E6E6")) #h(3pt) #box(width: 2.6em)[#align(right)[73%]]#h(2pt)#box(width: 0.9em)[]], [1,775], [#box(width: 0.62cm, height: 5pt, fill: rgb("#008DC9"))#box(width: 0.68cm, height: 5pt, fill: rgb("#E6E6E6")) #h(3pt) #box(width: 2.6em)[#align(right)[48%]]#h(2pt)#box(width: 0.9em)[▲]], [332],
  table.hline(stroke: 0.25pt + rgb("#CCCCCC")),
  [Ostan], [4,550], [▲ 38%], [#box(width: 0.84cm, height: 5pt, fill: rgb("#008DC9"))#box(width: 0.46cm, height: 5pt, fill: rgb("#E6E6E6")) #h(3pt) #box(width: 2.6em)[#align(right)[64%]]#h(2pt)#box(width: 0.9em)[]], [1,917], [#box(width: 0.48cm, height: 5pt, fill: rgb("#008DC9"))#box(width: 0.82cm, height: 5pt, fill: rgb("#E6E6E6")) #h(3pt) #box(width: 2.6em)[#align(right)[37%]]#h(2pt)#box(width: 0.9em)[▲]], [350],
  table.hline(stroke: 0.8pt + rgb("#0F2D5B")))
#v(-0.35em)
#text(size: 7pt, fill: rgb("#595959"))[Same row order as the table above. ▲ marks positivity above 10%. Suspected cases have no test result yet.]
]
#block(breakable: false, width: 100%)[
#text(size: 9pt, weight: "bold")[Areas to watch: Dabel and Renlo lead the ward attack rates; the top 10 span 4 health zones]
#v(-0.3em)
#set text(size: 8pt)
#table(columns: (auto, 1fr, 1.3fr, 1.4fr, 1fr),
  align: (left, right, right, right, right), stroke: none, inset: (x: 4pt, y: 2.6pt),
  table.hline(stroke: 0.8pt + rgb("#0F2D5B")),
  table.header(table.cell(align: left + bottom)[#text(fill: rgb("#595959"))[Ward, health zone]], table.cell(align: right + bottom)[#text(fill: rgb("#595959"))[Confirmed, last 7 days]], table.cell(align: right + bottom)[#text(fill: rgb("#595959"))[Change vs previous week]], table.cell(align: right + bottom)[#text(fill: rgb("#595959"))[Attack rate per 100,000, last 7 days]], table.cell(align: right + bottom)[#text(fill: rgb("#595959"))[Days since first case]]),
  table.hline(stroke: 0.6pt + rgb("#595959")),
  table.cell(fill: rgb("#F7F7F7"))[*Kirmi City (total)*], table.cell(fill: rgb("#F7F7F7"))[*5,120*], table.cell(fill: rgb("#D9777D"))[*▲ 132%*], table.cell(fill: rgb("#F7F7F7"))[*597*], table.cell(fill: rgb("#F7F7F7"))[*45*],
  table.hline(stroke: 0.6pt + rgb("#595959")),
  [Dabel, Lifelo], [722], table.cell(fill: rgb("#D9777D"))[▲ 66%], [1,360], [45],
  table.hline(stroke: 0.25pt + rgb("#CCCCCC")),
  [Renlo, Renna], [117], table.cell(fill: rgb("#D9777D"))[▲ 244%], [1,182], [25],
  table.hline(stroke: 0.25pt + rgb("#CCCCCC")),
  [Feka, Lifelo], [13], [▼ 13%], [1,000], [27],
  table.hline(stroke: 0.25pt + rgb("#CCCCCC")),
  [Ilvelko, Mita], [814], table.cell(fill: rgb("#D9777D"))[▲ 115%], [970], [34],
  table.hline(stroke: 0.25pt + rgb("#CCCCCC")),
  [Nosmi, Renna], [57], table.cell(fill: rgb("#D9777D"))[▲ 73%], [950], [21],
  table.hline(stroke: 0.25pt + rgb("#CCCCCC")),
  [Sakari, Mita], [129], table.cell(fill: rgb("#D9777D"))[▲ 90%], [838], [37],
  table.hline(stroke: 0.25pt + rgb("#CCCCCC")),
  [Lilo, Lifelo], [113], table.cell(fill: rgb("#D9777D"))[▲ 163%], [813], [31],
  table.hline(stroke: 0.25pt + rgb("#CCCCCC")),
  [Ostsa, Lifelo], [298], table.cell(fill: rgb("#D9777D"))[▲ 114%], [768], [37],
  table.hline(stroke: 0.25pt + rgb("#CCCCCC")),
  [Kopolko, Renren], [487], table.cell(fill: rgb("#D9777D"))[▲ 183%], [766], [35],
  table.hline(stroke: 0.25pt + rgb("#CCCCCC")),
  [Barko, Mita], [201], table.cell(fill: rgb("#D9777D"))[▲ 139%], [661], [40],
  table.hline(stroke: 0.8pt + rgb("#0F2D5B")))
#v(-0.35em)
#text(size: 7pt, fill: rgb("#595959"))[The 10 wards with the highest attack rate in the last 7 days. "new" = first confirmed case in the last 7 days.]
]
#box(image("sitrep_2026-04-28_files/figure-typst/maps-1.png"))

= Demographics
<demographics>
Confirmed cases have a median age of 13 years and 52% are female; the 0--9 age group has the most cases. Among cases with a known outcome, 3.1% of those aged 60 or over died, compared with 2.3% of younger cases.

#box(image("sitrep_2026-04-28_files/figure-typst/pyramid-1.png"))

= Contact tracing
<contact-tracing>
6,354 contacts have been listed; 88% are under follow-up or became a case, and 9.8% were lost to follow-up. Follow-up is below the 90% target in 21 of 30 wards with listed contacts.

#box(image("sitrep_2026-04-28_files/figure-typst/contacts-chart-1.png"))

#block(breakable: false, width: 100%)[
#text(size: 9pt, weight: "bold")[Follow-up is below 90% in 5 of 5 health zones and 21 of 30 wards]
#v(-0.3em)
#set text(size: 8pt)
#table(columns: (auto, 1fr, 1fr, 2fr, 1fr, 1fr),
  align: (left, right, right, right, right, right), stroke: none, inset: (x: 4pt, y: 2.6pt),
  table.hline(stroke: 0.8pt + rgb("#0F2D5B")),
  table.header(table.cell(align: left + bottom)[#text(fill: rgb("#595959"))[Health zone]], table.cell(align: right + bottom)[#text(fill: rgb("#595959"))[Contacts listed]], table.cell(align: right + bottom)[#text(fill: rgb("#595959"))[Active contacts]], table.cell(align: right + bottom)[#text(fill: rgb("#595959"))[% followed up, target ≥ 90%]], table.cell(align: right + bottom)[#text(fill: rgb("#595959"))[% lost to follow-up]], table.cell(align: right + bottom)[#text(fill: rgb("#595959"))[Became cases]]),
  table.hline(stroke: 0.6pt + rgb("#595959")),
  table.cell(fill: rgb("#F7F7F7"))[*Kirmi City (total)*], table.cell(fill: rgb("#F7F7F7"))[*6,354*], table.cell(fill: rgb("#F7F7F7"))[*4,980*], table.cell(fill: rgb("#F7F7F7"))[#strong[#box(width: 1.14cm, height: 5pt, fill: rgb("#DA484A"))#box(width: 0.16cm, height: 5pt, fill: rgb("#E6E6E6")) #h(3pt) #box(width: 2.6em)[#align(right)[88%]]#h(2pt)#box(width: 0.9em)[▼]]], table.cell(fill: rgb("#F7F7F7"))[*9.8%*], table.cell(fill: rgb("#F7F7F7"))[*582*],
  table.hline(stroke: 0.6pt + rgb("#595959")),
  [Renna], [997], [784], [#box(width: 1.13cm, height: 5pt, fill: rgb("#DA484A"))#box(width: 0.17cm, height: 5pt, fill: rgb("#E6E6E6")) #h(3pt) #box(width: 2.6em)[#align(right)[87%]]#h(2pt)#box(width: 0.9em)[▼]], table.cell(fill: rgb("#F5DBD9"))[11%], [82],
  table.hline(stroke: 0.25pt + rgb("#CCCCCC")),
  [Lifelo], [1,820], [1,423], [#box(width: 1.13cm, height: 5pt, fill: rgb("#DA484A"))#box(width: 0.17cm, height: 5pt, fill: rgb("#E6E6E6")) #h(3pt) #box(width: 2.6em)[#align(right)[87%]]#h(2pt)#box(width: 0.9em)[▼]], [9.9%], [163],
  table.hline(stroke: 0.25pt + rgb("#CCCCCC")),
  [Mita], [1,697], [1,303], [#box(width: 1.14cm, height: 5pt, fill: rgb("#DA484A"))#box(width: 0.16cm, height: 5pt, fill: rgb("#E6E6E6")) #h(3pt) #box(width: 2.6em)[#align(right)[88%]]#h(2pt)#box(width: 0.9em)[▼]], [9.8%], [186],
  table.hline(stroke: 0.25pt + rgb("#CCCCCC")),
  [Renren], [1,044], [824], [#box(width: 1.14cm, height: 5pt, fill: rgb("#DA484A"))#box(width: 0.16cm, height: 5pt, fill: rgb("#E6E6E6")) #h(3pt) #box(width: 2.6em)[#align(right)[88%]]#h(2pt)#box(width: 0.9em)[▼]], [9.4%], [94],
  table.hline(stroke: 0.25pt + rgb("#CCCCCC")),
  [Ostan], [796], [646], [#box(width: 1.15cm, height: 5pt, fill: rgb("#DA484A"))#box(width: 0.15cm, height: 5pt, fill: rgb("#E6E6E6")) #h(3pt) #box(width: 2.6em)[#align(right)[88%]]#h(2pt)#box(width: 0.9em)[▼]], [9.3%], [57],
  table.hline(stroke: 0.8pt + rgb("#0F2D5B")))
#v(-0.35em)
#text(size: 7pt, fill: rgb("#595959"))[Sorted by % followed up, lowest first. Followed up = under follow-up or became a case. ▼ = below target; shaded = more than 10% lost to follow-up. Ward-level table in the annex.]
]
= Key response indicators
<key-response-indicators>
#block(breakable: false, width: 100%)[
#text(size: 9pt, weight: "bold")[Hospital beds are 83% occupied and 5.6% of new cases were already known contacts]
#v(-0.3em)
#set text(size: 8pt)
#table(columns: (auto, auto, 1fr),
  align: (left, right, left), stroke: none, inset: (x: 4pt, y: 2.6pt),
  table.hline(stroke: 0.8pt + rgb("#0F2D5B")),
  table.header(table.cell(align: left + bottom)[#text(fill: rgb("#595959"))[Indicator]], table.cell(align: right + bottom)[#text(fill: rgb("#595959"))[Value]], table.cell(align: left + bottom)[#text(fill: rgb("#595959"))[Note]]),
  table.hline(stroke: 0.6pt + rgb("#595959")),
  [Health workers among cases], [n/a], [No occupation variable in the line list],
  table.hline(stroke: 0.25pt + rgb("#CCCCCC")),
  [Confirmed cases currently in hospital], [576], [699 confirmed or suspected inpatients against 840 outbreak beds (occupancy 83%)],
  table.hline(stroke: 0.25pt + rgb("#CCCCCC")),
  [Confirmed cases ever admitted], [14%], [1,243 of 8,646 confirmed cases],
  table.hline(stroke: 0.25pt + rgb("#CCCCCC")),
  [Confirmed cases recovered], [4,754], [44% of confirmed cases have no outcome yet],
  table.hline(stroke: 0.25pt + rgb("#CCCCCC")),
  [New confirmed cases already on a contact list], [5.6%], [Confirmed in the last 7 days, matched by name to the contact register (4,831 of 5,120 have a name)],
  table.hline(stroke: 0.25pt + rgb("#CCCCCC")),
  [Isolated within 24 hr of onset], [n/a], [No isolation date recorded],
  table.hline(stroke: 0.25pt + rgb("#CCCCCC")),
  [Median onset-to-report delay], [4 days], [4 days for cases confirmed in the last 7 days],
  table.hline(stroke: 0.25pt + rgb("#CCCCCC")),
  [Community deaths], [23], [Confirmed deaths with no hospital admission, of 116 deaths],
  table.hline(stroke: 0.25pt + rgb("#CCCCCC")),
  [Safe and dignified burials], [–], [Not relevant for influenza],
  table.hline(stroke: 0.25pt + rgb("#CCCCCC")),
  [Test positivity, last 7 days], [47%], [10,827 samples tested],
  table.hline(stroke: 0.25pt + rgb("#CCCCCC")),
  [Median report-to-test turnaround], [1 day], [From report date; no sample collection date recorded],
  table.hline(stroke: 0.25pt + rgb("#CCCCCC")),
  [Affected wards, total], [30 of 30], [Wards with at least one confirmed case],
  table.hline(stroke: 0.25pt + rgb("#CCCCCC")),
  [Active affected wards], [30 of 30], [Confirmed case in the last 14 days (about two incubation periods plus reporting delay)],
  table.hline(stroke: 0.25pt + rgb("#CCCCCC")),
  [New affected wards this week], [0], [First confirmed case in the last 7 days],
  table.hline(stroke: 0.25pt + rgb("#CCCCCC")),
  [Days since last confirmed case], [0], [Every affected ward had a confirmed case today],
  table.hline(stroke: 0.25pt + rgb("#CCCCCC")),
  [Vaccine doses per 100 population], [18.0], [154,440 doses in total, 30,030 in the last 7 days; 30 wards reached; 15% of new cases vaccinated],
  table.hline(stroke: 0.8pt + rgb("#0F2D5B")))
]
= Data notes and gaps
<data-notes-and-gaps>
#set text(size: 7.5pt, fill: rgb("#595959"))
#strong[Sources.] Ministry of Health line list, alert register, contact register, vaccination register and facility list (processed workbook outbreak\_data\_processed\_2026-04-29.xlsx); ward and health-zone boundaries and census populations (areas.geojson, health\_zones.geojson). Extract taken on the morning of 29 April 2026; data to 23:59 on 28 April 2026.

#strong[De-duplication.] The line list held 52,957 rows. We removed 482 exact duplicates, merged 80 rows sharing an identifier, classification, ward and report date, and merged 684 rows sharing a name, classification, ward and report date (missing fields filled from the duplicate). 51,711 records remain (8,646 confirmed, 1,928 suspected).

#strong[Geographic levels.] The data hold three levels: Kirmi City (one area, so not used as a reporting level), 5 health zones and 30 wards. Health zones are the top reporting level (epicurves and the two regional tables; contact tracing in the main body). Wards are the finest level and are used for the maps, "Areas to watch", the affected-area indicators and the annex. Every ward and health zone in the line list, alert register and contact register matched the boundary files. 0 confirmed cases have no ward. Ward populations sum exactly to the health-zone populations.

#strong[Definitions.] Case counts, deaths and CFR use confirmed cases only. New confirmed cases are counted by date of test (the day of confirmation), suspected cases by date of report, deaths by date of death and alerts by date of alert. Suspected cases are records still awaiting a test, so earlier weeks hold few. Where the previous week had fewer than 10 events the change is shown as an absolute number. CFR is deaths ÷ all confirmed cases (44% of outcomes still pending; CFR among resolved cases is 2.4%). 4 further deaths occurred among suspected cases.

#strong[Not computed.] Health workers among cases (no occupation variable); isolation within 24 hr and onset-to-isolation delay (no isolation date); sample-to-result turnaround (no sample collection date, so report-to-test is shown); daily contact follow-up visits (the contact register holds only a current status, so follow-up is shown by date of last contact); safe and dignified burials (not relevant to influenza). The sitrep number is not known, so it is not shown.

#strong[Not shown.] The WHO logo was not added because the official file is not in the skill's assets folder.

#set text(size: 9.5pt, fill: black)
#pagebreak()
= Annex: distribution by ward
<annex-distribution-by-ward>
#block(breakable: true, width: 100%)[
#text(size: 9pt, weight: "bold")[Confirmed cases and deaths by ward]
#v(-0.3em)
#set text(size: 8pt)
#table(columns: (auto, 1fr, 1.3fr, 1.4fr, 1fr, 1fr, 1fr),
  align: (left, right, right, right, right, right, right), stroke: none, inset: (x: 4pt, y: 2.6pt),
  table.hline(stroke: 0.8pt + rgb("#0F2D5B")),
  table.header(table.cell(colspan: 1)[], table.cell(colspan: 4, align: center, stroke: (bottom: 0.4pt + rgb("#595959")))[*Confirmed cases*], table.cell(colspan: 2, align: center, stroke: (bottom: 0.4pt + rgb("#595959")))[*Deaths*], table.cell(align: left + bottom)[#text(fill: rgb("#595959"))[Health zone / ward]], table.cell(align: right + bottom)[#text(fill: rgb("#595959"))[Last 7 days]], table.cell(align: right + bottom)[#text(fill: rgb("#595959"))[Change vs previous week]], table.cell(align: right + bottom)[#text(fill: rgb("#595959"))[Attack rate per 100,000, last 7 days]], table.cell(align: right + bottom)[#text(fill: rgb("#595959"))[Total]], table.cell(align: right + bottom)[#text(fill: rgb("#595959"))[Last 7 days]], table.cell(align: right + bottom)[#text(fill: rgb("#595959"))[Total]]),
  table.hline(stroke: 0.6pt + rgb("#595959")),
  table.cell(fill: rgb("#F7F7F7"))[#strong[Kirmi City (total)]], table.cell(fill: rgb("#F7F7F7"))[*5,120*], table.cell(fill: rgb("#D9777D"))[*▲ 132%*], table.cell(fill: rgb("#F7F7F7"))[*597*], table.cell(fill: rgb("#F7F7F7"))[*8,646*], table.cell(fill: rgb("#F7F7F7"))[*65*], table.cell(fill: rgb("#F7F7F7"))[*116*],
  table.hline(stroke: 0.6pt + rgb("#595959")),
  [#strong[Mita]], [*1,360*], table.cell(fill: rgb("#D9777D"))[*▲ 119%*], [*736*], [*2,315*], [*13*], [*21*],
  table.hline(stroke: 0.25pt + rgb("#CCCCCC")),
  [#h(1em)Ilvelko], [814], table.cell(fill: rgb("#D9777D"))[▲ 115%], [970], [1,412], [7], [11],
  table.hline(stroke: 0.25pt + rgb("#CCCCCC")),
  [#h(1em)Barko], [201], table.cell(fill: rgb("#D9777D"))[▲ 139%], [661], [318], [1], [3],
  table.hline(stroke: 0.25pt + rgb("#CCCCCC")),
  [#h(1em)Anrentor], [169], table.cell(fill: rgb("#D9777D"))[▲ 135%], [429], [298], [3], [5],
  table.hline(stroke: 0.25pt + rgb("#CCCCCC")),
  [#h(1em)Sakari], [129], table.cell(fill: rgb("#D9777D"))[▲ 90%], [838], [219], [1], [1],
  table.hline(stroke: 0.25pt + rgb("#CCCCCC")),
  [#h(1em)Koli], [29], table.cell(fill: rgb("#D9777D"))[▲ 123%], [426], [44], [1], [1],
  table.hline(stroke: 0.25pt + rgb("#CCCCCC")),
  [#h(1em)Vami], [18], [▲ 12 (from 6)], [205], [24], [0], [0],
  table.hline(stroke: 0.25pt + rgb("#CCCCCC")),
  [#strong[Lifelo]], [*1,331*], table.cell(fill: rgb("#D9777D"))[*▲ 93%*], [*722*], [*2,616*], [*23*], [*47*],
  table.hline(stroke: 0.25pt + rgb("#CCCCCC")),
  [#h(1em)Dabel], [722], table.cell(fill: rgb("#D9777D"))[▲ 66%], [1,360], [1,577], [16], [26],
  table.hline(stroke: 0.25pt + rgb("#CCCCCC")),
  [#h(1em)Ostsa], [298], table.cell(fill: rgb("#D9777D"))[▲ 114%], [768], [553], [4], [12],
  table.hline(stroke: 0.25pt + rgb("#CCCCCC")),
  [#h(1em)Mimo], [154], table.cell(fill: rgb("#D9777D"))[▲ 235%], [221], [215], [0], [1],
  table.hline(stroke: 0.25pt + rgb("#CCCCCC")),
  [#h(1em)Lilo], [113], table.cell(fill: rgb("#D9777D"))[▲ 163%], [813], [184], [3], [7],
  table.hline(stroke: 0.25pt + rgb("#CCCCCC")),
  [#h(1em)Torve], [31], table.cell(fill: rgb("#D9777D"))[▲ 182%], [419], [44], [0], [0],
  table.hline(stroke: 0.25pt + rgb("#CCCCCC")),
  [#h(1em)Feka], [13], [▼ 13%], [1,000], [43], [0], [1],
  table.hline(stroke: 0.25pt + rgb("#CCCCCC")),
  [#strong[Renren]], [*874*], table.cell(fill: rgb("#D9777D"))[*▲ 157%*], [*519*], [*1,377*], [*8*], [*20*],
  table.hline(stroke: 0.25pt + rgb("#CCCCCC")),
  [#h(1em)Kopolko], [487], table.cell(fill: rgb("#D9777D"))[▲ 183%], [766], [763], [2], [10],
  table.hline(stroke: 0.25pt + rgb("#CCCCCC")),
  [#h(1em)Umanve], [138], table.cell(fill: rgb("#D9777D"))[▲ 126%], [457], [227], [2], [3],
  table.hline(stroke: 0.25pt + rgb("#CCCCCC")),
  [#h(1em)Dukir], [93], table.cell(fill: rgb("#D9777D"))[▲ 98%], [286], [149], [2], [3],
  table.hline(stroke: 0.25pt + rgb("#CCCCCC")),
  [#h(1em)Marte], [79], table.cell(fill: rgb("#D9777D"))[▲ 216%], [399], [110], [1], [3],
  table.hline(stroke: 0.25pt + rgb("#CCCCCC")),
  [#h(1em)Zenmisa], [44], table.cell(fill: rgb("#D9777D"))[▲ 193%], [415], [63], [0], [0],
  table.hline(stroke: 0.25pt + rgb("#CCCCCC")),
  [#h(1em)Pollitor], [33], table.cell(fill: rgb("#D9777D"))[▲ 65%], [284], [65], [1], [1],
  table.hline(stroke: 0.25pt + rgb("#CCCCCC")),
  [#strong[Renna]], [*850*], table.cell(fill: rgb("#D9777D"))[*▲ 188%*], [*631*], [*1,272*], [*13*], [*15*],
  table.hline(stroke: 0.25pt + rgb("#CCCCCC")),
  [#h(1em)Lira], [332], table.cell(fill: rgb("#D9777D"))[▲ 189%], [638], [504], [5], [5],
  table.hline(stroke: 0.25pt + rgb("#CCCCCC")),
  [#h(1em)Vakir], [209], table.cell(fill: rgb("#D9777D"))[▲ 179%], [602], [324], [3], [5],
  table.hline(stroke: 0.25pt + rgb("#CCCCCC")),
  [#h(1em)Renlo], [117], table.cell(fill: rgb("#D9777D"))[▲ 244%], [1,182], [164], [2], [2],
  table.hline(stroke: 0.25pt + rgb("#CCCCCC")),
  [#h(1em)Sanos], [88], table.cell(fill: rgb("#D9777D"))[▲ 226%], [359], [119], [0], [0],
  table.hline(stroke: 0.25pt + rgb("#CCCCCC")),
  [#h(1em)Nosmi], [57], table.cell(fill: rgb("#D9777D"))[▲ 73%], [950], [101], [3], [3],
  table.hline(stroke: 0.25pt + rgb("#CCCCCC")),
  [#h(1em)Nosbelli], [47], table.cell(fill: rgb("#D9777D"))[▲ 327%], [610], [60], [0], [0],
  table.hline(stroke: 0.25pt + rgb("#CCCCCC")),
  [#strong[Ostan]], [*705*], table.cell(fill: rgb("#D9777D"))[*▲ 166%*], [*379*], [*1,066*], [*8*], [*13*],
  table.hline(stroke: 0.25pt + rgb("#CCCCCC")),
  [#h(1em)Feostfe], [260], table.cell(fill: rgb("#D9777D"))[▲ 171%], [468], [400], [3], [5],
  table.hline(stroke: 0.25pt + rgb("#CCCCCC")),
  [#h(1em)Veil], [159], table.cell(fill: rgb("#D9777D"))[▲ 184%], [472], [228], [3], [5],
  table.hline(stroke: 0.25pt + rgb("#CCCCCC")),
  [#h(1em)Velbelfe], [93], table.cell(fill: rgb("#D9777D"))[▲ 158%], [322], [138], [0], [0],
  table.hline(stroke: 0.25pt + rgb("#CCCCCC")),
  [#h(1em)Tabar], [93], table.cell(fill: rgb("#D9777D"))[▲ 343%], [293], [132], [1], [1],
  table.hline(stroke: 0.25pt + rgb("#CCCCCC")),
  [#h(1em)Feumlo], [74], table.cell(fill: rgb("#D9777D"))[▲ 95%], [301], [119], [1], [2],
  table.hline(stroke: 0.25pt + rgb("#CCCCCC")),
  [#h(1em)Dateri], [26], table.cell(fill: rgb("#D9777D"))[▲ 44%], [230], [49], [0], [0],
  table.hline(stroke: 0.8pt + rgb("#0F2D5B")))
#v(-0.35em)
#text(size: 7pt, fill: rgb("#595959"))[Health zones in bold with their wards beneath, each sorted by confirmed cases in the last 7 days.]
]
#block(breakable: true, width: 100%)[
#text(size: 9pt, weight: "bold")[Alerts and testing by ward]
#v(-0.3em)
#set text(size: 8pt)
#table(columns: (auto, 0.8fr, 1.1fr, 1.7fr, 0.9fr, 1.8fr, 0.9fr),
  align: (left, right, right, right, right, right, right), stroke: none, inset: (x: 4pt, y: 2.6pt),
  table.hline(stroke: 0.8pt + rgb("#0F2D5B")),
  table.header(table.cell(colspan: 1)[], table.cell(colspan: 3, align: center, stroke: (bottom: 0.4pt + rgb("#595959")))[*Alerts*], table.cell(colspan: 3, align: center, stroke: (bottom: 0.4pt + rgb("#595959")))[*Testing*], table.cell(align: left + bottom)[#text(fill: rgb("#595959"))[Health zone / ward]], table.cell(align: right + bottom)[#text(fill: rgb("#595959"))[Last 7 days]], table.cell(align: right + bottom)[#text(fill: rgb("#595959"))[Change vs previous week]], table.cell(align: right + bottom)[#text(fill: rgb("#595959"))[% validated, last 7 days]], table.cell(align: right + bottom)[#text(fill: rgb("#595959"))[Samples tested, last 7 days]], table.cell(align: right + bottom)[#text(fill: rgb("#595959"))[% positive, last 7 days]], table.cell(align: right + bottom)[#text(fill: rgb("#595959"))[Suspected awaiting test]]),
  table.hline(stroke: 0.6pt + rgb("#595959")),
  table.cell(fill: rgb("#F7F7F7"))[#strong[Kirmi City (total)]], table.cell(fill: rgb("#F7F7F7"))[*23,030*], table.cell(fill: rgb("#F7F7F7"))[*▲ 36%*], table.cell(fill: rgb("#F7F7F7"))[#strong[#box(width: 0.89cm, height: 5pt, fill: rgb("#008DC9"))#box(width: 0.41cm, height: 5pt, fill: rgb("#E6E6E6")) #h(3pt) #box(width: 2.6em)[#align(right)[69%]]#h(2pt)#box(width: 0.9em)[]]], table.cell(fill: rgb("#F7F7F7"))[*10,827*], table.cell(fill: rgb("#F7F7F7"))[#strong[#box(width: 0.61cm, height: 5pt, fill: rgb("#008DC9"))#box(width: 0.69cm, height: 5pt, fill: rgb("#E6E6E6")) #h(3pt) #box(width: 2.6em)[#align(right)[47%]]#h(2pt)#box(width: 0.9em)[▲]]], table.cell(fill: rgb("#F7F7F7"))[*1,928*],
  table.hline(stroke: 0.6pt + rgb("#595959")),
  [#strong[Mita]], [*5,006*], [*▲ 37%*], [#strong[#box(width: 0.94cm, height: 5pt, fill: rgb("#008DC9"))#box(width: 0.36cm, height: 5pt, fill: rgb("#E6E6E6")) #h(3pt) #box(width: 2.6em)[#align(right)[73%]]#h(2pt)#box(width: 0.9em)[]]], [*2,619*], [#strong[#box(width: 0.68cm, height: 5pt, fill: rgb("#008DC9"))#box(width: 0.62cm, height: 5pt, fill: rgb("#E6E6E6")) #h(3pt) #box(width: 2.6em)[#align(right)[52%]]#h(2pt)#box(width: 0.9em)[▲]]], [*446*],
  table.hline(stroke: 0.25pt + rgb("#CCCCCC")),
  [#h(1em)Ilvelko], [2,443], [▲ 38%], [#box(width: 0.98cm, height: 5pt, fill: rgb("#008DC9"))#box(width: 0.32cm, height: 5pt, fill: rgb("#E6E6E6")) #h(3pt) #box(width: 2.6em)[#align(right)[76%]]#h(2pt)#box(width: 0.9em)[]], [1,401], [#box(width: 0.76cm, height: 5pt, fill: rgb("#008DC9"))#box(width: 0.54cm, height: 5pt, fill: rgb("#E6E6E6")) #h(3pt) #box(width: 2.6em)[#align(right)[58%]]#h(2pt)#box(width: 0.9em)[▲]], [252],
  table.hline(stroke: 0.25pt + rgb("#CCCCCC")),
  [#h(1em)Barko], [876], [▲ 50%], [#box(width: 0.93cm, height: 5pt, fill: rgb("#008DC9"))#box(width: 0.37cm, height: 5pt, fill: rgb("#E6E6E6")) #h(3pt) #box(width: 2.6em)[#align(right)[72%]]#h(2pt)#box(width: 0.9em)[]], [401], [#box(width: 0.65cm, height: 5pt, fill: rgb("#008DC9"))#box(width: 0.65cm, height: 5pt, fill: rgb("#E6E6E6")) #h(3pt) #box(width: 2.6em)[#align(right)[50%]]#h(2pt)#box(width: 0.9em)[▲]], [70],
  table.hline(stroke: 0.25pt + rgb("#CCCCCC")),
  [#h(1em)Anrentor], [880], [▲ 33%], [#box(width: 0.87cm, height: 5pt, fill: rgb("#008DC9"))#box(width: 0.43cm, height: 5pt, fill: rgb("#E6E6E6")) #h(3pt) #box(width: 2.6em)[#align(right)[67%]]#h(2pt)#box(width: 0.9em)[]], [418], [#box(width: 0.53cm, height: 5pt, fill: rgb("#008DC9"))#box(width: 0.77cm, height: 5pt, fill: rgb("#E6E6E6")) #h(3pt) #box(width: 2.6em)[#align(right)[40%]]#h(2pt)#box(width: 0.9em)[▲]], [68],
  table.hline(stroke: 0.25pt + rgb("#CCCCCC")),
  [#h(1em)Sakari], [398], [▲ 9.9%], [#box(width: 0.97cm, height: 5pt, fill: rgb("#008DC9"))#box(width: 0.33cm, height: 5pt, fill: rgb("#E6E6E6")) #h(3pt) #box(width: 2.6em)[#align(right)[75%]]#h(2pt)#box(width: 0.9em)[]], [248], [#box(width: 0.68cm, height: 5pt, fill: rgb("#008DC9"))#box(width: 0.62cm, height: 5pt, fill: rgb("#E6E6E6")) #h(3pt) #box(width: 2.6em)[#align(right)[52%]]#h(2pt)#box(width: 0.9em)[▲]], [29],
  table.hline(stroke: 0.25pt + rgb("#CCCCCC")),
  [#h(1em)Koli], [193], [▲ 46%], [#box(width: 0.97cm, height: 5pt, fill: rgb("#008DC9"))#box(width: 0.33cm, height: 5pt, fill: rgb("#E6E6E6")) #h(3pt) #box(width: 2.6em)[#align(right)[75%]]#h(2pt)#box(width: 0.9em)[]], [77], [#box(width: 0.49cm, height: 5pt, fill: rgb("#008DC9"))#box(width: 0.81cm, height: 5pt, fill: rgb("#E6E6E6")) #h(3pt) #box(width: 2.6em)[#align(right)[38%]]#h(2pt)#box(width: 0.9em)[▲]], [16],
  table.hline(stroke: 0.25pt + rgb("#CCCCCC")),
  [#h(1em)Vami], [216], [▲ 51%], [#box(width: 0.75cm, height: 5pt, fill: rgb("#008DC9"))#box(width: 0.55cm, height: 5pt, fill: rgb("#E6E6E6")) #h(3pt) #box(width: 2.6em)[#align(right)[58%]]#h(2pt)#box(width: 0.9em)[]], [74], [#box(width: 0.32cm, height: 5pt, fill: rgb("#008DC9"))#box(width: 0.98cm, height: 5pt, fill: rgb("#E6E6E6")) #h(3pt) #box(width: 2.6em)[#align(right)[24%]]#h(2pt)#box(width: 0.9em)[▲]], [11],
  table.hline(stroke: 0.25pt + rgb("#CCCCCC")),
  [#strong[Lifelo]], [*5,634*], [*▲ 37%*], [#strong[#box(width: 0.89cm, height: 5pt, fill: rgb("#008DC9"))#box(width: 0.41cm, height: 5pt, fill: rgb("#E6E6E6")) #h(3pt) #box(width: 2.6em)[#align(right)[68%]]#h(2pt)#box(width: 0.9em)[]]], [*2,533*], [#strong[#box(width: 0.68cm, height: 5pt, fill: rgb("#008DC9"))#box(width: 0.62cm, height: 5pt, fill: rgb("#E6E6E6")) #h(3pt) #box(width: 2.6em)[#align(right)[53%]]#h(2pt)#box(width: 0.9em)[▲]]], [*441*],
  table.hline(stroke: 0.25pt + rgb("#CCCCCC")),
  [#h(1em)Dabel], [1,921], [▲ 29%], [#box(width: 1.00cm, height: 5pt, fill: rgb("#008DC9"))#box(width: 0.30cm, height: 5pt, fill: rgb("#E6E6E6")) #h(3pt) #box(width: 2.6em)[#align(right)[77%]]#h(2pt)#box(width: 0.9em)[]], [1,066], [#box(width: 0.88cm, height: 5pt, fill: rgb("#008DC9"))#box(width: 0.42cm, height: 5pt, fill: rgb("#E6E6E6")) #h(3pt) #box(width: 2.6em)[#align(right)[68%]]#h(2pt)#box(width: 0.9em)[▲]], [184],
  table.hline(stroke: 0.25pt + rgb("#CCCCCC")),
  [#h(1em)Ostsa], [1,289], [▲ 41%], [#box(width: 0.88cm, height: 5pt, fill: rgb("#008DC9"))#box(width: 0.42cm, height: 5pt, fill: rgb("#E6E6E6")) #h(3pt) #box(width: 2.6em)[#align(right)[68%]]#h(2pt)#box(width: 0.9em)[]], [539], [#box(width: 0.72cm, height: 5pt, fill: rgb("#008DC9"))#box(width: 0.58cm, height: 5pt, fill: rgb("#E6E6E6")) #h(3pt) #box(width: 2.6em)[#align(right)[55%]]#h(2pt)#box(width: 0.9em)[▲]], [98],
  table.hline(stroke: 0.25pt + rgb("#CCCCCC")),
  [#h(1em)Mimo], [1,626], [▲ 42%], [#box(width: 0.77cm, height: 5pt, fill: rgb("#008DC9"))#box(width: 0.53cm, height: 5pt, fill: rgb("#E6E6E6")) #h(3pt) #box(width: 2.6em)[#align(right)[59%]]#h(2pt)#box(width: 0.9em)[]], [607], [#box(width: 0.33cm, height: 5pt, fill: rgb("#008DC9"))#box(width: 0.97cm, height: 5pt, fill: rgb("#E6E6E6")) #h(3pt) #box(width: 2.6em)[#align(right)[25%]]#h(2pt)#box(width: 0.9em)[▲]], [94],
  table.hline(stroke: 0.25pt + rgb("#CCCCCC")),
  [#h(1em)Lilo], [530], [▲ 51%], [#box(width: 0.86cm, height: 5pt, fill: rgb("#008DC9"))#box(width: 0.44cm, height: 5pt, fill: rgb("#E6E6E6")) #h(3pt) #box(width: 2.6em)[#align(right)[66%]]#h(2pt)#box(width: 0.9em)[]], [214], [#box(width: 0.69cm, height: 5pt, fill: rgb("#008DC9"))#box(width: 0.61cm, height: 5pt, fill: rgb("#E6E6E6")) #h(3pt) #box(width: 2.6em)[#align(right)[53%]]#h(2pt)#box(width: 0.9em)[▲]], [48],
  table.hline(stroke: 0.25pt + rgb("#CCCCCC")),
  [#h(1em)Torve], [198], [▲ 43%], [#box(width: 0.89cm, height: 5pt, fill: rgb("#008DC9"))#box(width: 0.41cm, height: 5pt, fill: rgb("#E6E6E6")) #h(3pt) #box(width: 2.6em)[#align(right)[69%]]#h(2pt)#box(width: 0.9em)[]], [69], [#box(width: 0.58cm, height: 5pt, fill: rgb("#008DC9"))#box(width: 0.72cm, height: 5pt, fill: rgb("#E6E6E6")) #h(3pt) #box(width: 2.6em)[#align(right)[45%]]#h(2pt)#box(width: 0.9em)[▲]], [14],
  table.hline(stroke: 0.25pt + rgb("#CCCCCC")),
  [#h(1em)Feka], [70], [▼ 5.4%], [#box(width: 0.71cm, height: 5pt, fill: rgb("#008DC9"))#box(width: 0.59cm, height: 5pt, fill: rgb("#E6E6E6")) #h(3pt) #box(width: 2.6em)[#align(right)[54%]]#h(2pt)#box(width: 0.9em)[]], [38], [#box(width: 0.44cm, height: 5pt, fill: rgb("#008DC9"))#box(width: 0.86cm, height: 5pt, fill: rgb("#E6E6E6")) #h(3pt) #box(width: 2.6em)[#align(right)[34%]]#h(2pt)#box(width: 0.9em)[▲]], [3],
  table.hline(stroke: 0.25pt + rgb("#CCCCCC")),
  [#strong[Renren]], [*4,149*], [*▲ 30%*], [#strong[#box(width: 0.87cm, height: 5pt, fill: rgb("#008DC9"))#box(width: 0.43cm, height: 5pt, fill: rgb("#E6E6E6")) #h(3pt) #box(width: 2.6em)[#align(right)[67%]]#h(2pt)#box(width: 0.9em)[]]], [*1,983*], [#strong[#box(width: 0.57cm, height: 5pt, fill: rgb("#008DC9"))#box(width: 0.73cm, height: 5pt, fill: rgb("#E6E6E6")) #h(3pt) #box(width: 2.6em)[#align(right)[44%]]#h(2pt)#box(width: 0.9em)[▲]]], [*359*],
  table.hline(stroke: 0.25pt + rgb("#CCCCCC")),
  [#h(1em)Kopolko], [1,701], [▲ 34%], [#box(width: 0.94cm, height: 5pt, fill: rgb("#008DC9"))#box(width: 0.36cm, height: 5pt, fill: rgb("#E6E6E6")) #h(3pt) #box(width: 2.6em)[#align(right)[73%]]#h(2pt)#box(width: 0.9em)[]], [938], [#box(width: 0.67cm, height: 5pt, fill: rgb("#008DC9"))#box(width: 0.63cm, height: 5pt, fill: rgb("#E6E6E6")) #h(3pt) #box(width: 2.6em)[#align(right)[52%]]#h(2pt)#box(width: 0.9em)[▲]], [172],
  table.hline(stroke: 0.25pt + rgb("#CCCCCC")),
  [#h(1em)Umanve], [763], [▲ 38%], [#box(width: 0.88cm, height: 5pt, fill: rgb("#008DC9"))#box(width: 0.42cm, height: 5pt, fill: rgb("#E6E6E6")) #h(3pt) #box(width: 2.6em)[#align(right)[68%]]#h(2pt)#box(width: 0.9em)[]], [340], [#box(width: 0.53cm, height: 5pt, fill: rgb("#008DC9"))#box(width: 0.77cm, height: 5pt, fill: rgb("#E6E6E6")) #h(3pt) #box(width: 2.6em)[#align(right)[41%]]#h(2pt)#box(width: 0.9em)[▲]], [69],
  table.hline(stroke: 0.25pt + rgb("#CCCCCC")),
  [#h(1em)Dukir], [714], [▲ 18%], [#box(width: 0.79cm, height: 5pt, fill: rgb("#008DC9"))#box(width: 0.51cm, height: 5pt, fill: rgb("#E6E6E6")) #h(3pt) #box(width: 2.6em)[#align(right)[61%]]#h(2pt)#box(width: 0.9em)[]], [298], [#box(width: 0.41cm, height: 5pt, fill: rgb("#008DC9"))#box(width: 0.89cm, height: 5pt, fill: rgb("#E6E6E6")) #h(3pt) #box(width: 2.6em)[#align(right)[31%]]#h(2pt)#box(width: 0.9em)[▲]], [50],
  table.hline(stroke: 0.25pt + rgb("#CCCCCC")),
  [#h(1em)Marte], [480], [▲ 27%], [#box(width: 0.77cm, height: 5pt, fill: rgb("#008DC9"))#box(width: 0.53cm, height: 5pt, fill: rgb("#E6E6E6")) #h(3pt) #box(width: 2.6em)[#align(right)[59%]]#h(2pt)#box(width: 0.9em)[]], [195], [#box(width: 0.53cm, height: 5pt, fill: rgb("#008DC9"))#box(width: 0.77cm, height: 5pt, fill: rgb("#E6E6E6")) #h(3pt) #box(width: 2.6em)[#align(right)[41%]]#h(2pt)#box(width: 0.9em)[▲]], [39],
  table.hline(stroke: 0.25pt + rgb("#CCCCCC")),
  [#h(1em)Zenmisa], [253], [▲ 38%], [#box(width: 0.78cm, height: 5pt, fill: rgb("#008DC9"))#box(width: 0.52cm, height: 5pt, fill: rgb("#E6E6E6")) #h(3pt) #box(width: 2.6em)[#align(right)[60%]]#h(2pt)#box(width: 0.9em)[]], [107], [#box(width: 0.53cm, height: 5pt, fill: rgb("#008DC9"))#box(width: 0.77cm, height: 5pt, fill: rgb("#E6E6E6")) #h(3pt) #box(width: 2.6em)[#align(right)[41%]]#h(2pt)#box(width: 0.9em)[▲]], [12],
  table.hline(stroke: 0.25pt + rgb("#CCCCCC")),
  [#h(1em)Pollitor], [238], [▲ 17%], [#box(width: 0.81cm, height: 5pt, fill: rgb("#008DC9"))#box(width: 0.49cm, height: 5pt, fill: rgb("#E6E6E6")) #h(3pt) #box(width: 2.6em)[#align(right)[62%]]#h(2pt)#box(width: 0.9em)[]], [105], [#box(width: 0.41cm, height: 5pt, fill: rgb("#008DC9"))#box(width: 0.89cm, height: 5pt, fill: rgb("#E6E6E6")) #h(3pt) #box(width: 2.6em)[#align(right)[31%]]#h(2pt)#box(width: 0.9em)[▲]], [17],
  table.hline(stroke: 0.25pt + rgb("#CCCCCC")),
  [#strong[Renna]], [*3,691*], [*▲ 39%*], [#strong[#box(width: 0.94cm, height: 5pt, fill: rgb("#008DC9"))#box(width: 0.36cm, height: 5pt, fill: rgb("#E6E6E6")) #h(3pt) #box(width: 2.6em)[#align(right)[73%]]#h(2pt)#box(width: 0.9em)[]]], [*1,775*], [#strong[#box(width: 0.62cm, height: 5pt, fill: rgb("#008DC9"))#box(width: 0.68cm, height: 5pt, fill: rgb("#E6E6E6")) #h(3pt) #box(width: 2.6em)[#align(right)[48%]]#h(2pt)#box(width: 0.9em)[▲]]], [*332*],
  table.hline(stroke: 0.25pt + rgb("#CCCCCC")),
  [#h(1em)Lira], [1,340], [▲ 38%], [#box(width: 0.92cm, height: 5pt, fill: rgb("#008DC9"))#box(width: 0.38cm, height: 5pt, fill: rgb("#E6E6E6")) #h(3pt) #box(width: 2.6em)[#align(right)[71%]]#h(2pt)#box(width: 0.9em)[]], [685], [#box(width: 0.63cm, height: 5pt, fill: rgb("#008DC9"))#box(width: 0.67cm, height: 5pt, fill: rgb("#E6E6E6")) #h(3pt) #box(width: 2.6em)[#align(right)[48%]]#h(2pt)#box(width: 0.9em)[▲]], [135],
  table.hline(stroke: 0.25pt + rgb("#CCCCCC")),
  [#h(1em)Vakir], [891], [▲ 26%], [#box(width: 0.96cm, height: 5pt, fill: rgb("#008DC9"))#box(width: 0.34cm, height: 5pt, fill: rgb("#E6E6E6")) #h(3pt) #box(width: 2.6em)[#align(right)[74%]]#h(2pt)#box(width: 0.9em)[]], [441], [#box(width: 0.62cm, height: 5pt, fill: rgb("#008DC9"))#box(width: 0.68cm, height: 5pt, fill: rgb("#E6E6E6")) #h(3pt) #box(width: 2.6em)[#align(right)[47%]]#h(2pt)#box(width: 0.9em)[▲]], [82],
  table.hline(stroke: 0.25pt + rgb("#CCCCCC")),
  [#h(1em)Renlo], [402], [▲ 76%], [#box(width: 1.08cm, height: 5pt, fill: rgb("#008DC9"))#box(width: 0.22cm, height: 5pt, fill: rgb("#E6E6E6")) #h(3pt) #box(width: 2.6em)[#align(right)[83%]]#h(2pt)#box(width: 0.9em)[]], [191], [#box(width: 0.80cm, height: 5pt, fill: rgb("#008DC9"))#box(width: 0.50cm, height: 5pt, fill: rgb("#E6E6E6")) #h(3pt) #box(width: 2.6em)[#align(right)[61%]]#h(2pt)#box(width: 0.9em)[▲]], [38],
  table.hline(stroke: 0.25pt + rgb("#CCCCCC")),
  [#h(1em)Sanos], [650], [▲ 47%], [#box(width: 0.91cm, height: 5pt, fill: rgb("#008DC9"))#box(width: 0.39cm, height: 5pt, fill: rgb("#E6E6E6")) #h(3pt) #box(width: 2.6em)[#align(right)[70%]]#h(2pt)#box(width: 0.9em)[]], [260], [#box(width: 0.44cm, height: 5pt, fill: rgb("#008DC9"))#box(width: 0.86cm, height: 5pt, fill: rgb("#E6E6E6")) #h(3pt) #box(width: 2.6em)[#align(right)[34%]]#h(2pt)#box(width: 0.9em)[▲]], [36],
  table.hline(stroke: 0.25pt + rgb("#CCCCCC")),
  [#h(1em)Nosmi], [190], [▲ 8.6%], [#box(width: 0.87cm, height: 5pt, fill: rgb("#008DC9"))#box(width: 0.43cm, height: 5pt, fill: rgb("#E6E6E6")) #h(3pt) #box(width: 2.6em)[#align(right)[67%]]#h(2pt)#box(width: 0.9em)[]], [99], [#box(width: 0.75cm, height: 5pt, fill: rgb("#008DC9"))#box(width: 0.55cm, height: 5pt, fill: rgb("#E6E6E6")) #h(3pt) #box(width: 2.6em)[#align(right)[58%]]#h(2pt)#box(width: 0.9em)[▲]], [23],
  table.hline(stroke: 0.25pt + rgb("#CCCCCC")),
  [#h(1em)Nosbelli], [218], [▲ 58%], [#box(width: 0.94cm, height: 5pt, fill: rgb("#008DC9"))#box(width: 0.36cm, height: 5pt, fill: rgb("#E6E6E6")) #h(3pt) #box(width: 2.6em)[#align(right)[72%]]#h(2pt)#box(width: 0.9em)[]], [99], [#box(width: 0.62cm, height: 5pt, fill: rgb("#008DC9"))#box(width: 0.68cm, height: 5pt, fill: rgb("#E6E6E6")) #h(3pt) #box(width: 2.6em)[#align(right)[47%]]#h(2pt)#box(width: 0.9em)[▲]], [18],
  table.hline(stroke: 0.25pt + rgb("#CCCCCC")),
  [#strong[Ostan]], [*4,550*], [*▲ 38%*], [#strong[#box(width: 0.84cm, height: 5pt, fill: rgb("#008DC9"))#box(width: 0.46cm, height: 5pt, fill: rgb("#E6E6E6")) #h(3pt) #box(width: 2.6em)[#align(right)[64%]]#h(2pt)#box(width: 0.9em)[]]], [*1,917*], [#strong[#box(width: 0.48cm, height: 5pt, fill: rgb("#008DC9"))#box(width: 0.82cm, height: 5pt, fill: rgb("#E6E6E6")) #h(3pt) #box(width: 2.6em)[#align(right)[37%]]#h(2pt)#box(width: 0.9em)[▲]]], [*350*],
  table.hline(stroke: 0.25pt + rgb("#CCCCCC")),
  [#h(1em)Feostfe], [1,451], [▲ 43%], [#box(width: 0.89cm, height: 5pt, fill: rgb("#008DC9"))#box(width: 0.41cm, height: 5pt, fill: rgb("#E6E6E6")) #h(3pt) #box(width: 2.6em)[#align(right)[68%]]#h(2pt)#box(width: 0.9em)[]], [624], [#box(width: 0.54cm, height: 5pt, fill: rgb("#008DC9"))#box(width: 0.76cm, height: 5pt, fill: rgb("#E6E6E6")) #h(3pt) #box(width: 2.6em)[#align(right)[42%]]#h(2pt)#box(width: 0.9em)[▲]], [115],
  table.hline(stroke: 0.25pt + rgb("#CCCCCC")),
  [#h(1em)Veil], [812], [▲ 41%], [#box(width: 0.85cm, height: 5pt, fill: rgb("#008DC9"))#box(width: 0.45cm, height: 5pt, fill: rgb("#E6E6E6")) #h(3pt) #box(width: 2.6em)[#align(right)[65%]]#h(2pt)#box(width: 0.9em)[]], [367], [#box(width: 0.56cm, height: 5pt, fill: rgb("#008DC9"))#box(width: 0.74cm, height: 5pt, fill: rgb("#E6E6E6")) #h(3pt) #box(width: 2.6em)[#align(right)[43%]]#h(2pt)#box(width: 0.9em)[▲]], [60],
  table.hline(stroke: 0.25pt + rgb("#CCCCCC")),
  [#h(1em)Velbelfe], [685], [▲ 32%], [#box(width: 0.79cm, height: 5pt, fill: rgb("#008DC9"))#box(width: 0.51cm, height: 5pt, fill: rgb("#E6E6E6")) #h(3pt) #box(width: 2.6em)[#align(right)[61%]]#h(2pt)#box(width: 0.9em)[]], [261], [#box(width: 0.46cm, height: 5pt, fill: rgb("#008DC9"))#box(width: 0.84cm, height: 5pt, fill: rgb("#E6E6E6")) #h(3pt) #box(width: 2.6em)[#align(right)[36%]]#h(2pt)#box(width: 0.9em)[▲]], [55],
  table.hline(stroke: 0.25pt + rgb("#CCCCCC")),
  [#h(1em)Tabar], [751], [▲ 45%], [#box(width: 0.85cm, height: 5pt, fill: rgb("#008DC9"))#box(width: 0.45cm, height: 5pt, fill: rgb("#E6E6E6")) #h(3pt) #box(width: 2.6em)[#align(right)[66%]]#h(2pt)#box(width: 0.9em)[]], [324], [#box(width: 0.37cm, height: 5pt, fill: rgb("#008DC9"))#box(width: 0.93cm, height: 5pt, fill: rgb("#E6E6E6")) #h(3pt) #box(width: 2.6em)[#align(right)[29%]]#h(2pt)#box(width: 0.9em)[▲]], [61],
  table.hline(stroke: 0.25pt + rgb("#CCCCCC")),
  [#h(1em)Feumlo], [587], [▲ 25%], [#box(width: 0.79cm, height: 5pt, fill: rgb("#008DC9"))#box(width: 0.51cm, height: 5pt, fill: rgb("#E6E6E6")) #h(3pt) #box(width: 2.6em)[#align(right)[60%]]#h(2pt)#box(width: 0.9em)[]], [242], [#box(width: 0.40cm, height: 5pt, fill: rgb("#008DC9"))#box(width: 0.90cm, height: 5pt, fill: rgb("#E6E6E6")) #h(3pt) #box(width: 2.6em)[#align(right)[31%]]#h(2pt)#box(width: 0.9em)[▲]], [36],
  table.hline(stroke: 0.25pt + rgb("#CCCCCC")),
  [#h(1em)Dateri], [264], [▲ 37%], [#box(width: 0.70cm, height: 5pt, fill: rgb("#008DC9"))#box(width: 0.60cm, height: 5pt, fill: rgb("#E6E6E6")) #h(3pt) #box(width: 2.6em)[#align(right)[54%]]#h(2pt)#box(width: 0.9em)[]], [99], [#box(width: 0.34cm, height: 5pt, fill: rgb("#008DC9"))#box(width: 0.96cm, height: 5pt, fill: rgb("#E6E6E6")) #h(3pt) #box(width: 2.6em)[#align(right)[26%]]#h(2pt)#box(width: 0.9em)[▲]], [23],
  table.hline(stroke: 0.8pt + rgb("#0F2D5B")))
#v(-0.35em)
#text(size: 7pt, fill: rgb("#595959"))[Same row order as the table above. ▲ marks positivity above 10%.]
]
#block(breakable: true, width: 100%)[
#text(size: 9pt, weight: "bold")[Contact follow-up by ward: 21 of 30 wards are below target]
#v(-0.3em)
#set text(size: 8pt)
#table(columns: (auto, 1fr, 1fr, 2fr, 1fr, 1fr),
  align: (left, right, right, right, right, right), stroke: none, inset: (x: 4pt, y: 2.6pt),
  table.hline(stroke: 0.8pt + rgb("#0F2D5B")),
  table.header(table.cell(align: left + bottom)[#text(fill: rgb("#595959"))[Health zone / ward]], table.cell(align: right + bottom)[#text(fill: rgb("#595959"))[Contacts listed]], table.cell(align: right + bottom)[#text(fill: rgb("#595959"))[Active contacts]], table.cell(align: right + bottom)[#text(fill: rgb("#595959"))[% followed up, target ≥ 90%]], table.cell(align: right + bottom)[#text(fill: rgb("#595959"))[% lost to follow-up]], table.cell(align: right + bottom)[#text(fill: rgb("#595959"))[Became cases]]),
  table.hline(stroke: 0.6pt + rgb("#595959")),
  table.cell(fill: rgb("#F7F7F7"))[#strong[Kirmi City (total)]], table.cell(fill: rgb("#F7F7F7"))[*6,354*], table.cell(fill: rgb("#F7F7F7"))[*4,980*], table.cell(fill: rgb("#F7F7F7"))[#strong[#box(width: 1.14cm, height: 5pt, fill: rgb("#DA484A"))#box(width: 0.16cm, height: 5pt, fill: rgb("#E6E6E6")) #h(3pt) #box(width: 2.6em)[#align(right)[88%]]#h(2pt)#box(width: 0.9em)[▼]]], table.cell(fill: rgb("#F7F7F7"))[*9.8%*], table.cell(fill: rgb("#F7F7F7"))[*582*],
  table.hline(stroke: 0.6pt + rgb("#595959")),
  [#strong[Renna]], [*997*], [*784*], [#strong[#box(width: 1.13cm, height: 5pt, fill: rgb("#DA484A"))#box(width: 0.17cm, height: 5pt, fill: rgb("#E6E6E6")) #h(3pt) #box(width: 2.6em)[#align(right)[87%]]#h(2pt)#box(width: 0.9em)[▼]]], table.cell(fill: rgb("#F5DBD9"))[*11%*], [*82*],
  table.hline(stroke: 0.25pt + rgb("#CCCCCC")),
  [#h(1em)Renlo], [111], [80], [#box(width: 1.05cm, height: 5pt, fill: rgb("#DA484A"))#box(width: 0.25cm, height: 5pt, fill: rgb("#E6E6E6")) #h(3pt) #box(width: 2.6em)[#align(right)[81%]]#h(2pt)#box(width: 0.9em)[▼]], table.cell(fill: rgb("#F5DBD9"))[15%], [10],
  table.hline(stroke: 0.25pt + rgb("#CCCCCC")),
  [#h(1em)Lira], [382], [300], [#box(width: 1.12cm, height: 5pt, fill: rgb("#DA484A"))#box(width: 0.18cm, height: 5pt, fill: rgb("#E6E6E6")) #h(3pt) #box(width: 2.6em)[#align(right)[86%]]#h(2pt)#box(width: 0.9em)[▼]], table.cell(fill: rgb("#F5DBD9"))[12%], [29],
  table.hline(stroke: 0.25pt + rgb("#CCCCCC")),
  [#h(1em)Vakir], [269], [208], [#box(width: 1.13cm, height: 5pt, fill: rgb("#DA484A"))#box(width: 0.17cm, height: 5pt, fill: rgb("#E6E6E6")) #h(3pt) #box(width: 2.6em)[#align(right)[87%]]#h(2pt)#box(width: 0.9em)[▼]], [9.7%], [25],
  table.hline(stroke: 0.25pt + rgb("#CCCCCC")),
  [#h(1em)Nosbelli], [59], [49], [#box(width: 1.17cm, height: 5pt, fill: rgb("#008DC9"))#box(width: 0.13cm, height: 5pt, fill: rgb("#E6E6E6")) #h(3pt) #box(width: 2.6em)[#align(right)[90%]]#h(2pt)#box(width: 0.9em)[]], [6.8%], [4],
  table.hline(stroke: 0.25pt + rgb("#CCCCCC")),
  [#h(1em)Nosmi], [81], [65], [#box(width: 1.19cm, height: 5pt, fill: rgb("#008DC9"))#box(width: 0.11cm, height: 5pt, fill: rgb("#E6E6E6")) #h(3pt) #box(width: 2.6em)[#align(right)[91%]]#h(2pt)#box(width: 0.9em)[]], [8.6%], [9],
  table.hline(stroke: 0.25pt + rgb("#CCCCCC")),
  [#h(1em)Sanos], [95], [82], [#box(width: 1.19cm, height: 5pt, fill: rgb("#008DC9"))#box(width: 0.11cm, height: 5pt, fill: rgb("#E6E6E6")) #h(3pt) #box(width: 2.6em)[#align(right)[92%]]#h(2pt)#box(width: 0.9em)[]], [7.4%], [5],
  table.hline(stroke: 0.25pt + rgb("#CCCCCC")),
  [#strong[Lifelo]], [*1,820*], [*1,423*], [#strong[#box(width: 1.13cm, height: 5pt, fill: rgb("#DA484A"))#box(width: 0.17cm, height: 5pt, fill: rgb("#E6E6E6")) #h(3pt) #box(width: 2.6em)[#align(right)[87%]]#h(2pt)#box(width: 0.9em)[▼]]], [*9.9%*], [*163*],
  table.hline(stroke: 0.25pt + rgb("#CCCCCC")),
  [#h(1em)Mimo], [156], [121], [#box(width: 1.08cm, height: 5pt, fill: rgb("#DA484A"))#box(width: 0.22cm, height: 5pt, fill: rgb("#E6E6E6")) #h(3pt) #box(width: 2.6em)[#align(right)[83%]]#h(2pt)#box(width: 0.9em)[▼]], table.cell(fill: rgb("#F5DBD9"))[12%], [9],
  table.hline(stroke: 0.25pt + rgb("#CCCCCC")),
  [#h(1em)Ostsa], [390], [311], [#box(width: 1.13cm, height: 5pt, fill: rgb("#DA484A"))#box(width: 0.17cm, height: 5pt, fill: rgb("#E6E6E6")) #h(3pt) #box(width: 2.6em)[#align(right)[87%]]#h(2pt)#box(width: 0.9em)[▼]], [9.7%], [28],
  table.hline(stroke: 0.25pt + rgb("#CCCCCC")),
  [#h(1em)Lilo], [108], [81], [#box(width: 1.13cm, height: 5pt, fill: rgb("#DA484A"))#box(width: 0.17cm, height: 5pt, fill: rgb("#E6E6E6")) #h(3pt) #box(width: 2.6em)[#align(right)[87%]]#h(2pt)#box(width: 0.9em)[▼]], table.cell(fill: rgb("#F5DBD9"))[11%], [13],
  table.hline(stroke: 0.25pt + rgb("#CCCCCC")),
  [#h(1em)Dabel], [1,108], [859], [#box(width: 1.14cm, height: 5pt, fill: rgb("#DA484A"))#box(width: 0.16cm, height: 5pt, fill: rgb("#E6E6E6")) #h(3pt) #box(width: 2.6em)[#align(right)[88%]]#h(2pt)#box(width: 0.9em)[▼]], [9.7%], [111],
  table.hline(stroke: 0.25pt + rgb("#CCCCCC")),
  [#h(1em)Feka], [27], [22], [#box(width: 1.16cm, height: 5pt, fill: rgb("#DA484A"))#box(width: 0.14cm, height: 5pt, fill: rgb("#E6E6E6")) #h(3pt) #box(width: 2.6em)[#align(right)[89%]]#h(2pt)#box(width: 0.9em)[▼]], [7.4%], [2],
  table.hline(stroke: 0.25pt + rgb("#CCCCCC")),
  [#h(1em)Torve], [31], [29], [#box(width: 1.22cm, height: 5pt, fill: rgb("#008DC9"))#box(width: 0.08cm, height: 5pt, fill: rgb("#E6E6E6")) #h(3pt) #box(width: 2.6em)[#align(right)[94%]]#h(2pt)#box(width: 0.9em)[]], [6.5%], [0],
  table.hline(stroke: 0.25pt + rgb("#CCCCCC")),
  [#strong[Mita]], [*1,697*], [*1,303*], [#strong[#box(width: 1.14cm, height: 5pt, fill: rgb("#DA484A"))#box(width: 0.16cm, height: 5pt, fill: rgb("#E6E6E6")) #h(3pt) #box(width: 2.6em)[#align(right)[88%]]#h(2pt)#box(width: 0.9em)[▼]]], [*9.8%*], [*186*],
  table.hline(stroke: 0.25pt + rgb("#CCCCCC")),
  [#h(1em)Sakari], [148], [105], [#box(width: 1.10cm, height: 5pt, fill: rgb("#DA484A"))#box(width: 0.20cm, height: 5pt, fill: rgb("#E6E6E6")) #h(3pt) #box(width: 2.6em)[#align(right)[84%]]#h(2pt)#box(width: 0.9em)[▼]], table.cell(fill: rgb("#F5DBD9"))[11%], [20],
  table.hline(stroke: 0.25pt + rgb("#CCCCCC")),
  [#h(1em)Koli], [37], [32], [#box(width: 1.12cm, height: 5pt, fill: rgb("#DA484A"))#box(width: 0.18cm, height: 5pt, fill: rgb("#E6E6E6")) #h(3pt) #box(width: 2.6em)[#align(right)[86%]]#h(2pt)#box(width: 0.9em)[▼]], [8.1%], [0],
  table.hline(stroke: 0.25pt + rgb("#CCCCCC")),
  [#h(1em)Barko], [222], [170], [#box(width: 1.14cm, height: 5pt, fill: rgb("#DA484A"))#box(width: 0.16cm, height: 5pt, fill: rgb("#E6E6E6")) #h(3pt) #box(width: 2.6em)[#align(right)[87%]]#h(2pt)#box(width: 0.9em)[▼]], table.cell(fill: rgb("#F5DBD9"))[11%], [24],
  table.hline(stroke: 0.25pt + rgb("#CCCCCC")),
  [#h(1em)Ilvelko], [1,056], [807], [#box(width: 1.14cm, height: 5pt, fill: rgb("#DA484A"))#box(width: 0.16cm, height: 5pt, fill: rgb("#E6E6E6")) #h(3pt) #box(width: 2.6em)[#align(right)[88%]]#h(2pt)#box(width: 0.9em)[▼]], table.cell(fill: rgb("#F5DBD9"))[10%], [118],
  table.hline(stroke: 0.25pt + rgb("#CCCCCC")),
  [#h(1em)Anrentor], [215], [171], [#box(width: 1.18cm, height: 5pt, fill: rgb("#008DC9"))#box(width: 0.12cm, height: 5pt, fill: rgb("#E6E6E6")) #h(3pt) #box(width: 2.6em)[#align(right)[91%]]#h(2pt)#box(width: 0.9em)[]], [7.0%], [24],
  table.hline(stroke: 0.25pt + rgb("#CCCCCC")),
  [#h(1em)Vami], [19], [18], [#box(width: 1.23cm, height: 5pt, fill: rgb("#008DC9"))#box(width: 0.07cm, height: 5pt, fill: rgb("#E6E6E6")) #h(3pt) #box(width: 2.6em)[#align(right)[95%]]#h(2pt)#box(width: 0.9em)[]], [5.3%], [0],
  table.hline(stroke: 0.25pt + rgb("#CCCCCC")),
  [#strong[Renren]], [*1,044*], [*824*], [#strong[#box(width: 1.14cm, height: 5pt, fill: rgb("#DA484A"))#box(width: 0.16cm, height: 5pt, fill: rgb("#E6E6E6")) #h(3pt) #box(width: 2.6em)[#align(right)[88%]]#h(2pt)#box(width: 0.9em)[▼]]], [*9.4%*], [*94*],
  table.hline(stroke: 0.25pt + rgb("#CCCCCC")),
  [#h(1em)Kopolko], [574], [440], [#box(width: 1.13cm, height: 5pt, fill: rgb("#DA484A"))#box(width: 0.17cm, height: 5pt, fill: rgb("#E6E6E6")) #h(3pt) #box(width: 2.6em)[#align(right)[87%]]#h(2pt)#box(width: 0.9em)[▼]], table.cell(fill: rgb("#F5DBD9"))[11%], [57],
  table.hline(stroke: 0.25pt + rgb("#CCCCCC")),
  [#h(1em)Marte], [75], [60], [#box(width: 1.13cm, height: 5pt, fill: rgb("#DA484A"))#box(width: 0.17cm, height: 5pt, fill: rgb("#E6E6E6")) #h(3pt) #box(width: 2.6em)[#align(right)[87%]]#h(2pt)#box(width: 0.9em)[▼]], table.cell(fill: rgb("#F5DBD9"))[12%], [5],
  table.hline(stroke: 0.25pt + rgb("#CCCCCC")),
  [#h(1em)Zenmisa], [50], [40], [#box(width: 1.14cm, height: 5pt, fill: rgb("#DA484A"))#box(width: 0.16cm, height: 5pt, fill: rgb("#E6E6E6")) #h(3pt) #box(width: 2.6em)[#align(right)[88%]]#h(2pt)#box(width: 0.9em)[▼]], [10%], [4],
  table.hline(stroke: 0.25pt + rgb("#CCCCCC")),
  [#h(1em)Dukir], [113], [95], [#box(width: 1.15cm, height: 5pt, fill: rgb("#DA484A"))#box(width: 0.15cm, height: 5pt, fill: rgb("#E6E6E6")) #h(3pt) #box(width: 2.6em)[#align(right)[88%]]#h(2pt)#box(width: 0.9em)[▼]], [8.8%], [5],
  table.hline(stroke: 0.25pt + rgb("#CCCCCC")),
  [#h(1em)Umanve], [185], [149], [#box(width: 1.19cm, height: 5pt, fill: rgb("#008DC9"))#box(width: 0.11cm, height: 5pt, fill: rgb("#E6E6E6")) #h(3pt) #box(width: 2.6em)[#align(right)[91%]]#h(2pt)#box(width: 0.9em)[]], [5.9%], [20],
  table.hline(stroke: 0.25pt + rgb("#CCCCCC")),
  [#h(1em)Pollitor], [47], [40], [#box(width: 1.19cm, height: 5pt, fill: rgb("#008DC9"))#box(width: 0.11cm, height: 5pt, fill: rgb("#E6E6E6")) #h(3pt) #box(width: 2.6em)[#align(right)[91%]]#h(2pt)#box(width: 0.9em)[]], [2.1%], [3],
  table.hline(stroke: 0.25pt + rgb("#CCCCCC")),
  [#strong[Ostan]], [*796*], [*646*], [#strong[#box(width: 1.15cm, height: 5pt, fill: rgb("#DA484A"))#box(width: 0.15cm, height: 5pt, fill: rgb("#E6E6E6")) #h(3pt) #box(width: 2.6em)[#align(right)[88%]]#h(2pt)#box(width: 0.9em)[▼]]], [*9.3%*], [*57*],
  table.hline(stroke: 0.25pt + rgb("#CCCCCC")),
  [#h(1em)Velbelfe], [109], [81], [#box(width: 1.07cm, height: 5pt, fill: rgb("#DA484A"))#box(width: 0.23cm, height: 5pt, fill: rgb("#E6E6E6")) #h(3pt) #box(width: 2.6em)[#align(right)[83%]]#h(2pt)#box(width: 0.9em)[▼]], table.cell(fill: rgb("#F5DBD9"))[16%], [9],
  table.hline(stroke: 0.25pt + rgb("#CCCCCC")),
  [#h(1em)Tabar], [120], [94], [#box(width: 1.09cm, height: 5pt, fill: rgb("#DA484A"))#box(width: 0.21cm, height: 5pt, fill: rgb("#E6E6E6")) #h(3pt) #box(width: 2.6em)[#align(right)[84%]]#h(2pt)#box(width: 0.9em)[▼]], table.cell(fill: rgb("#F5DBD9"))[12%], [7],
  table.hline(stroke: 0.25pt + rgb("#CCCCCC")),
  [#h(1em)Dateri], [41], [33], [#box(width: 1.11cm, height: 5pt, fill: rgb("#DA484A"))#box(width: 0.19cm, height: 5pt, fill: rgb("#E6E6E6")) #h(3pt) #box(width: 2.6em)[#align(right)[85%]]#h(2pt)#box(width: 0.9em)[▼]], table.cell(fill: rgb("#F5DBD9"))[12%], [2],
  table.hline(stroke: 0.25pt + rgb("#CCCCCC")),
  [#h(1em)Veil], [162], [128], [#box(width: 1.13cm, height: 5pt, fill: rgb("#DA484A"))#box(width: 0.17cm, height: 5pt, fill: rgb("#E6E6E6")) #h(3pt) #box(width: 2.6em)[#align(right)[87%]]#h(2pt)#box(width: 0.9em)[▼]], [9.9%], [13],
  table.hline(stroke: 0.25pt + rgb("#CCCCCC")),
  [#h(1em)Feumlo], [80], [68], [#box(width: 1.15cm, height: 5pt, fill: rgb("#DA484A"))#box(width: 0.15cm, height: 5pt, fill: rgb("#E6E6E6")) #h(3pt) #box(width: 2.6em)[#align(right)[89%]]#h(2pt)#box(width: 0.9em)[▼]], [7.5%], [3],
  table.hline(stroke: 0.25pt + rgb("#CCCCCC")),
  [#h(1em)Feostfe], [284], [242], [#box(width: 1.21cm, height: 5pt, fill: rgb("#008DC9"))#box(width: 0.09cm, height: 5pt, fill: rgb("#E6E6E6")) #h(3pt) #box(width: 2.6em)[#align(right)[93%]]#h(2pt)#box(width: 0.9em)[]], [5.6%], [23],
  table.hline(stroke: 0.8pt + rgb("#0F2D5B")))
#v(-0.35em)
#text(size: 7pt, fill: rgb("#595959"))[Health zones in bold, sorted by % followed up (lowest first); wards sorted the same way within each zone.]
]



