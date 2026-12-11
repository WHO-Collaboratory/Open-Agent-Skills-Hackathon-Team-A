---
name: severity-cfr
description: Estimates disease severity as the case fatality ratio (CFR) during an epidemic, from a case line list or from aggregated case and death counts. Reports a competing-outcomes CFR (headline) plus the naive, resolved and delay-adjusted (Nishiura) CFR with confidence intervals, required data checks, sensitivity analyses, and breakdowns by age, sex, area and time. Use when asked how deadly or severe an outbreak is, for a CFR or case fatality rate, for mortality among cases, or for severity by subgroup or over time. Works with any column names and outcome codes through a short config.
---

# Case fatality ratio (CFR) during an outbreak

During an outbreak, deaths ÷ cases gives the wrong answer:
- **too low** if cases still ill are counted as survivors;
- **too high** if only cases with an outcome are counted, because deaths are
  recorded sooner than recoveries.

The headline is a **competing-outcomes CFR**. It models death and recovery delays
together, so it uses every record, including those with an outcome date but no outcome
type. The Nishiura delay-adjusted CFR is a cross-check, and the two simple estimates
are bounds. With aggregate counts (or fewer than 10 dated recoveries), the headline is
the Nishiura CFR.

The script does the calculations. **It is not the whole analysis.** The checks and
sensitivity analyses below are required, and each must appear in the report with its
numbers. Then look for anything else unusual.

## Inputs
- **Required:** a case line list (one row per case or alert), in CSV, Excel or
  Parquet. It needs an outcome column and an onset, report or test date.
- **Or:** counts of new cases and deaths by date (`format: aggregate`), plus a delay
  distribution with its source.
- **Optional:** case classification, outcome date, age, sex and area.
- **Required:** the extract date and any official totals (e.g. in a situation report),
  to compare with.

## Tools and resources
- Python 3 with pandas, numpy, scipy, matplotlib and openpyxl.
- `scripts/cfr.py`: estimates, sensitivity rows, tables, figure.
- `scripts/epi_common.py`: data mapping, duplicate removal, delay fitting.
  Delays use double interval censoring (both dates recorded to the day) and a
  right-truncation correction.
- `scripts/cfr_cfrnow.R` (optional): Bayesian cross-check with the R package
  `cfrnow` (epiforecasts). Needs R, `cfrnow` and CmdStan; skip it if they are missing.
- `references/config.md`: map any dataset onto the standard roles. Read it before step 2.
- `references/methods.md`: estimators and biases. Read it before writing the report.

## Instructions
1. **Inspect the data.**
   - Sheets, column names, types, missing values.
   - Distinct values of the classification and outcome columns.
   - The data dictionary and the situation brief: extract date, case definitions,
     official totals.
   - **Never print names or identifiers.** Show counts only.
2. **Write `severity_config.json`** in the output folder (see `references/config.md`).
   - List every code explicitly; do not rely on guessed synonyms.
   - If a code's meaning is unclear, ask the user; if you cannot ask, choose, state
     the choice and add a sensitivity analysis for it.
3. **Run** from the project root:
   ```bash
   python3 .agents/skills/severity-cfr/scripts/cfr.py --config <out>/severity_config.json --out <out>
   ```
   - Add `--delay-json <file>` (onset to death) and `--recovery-delay-json <file>`
     (onset to recovery) if fits from `delay-distributions` exist.
   - Default output folder: `outputs/severity_cfr/`.
   - **Optional Bayesian cross-check** (only if `Rscript -e 'library(cfrnow); cmdstanr::cmdstan_path()'`
     works; otherwise say it was not run). Rerun with
     `--export-linelist <tmpdir>/cfrnow_input.csv`, where `<tmpdir>` is a temporary folder
     **outside** the output folder, then
     `Rscript .agents/skills/severity-cfr/scripts/cfr_cfrnow.R --input <tmpdir>/cfrnow_input.csv --ref <reference date> --out <out>`.
     The R script deletes the input file (record-level dates can re-identify people);
     check it is gone. Report the cfrnow estimate next to the headline and say whether
     they agree. It is a cross-check, not the headline: it leaves out records with an
     outcome date but no outcome type.
4. **Required checks.** Read `cfr_log.txt` and report each with its numbers:
   1. **Duplicates:** how many were removed, and how; any repeated ids that remain.
      If the data came from the cleaning pipeline (`linelist-deduplication`), set
      `"dedupe": {"enabled": false}` and say so: do not remove duplicates twice.
   2. **Codes:** every classification and outcome value is mapped; none unmapped.
   3. **Totals vs official figures:** records, cases by class and deaths compared with
      the brief. **Report every discrepancy with both numbers.** Do not force them to match.
   4. **Inconsistent outcome fields:** records with an outcome date but no outcome, and
      with an outcome but no date.
   5. **Dates:** missing onset dates (how many were imputed, how many dropped); dates
      out of order.
   6. **Follow-up, two groups kept apart:**
      - **untyped outcomes** (an outcome date but no outcome type): how many, and their
        median delay against deaths' and recoveries'. Say what they probably are.
      - **truly pending** (no outcome, no date) older than the 95th percentile of the
        delay to death: evidence of incomplete follow-up.
      - Do not count untyped outcomes as "pending" in this check.
   7. **Non-cases:** deaths among records that tested negative (excluded; report the number).
