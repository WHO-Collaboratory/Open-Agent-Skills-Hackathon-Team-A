---
name: infection-severity-serosurvey
description: Uses serosurvey (antibody) data to estimate how many infections occurred, what share of them were detected as cases (ascertainment), and the infection fatality ratio (IFR = CFR x ascertainment). Corrects for test sensitivity and specificity, does not rely on the antibody result of confirmed cases (who are often bled before they seroconvert), uses only participants sampled late enough after exposure to estimate missed infections, uses a cluster bootstrap, and runs required checks and sensitivity analyses. Use when asked for an IFR, for the share of mild or undetected infections, for true infections versus reported cases, or to analyse serology, antibody or seroprevalence data in an outbreak. Works with contact-based or population serosurveys and any column names.
---

# Infection severity from a serosurvey

The script does the calculations. **It is not the whole analysis.** The checks and
sensitivity analyses below are required, and each must appear in the report with its
numbers. Then look for anything else unusual.

## Inputs
- **Required:** a serosurvey table with one row per participant and a result
  (positive / negative).
- **Required:** assay sensitivity and specificity with their source (and the
  validation sample sizes, if known).
- **Strongly recommended:**
  - the sample date;
  - a cluster column (e.g. the case who named the contact, or the household);
  - a way to link participants to the case line list (for confirmed status and onset date).
- **Optional:** other tables to join (e.g. contact tracing status), and a CFR with its
  source for the IFR.

## Tools and resources
- Python 3 with pandas, numpy, scipy and matplotlib.
- `scripts/sero_ifr.py` and `scripts/epi_common.py`.
- `references/methods.md`: corrections, why the main estimate counts confirmed cases
  directly and uses serology only for the others, biases. **Read it before interpreting.**
- `references/config.md`: line-list config (shared with `severity-cfr`).

## Instructions
1. **Inspect the serosurvey.**
   - Who was sampled (contacts, households, random population…), when, and how long
     after exposure? This sets what the results describe.
   - How can participants be linked to cases?
   - **Never print names.** Linkage keys are used only inside the script.
2. **Write `sero_config.json`:**
   ```json
   {
     "serosurvey": {"path": "...", "sheet": "...",
       "columns": {"result": "...", "sampled": "<sample date>", "cluster": "<e.g. naming case>",
                   "area": "...", "age": "...", "sex": "..."},
       "positive": ["positive"], "negative": ["negative"], "strata": ["area", "age_group"]},
     "assay": {"sensitivity": <Se>, "specificity": <Sp>,
               "sensitivity_n": <n or null>, "specificity_n": <n or null>, "source": "..."},
     "linelist_config": "<out>/severity_config.json",
     "link": {"sero_on": ["<participant name col>"], "linelist_on": ["<case name col>"]},
     "extra_links": [{"path": "...", "sheet": "Contacts", "sero_on": ["...", "..."],
                      "other_on": ["...", "..."], "columns": ["<notified flag col>", "<follow-up status col>"]}],
     "notified_flag": "<notified flag col>",
     "sensitivity_excludes": [{"label": "exclude lost-to-follow-up contacts",
                               "column": "status", "values": ["lost_to_followup"]}],
     "seroconversion_days": 14,
     "exposure_date": "<date of last exposure, e.g. date_last_contact>",
     "late_sampling_days": 21,
     "cfr": {"estimate": <CFR>, "lo": <lower 95%>, "hi": <upper 95%>, "source": "..."}
   }
   ```
   - **CFR:** use `--cfr-summary` from a `severity-cfr` run, or a CFR the user gives,
     with its source. If neither is available, ask; **never invent one**. Without a
     CFR, report seroprevalence and ascertainment only.
   - **Every key the script reads** (anything else is ignored):

     | Key | Meaning |
     |---|---|
     | `serosurvey.path`, `.sheet` | Serosurvey table (CSV, Excel or Parquet). |
     | `serosurvey.columns` | Role → column: `result` (required), `sampled` (sample date), `cluster` (e.g. naming case or household, for the cluster bootstrap), `area`, `age`, `sex`, and `case_flag` (a yes/true column marking participants who are notified cases; used **only when there is no `link`**). |
     | `serosurvey.positive`, `.negative` | Raw result codes. Default `positive/pos/1/true` and `negative/neg/0/false`; anything else is excluded and logged. |
     | `serosurvey.strata` | Breakdowns for seroprevalence. Default `["area", "age_group", "sex"]`. |
     | `serosurvey.dedupe_on` | Columns identifying a participant, to drop repeat samples. Leave out when the data came from the cleaning pipeline (already de-duplicated). |
     | `assay.sensitivity`, `.specificity` | Required, with `assay.source`. |
     | `assay.sensitivity_n`, `.specificity_n` | Validation sample sizes; when given, assay uncertainty enters the bootstrap. |
     | `assay.grid` | Values for the assay sensitivity rows, e.g. `{"sensitivity": [0.88, 0.95], "specificity": [0.97, 0.995]}`. Default: Se ± 0.03, Sp ± 0.01. |
     | `linelist_config` | Path to (or inline copy of) the `severity_config.json` used to read the line list. |
     | `link.sero_on`, `link.linelist_on` | Columns that join participants to line-list cases. |
     | `extra_links[]` | Other tables to join: `path`, `sheet`, `sero_on`, `other_on`, `columns`. |
     | `notified_flag` | Column (from the serosurvey or an extra link) flagging notified cases; unlinked ones are reported and used in a sensitivity row. |
     | `sensitivity_excludes[]` | `{label, column, values}`: rerun the main estimate without these participants. |
     | `seroconversion_days` | Days from onset to detectable antibodies (default 14). |
     | `exposure_date` | Column (in the serosurvey or brought in by `extra_links`) with each participant's last exposure, e.g. last contact with the naming case. Strongly recommended: without it the main estimate leans high. |
     | `late_sampling_days` | Others (not confirmed) count towards the infected share only if sampled at least this many days after exposure (default 21). Choose it from the exposure timing table: the first bin where positivity among the others has levelled off. |
     | `cfr` | `{estimate, lo, hi, source}` when not using `--cfr-summary`. |
     | `age_breaks`, `seed` | As in `references/config.md`. |
   - **`seroconversion_days`:** the time for antibodies to appear. Take it from the data
     dictionary or literature (cite it), and check it against the timing table.
   - **`exposure_date`:** in a contact survey, add the last-contact date via
     `extra_links` and name it here. Run once, read the exposure timing table, and set
     `late_sampling_days` where positivity among the others levels off; say why.
