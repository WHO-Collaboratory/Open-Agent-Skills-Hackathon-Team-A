"""clean-linelist module 4 (duplicates): remove exact duplicate records and
flag conflicting IDs.

Usage (from the project root):
    python .agents/skills/clean-linelist/scripts/deduplicate.py \
        --input <workbook.xlsx> --config <cleaning_config.yaml> [--run-dir DIR]

Rules, per configured table (from the user-confirmed `duplicates:` section of
the single cleaning config; nothing about one dataset is built in):
  D1  rows with a filled ID that agree on every `match_columns` value are
      exact duplicates: the first row is kept, later copies are removed.
  D2  an ID linked to more than one distinct value of a `conflict_columns`
      column (for example two different names) is flagged for review.
  D4  rows identical on every other match column (conflict columns filled)
      but with different IDs are flagged: likely an ID typo. Never removed.
  D3  an ID that appears on several rows that are not exact duplicates (and
      have no D2 conflict) is flagged for review: possible repeat episode,
      update or data-entry error. Never merged automatically.

Rows without an ID are never removed.

Never edits the input. The deduplicated workbook goes, timestamped, to the
data folder's processed/, together with <input stem>_removed_rows_<ts>.csv
(the full removed rows — same sensitivity as the data, so it stays with the
data, never under outputs/). Logs go to <run dir>/04-duplicates/
(needs_review.csv, changes.csv in the shared C2 format, dedup_report.md, the
config copy and run_command.txt).
"""
import argparse
import csv
import datetime as dt
import re
import shutil
import sys
from collections import defaultdict
from pathlib import Path

import openpyxl

from _common import (append_state, header, load_config, load_run_config, make_run_dir,
                     module_dir, processed_dir, rc_value, require_fingerprints, sha,
                     verify_chain)

MODULE = "duplicates"

ap = argparse.ArgumentParser(description="clean-linelist module 4: duplicates")
ap.add_argument("--input", required=True)
ap.add_argument("--config", required=True)
ap.add_argument("--run-dir", help="shared run folder (outputs/data-management/cleaning/<timestamp>)")
args = ap.parse_args()

src = Path(args.input)
cfg, mc = load_config(args.config, MODULE)
run_cfg, rc_path = load_run_config(cfg)
fp_notes = require_fingerprints(run_cfg, rc_path)

MISSING = {str(x).strip().lower() for x in
           (rc_value(run_cfg, "cleaning_rules", "missing_value_tokens") or [""])}
MISSING |= {str(x).strip().lower() for x in (mc.get("missing_tokens") or [])}
NORM_TEXT = mc.get("normalise_text", True)
AUDIT = bool(cfg.get("audit_only") or mc.get("audit_only"))
TABLES = mc.get("tables") or []
if not TABLES:
    sys.exit("STOP: no tables configured (duplicates.tables).")


def norm(v):
    """Comparison key for a cell: blanks/missing tokens -> None; text trimmed (and case-folded)."""
    if v is None:
        return None
    if isinstance(v, dt.datetime) and v.time() == dt.time(0):
        v = v.date()
    if isinstance(v, str):
        s = re.sub(r"\s+", " ", v.strip())
        if s.lower() in MISSING:
            return None
        return s.casefold() if NORM_TEXT else s
    if isinstance(v, float) and v.is_integer():
        v = int(v)
    if isinstance(v, int):
        return str(v)  # a number and the same digits stored as text compare equal
    return v


def norm_id(v, numeric):
    """IDs: as norm(); with numeric IDs also '004809', '4809.0' and 4809 compare equal."""
    k = norm(v)
    if numeric and isinstance(k, str) and re.fullmatch(r"\d+(\.0+)?", k):
        return str(int(float(k)))
    return k


now = dt.datetime.now().astimezone()
stamp = now.strftime("%Y%m%d_%H%M%S")
RUN_DIR = make_run_dir(cfg, args.run_dir, stamp)
verify_chain(RUN_DIR, src)
OUT_DIR = module_dir(RUN_DIR, MODULE)
PROC = processed_dir(cfg, src)