5. **Required sensitivity analyses.** The script produces these rows in
   `cfr_summary.csv`; report them as a table and say which change the conclusion:
   - including unconfirmed (suspected/probable) cases, all and weighted by test positivity;
   - complete cases only (no imputed dates);
   - the Nishiura CFR with untyped outcomes excluded;
   - records with an outcome date but no outcome counted as deaths, and as recoveries
     (the range these give is reported with the headline; use the competing-outcomes
     column, because in the Nishiura column "as recoveries" equals the primary);
   - delay fitted without the right-truncation correction.

   Give a 95% CI for the naive and resolved bounds as well as the headline, and say
   how many records each estimate uses (from the totals to the analysed set, step by step).
6. **Then look for anything else unusual in the data and report it.** Examples:
   - an area or period with a very different CFR or testing rate;
   - deaths with no onset date;
   - outcome recording that stops at some date;
   - totals that don't add up.

   Use your own small checks for these if needed.
7. **Interpret** using `references/methods.md`:
   - headline = primary competing-outcomes CFR (`co_cfr`, profile CI `co_lo`–`co_hi`;
     bootstrap CI in the log), with the range across treatments of untyped outcomes
     (`range_lo`–`range_hi`);
   - cross-check = Nishiura (`adjusted_cfr`); explain any gap between the two;
   - bounds = naive and resolved CFR;
   - breakdowns by age, sex, area and time: interpret only rows with
     `reliable = True` (≥ 30 cases, ≥ 10 closed outcomes, ≥ 70% of outcomes expected
     by now);
   - claim a difference between groups only if the CIs do not overlap **and** the
     heterogeneity test agrees. If they disagree, call it "a signal to check", not a
     difference. Never say "no effect": say "no clear difference" and give the CIs.
8. **Stop and tell the user, rather than reporting a CFR, when:**
   - there are fewer than 10 deaths and 10 recoveries;
   - `expected_resolved_share` < 0.5 overall;
   - no usable date and no delay can be supplied (give naive and resolved as bounds only).

## Outputs
In the output folder:
- **`severity_config.json`:** the mapping used.
- **`cfr_summary.csv`:** primary estimate and all sensitivity rows.
- **`cfr_by_stratum.csv`** and **`cfr_by_period.csv`**, each with a `reliable` flag.
- **`cfr_figure.png`**, **`delay_used.json`**, **`recovery_delay_used.json`** and **`cfr_log.txt`**.
- If the cross-check ran: **`cfrnow_summary.csv`**, **`cfrnow_figure.png`**, **`cfrnow_log.txt`**.
  Never leave the record-level input file in the outputs.
- **`cfr_report.md`:** **at most 1,000 words** (tables excluded), with these sections in order. Put detail in tables, not prose:
  1. **Headline:** CFR, 95% CI, which cases, data as of which date.
  2. **Bounds** (naive, resolved) and why they differ.
  3. **Who and when:** reliable breakdowns only.
  4. **Checks done:** each item from step 4 with its numbers.
  5. **Sensitivity analyses:** table, and which ones matter.
  6. **Other unusual findings** (step 6).
  7. **Assumptions and limitations,** including that this is a CFR, not an IFR.
  8. **What a person must check before use.**

If writing the report file fails, put the whole report in your reply.

**Final reply:** the headline, the three most important caveats, and the list of files.

## Success criteria
- Every check in step 4 and every sensitivity analysis in step 5 is reported with numbers.
- Discrepancies with official totals are reported, not hidden.
- The headline is the competing-outcomes CFR with a 95% CI and the range across treatments of untyped outcomes. Nishiura, naive and resolved are given for comparison.
- Untyped outcomes and truly pending cases are reported separately.
- The delay source is stated: fitted here (n, mean, p95, truncation-adjusted) or cited.
- No claim of a difference or trend that the CIs do not support.
- No personal identifiers appear in any output.

## Limitations and human review
- **Deaths fully recorded:** assumed. Check that community deaths are notified.
- **Same delay everywhere:** the delays to death and recovery are assumed the same
  across groups and over time.
- **Untyped outcomes and pending cases:** assumed missing at random given their delay.
- **Detection:** changes in testing or the case definition change the CFR without any
  change in the disease.
- **Positivity weighting:** assumes untested suspected cases are like tested alerts.
- **Before use:** a person must check the code mapping, the extract and reference dates,
  and the discrepancies reported.
