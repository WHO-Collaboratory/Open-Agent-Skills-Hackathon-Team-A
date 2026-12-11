# Cleaning run — scenario B, 2026-12-11

Full linelist-cleaning-pipeline run on `data-scenario-B/raw/outbreak_data_2026-04-29.xlsx`
(raw SHA-256 `648dac3f…`, unchanged). Cleaning config approved by the user before
application; imputation declined (report-only); anonymisation at `internal` level.

## Results in one line per stage

| Stage | Result |
|---|---|
| 1 input-validation | WARN: personal-data columns present; storage checks OK |
| 2 data-profiling | 44 issues routed |
| 3 schema-standardisation | 48,365 fixed (46,186 category, 1,507 age units, 604 IDs, 68 casts); 183 `outcome="alive"` flagged |
| 4 geolocation-validation | 761 ward names fixed (570 format, 191 fuzzy); health zones verified; 1 boundary flag (legacy CRS) |
| 5 date-cleaning | 468 onset↔reporting swaps; 5 residual order violations flagged |
| 6 deduplication | 398 exact duplicates removed (52,957 → 52,559); 104 ID groups flagged for review |
| 7 imputation | skipped (user choice: report-only) |
| 8 consistency/reconciliation | 4,606 records flagged; totals 886 above taskforce figures (residual blank-ID/D3/D4 duplicates) |
| 9 anonymisation | names → HMAC pseudonyms; leak scan 0 hits; links preserved; key in `secure/` |

## Path mapping (project-organisation supersedes skill paths)

| Skill asked for | Written to |
|---|---|
| `data-scenario-B/cleaned/…` (working files incl. personal data) | unchanged, but **git-ignored**: never committed |
| final clean workbook (identifiable) | `data-scenario-B/cleaned/outbreak_data_2026-04-29_clean.xlsx` (local only) |
| anonymised workbook | `data-scenario-B/processed/outbreak_data_2026-04-29_clean_anon.xlsx` (committed; **this is the analysis input for all downstream skills**) |
| per-stage reports/configs (no personal values) | this folder |
| pseudonym key + secret | `data-scenario-B/secure/` (git-ignored, chmod 700) |

Files NOT copied here on purpose (they hold row-level values): `cleaning_log.csv`,
every stage `changes.csv`, `removed_rows.csv`, `issue_rows.csv`, `value_variants.csv`,
`unresolved_issues.csv` (302,885 rows; see `pipeline_report.md` for the summary).

## What a person must review

- 104 flagged ID groups (`linelist-deduplication/needs_review.csv`).
- 183 `outcome="alive"` records (ambiguous: recovered or still ill).
- 2,223 outcomes without a date / 2,249 dates without an outcome; 129 hospital-without-admission-date.
- Totals sit 886 (~1.7%) above the taskforce figures; difference is consistent with
  undeduplicable blank-ID rows (3,734 rows have no ID) and flagged D3/D4 groups.