hash_before = sha(src)
wb = openpyxl.load_workbook(src)  # never saved back to src
cleaned_at = now.isoformat(timespec="seconds")
changes, review, removed_rows, summary = [], [], [], []


def log(rid, t, c, old, new, action, rule, expl):
    changes.append({"row_id": rid, "table": t, "column": c, "old_value": old, "new_value": new, "action": action,
                    "rule": rule, "module": MODULE, "confidence": "HIGH" if action == "removed" else "",
                    "explanation": expl, "cleaned_at": cleaned_at})


to_delete = defaultdict(list)
for T in TABLES:
    t, idc = T["table"], T["id_column"]
    if t not in wb.sheetnames:
        sys.exit(f"STOP: sheet {t} not found.")
    ws, h = wb[t], header(wb[t])
    match = list(T.get("match_columns") or [c for c in h if c and c != "row_id"])
    conflict = list(T.get("conflict_columns") or [])
    for c in [idc] + match + conflict:
        if c not in h:
            sys.exit(f"STOP: column {t}.{c} not found.")
    rows = []
    for r in range(2, ws.max_row + 1):
        if all(ws.cell(r, ci).value in (None, "") for ci in h.values()):
            continue
        rid = ws.cell(r, h["row_id"]).value if "row_id" in h else f"{t}:{r}"
        rows.append((r, rid, norm_id(ws.cell(r, h[idc]).value, T.get("numeric_id", False))))
    n_in = len(rows)
    by_id = defaultdict(list)
    for r, rid, k in rows:
        if k is not None:
            by_id[k].append((r, rid))
    n_removed = n_conflict = n_multi = 0
    for k, grp in by_id.items():
        if len(grp) < 2:
            continue
        # D1 exact duplicates
        kept = {}
        survivors = []
        for r, rid in grp:
            key = tuple(norm_id(ws.cell(r, h[c]).value, T.get("numeric_id", False)) if c == idc else norm(ws.cell(r, h[c]).value)
                        for c in match)
            if key in kept:
                kr, krid = kept[key]
                n_removed += 1
                to_delete[t].append(r)
                removed_rows.append({"table": t, "removed_row_id": rid, "kept_row_id": krid,
                                     **{c: ws.cell(r, h[c]).value for c in h if c and c != "row_id"}})
                log(rid, t, "(row)", "", f"duplicate of {krid}", "removed", "D1_EXACT_DUPLICATE",
                    f"Identical to {krid} on all {len(match)} match columns; first occurrence kept.")
            else:
                kept[key] = (r, rid)
                survivors.append((r, rid))
        if len(survivors) < 2:
            continue
        # D2 conflicting values for the same ID
        rule = None
        for c in conflict:
            vals = {norm(ws.cell(r, h[c]).value) for r, _ in survivors} - {None}
            if len(vals) > 1:
                rule, why = "D2_ID_CONFLICT", f"same {idc} on {len(survivors)} rows with {len(vals)} different {c} values"
                col = c
                break
        if not rule:
            rule, why, col = "D3_ID_REPEATED", f"same {idc} on {len(survivors)} rows that differ in other columns", idc
        n_conflict += rule == "D2_ID_CONFLICT"
        n_multi += rule == "D3_ID_REPEATED"
        others = [x for _, x in survivors]
        for r, rid in survivors:
            review.append({"row_id": rid, "table": t, "column": col, "rule": rule, "group": others[0],
                           "group_rows": " ".join(others), "reason": why})
            log(rid, t, col, "", "", "flagged", rule,
                f"{why} (rows {' '.join(others)}). Not merged: check the source records.")
    # D4 same record under different IDs (possible ID typo); never removed
    n_d4 = 0
    gone = set(to_delete[t])
    others_cols = [c for c in match if c != idc]
    need = conflict or others_cols[:1]
    by_rec = defaultdict(list)
    for r, rid, k in rows:
        if k is None or r in gone:
            continue
        vals = tuple(norm(ws.cell(r, h[c]).value) for c in others_cols)
        filled_n = sum(v is not None for v in vals)
        if all(norm(ws.cell(r, h[c]).value) is not None for c in need) and filled_n >= 2:
            by_rec[vals].append((r, rid, k))
    for grp in by_rec.values():
        ids = {k for _, _, k in grp}
        if len(ids) < 2:
            continue
        n_d4 += 1
        a, b = sorted(str(x) for x in ids)[:2]
        near = len(a) == len(b) and (sum(x != y for x, y in zip(a, b)) == 1 or
                                     (sorted(a) == sorted(b) and sum(x != y for x, y in zip(a, b)) == 2))
        why = (f"{len(grp)} rows identical on all {len(others_cols)} other match columns but with {len(ids)} different {idc} values"
               + ("; the IDs differ by one character or two swapped characters (likely typo)" if near else ""))
        rids = [x for _, x, _ in grp]
        for r, rid, k in grp:
            review.append({"row_id": rid, "table": t, "column": idc, "rule": "D4_SAME_RECORD_DIFFERENT_ID", "group": rids[0],
                           "group_rows": " ".join(rids), "reason": why})
            log(rid, t, idc, "", "", "flagged", "D4_SAME_RECORD_DIFFERENT_ID",
                f"{why} (rows {' '.join(rids)}). Not removed: confirm the correct ID with the data owner.")
    summary.append({"d4": n_d4, "table": t, "id": idc, "match": match, "conflict": conflict, "rows_in": n_in,
                    "removed": n_removed, "rows_out": n_in - n_removed, "d2": n_conflict, "d3": n_multi})

