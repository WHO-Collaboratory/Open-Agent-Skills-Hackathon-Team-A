"""clean-linelist module 1 (schema): map columns, vocabularies and IDs to the
data dictionary and standards.

Usage (from the project root):
    python .agents/skills/clean-linelist/scripts/standardize_schema.py \
        --input <workbook.xlsx> --config <cleaning_config.yaml> [--run-dir DIR]

Does only what the schema module owns, driven by the user-confirmed `schema:`
section of the single cleaning config (nothing about one dataset is built in):
  S1  column names: trimmed and renamed to the confirmed standard names
      (`columns`), other columns to snake_case (`auto_snake_case`).
  S2  categories: variants mapped to one code per value (`value_maps`, keys
      compared ignoring case, spaces and a trailing dot). Values not in the
      map are flagged and left unchanged.
  S3  numbers with units: ages such as "34 yrs", "12y", "5 ans" become 34,
      12, 5 (`age_columns`, `age_units`). Other text is flagged.
  S4  ID format: "4809.0" or " 4809 " becomes "4809" (`id_columns`). Leading
      zeros are kept.
  S5  the dictionary sheet, if configured, gets the new column names.

It never removes or merges rows, never drops or pseudonymises columns, and
does not touch dates or place names: those belong to the later modules
(duplicates, dates, places) and to anonymise-data.

Never edits the input. The cleaned workbook goes, timestamped, to the data
folder's processed/; logs go to <run dir>/01-schema/ (column_map.csv,
changes.csv in the shared C2 format, schema_report.md, the config copy and
run_command.txt).
"""
import argparse
import csv
import datetime as dt
import re
import shutil
import sys
from collections import Counter, defaultdict
from pathlib import Path

import openpyxl
from openpyxl.styles import PatternFill

from _common import (append_state, header, load_config, load_run_config, make_run_dir,
                     module_dir, processed_dir, require_fingerprints, sha, verify_chain)

MODULE = "schema"
FILL = {"fixed": PatternFill("solid", fgColor="FFFFEB9C"), "flagged": PatternFill("solid", fgColor="FFF8CBAD")}


def snake(s):
    return re.sub(r"_+", "_", re.sub(r"[^0-9a-z]+", "_", str(s).strip().lower())).strip("_")


def vkey(v):
    return re.sub(r"\s+", " ", str(v).strip().lower()).rstrip(".").strip()


ap = argparse.ArgumentParser(description="clean-linelist module 1: schema")
ap.add_argument("--input", required=True)
ap.add_argument("--config", required=True)
ap.add_argument("--run-dir", help="shared run folder (outputs/data-management/cleaning/<timestamp>)")
args = ap.parse_args()

src = Path(args.input)
cfg, mc = load_config(args.config, MODULE)
run_cfg, rc_path = load_run_config(cfg)
fp_notes = require_fingerprints(run_cfg, rc_path)

COLS = mc.get("columns") or {}
AUTO = mc.get("auto_snake_case", True)
VMAPS = {t: {c: {vkey(k): v for k, v in m.items()} for c, m in cs.items()} for t, cs in (mc.get("value_maps") or {}).items()}
AGES = mc.get("age_columns") or {}
UNITS = [re.escape(u) for u in (mc.get("age_units") or ["years", "year", "yrs", "yr", "y", "ans", "an", "a"])]
AGE_RE = re.compile(r"^(\d+(?:[.,]\d+)?)\s*(?:(" + "|".join(sorted(UNITS, key=len, reverse=True)) + r")\.?)?$", re.I)
IDS = mc.get("id_columns") or {}
DICT = mc.get("dictionary") or {}
AUDIT = bool(cfg.get("audit_only") or mc.get("audit_only"))

now = dt.datetime.now().astimezone()
stamp = now.strftime("%Y%m%d_%H%M%S")
RUN_DIR = make_run_dir(cfg, args.run_dir, stamp)
verify_chain(RUN_DIR, src)
OUT_DIR = module_dir(RUN_DIR, MODULE)
PROC = processed_dir(cfg, src)

hash_before = sha(src)
wb = openpyxl.load_workbook(src)  # never saved back to src
data_sheets = [s for s in wb.sheetnames if s != DICT.get("sheet") and not re.search(r"dictionar|codebook|metadata", s, re.I)]
for t in list(COLS) + list(VMAPS) + list(AGES) + list(IDS):
    if t not in wb.sheetnames:
        sys.exit(f"STOP: sheet {t} not found in {src}.")

