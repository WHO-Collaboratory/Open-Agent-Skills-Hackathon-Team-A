# Hospital-burden config: mapping any line list onto standard roles

`hospital-burden` reads the same JSON line-list config as
`estimate-severity` (whose `references/config.md` is the canonical copy of
this mapping documentation — keep the two in step). Write the config
**after looking at the data**, not from memory of another dataset: column
names, codes and the extract date differ between outbreaks. If
`estimate-severity` already wrote `severity_config.json` for this dataset,
reuse it and only add the hospital keys (`beds`, `population`,
`hospital_plot_stratum`).

## Line-list config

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
  "age_breaks": [0, 5, 15, 65],
  "strata": ["age_group", "sex", "area"],
  "beds": {"path": "path/to/beds.xlsx", "sheet": "Hospitals",
           "hospital_col": "hospital", "beds_col": "outbreak_beds"},
  "population": {"path": "path/to/population.xlsx", "sheet": "Population",
                 "area_col": "district", "pop_col": "population"},
  "hospital_plot_stratum": "area",
  "seed": 1
}
```

(Every value above is a placeholder — replace it with what the dataset
actually contains.)

| Key | Meaning |
|---|---|
| `data.path` | CSV, TSV, Excel or Parquet. Path relative to where the script is run. |
| `reference_date` | Last day the data are complete for: usually the day **before** the extract. If missing, the latest date in the data is used and a warning is logged. |
| `dayfirst` | `true` for text dates such as 03/04/2024 meaning 3 April. |
| `columns` | Standard role → the dataset's column name. `null` for absent roles. An admission date or hospital column is required; map `test` and `report` if they exist — they drive the occupancy scenarios and the reporting-delay warning. Unmapped columns are kept as they are. |
| `codes` | Raw values for each standard category (case-insensitive). If a block is left out, common synonyms are guessed and the mapping table is logged **for checking**; unmatched values are reported as `unmapped`. Blank outcomes are `pending`. |
| `dedupe` | Removes rows identical in every column except `ignore` (default: the id column), or identical on `key: [...]`. **Default it to `enabled: false` when the data came from the cleaning pipeline (`clean-linelist`)** — it has already deduplicated, and removing again risks dropping legitimate repeats. Enable only for data that never passed the pipeline. |
| `include_classes` | Classes for the severity ratios. Default `["confirmed"]`; unconfirmed classes feed the sensitivity rows and occupancy scenarios automatically. |
| `age_breaks` | Lower bounds of the age groups; default `[0,5,15,65]`. Match the population table if one is used. |
| `strata` | Breakdowns to report: `age_group`, `sex`, `area`, or any other column. |
| `beds` | `{"path", "sheet", "hospital_col", "beds_col"}`, or an inline map `{"Hospital A": 20, ...}`. Hospital names must match the line list's. |
| `population` | `{"path", "sheet", "area_col", "pop_col"}` for admissions per 100,000. Rows are summed by area, so an age-group table works. |
| `hospital_plot_stratum` | Breakdown in the severity figure: `area`, `age_group` or `sex`. |

The script fits its own hospital delays (onset→admission, admission→death,
length of stay) with double interval censoring and right truncation. When
the `estimate-delays` cache (`outputs/modelling/cache/delays/<delay_id>/
delay_params.json`) holds accepted fits for the same delays, compare them
with the script's fits in the report and flag any disagreement.