# ------------------------------------------------------------------ write
out_file = PROC / f"{src.stem}_{MODULE}_{stamp}{src.suffix}"
if not AUDIT:
    for t, rs in to_delete.items():
        for r in sorted(rs, reverse=True):
            wb[t].delete_rows(r)
wb.save(out_file)
shared = ["row_id", "table", "column", "old_value", "new_value", "action", "rule", "module", "confidence", "explanation", "cleaned_at"]
if AUDIT:
    for c in changes:
        if c["action"] == "removed":
            c["action"], c["new_value"] = "flagged", "(proposed) remove: " + c["new_value"]
with open(OUT_DIR / "changes.csv", "w", newline="") as fh:
    w = csv.DictWriter(fh, fieldnames=shared)
    w.writeheader()
    w.writerows(changes)
# removed_rows.csv holds full rows (personal data): it lives in the data
# folder next to the workbook, never under outputs/.
removed_file = PROC / f"{src.stem}_removed_rows_{stamp}.csv"
rcols = ["table", "removed_row_id", "kept_row_id"] + sorted({k for x in removed_rows for k in x} - {"table", "removed_row_id", "kept_row_id"})
with open(removed_file, "w", newline="") as fh:
    w = csv.DictWriter(fh, fieldnames=rcols)
    w.writeheader()
    w.writerows(removed_rows)
with open(OUT_DIR / "needs_review.csv", "w", newline="") as fh:
    w = csv.DictWriter(fh, fieldnames=["row_id", "table", "column", "rule", "group", "group_rows", "reason"])
    w.writeheader()
    w.writerows(review)
shutil.copyfile(args.config, OUT_DIR / "cleaning_config.yaml")
(OUT_DIR / "run_command.txt").write_text("python " + " ".join(sys.argv) + "\n")

# -------------------------------------------------------------- verification
wb2 = openpyxl.load_workbook(out_file, read_only=True)
checks = []
for s in summary:
    ws = wb2[s["table"]]
    hdr = [str(c.value).strip() if c.value is not None else "" for c in next(ws.iter_rows(max_row=1))]
    data = [r for r in ws.iter_rows(min_row=2, values_only=True) if any(v not in (None, "") for v in r)]
    n_out = len(data)
    expected = s["rows_in"] if AUDIT else s["rows_out"]
    checks.append((s["table"], "rows in = rows out + removed", n_out == expected, f"{s['rows_in']} = {n_out} + {s['rows_in'] - n_out}"))
    if "row_id" in hdr:
        left = {r[hdr.index("row_id")] for r in data}
        bad = sum(1 for x in removed_rows if x["table"] == s["table"] and (x["removed_row_id"] in left) != AUDIT)
        checks.append((s["table"], "removed rows absent from the output", bad == 0, f"{bad} problems"))
    by = {x["removed_row_id"]: x for x in removed_rows if x["table"] == s["table"]}
    checks.append((s["table"], "every removed row logged in changes.csv",
                   all(any(c["row_id"] == k for c in changes) for k in by), f"{len(by)} removed"))
