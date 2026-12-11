# Severity configs: mapping any dataset onto standard roles

The severity family (`estimate-severity` Modules A and B, `hospital-burden`)
reads JSON configs built on one shared line-list mapping. Write a config
**after looking at the data**, not from memory of another dataset: column
names, codes and the extract date differ between outbreaks.

## Part 1 — Line-list config (Module A: CFR; also used by hospital-burden)

```json
{
  "data": {"path": "path/to/linelist.xlsx", "sheet": "Linelist", "format": "linelist"},
  "reference_date": "2024-07-01",
  "dayfirst": false,
  "columns": {
    "id": "id",
    "classification": "case_type",
    "onset": "date_onset",
    "report": "date_reporting",
    "test": "date_test",
    "admission": "date_admission",
    "discharge": null,
    "hospital": "hospital",
    "outcome": "outcome",
    "outcome_date": "date_outcome",
    "age": "age",
    "sex": "sex",
    "area": "district"
  },
  "codes": {
    "classification": {
      "confirmed": ["Confirmed case"],
      "probable": [],
      "suspected": ["Suspected case"],
      "non_case": ["Not a case"]
    },
    "outcome": {"death": ["died"], "recovered": ["recovered"], "pending": []}
  },
  "dedupe": {"enabled": false},
  "include_classes": ["confirmed"],
  "anchor": "onset",
  "anchor_fallback": "report",
  "age_breaks": [0, 5, 15, 65],
  "strata": ["age_group", "sex", "area"],
  "time_unit": "M",
  "seed": 1
}
```

(Every value above is a placeholder — replace it with what the dataset
actually contains.)

| Key | Meaning |
|---|---|
| `data.path` | CSV, TSV, Excel or Parquet. Path relative to where the script is run. |
| `reference_date` | Last day the data are complete for: usually the day **before** the extract. Required for delay adjustment; if it is missing, the latest date in the data is used and a warning is logged. |
| `dayfirst` | `true` for text dates such as 03/04/2024 meaning 3 April. |
| `columns` | Standard role → the dataset's column name. Use `null` for roles that are absent. Only `outcome` (and a date for delay adjustment) is essential for a CFR. Columns that are not mapped are kept as they are. |
| `codes` | Raw values for each standard category. Matching ignores case and surrounding spaces. If a block is left out, common synonyms are guessed (died/dead/deceased…, recovered/discharged/alive…) and the mapping table is written to the log **for checking**. Values that match no category are reported as `unmapped`. Blank outcomes are treated as `pending`. |
| `dedupe` | Removes rows identical in every column except `ignore` (default: the id column), or identical on `key: [...]`. **Default it to `enabled: false` when the data came from the cleaning pipeline (`clean-linelist`)** — it has already deduplicated, and removing again risks dropping legitimate repeats. Enable only for data that never passed the pipeline. |
| `include_classes` | Classes for the primary analysis. Default `["confirmed"]`. Probable or suspected cases are added in sensitivity analyses automatically. |
| `anchor` | Date the delay to death is measured from: `onset` if available, otherwise `report` or `test`. |
| `anchor_fallback` | Used to fill in a missing anchor date, as the fallback date minus the median gap between the two dates. |
| `test` (role) | Test date: lets `hospital-burden` count ruled-out patients only until their negative test. |
| `age_breaks` | Lower bounds of the age groups. The default `[0,5,15,65]` gives 0-4, 5-14, 15-64 and 65+. Match these to the population table if one is used. |
| `strata` | Breakdowns to report: `age_group`, `sex`, `area`, or any other column name in the data. |
| `time_unit` | `M` (month), `W` (week) or `D` (day) for the trend over time. |
| `delay` | Optional. A delay to death taken from the literature: `{"dist":"gamma","mean":9,"sd":4,"source":"Author et al., year"}`. **A source is required.** Prefer a fitted delay from the `estimate-delays` cache (`--delay-json`). |
| `recovery_delay` | Optional, CFR only. A delay to recovery, same format and source rule. Without it, the delay is fitted from dated recoveries (needs ≥ 10) for the competing-outcomes headline. |
| `beds` | `hospital-burden` only: `{"path":..., "sheet":..., "hospital_col":..., "beds_col":...}` or `{"Hospital A": 20, ...}`. |
| `population` | `hospital-burden` only: `{"path":..., "sheet":..., "area_col":..., "pop_col":...}` for admissions per 100,000. Rows are summed by area, so an age-group table works. |
| `hospital_plot_stratum` | `hospital-burden` only: breakdown in the severity figure (`area`, `age_group` or `sex`). |

### Aggregate config (counts by date, no line list)

```json
{
  "data": {"path": "daily_counts.csv", "format": "aggregate"},
  "reference_date": "2024-07-01",
  "columns": {"date": "date", "cases": "new_cases", "deaths": "new_deaths", "group": null},
  "delay": {"dist": "gamma", "mean": 9.0, "sd": 4.0, "source": "..."},
  "time_unit": "W"
}
```