cleaned_at = now.isoformat(timespec="seconds")
changes, counts, states = [], Counter(), {}
variants = defaultdict(Counter)  # (table, col, new) -> Counter(raw)

# ------------------------------------------------------------ S1 column map
cmap = []  # (table, old_raw, new)
newname = {}  # (table, stripped old) -> new
for t in data_sheets:
    ws = wb[t]
    seen = {}
    for c in ws[1]:
        if c.value is None:
            continue
        raw, old = str(c.value), str(c.value).strip()
        new = (COLS.get(t) or {}).get(old) or (COLS.get(t) or {}).get(raw) or (snake(old) if AUTO else old)
        if new in seen:
            sys.exit(f"STOP: {t}: columns '{seen[new]}' and '{old}' would both be named '{new}'.")
        seen[new] = old
        newname[(t, old)] = new
        cmap.append((t, raw, new))
for t, m in COLS.items():
    for old in m:
        if (t, str(old).strip()) not in newname:
            sys.exit(f"STOP: column {t}.{old} in the config is not in the data.")


def log(t, r, c, old, new, action, rule, conf, expl):
    changes.append({"row_id": f"{t}:{r}" if isinstance(r, int) else r, "table": t, "column": c,
                    "old_value": "" if old is None else str(old), "new_value": "" if new is None else str(new),
                    "action": action, "rule": rule, "module": MODULE, "confidence": conf, "explanation": expl,
                    "cleaned_at": cleaned_at})


def cells(t, col):
    ws, h = wb[t], header(wb[t])
    if col not in h:
        sys.exit(f"STOP: column {t}.{col} not found (use the raw column name in the config).")
    for r in range(2, ws.max_row + 1):
        yield r, ws.cell(r, h[col])


# --------------------------------------------------------------- S2 categories
for t, cs in VMAPS.items():
    for col, m in cs.items():
        nc = newname[(t, col.strip())]
        canon = set(m.values())
        for r, cell in cells(t, col.strip()):
            v = cell.value
            if v is None or (isinstance(v, str) and not v.strip()):
                continue
            k = vkey(v)
            if k in m:
                new = m[k]
                variants[(t, nc, new)][str(v)] += 1
                if str(v) != new:
                    counts[f"S2 {t}.{nc} standardised"] += 1
                    if AUDIT:
                        states[(t, r, col)] = "flagged"
                        log(t, r, nc, v, f"(proposed) {new}", "flagged", "S2_VALUE_STANDARDISED", "HIGH", "Variant of a confirmed code.")
                    else:
                        cell.value = new
                        states[(t, r, col)] = "fixed"
                        log(t, r, nc, v, new, "fixed", "S2_VALUE_STANDARDISED", "HIGH", "Variant of a confirmed code (value_maps).")
            elif str(v) not in canon:
                variants[(t, nc, None)][str(v)] += 1
                counts[f"S2 {t}.{nc} not in the map"] += 1
                states[(t, r, col)] = "flagged"
                log(t, r, nc, v, "", "flagged", "S2_UNMAPPED_VALUE", "",
                    f"'{v}' is not in the confirmed value map for {nc}; left unchanged. Add it to value_maps once its meaning is confirmed.")

# ------------------------------------------------------------------- S3 ages
for t, cs in AGES.items():
    for col in cs:
        nc = newname[(t, col.strip())]
        for r, cell in cells(t, col.strip()):
            v = cell.value
            if v is None or isinstance(v, bool):
                continue
            if isinstance(v, (int, float)):
                if isinstance(v, float) and v.is_integer() and not AUDIT:
                    cell.value = int(v)
                continue
            s = v.strip()
            if not s:
                continue
            m = AGE_RE.match(s)
            if m:
                n = float(m[1].replace(",", "."))
                n = int(n) if n.is_integer() else n
                had_unit = bool(m[2])
                rule = "S3_AGE_UNIT_REMOVED" if had_unit else "S3_TEXT_TO_NUMBER"
                counts[f"S3 {t}.{nc} {'unit removed' if had_unit else 'text to number'}"] += 1
                if AUDIT:
                    if had_unit:
                        states[(t, r, col)] = "flagged"
                        log(t, r, nc, v, f"(proposed) {n}", "flagged", rule, "HIGH", "Age in years written with a unit.")
                else:
                    cell.value = n
                    if had_unit:
                        states[(t, r, col)] = "fixed"
                        log(t, r, nc, v, n, "fixed", rule, "HIGH", f"Age in years written with a unit ('{m[2]}'); unit removed.")
            else:
                counts[f"S3 {t}.{nc} not read"] += 1
                states[(t, r, col)] = "flagged"
                log(t, r, nc, v, "", "flagged", "S3_AGE_NOT_READ", "",
                    "Not a number of years (other unit or text); left unchanged. Convert by hand if the unit is known.")

