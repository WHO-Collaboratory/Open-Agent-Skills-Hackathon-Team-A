---
name: aggregate
description: Aggregates any line item data (i.e. data where every row is a separate entity) in a collection of data into summary tables, wherever aggregation is logical. Examples are outbreak line lists, contact lists, survey results and daily surveillance counts. Use when the user asks to aggregate, summarise, tabulate, roll up or count the line items, rows or records in a workbook or its worksheets, or asks for counts, totals or rates by time, place, person, status or outcome.
---

# Aggregate worksheet line items

Turn each line-level dataset into small set of reproducible summary tables. Each table should include counts, ranges and proportions.

## Inputs
- Required: a "dataset", which might be a single table (such as a .csv file) or multiple tables (such as an Excel workbook with multiple worksheets, or a collection of .csv files).
- Optional: a "briefing note" which might be a data dictionary, README file or explanatory note that gives further information about the meaning of variables represented by columns.
- Optional: user specified groupings (for example by time, geography or personal characteristics like age or sex).

## Tools and resources
- R (`readxl`, `dplyr`, `tidyr`) or Python (`pandas`, `openpyxl`). Use
  whichever is installed: check first, and do not install a language runtime.
  On Windows, `python` may be a Microsoft Store stub; R is often at
  `C:/Program Files/R/R-*/bin/Rscript.exe`.
- Write CSV with base functions if no Excel writer package is installed.
- Use no external data sources.

## Instructions
1. **Inventory the data set.** List every table with its dimensions, column types and first rows. Read the breifing note if it exists.
2. **Aggregate each table** along the dimensions that make sense for it (time, place, person, and status or outcome). A table may have more than one dimension it makes sense to aggregate by; if so give a stratified aggregation.
5. **Write a script** that reads the dataset, writes every table to a separate .csv file, generates a suitable bar graph or line graph visualising the table to a separate *.png file, and runs checks. Stop and ask the user if anything is unclear or requires judgment e.g., which table(s) to use, or what dimensions to aggregate by.
6. **Write a short report** to the user containing
- a table listing each output table and what it holds, grouped by source table.
- which tables were not aggregated, and why.
- any discrepancies or data-quality caveats noted.

## Success criteria
- At least one aggregate table is generated, and is epidemiologically sensible.
- Running the script regenerates every output without errors.