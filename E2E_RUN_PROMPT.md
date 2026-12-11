# E2E run prompt

Paste the prompt below into a **fresh chat** in this repository (branch
`new-architecture`). It kicks off the full pipeline, stages 1–7. Expect a
long run with a handful of confirmation pauses (cleaning config,
anonymisation, audience choices).

---

Use the outbreak-workflow skill to run the complete end-to-end outbreak
analysis in this repository, stages 1 through 7, working directly in this
working tree on the current branch (`new-architecture`).

**Run context** (use this to fill `run_config.yaml` and skill configs
instead of asking me again):

- Disease: kentrovirus disease — a newly recognised virus; for literature
  priors treat it as novel and use analogous real diseases.
- Place: Ante District, Kirriia — population 350,000, 5 sub-counties;
  boundaries with population and area in `data-scenario-A/raw/areas.geojson`.
- Data: `data-scenario-A/raw/outbreak_data_2027-01-09.xlsx` — the raw
  export, including its data dictionary sheet. Extract taken on the morning
  of 2027-01-09; complete through end of 2027-01-08. Treat names as real
  personal data.
- Study period: 2026-07-06 (earliest known onset, in Tesasa) to 2027-01-08.
- Case classification: tested positive = Confirmed, tested negative = Not a
  case, untested = Suspected.
- Intervention to assess: contact tracing with isolation of notified cases
  and quarantine of contacts, started 2026-12-02; coverage incomplete.
- Languages in the data: English.
- No parameter estimates are provided: estimate the delays the analysis
  needs from the data, and cite the source of any value taken from the
  literature.

**What I want from the run:**

1. Stage 1: `data-intake` on the raw workbook; then `clean-linelist` (all
   five modules — show me the proposed cleaning config once, in one
   consolidated message); then `anonymise-data` at the internal sharing
   level.
2. Stage 2: `outbreak-priors` (novel pathogen → analogous diseases, cited).
3. Stage 3: `descriptive-aggregates` (time, place, person) and
   `surveillance-indicators` (timeliness, completeness, investigation and
   testing coverage by sub-county, contact-tracing performance).
4. Stage 4: `estimate-delays` — at least onset→report, onset→admission,
   onset→death, onset→recovery; serial interval if the contact data
   supports it.
5. Stage 5: `model-transmission` (Rt, growth, doubling time);
   `project-incidence` (nowcast + a default-horizon forecast);
   `intervention-impact` with breakpoint 2026-12-02; `estimate-severity`
   (CFR always; IFR if a serosurvey sheet exists); `hospital-burden` if the
   data has admissions/hospital capacity.
6. Stage 6: `epi-figures`, then `daily-sitrep` as the reporting product
   (neutral branding, data up to 2027-01-08).
7. Stage 7: run `e2e-workflow-review` to produce the flowmap, then
   `workflow-run-review` to close the run.

**Ground rules:**

- `project-organisation` governs every path. `raw/` is read-only; cleaned
  workbooks go to `data-scenario-A/processed/`; all results under
  `outputs/`.
- Ask me only at genuine decision gates (cleaning config confirmation,
  anonymisation classification, anything a skill's stop condition raises).
  Everywhere else proceed with the skill's proposed defaults and record the
  decision in the run log.
- Honour every skill's stop conditions — if a stage stops, report where and
  why rather than working around it.
- Record run metadata in the workflow run log as you go (start/end time,
  model, agents used, token usage where known; "not recorded" otherwise).
- Commit at the end of each stage on this branch with a message
  `e2e run: stage N — <what>`. Never commit `data-scenario-A/secure/`
  (pseudonym key/secret) or any file containing unmasked personal values
  outside the data folder.
- If a package cannot be installed (e.g. CmdStan, sf, epishiny), follow the
  skill's stated fallback and say so; do not silently substitute methods.

Start now with stage 1 and give me a one-paragraph status at the end of
each stage.