With aggregate data: the delay must be supplied (from the `estimate-delays`
cache via `--delay-json`, or from the literature with its source); no
resolved CFR can be calculated (aggregate data have no recoveries); the
rows over time are cumulative real-time estimates.

### Common situations

| Data look like | Do this |
|---|---|
| Outcome as two columns (`died` yes/no and `outcome_date`) | Map `outcome` to the yes/no column and set codes `death: ["yes"]`, `recovered: ["no"]`. **Check** that "no" means recovered and not "still alive". If it means still alive, put "no" under `pending`. |
| No onset dates | `"anchor": "report"` (or `test`). The delay is then report → death. |
| No classification (all records are cases) | Leave out `classification`. All records are treated as confirmed. |
| Probable cases (e.g. epidemiologically linked) | List them under `probable`. They form a sensitivity analysis. |
| Ages given as bands ("0-4") | Leave out `age` and add the band column to `strata`. |
| Several sheets or files | Join them before analysis (or ask data management). Keep one row per case. |

## Part 2 — Serosurvey config (Module B: IFR)

```json
{
  "serosurvey": {
    "path": "path/to/serosurvey.xlsx", "sheet": "Serosurvey",
    "columns": {"result": "sero_result", "sampled": "date_sampled",
                "cluster": "naming_case_id", "case_flag": null,
                "area": "district", "age": "age", "sex": "sex"},
    "positive": ["positive"], "negative": ["negative"],
    "dedupe_on": null,
    "strata": ["area", "age_group"]
  },
  "assay": {"sensitivity": 0.92, "specificity": 0.98,
            "sensitivity_n": null, "specificity_n": null,
            "source": "Assay validation report, year",
            "grid": null},
  "linelist_config": "outputs/modelling/severity/severity_config.json",
  "link": {"sero_on": ["participant_id"], "linelist_on": ["case_id"]},
  "extra_links": [],
  "notified_flag": null,
  "sensitivity_excludes": [],
  "seroconversion_days": 14,
  "cfr": null,
  "seed": 1
}
```

(Placeholders again — map what the survey actually contains.)

| Key | Meaning |
|---|---|
| `serosurvey.path` / `sheet` | The participant table: one row per participant with a result. |
| `serosurvey.columns.result` | The positive/negative result column. Required. |
| `serosurvey.columns.sampled` | Sample date — needed for the timing check and the sample-vs-death check. |
| `serosurvey.columns.cluster` | Cluster column (e.g. the case who named the contact, or the household). When given, the bootstrap resamples whole clusters. |
| `serosurvey.columns.case_flag` | **Fallback linkage only.** A column in the serosurvey itself that flags participants already known to be confirmed cases (`true/1/yes/y/confirmed`). Used instead of a line-list link when no `link` block is possible; a real `link` is always preferred because it also brings onset and outcome dates. |
| `serosurvey.positive` / `negative` | The raw result codes (case-insensitive). Unrecognised results are excluded with a warning. |
| `serosurvey.dedupe_on` | Optional list of columns identifying a participant (e.g. the participant id). When set, duplicate participants are dropped on those columns and counted in the log. **Leave `null` (off) when the survey came through the cleaning pipeline** — it has already deduplicated. |
| `serosurvey.strata` | Subgroup breakdowns for seroprevalence. |
| `assay.sensitivity` / `specificity` | Required, with `source`. Se + Sp must exceed 1. |
| `assay.sensitivity_n` / `specificity_n` | Validation sample sizes. When given, the bootstrap draws Se/Sp from beta distributions; when `null`, Se/Sp are treated as exact and only the grid rows show assay uncertainty. |
| `assay.grid` | Optional explicit sensitivity grid: `{"sensitivity": [0.89, 0.95], "specificity": [0.97, 0.99]}` — one sensitivity row per value. When `null`, a default grid of ±0.03 on Se and ±0.01 on Sp is used. |
| `linelist_config` | Path to the Part 1 config (or an inline copy): how to read the line list for linkage. |
| `link` | Linkage keys: `sero_on` (serosurvey columns) ↔ `linelist_on` (line-list columns). Keys are used only inside the script and never printed. |
| `extra_links` | Other tables to join (e.g. contact tracing): `{"path", "sheet", "sero_on", "other_on", "columns"}` per table. |
| `notified_flag` | A joined column flagging participants notified as cases; unlinked notified participants feed a sensitivity row. |
| `sensitivity_excludes` | Groups to exclude in sensitivity rows: `{"label", "column", "values"}`. |
| `seroconversion_days` | Days for antibodies to appear, from the data dictionary or literature (cite it); checked against the timing table. |
| `cfr` | Only when Module A could not run: `{"estimate", "lo", "hi", "source"}`. Prefer `--cfr-summary` from Module A; **never invent a CFR**. Without any CFR, only seroprevalence and ascertainment are reported. |
