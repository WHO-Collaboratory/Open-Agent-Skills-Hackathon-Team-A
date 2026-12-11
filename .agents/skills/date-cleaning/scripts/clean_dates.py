"""date-cleaning: audit and clean the date columns of an outbreak workbook.

Usage (from the project root):
    python .agents/skills/date-cleaning/scripts/clean_dates.py --input <workbook.xlsx> \
        --config <out root>/date-cleaning/date_cleaning_config.yaml [--out-root DIR]

Rules (from the confirmed config; nothing about one dataset is built in):
  R1  every readable date becomes a real date (shown yyyy-mm-dd). The calendar
      day never changes. Numeric a/b/yyyy dates are read in the order proven
      by the data (a value above 12); the run stops if both orders are proven.
  R2  a date outside the valid window moves to the same day and month in the
      adjacent year only if that lands in the window and keeps the row in
      order; otherwise the cell is blanked (original kept in changes.csv).
  R3  for the configured swap pair, when the later date is before the earlier
      one, the two are swapped if the swap restores the row's order (graded by
      a corroborating later date when configured).
  R4  everything else is flagged, never changed.

Never edits the input. Each run writes a new folder
<out root>/date-cleaning/<yyyyMMdd_HHmmss>/ with the cleaned workbook (row_id
column added if missing, changed cells highlighted), changes.csv in the
pipeline's shared format, date_cleaning_report.md and run_command.txt.
"""
import argparse
import datetime as dt
import hashlib
import json
import re
import shutil
import sys
from collections import defaultdict
from pathlib import Path

import openpyxl
import yaml
from openpyxl.styles import PatternFill

SKILL = "date-cleaning"
MONTHS = {m: i for i, m in enumerate(
    ["jan", "feb", "mar", "apr", "may", "jun", "jul", "aug", "sep", "oct", "nov", "dec"], 1)}
FILL = {"fixed": PatternFill("solid", fgColor="FFFFEB9C"), "flagged": PatternFill("solid", fgColor="FFF8CBAD"),
        "blanked": PatternFill("solid", fgColor="FFFFC7CE")}


# ----------------------------------------------------------------- helpers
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


def pct(values, p):
    s = sorted(values)
    return s[int((len(s) - 1) * p)] if s else None