# --------------------------------------------------------------------- S4 IDs
for t, cs in IDS.items():
    for col in cs:
        nc = newname[(t, col.strip())]
        for r, cell in cells(t, col.strip()):
            v = cell.value
            if v is None:
                continue
            s = str(int(v)) if isinstance(v, float) and v.is_integer() else str(v).strip()
            s = re.sub(r"^(\d+)\.0+$", r"\1", s)
            if s != v:
                is_format = isinstance(v, (int, float)) and str(v) == s
                if is_format and not AUDIT:  # number stored as number: store as text, not a real change
                    cell.value = s
                    continue
                counts[f"S4 {t}.{nc} format"] += 1
                if AUDIT:
                    log(t, r, nc, repr(v), f"(proposed) {s}", "flagged", "S4_ID_FORMAT", "HIGH", "Spaces or '.0' in an ID.")
                else:
                    cell.value = s
                    states[(t, r, col)] = "fixed"
                    log(t, r, nc, repr(v), s, "fixed", "S4_ID_FORMAT", "HIGH", "Spaces or a trailing '.0' removed from the ID; leading zeros kept.")

# --------------------------------------------------- highlight, rename, row_id
for (t, r, col), st in states.items():
    wb[t].cell(r, header(wb[t])[col.strip()]).fill = FILL[st]
renamed = 0
if not AUDIT:
    for t in data_sheets:
        for c in wb[t][1]:
            if c.value is None:
                continue
            new = newname[(t, str(c.value).strip())]
            if str(c.value) != new:
                renamed += 1
                log(t, f"{t}:header", new, c.value, new, "fixed", "S1_COLUMN_RENAMED", "HIGH", "Column name standardised.")
                c.value = new
    if DICT.get("sheet") in wb.sheetnames:
        ws, h = wb[DICT["sheet"]], header(wb[DICT["sheet"]])
        tc, cc = h.get(DICT.get("table_column", "Sheet")), h.get(DICT.get("column_column", "Column"))
        if tc and cc:
            for r in range(2, ws.max_row + 1):
                t, old = ws.cell(r, tc).value, ws.cell(r, cc).value
                if t is not None and old is not None and (str(t).strip(), str(old).strip()) in newname:
                    ws.cell(r, cc).value = newname[(str(t).strip(), str(old).strip())]
                    counts["S5 dictionary entries renamed"] += 1
for t in data_sheets:
    ws = wb[t]
    if "row_id" not in header(ws):
        last = ws.max_row
        ws.insert_cols(1)
        ws.cell(1, 1, "row_id")
        for r in range(2, last + 1):
            ws.cell(r, 1, f"{t}:{r}")

# ------------------------------------------------------------------ write
out_file = PROC / f"{src.stem}_{MODULE}_{stamp}{src.suffix}"
wb.save(out_file)
with open(OUT_DIR / "column_map.csv", "w", newline="") as fh:
    w = csv.writer(fh)
    w.writerow(["table", "old_name", "new_name"])
    w.writerows(cmap)
shared = ["row_id", "table", "column", "old_value", "new_value", "action", "rule", "module", "confidence", "explanation", "cleaned_at"]
with open(OUT_DIR / "changes.csv", "w", newline="") as fh:
    w = csv.DictWriter(fh, fieldnames=shared)
    w.writeheader()
    w.writerows(changes)
shutil.copyfile(args.config, OUT_DIR / "cleaning_config.yaml")
(OUT_DIR / "run_command.txt").write_text("python " + " ".join(sys.argv) + "\n")

