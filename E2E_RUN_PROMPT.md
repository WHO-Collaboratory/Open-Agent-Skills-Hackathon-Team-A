# E2E run prompt

Paste the text below into a **fresh chat** in this repository (branch
`new-architecture`). Expect a long run with a few pauses where it needs a
real decision (cleaning config, anonymisation choices).

---

Hi — I'm supporting the response to the kentrovirus disease outbreak in Ante
District, Kirriia (pop. 350,000, five sub-counties), and I'd like you to run
the full analysis end to end with our skills, right here on this branch.

The raw export is `data-scenario-A/raw/outbreak_data_2027-01-09.xlsx` — taken
on the morning of 9 January 2027, complete through the 8th, with a data
dictionary inside. Sub-county boundaries with populations are in
`data-scenario-A/raw/areas.geojson`. The first known case had onset on
6 July 2026 in Tesasa. Cases are confirmed by testing (positive = confirmed,
negative = not a case, untested still suspected). The names are fictional but
treat them as real personal data.

Take it from intake and cleaning all the way through to a sitrep: profile and
clean the data (show me the proposed cleaning config once before applying
it), make an internally-shareable anonymised version, pull together what's
known about the disease — it's a newly recognised virus, so lean on analogous
real diseases and cite every number — then describe the outbreak by time,
place and person, and tell me how the surveillance system itself is doing
(timeliness, completeness, testing coverage by sub-county, contact tracing).
Estimate the delays from the data (nothing is given), then transmission — Rt,
growth, doubling time — a nowcast and a short forecast, severity (CFR, and
IFR if the serology stretches that far), hospital burden if the admissions
data supports it, and whether the contact tracing we started on 2 December
2026 has actually reduced transmission. Wrap up with figures and a daily
sitrep I could hand to the taskforce (neutral branding, data to 8 January),
then the workflow flowmap and your run review so I can see what ran, on what
assumptions and priors, and how the chain held together.

House rules: the project layout skill decides where files go; never touch
`raw/`; commit as you finish each stage on this branch, but never the
`secure/` folder or unmasked personal data outside the data folder. Ask me
only when you genuinely need a decision or a skill's stop condition fires —
otherwise go with sensible defaults and write down what you chose, plus the
run metadata as you go. If a package won't install, use the documented
fallback and say so. Give me a short status note at the end of each stage.
