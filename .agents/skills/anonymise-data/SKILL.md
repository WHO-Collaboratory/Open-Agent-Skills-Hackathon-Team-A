---
name: anonymise-data
description: "Prepares a version of a cleaned dataset (line list, contacts, survey or other tables about people) that is safe to share with analysts or partners: removes or pseudonymises direct identifiers while keeping the links between tables, generalises quasi-identifiers to the chosen sharing level (the external level's generalisation and suppression are agent-implemented per this skill's steps; the bundled script covers the internal level), checks re-identification risk (k-anonymity, small cells), keeps the pseudonym key secure and separate, and verifies that no personal values remain in the outputs. Use when the user asks to anonymise, pseudonymise, de-identify or protect personal data, or to prepare data for sharing."
compatibility: Python 3 with pandas, openpyxl, pyyaml (stdlib hmac, hashlib, secrets)
---

# Anonymise data

The sharing gate of the data chain. Turns a cleaned dataset into a
**shareable** version. Each person's identity is replaced by a stable code.
The links between tables still work. The detail that could identify someone
is reduced to what the chosen sharing level allows. The key that maps codes
back to people is stored separately and is never shared.

The skill is generic. It finds personal columns from the data, the
dictionary and the `data-intake` outputs, not from a list prepared for one
dataset.

Run it **after** `clean-linelist`. Names must be spelled consistently first,
or the same person gets two different codes.

## Inputs
- Required: the cleaned data files (`.xlsx`, `.csv`) — normally
  `clean-linelist`'s output workbook.
- Required: the **sharing level**. If the user does not give it, ask:
  - `internal`: analysts in the same response team. Direct identifiers are
    removed or pseudonymised. Exact ages, dates and places are kept.
  - `external`: partners, publication or open data. Also generalises age,
    dates and small areas, and enforces k-anonymity.
- Optional:
  - The run config written by `data-intake`
    (`outputs/data-management/intake/<latest run>/run_config.yaml`): its
    `security.personal_data_columns` is the starting list of columns to
    treat. Its `sharing_level`, `secure_dir`, `link_keys` and `age_range`
    are used if the user does not give them. Its
    `external_services_allowed: false` applies here too.
  - The data dictionary.
  - **Link columns**: columns that link tables (for example a case name
    that appears in both a case list and a contact list). If none are
    given, find columns in different tables that share many values.
  - `PSEUDONYM_SECRET`: an environment variable holding a secret, so that
    the same person gets the same code in every future extract. If it is
    not set, generate a new secret (see step 4).
  - `k`: the minimum group size. The default is 5 for `external`.

## Tools and resources
- **Bundled script**: [scripts/anonymise.py](scripts/anonymise.py)
  carries out steps 2, 4, 5, 7, 8 and 9 at the `internal` level, using the
  classification confirmed in step 1. It refuses to run until the
  classification is marked as confirmed. Run it from the project root:
  ```
  python .agents/skills/anonymise-data/scripts/anonymise.py <cleaned data file> --classification outputs/data-management/anonymisation/column_classification.yaml [--out-root DIR] [--secure-dir DIR]
  ```
  For the `external` level, the generalisation and suppression are
  **agent-implemented**: carry out steps 6 and 8 yourself, then the checks
  in step 9. Any script you write must not contain the secret or any
  personal value; save it under `scripts/data-management/`.
- [references/column_classification_template.yaml](references/column_classification_template.yaml):
  the format of the classification file used in step 1.
- Python 3 with `pandas`, `openpyxl` and `pyyaml`, plus the standard-library
  modules `hmac`, `hashlib` and `secrets`.

## File locations
Per `project-organisation`:
- **Outputs**: `outputs/data-management/anonymisation/<yyyyMMdd_HHmmss>/`
  (one folder per run). The confirmed classification lives beside the run
  folders as `outputs/data-management/anonymisation/column_classification.yaml`.
- **Secure folder**, for the key and the secret only: `<data root>/secure/`,
  where the data root is the folder holding the input data (its parent if
  that folder is named `raw`, `processed`, `input`, `original` or `source`).
  It is git-ignored and only its owner can read it. It is never inside the
  outputs.
- Never write into the folder holding the input data, or into another
  version of it.

## Instructions
1. **Classify every column** in every table, starting from the intake
   manifest's personal-data columns and the dictionary:
   - **Direct identifier**: names, phone numbers, addresses, national ID
     numbers, email addresses, exact birth dates, household coordinates.
   - **Link key**: a direct identifier used to join tables, typically a
     name.
   - **Record identifier**: the dataset's own ID, such as a case ID.
   - **Quasi-identifier**: age, sex, place of residence, dates (onset,
     admission, outcome), occupation, facility.
   - **Free text**: comments and notes. These can hide names.
   - **Other**: everything else, kept as it is.

   Write the classification to
   `outputs/data-management/anonymisation/column_classification.yaml`,
   following the template. Include the links to check, and the
   quasi-identifiers to test together for k-anonymity. **Show it to the
   user for confirmation in one consolidated message** (classification,
   sharing level, k, planned generalisation if `external`) before going
   on. Set `confirmed_by_user: true` only after they confirm; never
   confirm it yourself. A wrongly classified column is the main way
   personal data leaks.
2. **Remove direct identifiers** that are not link keys. Drop the column.
3. **Drop free-text columns** by default. If the user needs them, flag
   every value that contains a value from any direct-identifier column,
   and drop or redact those values.
