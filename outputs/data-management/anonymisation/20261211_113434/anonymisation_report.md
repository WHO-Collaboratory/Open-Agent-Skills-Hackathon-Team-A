# Anonymisation report: sharing level **internal**

Input: `data-scenario-A/processed/outbreak_data_2027-01-09_clean_20261211_113312.xlsx`. Output: `outputs/data-management/anonymisation/20261211_113434/outbreak_data_2027-01-09_clean_20261211_113312_anon.xlsx`. Every table keeps its rows: yes.

## What was done

| Table | Column | Class | Action |
|---|---|---|---|
| Linelist | case_id | record identifier | kept |
| Linelist | name | link key | pseudonymised |
| Linelist | sex | quasi-identifier | kept |
| Linelist | age_years | quasi-identifier | kept |
| Linelist | sub_county | quasi-identifier | kept |
| Linelist | onset_date | quasi-identifier | kept |
| Linelist | date_notified | quasi-identifier | kept |
| Linelist | date_test | quasi-identifier | kept |
| Linelist | admission_date | quasi-identifier | kept |
| Linelist | hospital | quasi-identifier | kept |
| Linelist | outcome_date | quasi-identifier | kept |
| Linelist | first_contact | quasi-identifier | kept |
| Linelist | last_contact | quasi-identifier | kept |
| Contacts | case_name | link key | pseudonymised |
| Contacts | sub_county | quasi-identifier | kept |
| Contacts | contact_name | link key | pseudonymised |
| Contacts | age_years | quasi-identifier | kept |
| Contacts | sex | quasi-identifier | kept |
| Contacts | first_contact | quasi-identifier | kept |
| Contacts | last_contact | quasi-identifier | kept |
| Contacts | date_traced | quasi-identifier | kept |
| Serosurvey | participant_id | record identifier | kept |
| Serosurvey | contact_name | link key | pseudonymised |
| Serosurvey | named_by | link key | pseudonymised |
| Serosurvey | sub_county | quasi-identifier | kept |
| Serosurvey | date_sampled | quasi-identifier | kept |
| Serosurvey | age_years | quasi-identifier | kept |
| Serosurvey | sex | quasi-identifier | kept |

Columns not listed were kept unchanged.

Pseudonyms: HMAC-SHA256 with a secret (data-scenario-A/secure/secret.txt (existing)), on the value lowercased, trimmed and without accents. 4827 distinct codes; 0 codes cover values that differ after normalising (expected 0).

## Links between tables

| Link (share of the first column's values found in the second) | Before | After | Same |
|---|---|---|---|
| Linelist.name → Contacts.case_name | 38.9% | 38.9% | yes |
| Linelist.name → Serosurvey.named_by | 17.6% | 17.6% | yes |
| Contacts.case_name → Serosurvey.named_by | 44.4% | 44.4% | yes |
| Contacts.contact_name → Serosurvey.contact_name | 16.8% | 16.8% | yes |

## Re-identification risk (k = 5)

| Table | Quasi-identifiers | Groups | Groups below k | Records in those groups | Records |
|---|---|---|---|---|---|
| Linelist | age_years, sex, sub_county | 665 | 581 | 1110 | 1778 |
| Contacts | age_years, sex, sub_county | 681 | 415 | 855 | 3561 |
| Serosurvey | age_years, sex, sub_county | 339 | 321 | 500 | 600 |

At the internal level this is reported only. Records in small groups can be recognised by someone who knows the person, so this file is still personal data: share it only within the team. For external sharing, generalise and suppress (SKILL.md steps 6 and 8).

## Leak scan

Every output file searched for the 4827 original identifier values (4+ characters).

| File | Identifier values found |
|---|---|
| outbreak_data_2027-01-09_clean_20261211_113312_anon.xlsx | 0 |
| transformation_log.csv | 0 |
| run_command.txt | 0 |
| column_classification.yaml | 0 |
| anonymisation_report.md | 0 |

**Result: zero hits.**

## Key storage

- `data-scenario-A/secure/pseudonym_key.csv` (code → original value) and the secret, owner-only permissions, folder git-ignored.
- Keep the secret and reuse it for the next extract (`PSEUDONYM_SECRET`), so people keep the same codes. If it is lost, codes cannot be matched across extracts; if it leaks, every code can be re-identified.

## To check before sharing

- The column classification (`column_classification.yaml`).
- Kept record IDs cannot be linked to people outside the team's systems.
- Small counts in any table or figure made from this file.
