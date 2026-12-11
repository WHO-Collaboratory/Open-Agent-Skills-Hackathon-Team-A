---
name: hospital-burden
description: "Answers whether hospitals can cope: measures hospital severity and burden from a case line list — the case hospitalisation ratio, the hospital fatality ratio (naive, resolved, delay-adjusted and competing-risks), onset to admission and length of stay, and daily bed occupancy per hospital against capacity in three scenarios, with reporting-delay warnings, weekly admissions, admission rates and referral flows. Use when asked how many cases need hospital care, how many hospitalised patients die, whether hospitals are over capacity, length of stay, bed occupancy or hospital burden in an outbreak. Works with any column names through a short config."
compatibility: Python
---

# Hospital burden — "Can hospitals cope?"

The script does the calculations. **It is not the whole analysis.** The
checks and sensitivity analyses below are required, and each must appear in
the report with its numbers. Then look for anything else unusual.

## Inputs
- **Required:** the analysis-ready line list (C3, from `clean-linelist`)
  with an admission date or hospital name, and an outcome.
- **Required:** the extract (reference) date.
- **Optional:**
  - outcome, discharge, onset, report and test dates;
  - age, sex and area;
  - a beds table;
  - a population table (for admission rates).

## Tools and resources
- Python 3 with pandas, numpy, scipy and matplotlib.
- `scripts/hospital_burden.py` and `scripts/epi_common.py` (synced copy —
  the canonical `epi_common.py` lives in `estimate-severity/scripts/`).
- `references/config.md`: config format, shared with `estimate-severity`
  (reuse its `severity_config.json` and add the `beds` / `population` /
  `hospital_plot_stratum` keys).
- `references/methods.md`: HFR estimators and occupancy scenarios.
- **Upstream** (by name): `estimate-delays` owns the C6 delay cache
  (`outputs/modelling/cache/delays/<delay_id>/delay_params.json`). The
  script fits its own hospital delays (censoring- and truncation-adjusted);
  when the cache holds accepted fits for the same delays (onset→admission,
  admission→death, length of stay), compare them with the script's fits in
  the report and flag any disagreement.

## Instructions
1. **Inspect the data.**
   - Which columns record admission, hospital, discharge, outcome and test
     dates? How complete is each?
   - Do hospital names match the beds table?
   - The situation brief: extract date, official totals, beds, which
     hospital is a referral hospital.
   - **Never print names or identifiers.**
2. **Write `severity_config.json`** in `outputs/modelling/hospital/` (or
   reuse `estimate-severity`'s and add the hospital keys). Map the `test`
   and `report` roles if they exist: they are needed for the occupancy
   scenarios and the reporting-delay warning. Data from the cleaning
   pipeline is already deduplicated: set `dedupe.enabled: false` and say so.
3. **Run** from the project root:
   ```bash
   python3 .agents/skills/hospital-burden/scripts/hospital_burden.py \
     --config outputs/modelling/hospital/severity_config.json \
     --out outputs/modelling/hospital
   ```
4. **Required checks.** Report each with its numbers, from
   `hospital_log.txt`:
   1. **Duplicates removed** (or dedupe off because the pipeline already
      ran); totals compared with the official figures in the brief (report
      every discrepancy with both numbers).
   2. **Admission fields:** admitted patients without an admission date
      (imputed how); hospital named but no date.
   3. **Outcome fields:** outcome date but no outcome; outcome but no date.
   4. **Patients pending for longer than the 95th percentile of stay**
      (probably missing follow-up).
   5. **Reporting delay** from admission to the line list, and how many
      recent days are incomplete. **Do not describe a recent fall in
      admissions or occupancy as real if it falls in the incomplete
      period.**
5. **Required sensitivity analyses.** Report each:
   - **HFR:** competing-risks (Aalen–Johansen) and delay-adjusted
     (Nishiura) side by side, with naive and resolved as bounds. If the two
     adjusted estimates differ by more than their CIs, say so and explain
     the difference (see methods.md).
   - **HFR with blank outcomes** (outcome date but no outcome) counted as
     deaths, and as recoveries.
   - **HFR including unconfirmed cases.**
   - **Occupancy in three scenarios:**
     - lower = confirmed only;
     - **main** = confirmed + unconfirmed, with ruled-out patients counted
       until their negative test;
     - upper = all admitted alerts.

     Beds are used by everyone admitted, not only confirmed cases, so **use
     the main scenario for capacity statements** and give the range.
6. **Then look for anything else unusual in the data and report it.**
   Examples:
   - a hospital whose admissions stop;
   - a rising share of untested (suspected) admissions, which may mean a
     testing backlog;
   - an area with a much higher admission rate;
   - stays of 0 days or very long stays.
7. **Interpret.**
   - Share of cases admitted (CHR among cases past the 95th percentile of
     onset to admission).
   - HFR: **headline is the range from Nishiura to Aalen–Johansen** (row
     "HFR headline range"), not a single method. Say what would decide
     between them (are blank and long-pending outcomes unrecorded deaths or
     unrecorded discharges?).
   - Deaths outside hospital.
   - Length of stay by outcome.
   - Hospitals over capacity: when, for how long, and now.
   - **Current occupancy: say the error could go either way** (missing
     recent admissions push it up; pending patients who may have left push
     it down). Do not write "probably higher" or "probably lower" without a
     hospital census.
   - Referral load. Admission rates per 100,000 if population is given.

## Outputs
All in `outputs/modelling/hospital/` (C7):
- **Tables:** `hospital_ratios.csv`, `hospital_by_stratum.csv`,
  `length_of_stay.csv`, `capacity.csv` (all scenarios),
  `occupancy_daily.csv`, `weekly_admissions_by_class.csv`,
  `admission_flows.csv`, `hospital_log.txt`.
- **Figures:**
  - `occupancy.png`: main line, lower–upper range, beds, incomplete period
    shaded;
  - `hospital_severity.png`: ratios, by area, weekly admissions by class.
- **`hospital_report.md`:** **at most 1,000 words** (tables excluded). Put
  detail in tables, not prose; one line per check. Sections in order:
  1. Summary for decision-makers (5 bullets maximum);
  2. Capacity table (main scenario, with range);
  3. Severity;
  4. Checks done (step 4);
  5. Sensitivity analyses (step 5);
  6. Other unusual findings (step 6);
  7. Assumptions and limitations;
  8. What a person must check.

If writing the report file fails, put the whole report in your reply.

## Success criteria
- Every check in step 4 and every sensitivity analysis in step 5 is
  reported with numbers.
- Capacity is stated from the main scenario, with the range. The incomplete
  recent period is flagged.
- Discrepancies with official totals are reported.
- CHR is given with a 95% CI; HFR as a range across methods with the widest
  CI (CI bounds finite and in [0, 1], including when deaths are zero).
- Current occupancy is described as uncertain in both directions unless
  confirmed.
- The report is at most 1,000 words.
- No personal identifiers appear in any output.

## Limitations and human review
- **Occupancy is reconstructed from the line list:** it depends on imputed
  admission and end dates, and covers outbreak patients only.
- **No discharge date:** the outcome date stands in for discharge.
- **Admission criteria:** these change (e.g. when beds are full), which
  changes the CHR and HFR.
- **Severity vs burden:** this skill answers an operational-capacity
  question on hospital data; population severity (CFR, IFR) belongs to
  `estimate-severity` and is not re-estimated here.
- **Before use:** hospital staff should confirm bed numbers and current
  occupancy.
