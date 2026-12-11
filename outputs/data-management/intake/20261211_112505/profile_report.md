# Data profile

Inputs: data-scenario-A/raw/outbreak_data_2027-01-09.xlsx, data-scenario-A/raw/areas.geojson (fingerprints match intake phase 1). Extract date 2027-01-09. Values from personal-data columns are not shown.

## Tables

| Table | Rows | Columns | Columns with issues | Identical rows | Identical except IDs |
|---|---|---|---|---|---|
| Linelist | 1801 | 15 | 15 | 19 | 31 |
| Contacts | 3561 | 10 | 3 | 0 | 0 |
| Serosurvey | 600 | 8 | 1 | 0 | 0 |
| Alerts | 980 | 5 | 0 | 0 | 0 |
| Hospitals | 5 | 6 | 0 | 0 | 0 |
| Population | 20 | 3 | 0 | 0 | 0 |
| Mixing | 25 | 3 | 0 | 0 | 0 |

## Top issues by table

**Linelist**

| Column | Issue | Rows | Examples | Routed to |
|---|---|---|---|---|
| date_test | mixed date formats (5): %d %B %Y=563, %Y/%m/%d=229, a/b/yyyy=241, %Y-%m-%d=381, a-b-yyyy=254 | 1668 | 09 July 2026; 2026/07/22; 10/08/2026; 2026-08-28; 09-09-2026 | clean-linelist:dates |
| Date notified | mixed date formats (5): %d %B %Y=609, %Y/%m/%d=247, a/b/yyyy=259, a-b-yyyy=277, %Y-%m-%d=249 | 1641 | 08 July 2026; 2026/07/21; 09/08/2026; 08-09-2026; 2026-09-23 | clean-linelist:dates |
| onset_date | mixed date formats (5): %d %B %Y=606, %Y/%m/%d=248, a/b/yyyy=255, a-b-yyyy=280, %Y-%m-%d=240 | 1629 | 06 July 2026; 2026/07/18; 05/08/2026; 02-09-2026; 2026-09-05 | clean-linelist:dates |
| first_contact | missing values: 83% of rows | 1501 |  | clean-linelist:missingness |
| last_contact | missing values: 83% of rows | 1488 |  | clean-linelist:missingness |
| outcome_date | mixed date formats (5): %d %B %Y=497, %Y/%m/%d=224, a/b/yyyy=216, a-b-yyyy=231, %Y-%m-%d=213 | 1381 | 18 July 2026; 2026/07/27; 22/08/2026; 14-10-2026; 2026-09-14 | clean-linelist:dates |
| admission_date | missing values: 65% of rows | 1170 |  | clean-linelist:missingness |
| Hospital | missing values: 61% of rows | 1106 |  | clean-linelist:missingness |
| admission_date | mixed date formats (5): %d %B %Y=244, %Y/%m/%d=93, %Y-%m-%d=87, a/b/yyyy=99, a-b-yyyy=108 | 631 | 08 July 2026; 2026/07/23; 2026-09-09; 12/09/2026; 15-09-2026 | clean-linelist:dates |
| Sex | 9 spellings of 'Female' | 605 | female; F; f; F ; f. | clean-linelist:schema |
| Sex | 10 spellings of 'm' | 599 | Male; male; M; Man; M  | clean-linelist:schema |
| outcome_date | missing values: 23% of rows | 420 |  | clean-linelist:missingness |
| Outcome  | missing values: 22% of rows | 398 |  | clean-linelist:missingness |
| last_contact | mixed date formats (5): %Y/%m/%d=48, %d %B %Y=110, a-b-yyyy=57, a/b/yyyy=43, %Y-%m-%d=55 | 313 | 2026/07/25; 07 Aug 2026; 01-09-2026; 31/08/2026; 2026-09-21 | clean-linelist:dates |
| first_contact | mixed date formats (5): %Y/%m/%d=44, %d %B %Y=105, a-b-yyyy=60, a/b/yyyy=40, %Y-%m-%d=51 | 300 | 2026/07/19; 31 Jul 2026; 27-08-2026; 31/08/2026; 2026-09-13 | clean-linelist:dates |
| Case ID | blank identifiers | 214 |  | clean-linelist:duplicates |
| Case ID | identifiers with an unusual length | 202 | 15635 ; 14922 ; ID-14838; 840; ID-16696 | clean-linelist:duplicates |
| Age (years) | missing values: 11% of rows | 192 |  | clean-linelist:missingness |
| Name | missing values: 10% of rows | 183 | *** | clean-linelist:missingness |
| Sex | missing values: 10% of rows | 178 |  | clean-linelist:missingness |
| onset_date | missing values: 10% of rows | 172 |  | clean-linelist:missingness |
| Sub-county | 5 spellings of 'Surte' | 166 | Sutre; SURTE; surte; Surte  | clean-linelist:places |
| Age (years) | numbers with units: ans=46, y=45, yrs=39, years=33 | 163 | 16 yrs; 40 years; 24 ans; 41 ans; 30y | clean-linelist:schema |
| Date notified | missing values: 9% of rows | 160 |  | clean-linelist:missingness |
| date_test | missing values: 7% of rows | 133 |  | clean-linelist:missingness |
| Case ID | identifiers with a decimal ending (.0) | 90 | 16242.0; 8237.0; 17221.0; 4994.0; 17837.0 | clean-linelist:duplicates |
| Case ID | identifiers with leading zeros | 87 | 0011998; 005318; 0014481; 0013447; 0010468 | clean-linelist:duplicates |
| (table) | rows identical except for ['Case ID'] | 62 |  | clean-linelist:duplicates |
| Sub-county | 5 spellings of 'Selteli' | 62 | SELTELI; Selteli ; selteli; Setleli | clean-linelist:places |
| Sub-county | place names not in the reference list | 58 | Sutre; Setleli | clean-linelist:places |
| Case ID | repeated identifiers (25 IDs used more than once) | 50 | 4243; 4120; 6252; 16930; 17088 | clean-linelist:duplicates |
| Outcome  | 7 rare values not matched to a frequent value (need a codebook) | 43 | Discharged; alive; discharged; death; Deceased | clean-linelist:schema |
| (table) | rows identical in every column | 38 |  | clean-linelist:duplicates |
| Classification | 4 spellings of 'Not a case' | 37 | not a case; NOT A CASE; Not case | clean-linelist:schema |
| Classification | 6 spellings of 'Confirmed case' | 32 | CONFIRMED; conf; Conf.; confirmed ; lab confirmed | clean-linelist:schema |
| Outcome  | 4 spellings of 'recovered' | 26 | recovered ; RECOVERED; recov | clean-linelist:schema |
| Classification | 2 rare values not matched to a frequent value (need a codebook) | 18 | discarded; negative | clean-linelist:schema |
| onset_date | dates far from the bulk of the column (possible year typo) | 16 | 21 Nov 2025; 2027/11/27; 2027-12-15; 2027/12/17; 23 Dec 2025 | clean-linelist:dates |
| Outcome  | 3 spellings of 'died' | 10 | died ; DIED | clean-linelist:schema |
| onset_date | dates after the extract date 2027-01-09 | 9 | 2027/11/27; 2027-12-15; 2027/12/17; 24 Dec 2027; 07 December 2027 | clean-linelist:dates |
| Classification | 4 spellings of 'Suspected case' | 6 | SUSPECTED; Suspect; suspect | clean-linelist:schema |
| Sex | 1 rare values not matched to a frequent value (need a codebook) | 3 | Woman | clean-linelist:schema |