def median_date(ds):
    s = sorted(ds)
    return s[(len(s) - 1) // 2] if s else None


def fd(d):
    return d.isoformat() if d else ""


ORDER = {"value": "DMY"}


def parse(raw):
    """Return (date|None, fmt, ambiguous, alternative)."""
    if raw is None or (isinstance(raw, str) and not raw.strip()):
        return None, "blank", False, None
    if isinstance(raw, dt.datetime):
        return raw.date(), "Excel date", False, None
    if isinstance(raw, dt.date):
        return raw, "Excel date", False, None
    if isinstance(raw, (int, float)):
        if 20000 < raw < 80000:
            return (dt.date(1899, 12, 30) + dt.timedelta(days=int(raw))), "Excel serial", False, None
        return None, "UNPARSEABLE", False, None
    s = str(raw).strip()
    m = re.fullmatch(r"(\d{4})[-/](\d{1,2})[-/](\d{1,2})(?:[ T]\d{2}:\d{2}(?::\d{2})?)?", s)
    if m:
        try:
            return dt.date(int(m[1]), int(m[2]), int(m[3])), ("YYYY-MM-DD" if "-" in s[:8] else "YYYY/MM/DD"), False, None
        except ValueError:
            return None, "UNPARSEABLE", False, None
    m = re.fullmatch(r"(\d{1,2})\s+([A-Za-z]{3,})\.?\s+(\d{4})", s)
    if m and m[2][:3].lower() in MONTHS:
        try:
            return dt.date(int(m[3]), MONTHS[m[2][:3].lower()], int(m[1])), ("DD Mon YYYY" if len(m[2]) == 3 else "DD Month YYYY"), False, None
        except ValueError:
            return None, "UNPARSEABLE", False, None
    m = re.fullmatch(r"(\d{1,2})([/\-.])(\d{1,2})\2(\d{4})", s)
    if m:
        n1, n2, y = int(m[1]), int(m[3]), int(m[4])
        dy, mo = (n2, n1) if ORDER["value"] == "MDY" else (n1, n2)
        name = ("MM{0}DD{0}YYYY" if ORDER["value"] == "MDY" else "DD{0}MM{0}YYYY").format(m[2])
        prim = alt = None
        try:
            prim = dt.date(y, mo, dy)
        except ValueError:
            pass
        try:
            alt = dt.date(y, dy, mo)
        except ValueError:
            pass
        if prim and alt and dy != mo:
            return prim, name, True, alt
        if prim:
            return prim, name, False, None
    return None, "UNPARSEABLE", False, None


# ------------------------------------------------------------------ inputs
ap = argparse.ArgumentParser(description="date-cleaning")
ap.add_argument("--input", required=True)
ap.add_argument("--config", required=True)
ap.add_argument("--out-root")
args = ap.parse_args()

src = Path(args.input)
cfg = yaml.safe_load(open(args.config))
if not cfg.get("confirmed_by_user"):
    sys.exit("STOP: the date-cleaning config has not been confirmed by the user (confirmed_by_user: false).")
OUT_ROOT = Path(args.out_root) if args.out_root else default_out_root(src)
run_cfg = {}
rc = OUT_ROOT / "input-validation" / "run_config.yaml"
if rc.exists():
    run_cfg = yaml.safe_load(open(rc))
manifest = json.load(open(OUT_ROOT / "input-validation" / "manifest.json")) if (OUT_ROOT / "input-validation" / "manifest.json").exists() else {}
AUDIT = bool(cfg.get("audit_only"))
DATECOLS = {t: list(cs) for t, cs in (cfg.get("date_columns") or {}).items()}
if not DATECOLS:
    sys.exit("STOP: no date columns configured.")
order_pairs = [tuple(x) for x in (cfg.get("order") or [])]
if not order_pairs:
    pc = OUT_ROOT / "pipeline_checks.yaml"
    if pc.exists():
        order_pairs = [tuple(x) for x in (yaml.safe_load(open(pc)).get("date_order") or [])]
LEAD = {t: set(cs) for t, cs in (cfg.get("lead_columns") or {}).items()}
LEAD_DAYS = int(cfg.get("lead_days", 14))
SWAP = tuple(cfg["swap_pair"]) if cfg.get("swap_pair") else None
CORR = tuple(cfg["corroborate"]) if cfg.get("corroborate") else None
COLMIN = {k: dt.date.fromisoformat(str(v)) for k, v in (cfg.get("column_min") or {}).items()}
MAX_UNP = float(cfg.get("max_unparseable_pct", 5))

hash_before = sha(src)
wb = openpyxl.load_workbook(src)  # never saved back to src
for t in DATECOLS:
    if t not in wb.sheetnames:
        sys.exit(f"STOP: sheet {t} not found in {src}.")


def header(ws):
    return {str(c.value).strip() if c.value is not None else "": c.column for c in ws[1]}


# --------------------------------------------- R1 order: proven from the data
proof_dm = proof_md = 0
for t, cols in DATECOLS.items():
    ws, h = wb[t], header(wb[t])
    for c in cols:
        if c not in h:
            sys.exit(f"STOP: column {t}.{c} not found.")
        for (v,) in ws.iter_rows(min_row=2, min_col=h[c], max_col=h[c], values_only=True):
            if isinstance(v, str):
                m = re.fullmatch(r"\s*(\d{1,2})[/\-.](\d{1,2})[/\-.]\d{4}\s*", v)
                if m:
                    a, b = int(m[1]), int(m[2])
                    proof_dm += a > 12 >= b
                    proof_md += b > 12 >= a
if proof_dm and proof_md:
    sys.exit(f"STOP: both day-first ({proof_dm}) and month-first ({proof_md}) numeric dates are proven; "
             "resolve the convention with the data owner before cleaning.")
conv = (cfg.get("date_convention") or "auto").lower()
if conv in ("day_first", "dmy"):
    ORDER["value"], order_note = "DMY", "set in the config"
    if proof_md:
        sys.exit("STOP: config says day-first but month-first dates are proven.")
elif conv in ("month_first", "mdy"):
    ORDER["value"], order_note = "MDY", "set in the config"
    if proof_dm:
        sys.exit("STOP: config says month-first but day-first dates are proven.")
elif proof_md:
    ORDER["value"], order_note = "MDY", f"proven by {proof_md} dates with a day above 12"
elif proof_dm:
    ORDER["value"], order_note = "DMY", f"proven by {proof_dm} dates with a day above 12"
else:
    ORDER["value"], order_note = "DMY", "ASSUMED: no numeric date with a day above 12; confirm with the data owner"

# ------------------------------------------------------------- load rows
rows = defaultdict(list)  # table -> list of row dicts
fmt_tally = defaultdict(lambda: defaultdict(int))
nonempty = unparseable = 0
for t, cols in DATECOLS.items():
    ws, h = wb[t], header(wb[t])
    rid_col = h.get("row_id")
    for r in range(2, ws.max_row + 1):
        if all(ws.cell(r, ci).value in (None, "") for ci in h.values()):
            continue
        R = {"row": r, "row_id": ws.cell(r, rid_col).value if rid_col else f"{t}:{r}", "raw": {}, "P": {}, "val": {}, "orig": {}, "state": {}}
        for c in cols:
            v = ws.cell(r, h[c]).value
            p = parse(v)
            R["raw"][c], R["P"][c], R["val"][c], R["orig"][c] = v, p, p[0], p[0]
            if p[1] != "blank":
                nonempty += 1
                fmt_tally[f"{t}.{c}"][p[1]] += 1
                unparseable += p[1] == "UNPARSEABLE"
        rows[t].append(R)
unp_pct = 100 * unparseable / nonempty if nonempty else 0
if unp_pct > MAX_UNP:
    sys.exit(f"STOP: {unp_pct:.1f}% of date cells ({unparseable} of {nonempty}) cannot be read, above the {MAX_UNP}% limit.")

# ---------------------------------------------------------------- window
src_start = src_end = None
win_start = win_end = None
w = cfg.get("window") or {}
if w.get("start"):
    win_start, src_start = dt.date.fromisoformat(str(w["start"])), "config"
elif ((run_cfg.get("context") or {}).get("study_period") or {}).get("start", {}).get("value"):
    win_start, src_start = dt.date.fromisoformat(str(run_cfg["context"]["study_period"]["start"]["value"])), "run_config study period"
else:
    for t in [x["sheet"] for f in manifest.get("inputs", []) for x in f.get("tables", []) if x.get("type") == "aggregated_counts"]:
        if t in wb.sheetnames:
            ws = wb[t]
            ds = [parse(c.value)[0] for col in ws.iter_cols(min_row=2) for c in col]
            ds = [d for d in ds if d]
            if ds:
                win_start, src_start = min(ds), f"first date in the aggregated table {t}"
                break
if w.get("end"):
    win_end, src_end = dt.date.fromisoformat(str(w["end"])), "config"
else:
    ex = ((run_cfg.get("context") or {}).get("extract_date") or {}).get("value")
    if ex:
        win_end, src_end = dt.date.fromisoformat(str(ex)) - dt.timedelta(days=1), "day before the extract date"


def win_ok(t, c, d):
    lo = win_start - dt.timedelta(days=LEAD_DAYS) if (win_start and c in LEAD.get(t, set())) else win_start
    return (lo is None or d >= lo) and (win_end is None or d <= win_end)


# ------------------------------------------- order: transitive closure per table
before = defaultdict(set)  # (t, a) -> set of columns that must be >= a
for t, a, b in order_pairs:
    before[(t, a)].add(b)
changed = True
while changed:
    changed = False
    for (t, a), bs in list(before.items()):
        for b in list(bs):
            new = before.get((t, b), set()) - bs
            if new:
                bs |= new
                changed = True
closure = {(t, a, b) for (t, a), bs in before.items() for b in bs}


def valid(R, t, c):
    d = R["val"].get(c)
    return d if (d is not None and win_ok(t, c, d)) else None


def cand_ok(R, t, col, cand):
    for (tt, a, b) in closure:
        if tt != t:
            continue
        if a == col:
            x = valid(R, t, b)
            if x is not None and x < cand:
                return False
        if b == col:
            x = valid(R, t, a)
            if x is not None and x > cand:
                return False
    return True


# gaps between ordered pairs in rows already in order and in the window (data-derived)
gaps = defaultdict(list)
for t, rs in rows.items():
    for R in rs:
        for (tt, a, b) in closure:
            if tt == t:
                da, db = valid(R, t, a), valid(R, t, b)
                if da and db and da <= db:
                    gaps[(t, a, b)].append((db - da).days)
gap95 = {k: max(0, pct(v, 0.95)) for k, v in gaps.items() if v}

changes, now = [], dt.datetime.now().astimezone()
cleaned_at = now.isoformat(timespec="seconds")


def log(R, t, c, old, new, action, rule, conf, expl):
    changes.append({"row_id": R["row_id"], "table": t, "column": c, "old_value": "" if old is None else str(old),
                    "new_value": "" if new is None else str(new), "action": action, "rule": rule, "skill": SKILL,
                    "confidence": conf, "explanation": expl, "cleaned_at": cleaned_at})


counts = defaultdict(int)

# --------------------------------------------------------------- R2 window
for t, rs in rows.items():
    for R in rs:
        for c in DATECOLS[t]:
            v = R["val"][c]
            if v is None or win_ok(t, c, v):
                continue
            others = [valid(R, t, o) for o in DATECOLS[t] if o != c]
            anchor = median_date([o for o in others if o])
            best = None
            for y in (v.year - 1, v.year + 1):
                try:
                    cnd = v.replace(year=y)
                except ValueError:
                    continue
                if not win_ok(t, c, cnd) or not cand_ok(R, t, c, cnd):
                    continue
                if best is None or (anchor and abs((cnd - anchor).days) < abs((best - anchor).days)):
                    best = cnd
            if best:
                conf = "MEDIUM"
                for (tt, a, b), g in gap95.items():
                    if tt == t and c in (a, b):
                        other = valid(R, t, b if c == a else a)
                        if other:
                            gap = (other - best).days if c == a else (best - other).days
                            if 0 <= gap <= g:
                                conf = "HIGH"
                counts[f"R2 year corrected ({conf})"] += 1
                expl = (f"{fd(v)} is outside the valid window {fd(win_start)}..{fd(win_end)}; the same day and month in "
                        f"{best.year} is inside it and keeps the row in order.")
                if AUDIT:
                    R["state"][c] = "flagged"
                    log(R, t, c, R["raw"][c], f"(proposed) {fd(best)}", "flagged", "R2_YEAR_TYPO", conf, expl)
                else:
                    R["val"][c], R["state"][c] = best, "fixed"
                    log(R, t, c, R["raw"][c], fd(best), "fixed", "R2_YEAR_TYPO", conf, expl)
            else:
                counts["R2 blanked (no safe correction)"] += 1
                expl = (f"{fd(v)} is outside the valid window {fd(win_start)}..{fd(win_end)} and no adjacent-year "
                        "correction keeps the row in order. Never invent a date.")
                if AUDIT:
                    R["state"][c] = "flagged"
                    log(R, t, c, R["raw"][c], "(proposed) blank", "flagged", "R2_UNRESOLVABLE", "", expl)
                else:
                    R["val"][c], R["state"][c] = None, "blanked"
                    log(R, t, c, R["raw"][c], "", "fixed", "R2_BLANKED", "", expl + " Cell blanked; original kept here.")

# ----------------------------------------------------------------- R3 swap
swapped = set()
if SWAP:
    t, a, b = SWAP
    lag_key = (t, b, CORR[1]) if CORR and CORR[0] == t else None
    lag_max = gap95.get(lag_key) if lag_key else None
    for R in rows.get(t, []):
        da, db = R["val"].get(a), R["val"].get(b)
        if da is None or db is None or db >= da:
            continue
        conf = None
        if cand_ok(R, t, a, db):
            corr = R["val"].get(CORR[1]) if CORR else None
            if corr is not None and lag_max is not None:
                lag = (corr - da).days  # corroborating date after the new later date
                conf = "HIGH" if 0 <= lag <= lag_max else None
            else:
                conf = "MEDIUM"
        if not conf:
            continue
        counts[f"R3 swapped ({conf})"] += 1
        swapped.add((t, R["row_id"]))
        expl = f"{b} ({fd(db)}) was earlier than {a} ({fd(da)}); the swap is the only change that restores the row's order."
        if AUDIT:
            R["state"][a] = R["state"][b] = "flagged"
            log(R, t, a, fd(da), f"(proposed) {fd(db)}", "flagged", "R3_SWAP", conf, expl)
            log(R, t, b, fd(db), f"(proposed) {fd(da)}", "flagged", "R3_SWAP", conf, "Other half of the swap.")
        else:
            R["val"][a], R["val"][b] = db, da
            R["state"][a] = R["state"][b] = "fixed"
            log(R, t, a, fd(da), fd(db), "fixed", "R3_SWAP", conf, expl)
            log(R, t, b, fd(db), fd(da), "fixed", "R3_SWAP", conf, "Other half of the swap.")

# ---------------------------------------------------------- spike dates
spikes = defaultdict(dict)
for t, cols in DATECOLS.items():
    for c in cols:
        daily = defaultdict(int)
        for R in rows[t]:
            if R["val"][c]:
                daily[R["val"][c]] += 1
        for d, n in daily.items():
            nb = [daily.get(d + dt.timedelta(days=o), 0) for o in range(-7, 8) if o]
            med = pct(nb, 0.5)
            if n >= 20 and med and n >= 3 * med:
                spikes[(t, c)][d] = (n, med)

# ------------------------------------------------------------------ R4 flags
for t, rs in rows.items():
    for R in rs:
        V = R["val"]
        for c in DATECOLS[t]:
            if R["P"][c][1] == "UNPARSEABLE":
                counts["R4 unparseable"] += 1
                R["state"].setdefault(c, "flagged")
                log(R, t, c, R["raw"][c], "", "flagged", "UNPARSEABLE_DATE", "", "Value could not be read as a date; left unchanged.")
            k = f"{t}.{c}"
            if k in COLMIN and V[c] and V[c] < COLMIN[k]:
                counts[f"R4 {k} before {fd(COLMIN[k])}"] += 1
                log(R, t, c, fd(V[c]), "", "flagged", "BEFORE_COLUMN_MINIMUM", "", f"{c} is before {fd(COLMIN[k])}, the earliest possible date given in the config.")
        for (tt, a, b) in order_pairs:
            if tt != t or (SWAP and (t, a, b) == SWAP and (t, R["row_id"]) in swapped):
                continue
            if V.get(a) and V.get(b) and V[b] < V[a]:
                sp = spikes[(t, b)].get(V[b])
                rule = f"{b}_BEFORE_{a}".upper().replace(" ", "_")
                expl = f"{b} ({fd(V[b])}) is earlier than {a} ({fd(V[a])})."
                if sp:
                    expl += f" {fd(V[b])} is a spike date in {b} ({sp[0]} records vs ~{sp[1]}/day around it): probably a backlog or default date."
                counts[f"R4 {b} before {a}"] += 1
                for c in (a, b):
                    R["state"].setdefault(c, "flagged")
                log(R, t, f"{a}, {b}", f"{a}={fd(V[a])}; {b}={fd(V[b])}", "", "flagged", rule, "", expl)
        for c in DATECOLS[t]:
            d, f, amb, alt = R["P"][c]
            if not amb or R["state"].get(c) == "fixed":
                continue
            oth = [V[o] for o in DATECOLS[t] if o != c and V[o]]
            if len(oth) < 2:
                continue
            anc = median_date(oth)
            if abs((d - anc).days) > 25 and abs((alt - anc).days) < 12:
                counts["R4 ambiguous day/month"] += 1
                R["state"].setdefault(c, "flagged")
                log(R, t, c, R["raw"][c], "", "flagged", "AMBIGUOUS_DAY_MONTH", "",
                    f"Read as {ORDER['value']} it gives {fd(d)}; the other order gives {fd(alt)}, which fits the row better. Kept as {ORDER['value']}.")

# ------------------------------------------------------------------ write
stamp = now.strftime("%Y%m%d_%H%M%S")
run_dir = OUT_ROOT / SKILL / stamp
run_dir.mkdir(parents=True, exist_ok=False)
out_file = run_dir / src.name
fmt_changes = 0
for t, rs in rows.items():
    ws, h = wb[t], header(wb[t])
    for R in rs:
        for c in DATECOLS[t]:
            cell = ws.cell(R["row"], h[c])
            st = R["state"].get(c)
            if AUDIT:  # audit copy keeps every value as-is; only highlights
                pass
            elif st == "blanked":
                cell.value = None
            elif R["val"][c] is not None:
                if R["P"][c][1] not in ("Excel date",) and st != "fixed":
                    fmt_changes += 1
                    if cfg.get("include_format_changes"):
                        log(R, t, c, R["raw"][c], fd(R["val"][c]), "fixed", "R1_FORMAT", "", "Text date converted to a real date; same calendar day.")
                cell.value = R["val"][c]
                cell.number_format = "yyyy-mm-dd"
            if st in FILL:
                cell.fill = FILL[st]
# row_id column: add to every data sheet that lacks it (pipeline contract)
data_sheets = [x["sheet"] for f in manifest.get("inputs", []) for x in f.get("tables", [])] or \
              [s for s in wb.sheetnames if not re.search(r"dictionar|codebook|metadata", s, re.I)]
for s in data_sheets:
    if s in wb.sheetnames and "row_id" not in header(wb[s]):
        ws = wb[s]
        last = ws.max_row
        ws.insert_cols(1)
        ws.cell(1, 1, "row_id")
        for r in range(2, last + 1):
            ws.cell(r, 1, f"{s}:{r}")
wb.save(out_file)
cols = ["row_id", "table", "column", "old_value", "new_value", "action", "rule", "skill", "confidence", "explanation", "cleaned_at"]
import csv  # noqa: E402

with open(run_dir / "changes.csv", "w", newline="") as fh:
    wr = csv.DictWriter(fh, fieldnames=cols)
    wr.writeheader()
    wr.writerows(changes)
shutil.copyfile(args.config, run_dir / "date_cleaning_config.yaml")
(run_dir / "run_command.txt").write_text("python " + " ".join(sys.argv) + "\n")

# -------------------------------------------------------------- verification
wb2 = openpyxl.load_workbook(out_file, read_only=True)
ver = []
for t, cs in DATECOLS.items():
    ws = wb2[t]
    hdr = [str(c.value).strip() if c.value is not None else "" for c in next(ws.iter_rows(max_row=1))]
    idx = {c: hdr.index(c) for c in cs}
    text_left = out_win = 0
    pair_viol = defaultdict(int)
    for row in ws.iter_rows(min_row=2, values_only=True):
        vals = {}
        for c in cs:
            v = row[idx[c]]
            if isinstance(v, str) and v.strip():
                text_left += 1
            d = v.date() if isinstance(v, dt.datetime) else (v if isinstance(v, dt.date) else None)
            vals[c] = d
            if d and not win_ok(t, c, d):
                out_win += 1
        for (tt, a, b) in order_pairs:
            if tt == t and vals.get(a) and vals.get(b) and vals[b] < vals[a]:
                pair_viol[f"{b} before {a}"] += 1
    ver.append((t, text_left, out_win, dict(pair_viol)))
unchanged = sha(src) == hash_before

# ------------------------------------------------------------------ report
n_fixed = sum(1 for c in changes if c["action"] == "fixed" and c["rule"] != "R1_FORMAT")
n_flag = sum(1 for c in changes if c["action"] == "flagged")
L = [f"# Date cleaning report: {'AUDIT ONLY (no values changed)' if AUDIT else 'CLEAN (fixes applied)'}", "",
     f"Cleaning time: {cleaned_at} (UTC {now.astimezone(dt.timezone.utc).isoformat(timespec='seconds')})", "",
     f"- Input: `{src}` (SHA-256 `{hash_before[:12]}…`, unchanged after the run: {'yes' if unchanged else 'NO'})",
     f"- Output: `{out_file}` (SHA-256 `{sha(out_file)[:12]}…`)",
     f"- Numeric date order: **{ORDER['value']}** ({order_note})",
     f"- Valid window: {fd(win_start) or 'no lower bound'} ({src_start or 'not available'}) to "
     f"{fd(win_end) or 'no upper bound'} ({src_end or 'not available'}); lead of {LEAD_DAYS} days for "
     + (", ".join(f"{t}.{c}" for t, cs in LEAD.items() for c in cs) or "no columns"),
     f"- Unparseable date cells: {unparseable} of {nonempty} ({unp_pct:.1f}%)", "",
     "## Formats found", "", "| Column | Formats |", "|---|---|"]
L += [f"| {k} | " + ", ".join(f"{f} {n}" for f, n in v.items()) + " |" for k, v in fmt_tally.items()]
L += ["", "## What was done", "", f"{fmt_changes} text dates converted to real dates (same calendar day, R1). "
      f"{n_fixed} values changed and {n_flag} flags in `changes.csv`.", "", "| Rule | Count |", "|---|---|"]
L += [f"| {k} | {v} |" for k, v in sorted(counts.items())] or ["| none | 0 |"]
L += ["", "## Verification (re-read from the saved workbook)", "", "| Table | Text dates left | Outside the window | Order violations left (flagged) |", "|---|---|---|---|"]
L += [f"| {t} | {a} | {b} | " + (", ".join(f"{k} {v}" for k, v in c.items()) or "0") + " |" for t, a, b, c in ver]
L += ["", "## Review before use", "",
      "- Check every MEDIUM change and every blanked cell against source records (rows in `changes.csv`).",
      "- Order violations that were flagged are not corrected: a spike date in a later column is a likely backlog/default date.",
      "- If the numeric date order is ASSUMED, confirm it with the data owner."]
if not unchanged:
    L.insert(2, "> **STOP: the input file changed during the run.**")
(run_dir / "date_cleaning_report.md").write_text("\n".join(L) + "\n")
print(f"{'AUDIT' if AUDIT else 'CLEAN'}: {n_fixed} values changed, {n_flag} flags, {fmt_changes} format conversions. Output: {out_file}")
if not unchanged:
    sys.exit(2)