3. **Run** from the project root:
   ```bash
   python3 .agents/skills/infection-severity-serosurvey/scripts/sero_ifr.py \
     --config <out>/sero_config.json --out <out> \
     --cfr-summary <severity-cfr out>/cfr_summary.csv
   ```
   - `--cfr-summary` takes the headline CFR (and its CI) from a `severity-cfr` run.
     Leave it out when the CFR comes from the user or the literature: put it in the
     config `cfr` block with its source instead. Without either, the script reports
     seroprevalence and ascertainment only.
4. **Required checks.** Report each with its numbers, from `sero_log.txt`:
   1. **Linkage:** participants linked to the line list by class, and those flagged as
      cases elsewhere but unlinked. Line-list keys shared by more than one record.
   2. **Seroconversion timing:**
      - seropositivity of confirmed participants by days from onset to sampling, and how
        many were sampled too early;
      - seropositivity by days from exposure to sampling, confirmed vs not confirmed
        (`seropositivity_by_days_since_exposure.csv`). Say where the others level off
        and whether the confirmed are still rising. If they are, confirmed cases are
        bled before they seroconvert, and any estimate using their serology is biased low.
   3. **Assay:** whether validation sample sizes were given (if not, the CIs exclude
      assay uncertainty).
   4. **Clustering:** number of clusters used in the bootstrap.
   5. **Sample date vs death date:** for participants linked to a recorded death, how
      many died before, on, and after their sample date. **A death before sampling is
      impossible.** Report it as a data-integrity problem to resolve before the IFR is
      used (wrong link, wrong date, or a sample from someone else). Run the sensitivity
      row that excludes them. Never claim survivor bias is limited without this table.
   6. **Any subgroup with implausible serology** (e.g. 0 positives in a large group):
      say it may reflect how they were sampled or recorded.
5. **Required sensitivity analyses.** Report the `ascertainment_ifr.csv` table and say
   which rows change the conclusion:
   - **main:** confirmed participants ÷ (confirmed + corrected infected among the
     others sampled late enough), scaled to all others; see methods.md;
   - the same with no timing restriction, and with other late-sampling thresholds;
   - **lower bound:** serology in confirmed ÷ serology in all participants. Biased low
     when confirmed participants are bled before they seroconvert; do not call it the
     unbiased estimate;
   - unconfirmed and unlinked notified participants counted as confirmed;
   - exclusions (e.g. lost to follow-up);
   - assay sensitivity and specificity varied. **Specificity usually matters most.**
6. **Then look for anything else unusual in the data and report it.** Examples:
   - participants sampled before their exposure ended;
   - a sampling date range that does not match the description;
   - an area with very different positivity;
   - duplicate participants.
7. **Interpret.**
   - Corrected seroprevalence in the sampled population.
   - Ascertainment and IFR (main row, with the range across sensitivity rows).
   - The direction of each bias: contacts vs population, timing, and survivor bias
     (from check 5: say what the sample/death dates show; do not assume).
   - Report subgroups only if `interpretable = True`; with few positives, say the survey
     is too small to split.

## Outputs
- `seroprevalence.csv`, `ascertainment_ifr.csv`, `seropositivity_by_days_since_onset.csv`,
  `seropositivity_by_days_since_exposure.csv` (if `exposure_date` is set).
- `seroprevalence.png`: antibodies by time since onset and since exposure; prevalence
  by group; IFR by analysis.
- `sero_log.txt`.
- **`sero_report.md`:** **at most 1,000 words** (tables excluded), sections in order:
  1. Headline (IFR, 95% CI, population, date);
  2. Seroprevalence;
  3. Ascertainment and IFR with the sensitivity table;
  4. Checks done (step 4);
  5. Other unusual findings (step 6);
  6. Assumptions and limitations;
  7. What a person must check.

If writing the report file fails, put the whole report in your reply.

## Success criteria
- Seroconversion timing is checked from onset and from exposure, and the main estimate
  neither uses the serology of confirmed cases nor counts others bled too early.
- The assay correction is applied, with the source stated.
- The bootstrap accounts for clustering if a cluster column exists.
- Every check in step 4 and every sensitivity analysis in step 5 is reported.
- The sampling frame is stated, and results are not generalised beyond it.
- The IFR is given with a 95% CI and is ≤ the CFR.
- No personal identifiers appear in any output.

## Limitations and human review
- **Contacts are followed up,** so they are detected more often than the general
  population. The population IFR is probably lower.
- **Survivor bias:** if people who died were less often sampled, infections among the
  dead are missed. Judge it from the sample-date vs death-date check, not by assumption.
- **Linkage by name** can mismatch. A person should check a sample of links privately.
- **Assay values:** with validation sample sizes unknown, assay uncertainty appears
  only in the sensitivity rows.