**Contacts**

| Column | Issue | Rows | Examples | Routed to |
|---|---|---|---|---|
| Date traced | missing values: 52% of rows | 1840 |  | clean-linelist:missingness |
| Case | 15% of distinct values not found in Linelist.Name (possible spelling problems in a link) | 456 | *** | clean-linelist |
| Status | missing values: 12% of rows | 442 |  | clean-linelist:missingness |
| Status | possible placeholder values (unknown/99/999) — check whether they are real answers | 442 | unknown | clean-linelist:missingness |

**Serosurvey**

| Column | Issue | Rows | Examples | Routed to |
|---|---|---|---|---|
| named_by | 47% of distinct values not found in Contacts.Contact (possible spelling problems in a link) | 269 | *** | clean-linelist |
| named_by | 13% of distinct values not found in Linelist.Name (possible spelling problems in a link) | 75 | *** | clean-linelist |

**Alerts**: no issues found.

**Hospitals**: no issues found.

**Population**: no issues found.

**Mixing**: no issues found.

## Date columns

| Column | Formats | Day first? | Range (excluding outliers) | Missing |
|---|---|---|---|---|
| Linelist.onset_date | %d %B %Y (606); %Y/%m/%d (248); a/b/yyyy (255); a-b-yyyy (280); %Y-%m-%d (240) | True | 2026-06-27 → 2027-01-08 | 10% |
| Linelist.Date notified | %d %B %Y (609); %Y/%m/%d (247); a/b/yyyy (259); a-b-yyyy (277); %Y-%m-%d (249) | True | 2026-06-28 → 2027-01-08 | 9% |
| Linelist.date_test | %d %B %Y (563); %Y/%m/%d (229); a/b/yyyy (241); %Y-%m-%d (381); a-b-yyyy (254) | True | 2026-06-29 → 2027-01-08 | 7% |
| Linelist.admission_date | %d %B %Y (244); %Y/%m/%d (93); %Y-%m-%d (87); a/b/yyyy (99); a-b-yyyy (108) | True | 2026-07-02 → 2027-01-08 | 65% |
| Linelist.outcome_date | %d %B %Y (497); %Y/%m/%d (224); a/b/yyyy (216); a-b-yyyy (231); %Y-%m-%d (213) | True | 2026-07-08 → 2027-01-08 | 23% |
| Linelist.first_contact | %Y/%m/%d (44); %d %B %Y (105); a-b-yyyy (60); a/b/yyyy (40); %Y-%m-%d (51) | True | 2026-07-19 → 2026-12-31 | 83% |
| Linelist.last_contact | %Y/%m/%d (48); %d %B %Y (110); a-b-yyyy (57); a/b/yyyy (43); %Y-%m-%d (55) | True | 2026-07-25 → 2027-01-04 | 83% |
| Contacts.first_contact | %Y-%m-%d (3561) | None | 2026-07-02 → 2027-01-08 | 0% |
| Contacts.last_contact | %Y-%m-%d (3439) | None | 2026-07-09 → 2027-01-08 | 3% |
| Contacts.Date traced | %Y-%m-%d (1721) | None | 2026-12-03 → 2027-01-08 | 52% |
| Serosurvey.date_sampled | %Y-%m-%d (600) | None | 2026-07-29 → 2027-01-08 | 0% |
| Alerts.Date | %Y-%m-%d (980) | None | 2026-06-27 → 2027-01-08 | 0% |

