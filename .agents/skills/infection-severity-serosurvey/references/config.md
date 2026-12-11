# Severity config: mapping any line list onto standard roles

All severity skills (severity-cfr, delay-distributions, hospital-severity-burden,
infection-severity-serosurvey) read one JSON config. Write it **after looking at
the data**, not from memory of another dataset: column names, codes and the
extract date differ between outbreaks.

## Line-list config

Values in `<...>` are placeholders: replace each with what **this** dataset uses.

```json
{
  "data": {"path": "<path/to/linelist.csv or .xlsx>", "sheet": "<sheet name or null>", "format": "linelist"},
  "reference_date": "<YYYY-MM-DD: last day the data are complete for>",
  "dayfirst": false,
  "columns": {
    "id": "<case id column>",
    "classification": "<case classification column>",
    "onset": "<symptom onset date column>",
    "report": "<report / notification date column>",
    "test": "<test or sample date column, or null>",
    "admission": "<admission date column, or null>",
    "discharge": null,
    "hospital": "<hospital name column, or null>",
    "outcome": "<outcome column>",
    "outcome_date": "<outcome date column>",
    "age": "<age in years column>",
    "sex": "<sex column>",
    "area": "<admin area column, e.g. district or county>"
  },
  "codes": {
    "classification": {
      "confirmed": ["<raw value(s) meaning confirmed>"],
      "probable": [],
      "suspected": ["<raw value(s) meaning suspected>"],
      "non_case": ["<raw value(s) meaning ruled out>"]
    },
    "outcome": {"death": ["<raw value(s)>"], "recovered": ["<raw value(s)>"], "pending": []}
  },
  "dedupe": {"enabled": true, "ignore": ["id"]},
  "include_classes": ["confirmed"],
  "anchor": "onset",
  "anchor_fallback": "report",
  "age_breaks": [0, 5, 15, 65],
  "strata": ["age_group", "sex", "area"],
  "time_unit": "M",
  "seed": 1
}
```

| Key | Meaning |
|---|---|
| `data.path` | CSV, TSV, Excel or Parquet. Path relative to where the script is run. |
| `reference_date` | Last day the data are complete for: usually the day **before** the extract. Required for delay adjustment; if it is missing, the latest date in the data is used and a warning is logged. |
| `dayfirst` | `true` for text dates such as 03/04/2026 meaning 3 April. |
| `columns` | Standard role → the dataset's column name. Use `null` for roles that are absent. Only `outcome` (and a date for delay adjustment) is essential for a CFR. Columns that are not mapped are kept as they are. |
| `codes` | Raw values for each standard category. Matching ignores case and surrounding spaces. If a block is left out, common synonyms are guessed (died/dead/deceased…, recovered/discharged/alive…) and the mapping table is written to the log **for checking**. Values that match no category are reported as `unmapped`. Blank outcomes are treated as `pending`. |
| `dedupe` | Removes rows identical in every column except `ignore` (default: the id column), or identical on `key: [...]`. **Set `"enabled": false` when the data come from the cleaning pipeline** (`linelist-cleaning-pipeline` / `linelist-deduplication`) or data management has already removed duplicates: removing them twice can drop legitimate repeats. Say in the report which you did. |
| `include_classes` | Classes for the primary analysis. Default `["confirmed"]`. Probable or suspected cases are added in sensitivity analyses automatically. |
| `anchor` | Date the delay to death is measured from: `onset` if available, otherwise `report` or `test`. |
| `anchor_fallback` | Used to fill in a missing anchor date, as the fallback date minus the median gap between the two dates. |
| `test` (role) | Test date: lets the hospital skill count ruled-out patients only until their negative test. |
| `age_breaks` | Lower bounds of the age groups. The default `[0,5,15,65]` gives 0-4, 5-14, 15-64 and 65+. Match these to the population table if one is used. |
| `strata` | Breakdowns to report: `age_group`, `sex`, `area`, or any other column name in the data. |
| `time_unit` | `M` (month), `W` (week) or `D` (day) for the trend over time. |
| `delay` | Optional. A delay to death taken from the literature: `{"dist":"gamma","mean":9,"sd":4,"source":"Author et al. 2024"}`. **A source is required.** |
| `recovery_delay` | Optional, CFR only. A delay to recovery from the literature, same format and source rule. Without it, the delay is fitted from dated recoveries (needs ≥ 10) for the competing-outcomes headline. |
| `beds` | Hospital skill only: `{"path":..., "sheet":..., "hospital_col":..., "beds_col":...}` or `{"Hospital A": 20, ...}`. |
| `population` | Hospital skill only: `{"path":..., "sheet":..., "area_col":..., "pop_col":...}` for admissions per 100,000. Rows are summed by area, so an age-group table works. |
| `hospital_plot_stratum` | Hospital skill only: breakdown in the severity figure (`area`, `age_group` or `sex`). |

## Aggregate config (counts by date, no line list)

```json
{
  "data": {"path": "daily_counts.csv", "format": "aggregate"},
  "reference_date": "<YYYY-MM-DD>",
  "columns": {"date": "<date column>", "cases": "<new cases column>", "deaths": "<new deaths column>", "group": null},
  "delay": {"dist": "gamma", "mean": 9.0, "sd": 4.0, "source": "..."},
  "time_unit": "W"
}
```

With aggregate data:
- The delay must be supplied: from `--delay-json` (fitted on another dataset) or from the literature, with its source.
- No resolved CFR can be calculated, because aggregate data have no recoveries.
- The rows over time are cumulative real-time estimates.

## Common situations

| Data look like | Do this |
|---|---|
| Outcome as two columns (`died` yes/no and `outcome_date`) | Map `outcome` to the yes/no column and set codes `death: ["yes"]`, `recovered: ["no"]`. **Check** that "no" means recovered and not "still alive". If it means still alive, put "no" under `pending`. |
| No onset dates | `"anchor": "report"` (or `test`). The delay is then report → death. |
| No classification (all records are cases) | Leave out `classification`. All records are treated as confirmed. |
| Probable cases (e.g. epidemiologically linked) | List them under `probable`. They form a sensitivity analysis. |
| Ages given as bands ("0-4") | Leave out `age` and add the band column to `strata`. |
| Several sheets or files | Join them before analysis (or ask data management). Keep one row per case. |
