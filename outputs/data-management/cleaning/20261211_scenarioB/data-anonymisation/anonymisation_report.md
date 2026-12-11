# Anonymisation report: sharing level **internal**

Input: `data-scenario-B/cleaned/outbreak_data_2026-04-29_clean.xlsx`. Output: `data-scenario-B/cleaned/data-anonymisation/outbreak_data_2026-04-29_clean_anon.xlsx`. Every table keeps its rows: yes.

## What was done

| Table | Column | Class | Action |
|---|---|---|---|
| linelist | id | record identifier | kept |
| linelist | case_name | link key | pseudonymised |
| linelist | sex | quasi-identifier | kept |
| linelist | age | quasi-identifier | kept |
| linelist | health_zone | quasi-identifier | kept |
| linelist | ward | quasi-identifier | kept |
| linelist | date_onset | quasi-identifier | kept |
| linelist | date_reporting | quasi-identifier | kept |
| linelist | date_test | quasi-identifier | kept |
| linelist | date_admission | quasi-identifier | kept |
| linelist | hospital | quasi-identifier | kept |
| linelist | date_outcome | quasi-identifier | kept |
| linelist | date_first_contact | quasi-identifier | kept |
| linelist | date_last_contact | quasi-identifier | kept |
| linelist | date_vaccination | quasi-identifier | kept |
| contacts | from | link key | pseudonymised |
| contacts | health_zone | quasi-identifier | kept |
| contacts | ward | quasi-identifier | kept |
| contacts | to | link key | pseudonymised |
| contacts | contact_age | quasi-identifier | kept |
| contacts | contact_sex | quasi-identifier | kept |
| contacts | date_first_contact | quasi-identifier | kept |
| contacts | date_last_contact | quasi-identifier | kept |
| contacts | date_vaccination | quasi-identifier | kept |
| serosurvey | participant_id | record identifier | kept |
| serosurvey | contact_name | link key | pseudonymised |
| serosurvey | named_by | link key | pseudonymised |
| serosurvey | health_zone | quasi-identifier | kept |
| serosurvey | ward | quasi-identifier | kept |
| serosurvey | date_sampled | quasi-identifier | kept |
| serosurvey | age | quasi-identifier | kept |
| serosurvey | sex | quasi-identifier | kept |

Columns not listed were kept unchanged.

Pseudonyms: HMAC-SHA256 with a secret (generated this run, saved in data-scenario-B/secure/secret.txt), on the value lowercased, trimmed and without accents. 55690 distinct codes; 0 codes cover values that differ after normalising (expected 0).

## Links between tables

| Link (share of the first column's values found in the second) | Before | After | Same |
|---|---|---|---|
| contacts.from → linelist.case_name | 91.0% | 91.0% | yes |
| serosurvey.named_by → linelist.case_name | 92.1% | 92.1% | yes |
| serosurvey.contact_name → contacts.to | 100.0% | 100.0% | yes |

## Re-identification risk (k = 5)

| Table | Quasi-identifiers | Groups | Groups below k | Records in those groups | Records |
|---|---|---|---|---|---|
| linelist | age, sex, ward | 6107 | 3224 | 6740 | 52559 |
| contacts | contact_age, contact_sex, ward | 2489 | 2148 | 3650 | 6354 |
| serosurvey | age, sex, ward | 422 | 419 | 525 | 542 |

At the internal level this is reported only. Records in small groups can be recognised by someone who knows the person, so this file is still personal data: share it only within the team. For external sharing, generalise and suppress (SKILL.md steps 6 and 8).

## Leak scan

Every output file searched for the 55690 original identifier values (4+ characters).

| File | Identifier values found |
|---|---|
| outbreak_data_2026-04-29_clean_anon.xlsx | 0 |
| transformation_log.csv | 0 |
| run_command.txt | 0 |
| column_classification.yaml | 0 |
| anonymisation_report.md | 0 |

**Result: zero hits.**

## Key storage

- `data-scenario-B/secure/pseudonym_key.csv` (code → original value) and the secret, owner-only permissions, folder git-ignored.
- Keep the secret and reuse it for the next extract (`PSEUDONYM_SECRET`), so people keep the same codes. If it is lost, codes cannot be matched across extracts; if it leaks, every code can be re-identified.

## To check before sharing

- The column classification (`column_classification.yaml`).
- Kept record IDs cannot be linked to people outside the team's systems.
- Small counts in any table or figure made from this file.