4. **Pseudonymise the link keys.** Code = `HMAC-SHA256(secret,
   normalised value)`, cut to 12 hexadecimal characters and given a prefix
   (for example `P-3fa9c21e07bd`). Before hashing, normalise the value:
   lowercase, trim spaces, collapse repeated spaces, remove accents.
   - Use **one secret for all tables**, so the same person gets the same
     code everywhere and the links still work.
   - Never use a plain hash without the secret. Names can be guessed and
     their hashes recomputed.
   - If `PSEUDONYM_SECRET` is not set, generate the secret with
     `secrets.token_hex(32)` and store it in the key folder (step 7).
     Tell the user to keep it, because they need it to give the same
     people the same codes in the next extract.
5. **Record identifiers.** Keep them if they carry no meaning. Pseudonymise
   them with the same method if they encode a person, place or date, or if
   they are shared outside the team.
6. **Generalise quasi-identifiers**, at the `external` level only, unless
   the user asks otherwise:
   - Age → age groups. Use the groups of the population table if the
     dataset has one, otherwise `0-4, 5-14, 15-24, 25-44, 45-64, 65+`.
   - Dates → ISO week, or month if weeks still leave small groups. Keep
     the intervals between dates if the analysis needs them (for example
     onset to admission, in days) as separate columns.
   - Places → the lowest level where every group has at least `k` people;
     merge up to a higher level if needed.
   - Coordinates of people → remove, or replace with the area they fall
     in. Coordinates of facilities are not personal; keep them.
7. **Store the key securely.**
   - Write the code-to-identity mapping (`pseudonym_key.csv`) and the
     secret, if it was generated, to a folder **outside** the outputs:
     `<data root>/secure/` by default, or a location the user gives.
   - If the working folder is a git repository, make sure the secure
     folder is listed in `.gitignore` before writing anything into it. Add
     it if it is not.
   - Restrict the files to the owner (`chmod 600` on Mac or Linux).
   - Never print the secret or the mapping in the console, the report or
     the logs.
8. **Check the re-identification risk** on the anonymised tables:
   - **k-anonymity**: for the combination of quasi-identifiers that will be
     shared (for example age group, sex, place), count the groups with
     fewer than `k` records. At the `external` level, generalise further
     (step 6) or suppress those records until no group is below `k`.
     Report how many records were suppressed.
   - **Rare values**: values of any kept column that occur fewer than `k`
     times (for example a rare occupation).
9. **Verify the outputs** before finishing. This step is mandatory.
   - **Leak scan**: search every output file (data, report, logs, script)
     for every original value of every direct-identifier and link-key
     column. Compare in lowercase and after trimming, and ignore values
     shorter than 4 characters. The result must be zero hits. If anything
     is found, fix it and scan again.
   - **Link check**: the share of link-key values that match between
     tables is the same before and after pseudonymisation.
   - **Row counts**: the same as the input, minus any rows suppressed in
     step 8.
10. **Stop and tell the user** if a column cannot be classified, if the
    `external` level needs so much suppression that more than 5% of records
    would be lost, or if the leak scan cannot reach zero.

## Outputs
- In `outputs/data-management/anonymisation/<timestamp>/`. These are safe
  to share at the chosen level:
  - The anonymised data, in the same format and with the same table names
    as the input, with `_anon` added to the file name.
  - `run_command.txt`: the exact command used.
  - `transformation_log.csv`: one row per column, with the columns
    `table`, `column`, `class`, `action` (`kept`, `dropped`,
    `pseudonymised`, `generalised` or `suppressed`), `detail` and
    `rows_affected`. It contains no data values. This is the column-level
    form of the shared change-log contract (see
    `clean-linelist/references/change-log.md`): same action vocabulary,
    deliberately no per-cell old/new values, which for identifiers would
    themselves leak.
  - `anonymisation_report.md`: the sharing level, the column
    classification, what was done, the k-anonymity results, the
    suppressed records (count only), the leak scan result, the link check,
    where the key is stored, and what a person must check.
- `outputs/data-management/anonymisation/column_classification.yaml`: the
  confirmed classification. It contains column names only.
- In `<data root>/secure/`, never shared and never committed:
  - `pseudonym_key.csv`
  - `secret.txt`, only if the secret was generated in this run.

## Success criteria
- The leak scan finds zero original identifier values in the run folder.
- The link rate between tables is the same before and after.
- At the `external` level, no combination of shared quasi-identifiers
  covers fewer than `k` records.
- The key and the secret exist only in the secure folder, the secure
  folder is git-ignored, and neither appears in any output or console
  message.
- Running the script again with the same secret gives the same codes.

## Limitations and human review
- Pseudonymised data is still personal data under most data-protection
  laws: anyone holding the key can re-identify people. Treat the `internal`
  output accordingly.
- k-anonymity does not protect against every attack. For example, if
  everyone in a group shares the same outcome, that outcome is revealed.
  For publication, a person must also review small counts in the tables
  and figures made from the data, not just the data itself.
- The column classification is the critical step. A person must confirm it
  before the outputs are shared.
- Generalisation reduces what can be analysed, for example epidemic
  curves by day or delays in days. Agree the level with the analysts who
  will use the data.
- The secret must be kept safe and reused for later extracts. If it is
  lost, codes cannot be matched across extracts. If it leaks, every code
  can be re-identified.