# -------------------------------------------------------------- verification
wb_in = openpyxl.load_workbook(src, read_only=True)
wb2 = openpyxl.load_workbook(out_file, read_only=True)
changed = {(t, r, newname[(t, col.strip())]) for (t, r, col) in states}
changed |= {(c["table"], int(c["row_id"].split(":")[1]), c["column"]) for c in changes if not c["row_id"].endswith(":header")}
ver, ok_all = [], True
for t in data_sheets:
    a = list(wb_in[t].iter_rows(values_only=True))
    b = list(wb2[t].iter_rows(values_only=True))
    ha = [str(x).strip() if x is not None else "" for x in a[0]]
    hb = [str(x).strip() if x is not None else "" for x in b[0]]
    expected = ["row_id"] + [(newname[(t, x)] if not AUDIT else x) for x in ha if x] if "row_id" not in ha else None
    names_ok = expected is None or hb[:len(expected)] == expected
    other = 0
    for i, (ra, rb) in enumerate(zip(a[1:], b[1:]), start=2):
        for j, x in enumerate(ha):
            if not x:
                continue
            nx = newname[(t, x)] if not AUDIT else x
            if (t, i, nx) in changed or (t, x) in {(tt, cc.strip()) for tt, cs in list(AGES.items()) + list(IDS.items()) for cc in cs}:
                continue
            vb = rb[hb.index(nx)]
            if ra[j] != vb:
                other += 1
    ok = len(a) == len(b) and names_ok and other == 0
    ok_all &= ok
    ver.append((t, len(a) - 1, len(b) - 1, names_ok, other))
unchanged = sha(src) == hash_before

# ------------------------------------------------------------------ report
L = [f"# Schema module report (clean-linelist module 1): {'AUDIT ONLY' if AUDIT else 'CLEAN'}", "",
     f"Cleaning time: {cleaned_at}", "",
     f"- Input: `{src}` (SHA-256 `{hash_before[:12]}…`, unchanged after the run: {'yes' if unchanged else 'NO'})",
     f"- Output: `{out_file}` (SHA-256 `{sha(out_file)[:12]}…`)",
     f"- Run config (C1): `{rc_path or 'none given; fingerprints not checked'}`",
     "- Rows are never removed, merged or pseudonymised here; dates and place names are left to later modules.", "",
     "## Column names", "", "| Table | Old name | New name |", "|---|---|---|"]
L += [f"| {t} | `{o}` | `{n}` |" for t, o, n in cmap if o != n]
L += ["", f"{sum(1 for _, o, n in cmap if o == n)} columns already had the standard name.", "",
      "## Category values", "", "| Table.column | Value found | Standardised to | Rows |", "|---|---|---|---|"]
for (t, c, new), cnt in sorted(variants.items(), key=lambda x: (x[0][0], x[0][1], str(x[0][2]))):
    for raw, n in cnt.most_common():
        if raw != new:
            L.append(f"| {t}.{c} | `{raw}` | {new or '(not in the map: flagged)'} | {n} |")
L += ["", "## What was done", "", "| Rule | Count |", "|---|---|"]
L += [f"| {k} | {v} |" for k, v in sorted(counts.items())] + [f"| S1 columns renamed | {renamed} |"]
L += ["", "## Verification (re-read from the saved workbook)", "",
      "| Table | Rows in | Rows out | Column names as mapped | Other cells changed |", "|---|---|---|---|---|"]
L += [f"| {t} | {a} | {b} | {'yes' if n else 'NO'} | {o} |" for t, a, b, n, o in ver]
L += ["", "## Review before use", "",
      "- Flagged values (`S2_UNMAPPED_VALUE`, `S3_AGE_NOT_READ`) are unchanged; confirm their meaning and add them to the config.",
      "- Later modules and checks must use the new column names (`column_map.csv`)."]
for n in fp_notes:
    L.insert(2, f"> **WARN: {n}.**")
if not unchanged:
    L.insert(2, "> **STOP: the input file changed during the run.**")
(OUT_DIR / "schema_report.md").write_text("\n".join(L) + "\n")

append_state(RUN_DIR, cfg, {
    "module": MODULE, "status": "done", "timestamp": cleaned_at,
    "input": str(src), "input_sha256": hash_before,
    "output": str(out_file), "output_sha256": sha(out_file),
    "rows_in": {t: a for t, a, *_ in ver}, "rows_out": {t: b for t, _, b, *_ in ver},
    "changes": len(changes), "log_dir": str(OUT_DIR), "audit_only": AUDIT})

n_fix = sum(1 for c in changes if c["action"] == "fixed")
n_flag = sum(1 for c in changes if c["action"] == "flagged")
print(f"{'AUDIT' if AUDIT else 'CLEAN'}: {renamed} columns renamed, {n_fix - renamed} values changed, {n_flag} flags. Output: {out_file}")
if not unchanged or not ok_all:
    sys.exit(2)
