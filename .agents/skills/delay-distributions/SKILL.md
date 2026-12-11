---
name: delay-distributions
description: Fits epidemiological delay distributions (onset to death, onset to admission, onset to recovery, admission to discharge or death) from a case line list. Handles dates recorded to the day (double interval censoring) and right truncation during an ongoing outbreak, compares gamma, lognormal and Weibull fits, and runs required checks and sensitivity analyses. Use for severity work: when asked for time to death, time to hospitalisation, time to recovery or length of stay, or when severity-cfr or hospital-severity-burden needs a delay as JSON. Do NOT use for nowcasting, Rt or forecasting (including reporting delays for them), or for incubation periods and serial intervals: use estimate-delays, whose output feeds EpiNow2 directly. Works with any column names through a short config.
---

# Epidemiological delay distributions

**Which delay skill?**
- **This skill: severity only.** Frequentist fits (maximum likelihood, bootstrap CIs)
  written as JSON for `severity-cfr --delay-json` and `hospital-severity-burden`, or a
  standalone report on delays to death, admission, recovery or discharge.
- **`estimate-delays`: everything for EpiNow2.** Nowcasting, Rt and forecasting need
  delays (including onset-to-report and generation-time inputs) as a `<dist_spec>`
  from `EpiNow2::estimate_dist()`. Its fits plug straight into EpiNow2, so **do not use
  this skill's output for nowcasting or Rt**; stop and use `estimate-delays`. It also
  covers incubation periods and serial intervals from exposure windows.

The script fits the distributions. **It is not the whole analysis.** The checks and
sensitivity analyses below are required, and each must appear in the report with its
numbers. Then look for anything else unusual.

## Inputs
- **Required:** a line list with a start date and an end date per record, in CSV,
  Excel or Parquet.
- **Required:** the extract (reference) date.
- **Optional:** classification, outcome (to fit time to death or recovery), a grouping
  column, and the date of an intervention or other change.

## Tools and resources
- Python 3 with pandas, numpy, scipy and matplotlib.
- `scripts/fit_delays.py` and `scripts/epi_common.py`.
- `references/config.md`: config format, shared with `severity-cfr`.

## Instructions
1. **Inspect the data.**
   - Column names, date formats, the share of missing dates.
   - The situation brief: extract date, official totals, dates of interventions.
   - **Never print names or identifiers.**
2. **Write `severity_config.json`** as in `references/config.md`, listing codes explicitly.
3. **Run once per delay** from the project root, e.g.:
   ```bash
   python3 .agents/skills/delay-distributions/scripts/fit_delays.py \
     --config <out>/severity_config.json --start onset --end outcome_date \
     --outcome death --name onset_to_death --by area \
     --split-date <intervention date, if any> --out <out>
   ```
   - Fit time to an outcome only among people with that outcome (`--outcome death`
     or `--outcome recovered`).
   - Use `--no-truncation` only for an outbreak that is over.
   - If the data came from the cleaning pipeline, set `"dedupe": {"enabled": false}`
     in the config (see `references/config.md`).
   - **Stop for a delay with fewer than 10 usable records** (the script also refuses
     to fit it). Report the count and say the delay cannot be estimated from these data;
     do not substitute a literature value without citing it and saying so. With 10–29
     records, fit it but call it **unreliable** and give only the mean with its CI.
     Groups with fewer than 30 records are flagged `reliable = False`: do not interpret them.
4. **Required checks.** Report each with its numbers, from the logs:
   1. **Duplicates removed;** totals compared with the official figures in the brief
      (report every discrepancy with both numbers).
   2. **Exclusions per delay:** report `<name>_exclusions.csv` as it is. Its categories
      do not overlap (missing both, missing start only, missing end only, negative,
      usable) and add up to the eligible records. Do not make up overlapping counts.
   3. **Inconsistent outcome fields:** outcome date but no outcome, outcome but no date.
   4. **Truncation:** the delay-by-start-date panel of the figure. Recent records can
      only have short delays; say how much the correction changed the mean.
   5. **Model choice:** AIC of each distribution. If two are within 2 AIC, say the
      choice is uncertain and give both 95th percentiles.
5. **Required sensitivity analyses.** The script writes `<name>_sensitivity.csv`;
   report it as a table for each delay:
   - without the right-truncation correction;
   - observed delays among records with long follow-up (start ≥ 45, 60, 75 days before
     the reference date). These should agree with the corrected fit; if not, say so;
   - before vs after a split date (e.g. contact tracing start), if there is one;
   - confirmed vs confirmed + unconfirmed cases.
6. **Then look for anything else unusual in the data and report it.** Examples:
   - very long delays (possible date errors);
   - delays at exactly 0 days;
   - one area with a very different delay;
   - outcomes that stop being recorded after some date.
7. **Interpret.**
   - Give mean (95% CI), median and 95th percentile for each delay.
   - Say which delays are uncertain (few records, large truncation correction, unstable
     tail) and why.
   - State that each delay applies only to people who had that end event.
   - **Comparisons** (before/after, by area, by class): quote each mean with its 95% CI
     (in the sensitivity and by-group tables). Claim a difference only if the CIs do not
     overlap. Otherwise say "no clear difference". **Never write "no effect" or "has not
     changed"**: the data cannot show an absence. Interpret only by-group rows with
     `reliable = True` (n ≥ 30). Do not draw causal conclusions (e.g. about an
     intervention) from a before/after split.

## Outputs
- **`<name>.json`:** best fit, for other skills (`severity-cfr --delay-json`).
- **`<name>_fits.csv`, `<name>_sensitivity.csv`, `<name>_by_<group>.csv`** (means with
  95% CIs), **`<name>_exclusions.csv`**.
- **`<name>.png`:** fit, and delays by start date with the observable limit.
- **`<name>_log.txt`:** data checks.
- **`delays_report.md`:** **at most 1,000 words** (tables excluded), sections in order:
  1. Results table (all delays);
  2. Checks done (step 4);
  3. Sensitivity analyses (step 5);
  4. Other unusual findings (step 6);
  5. Assumptions and limitations;
  6. What a person must check.

If writing the report file fails, put the whole report in your reply.

## Success criteria
- Dates recorded to the day and right truncation are both handled, and this is stated.
- Every check in step 4 and every sensitivity analysis in step 5 is reported with numbers.
- Discrepancies with official totals are reported.
- Mean, median and 95th percentile are given with CIs and n. Excluded records are counted.
- No personal identifiers appear in any output.

## Limitations and human review
- **Selection:** only records with both dates are used. If dates are missing more often
  for severe or recent cases, the delay is biased.
- **Changes over time:** delays can change during an outbreak; the split-date analysis
  tests one change only.
- **Incubation periods:** exposure windows need a method that accounts for the whole
  window (not provided here).
- **Before use:** a person should check that the start and end events match the
  question asked.