unchanged = sha(src) == hash_before

# ------------------------------------------------------------------ report
L = [f"# Duplicates module report (clean-linelist module 4): {'AUDIT ONLY (no rows removed)' if AUDIT else 'CLEAN (duplicates removed)'}", "",
     f"Cleaning time: {cleaned_at}", "",
     f"- Input: `{src}` (SHA-256 `{hash_before[:12]}…`, unchanged after the run: {'yes' if unchanged else 'NO'})",
     f"- Output: `{out_file}` (SHA-256 `{sha(out_file)[:12]}…`)",
     f"- Removed rows (personal data, kept with the data, not under outputs/): `{removed_file}`",
     f"- Run config (C1): `{rc_path or 'none given; fingerprints not checked'}`",
     f"- Text compared {'trimmed and case-insensitive' if NORM_TEXT else 'exactly'}; missing tokens count as blank; "
     f"numbers and the same digits as text are equal. Numeric IDs (leading zeros, '.0' ignored): "
     f"{', '.join(T['table'] for T in TABLES if T.get('numeric_id')) or 'no table'}.", "",
     "## Per table", "", "| Table | ID column | Match columns | Rows in | Removed (D1) | Rows out | ID conflicts (D2) | Repeated IDs (D3) | Same record, different ID (D4) |",
     "|---|---|---|---|---|---|---|---|---|"]
L += [f"| {s['table']} | `{s['id']}` | {len(s['match'])} ({', '.join(f'`{c}`' for c in s['match'])}) | {s['rows_in']} | {s['removed']} | "
      f"{s['rows_out']} | {s['d2']} | {s['d3']} | {s['d4']} |" for s in summary]
L += ["", "## Verification (re-read from the saved workbook)", "", "| Table | Check | OK | Detail |", "|---|---|---|---|"]
L += [f"| {t} | {c} | {'yes' if ok else 'NO'} | {d} |" for t, c, ok, d in checks]
L += ["", "## Review before use", "",
      "- `needs_review.csv` lists every ID group that was not merged (D2 conflicts first). Check them against source records.",
      f"- `{removed_file.name}` (in processed/) holds the full removed rows so any removal can be undone; it contains personal data like the workbook.",
      "- Only exact duplicates are removed. Records identical except for the ID (D4) are flagged, not removed: fix the ID at source or in the schema module, then re-run.",
      "- Near-duplicates with typos in names or dates are not searched for."]
for n in fp_notes:
    L.insert(2, f"> **WARN: {n}.**")
if not unchanged:
    L.insert(2, "> **STOP: the input file changed during the run.**")
(OUT_DIR / "dedup_report.md").write_text("\n".join(L) + "\n")

append_state(RUN_DIR, cfg, {
    "module": MODULE, "status": "done", "timestamp": cleaned_at,
    "input": str(src), "input_sha256": hash_before,
    "output": str(out_file), "output_sha256": sha(out_file),
    "removed_rows_file": str(removed_file),
    "rows_in": {s["table"]: s["rows_in"] for s in summary},
    "rows_out": {s["table"]: (s["rows_in"] if AUDIT else s["rows_out"]) for s in summary},
    "rows_removed": sum(s["removed"] for s in summary) if not AUDIT else 0,
    "changes": len(changes), "log_dir": str(OUT_DIR), "audit_only": AUDIT})

print(f"{'AUDIT' if AUDIT else 'CLEAN'}: " + "; ".join(f"{s['table']} {s['rows_in']}→{s['rows_out'] if not AUDIT else s['rows_in']} "
      f"(removed {s['removed']}, D2 {s['d2']}, D3 {s['d3']}, D4 {s['d4']})" for s in summary) + f". Output: {out_file}")
if not unchanged or not all(ok for _, _, ok, _ in checks):
    sys.exit(2)