## Links between tables (shared values)

| From | To | Share of From found in To | Share of To found in From |
|---|---|---|---|
| Linelist.Name | Contacts.Case | 39% | 85% |
| Linelist.Name | Serosurvey.named_by | 18% | 87% |
| Linelist.Hospital | Hospitals.Hospital | 100% | 100% |
| Contacts.Case | Serosurvey.named_by | 44% | 100% |
| Contacts.Contact | Serosurvey.contact_name | 17% | 100% |
| Contacts.Contact | Serosurvey.named_by | 5% | 53% |

## Place names against the reference boundary file

| Column | Exact | After normalising | No match |
|---|---|---|---|
| Linelist.Sub-county | 1624 | 119 | 58 |
| Contacts.Sub-county | 3561 | 0 | 0 |
| Serosurvey.Sub-county | 600 | 0 | 0 |
| Alerts.Sub-county | 980 | 0 | 0 |
| Hospitals.Sub-county | 5 | 0 | 0 |
| Population.sub_county | 20 | 0 | 0 |
| Mixing.origin | 25 | 0 | 0 |
| Mixing.destination | 25 | 0 | 0 |

## Cleaning modules needed

- **clean-linelist**: 3 issues, e.g. Contacts.Case 15% of distinct values not found in Linelist.Name (possible spelling problems in a link); Serosurvey.named_by 47% of distinct values not found in Contacts.Contact (possible spelling problems in a link); Serosurvey.named_by 13% of distinct values not found in Linelist.Name (possible spelling problems in a link)
- **clean-linelist:dates**: 9 issues, e.g. Linelist.date_test mixed date formats (5): %d %B %Y=563, %Y/%m/%d=229, a/b/yyyy=241, %Y-%m-%d=381, a-b-yyyy=254; Linelist.Date notified mixed date formats (5): %d %B %Y=609, %Y/%m/%d=247, a/b/yyyy=259, a-b-yyyy=277, %Y-%m-%d=249; Linelist.onset_date mixed date formats (5): %d %B %Y=606, %Y/%m/%d=248, a/b/yyyy=255, a-b-yyyy=280, %Y-%m-%d=240
- **clean-linelist:duplicates**: 7 issues, e.g. Linelist.Case ID blank identifiers; Linelist.Case ID identifiers with an unusual length; Linelist.Case ID identifiers with a decimal ending (.0)
- **clean-linelist:missingness**: 15 issues, e.g. Contacts.Date traced missing values: 52% of rows; Linelist.first_contact missing values: 83% of rows; Linelist.last_contact missing values: 83% of rows
- **clean-linelist:places**: 3 issues, e.g. Linelist.Sub-county 5 spellings of 'Surte'; Linelist.Sub-county 5 spellings of 'Selteli'; Linelist.Sub-county place names not in the reference list
- **clean-linelist:schema**: 11 issues, e.g. Linelist.Sex 9 spellings of 'Female'; Linelist.Sex 10 spellings of 'm'; Linelist.Age (years) numbers with units: ans=46, y=45, yrs=39, years=33

