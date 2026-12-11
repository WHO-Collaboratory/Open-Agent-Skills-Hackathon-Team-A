"""missing-value-imputation: fill missing values only from consistent records of the same entity.

Usage (from the project root):
    python .agents/skills/missing-value-imputation/scripts/impute_missing.py \
        --input <workbook.xlsx> --config <imputation_config.yaml> [--out-root DIR]

Rules (applied in config order; nothing about one dataset is built in):
  M1  a cell is missing when it is empty, whitespace only, or a missing token
      (run_config missing_value_tokens plus `missing_tokens` in the config).
  M2  for each rule {table, fill, match_on}: a missing `fill` value is taken
      from other rows with the same filled `match_on` values, only when all
      those rows give the same value. Earlier rules' fills are used by later
      rules (e.g. fill a name from the ID, then fill sex from ID + name).
  M3  otherwise the cell stays missing and is flagged: key missing, no source
      value, or conflicting source values. Nothing is estimated statistically.

Never edits the input. Each run writes a new folder
<out root>/missing-value-imputation/<yyyyMMdd_HHmmss>/ with the filled workbook
(an indicator column <column>_imputed per filled column, filled cells
highlighted), changes.csv in the pipeline's shared format (values of personal
columns are not written), needs_review.csv, imputation_report.md, the config
copy and run_command.txt.
"""
import argparse
import csv
import datetime as dt
import hashlib
import re
import shutil
import sys
from collections import Counter, defaultdict
from pathlib import Path

import openpyxl
import yaml
from openpyxl.styles import PatternFill

SKILL = "missing-value-imputation"
FILL = PatternFill("solid", fgColor="FFDDEBF7")


def default_out_root(p):
    p = Path(p).resolve()
    for a in p.parents:
        if a.name == "cleaned":
            return a
    for a in p.parents:
        if a.name.lower().startswith("data-scenario"):
            return a / "cleaned"
    d = Path(p).parent
    return (d.parent if d.name.lower() in {"raw", "processed", "input", "inputs", "original", "source"} else d) / "cleaned"


def sha(p):
    return hashlib.sha256(Path(p).read_bytes()).hexdigest()


def header(ws):
    return {str(c.value).strip() if c.value is not None else "": c.column for c in ws[1]}


ap = argparse.ArgumentParser(description=SKILL)
ap.add_argument("--input", required=True)
ap.add_argument("--config", required=True)
ap.add_argument("--out-root")
args = ap.parse_args()

src = Path(args.input)
cfg = yaml.safe_load(open(args.config))
if not cfg.get("confirmed_by_user"):
    sys.exit("STOP: the imputation config has not been confirmed by the user (confirmed_by_user: false).")
OUT_ROOT = Path(args.out_root) if args.out_root else default_out_root(src)
rc_p = OUT_ROOT / "input-validation" / "run_config.yaml"
run_cfg = yaml.safe_load(open(rc_p)) if rc_p.exists() else {}
MISSING = {str(x).strip().lower() for x in
           (((run_cfg.get("cleaning_rules") or {}).get("missing_value_tokens") or {}).get("value") or [""])}
MISSING |= {str(x).strip().lower() for x in (cfg.get("missing_tokens") or [])} | {""}
PERSONAL = set(cfg.get("personal_columns") or
               (((run_cfg.get("security") or {}).get("personal_data_columns") or {}).get("value") or []))
# personal columns are named as in the raw data in run_config; follow stage 3 renames
for cm in sorted(OUT_ROOT.glob("schema-standardi[sz]ation/**/column_map.csv"), key=lambda x: x.stat().st_mtime)[-1:]:
    with open(cm) as fh:
        ren = {f"{r['table']}.{r['old_name'].strip()}": f"{r['table']}.{r['new_name']}" for r in csv.DictReader(fh)}
    PERSONAL |= {ren[x] for x in PERSONAL if x in ren}
PERSONAL_KEYS = {re.sub(r"[^0-9a-z]+", "_", x.lower()) for x in PERSONAL}
AUDIT = bool(cfg.get("audit_only"))
FLAG_COLS = cfg.get("add_flag_columns", True)
FLAG_UNRESOLVED = cfg.get("flag_unresolved", True)
RULES = cfg.get("rules") or []
if not RULES:
    sys.exit("STOP: no imputation rules configured.")


def missing(v):
    return v is None or (isinstance(v, str) and v.strip().lower() in MISSING)


def key(v):
    if isinstance(v, str):
        return re.sub(r"\s+", " ", v.strip()).casefold()
    if isinstance(v, dt.datetime) and v.time() == dt.time(0):
        return v.date()
    if isinstance(v, float) and v.is_integer():
        return int(v)
    return v


hash_before = sha(src)
wb = openpyxl.load_workbook(src)  # never saved back to src
now = dt.datetime.now().astimezone()
cleaned_at = now.isoformat(timespec="seconds")
changes, review = [], []
counts = Counter()
filled = defaultdict(set)  # (table, column) -> rows filled
before_missing = {}

for R in RULES:
    t, fill, on = R["table"], list(R["fill"]), list(R["match_on"])
    if t not in wb.sheetnames:
        sys.exit(f"STOP: sheet {t} not found.")
    ws, h = wb[t], header(wb[t])
    for c in fill + on:
        if c not in h:
            sys.exit(f"STOP: column {t}.{c} not found.")
    rows = [r for r in range(2, ws.max_row + 1) if any(ws.cell(r, ci).value not in (None, "") for ci in h.values())]
    rid = {r: (ws.cell(r, h["row_id"]).value if "row_id" in h else f"{t}:{r}") for r in rows}
    groups = defaultdict(list)
    for r in rows:
        ks = [ws.cell(r, h[c]).value for c in on]
        if not any(missing(k) for k in ks):
            groups[tuple(key(k) for k in ks)].append(r)
    grp_of = {r: g for g, rs in groups.items() for r in rs}
    for c in fill:
        before_missing.setdefault((t, c), sum(missing(ws.cell(r, h[c]).value) for r in rows))
        personal = f"{t}.{c}" in PERSONAL or re.sub(r"[^0-9a-z]+", "_", f"{t}.{c}".lower()) in PERSONAL_KEYS
        for r in rows:
            cell = ws.cell(r, h[c])
            if not missing(cell.value):
                continue
            old = "" if cell.value is None else str(cell.value)
            g = grp_of.get(r)
            reason = rule = None
            if g is None:
                rule, reason = "M3_KEY_MISSING", f"{' + '.join(on)} missing, so no matching rows can be used"
            else:
                srcs = [(o, ws.cell(o, h[c]).value) for o in groups[g] if o != r and not missing(ws.cell(o, h[c]).value)]
                distinct = {key(v) for _, v in srcs}
                if not srcs:
                    rule, reason = "M3_NO_SOURCE", f"no other row with the same {' + '.join(on)} has a {c} value"
                elif len(distinct) > 1:
                    rule, reason = "M3_CONFLICTING_SOURCES", f"{len(srcs)} rows with the same {' + '.join(on)} give {len(distinct)} different {c} values"
                else:
                    o, v = srcs[0]
                    counts[f"M2 filled {t}.{c}"] += 1
                    shown = f"(filled from {rid[o]})" if personal else str(v)
                    expl = f"Missing {c} filled from {len(srcs)} row(s) with the same {' + '.join(on)}, all agreeing (e.g. {rid[o]})."
                    if AUDIT:
                        changes.append(dict(row_id=rid[r], table=t, column=c, old_value=old, new_value="(proposed) " + shown,
                                            action="flagged", rule="M2_SAME_ENTITY", confidence="HIGH", explanation=expl))
                    else:
                        cell.value = v
                        cell.fill = FILL
                        filled[(t, c)].add(r)
                        changes.append(dict(row_id=rid[r], table=t, column=c, old_value=old, new_value=shown,
                                            action="imputed", rule="M2_SAME_ENTITY", confidence="HIGH", explanation=expl))
                    continue
            counts[f"{rule} {t}.{c}"] += 1
            review.append({"row_id": rid[r], "table": t, "column": c, "rule": rule, "reason": reason})
            if FLAG_UNRESOLVED:
                changes.append(dict(row_id=rid[r], table=t, column=c, old_value=old, new_value="", action="flagged",
                                    rule=rule, confidence="", explanation=reason + "; left missing."))

# indicator columns
if FLAG_COLS and not AUDIT:
    for t in {R["table"] for R in RULES}:
        ws = wb[t]
        h = header(ws)
        last = max(h.values())
        for c in [c for R in RULES if R["table"] == t for c in R["fill"]]:
            name = f"{c}_imputed"
            if name in h:
                col = h[name]
            else:
                last += 1
                col = h[name] = last
                ws.cell(1, col, name)
            for r in range(2, ws.max_row + 1):
                if any(ws.cell(r, ci).value not in (None, "") for ci in range(1, last) if ci != col):
                    ws.cell(r, col, r in filled[(t, c)] or bool(ws.cell(r, col).value is True))