## Missingness explanations (agent)

| Table.Column | Missing | Verdict | Reason / implication |
|---|---|---|---|
| Linelist.admission_date (65%), Hospital (61%) | expected | Only hospitalised cases have them; the ~35–39% with values is a plausible hospitalisation fraction. Usable for hospital-burden on the admitted subset. |
| Linelist.outcome_date (23%), Outcome (22%) | expected | Outcomes pending at extract (2027-01-09) during an ongoing outbreak; CFR must handle right-censoring (resolved/delay-adjusted estimators). |
| Linelist.first_contact / last_contact (83%) | expected | Exposure window known only for a minority of investigated cases; still enough rows (~300) to attempt incubation-period fitting with interval censoring. |
| Contacts.Date traced (52%) | expected | Contact tracing began 2026-12-02; traced dates range 2026-12-03 → 2027-01-08. Pre-December contacts legitimately untraced. |
| Contacts.Status 'unknown' (12%) | expected | Likely a real category (lost to follow-up), not a missing token; keep as a level. |
| Linelist.Age 11%, Sex 10%, onset_date 10%, Date notified 9%, date_test 7% | unexpected | Entry gaps; no fill possible beyond copy-from-agreeing-duplicates. Analyses use complete-case with denominators stated. |
| Linelist.Name (10%) | unexpected | Weakens Contacts/Serosurvey linkage; relevant to anonymisation and link repair, not filling. |

## Analysis-readiness verdict (agent)

**Ready for analysis after cleaning — full dataset, no subset restriction.**
All 7 tables parse; the dictionary covers them; place names reconcile to the
boundary file at 97–100% after normalisation. The Linelist needs all five
cleaning modules (mixed date formats in every date column, vocabulary
variants, ID repair, 38 exact + 62 near duplicates); Contacts, Serosurvey,
Alerts, Hospitals, Population and Mixing are clean or near-clean.
Reference facts check out: 5 sub-counties as briefed; onset range starts
2026-06-27, consistent with a first known onset of 2026-07-06 (a handful of
earlier/implausible onsets are routed to the dates module); extract date
2027-01-09 with data through 2027-01-08 as briefed. Expect ~1,750 unique
cases after deduplication. Severity (IFR) support: a 600-row serosurvey
with test results exists. Hospital-burden support: admission dates for ~630
cases plus a 5-row facility table with bed capacity.

## Notes

- Variant groups and suggested standards are guesses; confirm them before clean-linelist (schema module) applies them.
- Values `unknown`, `99`, `999` were counted as missing but listed separately: check whether they are real answers.
- Personal-data columns are profiled by counts only.
- Next: the agent adds missingness explanations and the readiness verdict, then writes proposed_cleaning_config.yaml (see the skill's references/profiling.md).