# ------------------------------------------------------------------ write
stamp = now.strftime("%Y%m%d_%H%M%S")
run_dir = OUT_ROOT / SKILL / stamp
run_dir.mkdir(parents=True, exist_ok=False)
out_file = run_dir / src.name
wb.save(out_file)
shared = ["row_id", "table", "column", "old_value", "new_value", "action", "rule", "skill", "confidence", "explanation", "cleaned_at"]
with open(run_dir / "changes.csv", "w", newline="") as fh:
    w = csv.DictWriter(fh, fieldnames=shared)
    w.writeheader()
    for c in changes:
        w.writerow({**c, "skill": SKILL, "cleaned_at": cleaned_at})
with open(run_dir / "needs_review.csv", "w", newline="") as fh:
    w = csv.DictWriter(fh, fieldnames=["row_id", "table", "column", "rule", "reason"])
    w.writeheader()
    w.writerows(review)
shutil.copyfile(args.config, run_dir / "imputation_config.yaml")
(run_dir / "run_command.txt").write_text("python " + " ".join(sys.argv) + "\n")

# -------------------------------------------------------------- verification
wb_in = openpyxl.load_workbook(src, read_only=True)
wb2 = openpyxl.load_workbook(out_file, read_only=True)
ver, ok_all = [], True
for t in {R["table"] for R in RULES}:
    a = list(wb_in[t].iter_rows(values_only=True))
    b = list(wb2[t].iter_rows(values_only=True))
    ha = [str(x).strip() if x is not None else "" for x in a[0]]
    hb = [str(x).strip() if x is not None else "" for x in b[0]]
    same_rows = len(a) == len(b)
    overwritten = 0
    for ra, rb in zip(a[1:], b[1:]):
        for i, c in enumerate(ha):
            if not missing(ra[i]) and key(ra[i]) != key(rb[hb.index(c)]):
                overwritten += 1
    after = {c: sum(missing(r[hb.index(c)]) for r in b[1:] if any(v not in (None, "") for v in r))
             for R in RULES if R["table"] == t for c in R["fill"]}
    ok = same_rows and overwritten == 0
    ok_all &= ok
    ver.append((t, len(a) - 1, len(b) - 1, overwritten, after))
unchanged = sha(src) == hash_before

n_imp = sum(1 for c in changes if c["action"] == "imputed")
L = [f"# Missing-value imputation report: {'AUDIT ONLY (nothing filled)' if AUDIT else 'CLEAN (values filled)'}", "",
     f"Cleaning time: {cleaned_at}", "",
     f"- Input: `{src}` (SHA-256 `{hash_before[:12]}…`, unchanged after the run: {'yes' if unchanged else 'NO'})",
     f"- Output: `{out_file}` (SHA-256 `{sha(out_file)[:12]}…`)",
     f"- Missing tokens: {', '.join(repr(x) for x in sorted(MISSING))}",
     "- Method: copy a value only from rows of the same entity that all agree. No statistical estimation.", "",
     "## Rules", "", "| Table | Fill | Match on |", "|---|---|---|"]
L += [f"| {R['table']} | {', '.join(f'`{c}`' for c in R['fill'])} | {' + '.join(f'`{c}`' for c in R['match_on'])} |" for R in RULES]
L += ["", "## Per column", "", "| Column | Missing before | Filled | Missing after |", "|---|---|---|---|"]
for t, _, _, _, after in ver:
    for c, n in after.items():
        L.append(f"| {t}.{c} | {before_missing.get((t, c), '')} | {len(filled[(t, c)])} | {n} |")
L += ["", "## Unresolved (left missing, in `needs_review.csv`)", "", "| Reason | Count |", "|---|---|"]
L += [f"| {k} | {v} |" for k, v in sorted(counts.items()) if not k.startswith("M2")] or ["| none | 0 |"]
L += ["", "## Verification (re-read from the saved workbook)", "", "| Table | Rows in | Rows out | Existing values overwritten |", "|---|---|---|---|"]
L += [f"| {t} | {a} | {b} | {o} |" for t, a, b, o, _ in ver]
L += ["", "## Review before use", "",
      "- Filled cells are highlighted blue and marked in `<column>_imputed`; analysts can exclude them.",
      "- Matching assumes one ID (or ID + name) is one person. Check suspected ID reuse in the deduplication review file.",
      f"- Values of personal columns ({', '.join(sorted(PERSONAL)) or 'none listed'}) are not written to `changes.csv`."]
if not unchanged:
    L.insert(2, "> **STOP: the input file changed during the run.**")
(run_dir / "imputation_report.md").write_text("\n".join(L) + "\n")
print(f"{'AUDIT' if AUDIT else 'CLEAN'}: {n_imp} values filled, {len(review)} left missing for review. Output: {out_file}")
if not unchanged or not ok_all:
    sys.exit(2)
