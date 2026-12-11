"""clean-linelist final step: consistency checks, reconciliation of totals and
the combined outputs of a cleaning run.

Usage (from the project root), after the modules have run:
    python .agents/skills/clean-linelist/scripts/run_pipeline_checks.py \
        --config <cleaning_config.yaml> --run-dir outputs/data-management/cleaning/<timestamp>

Reads:
  the single cleaning config        `checks:` section (confirmed by the user)
  <run dir>/cleaning_state.json     the modules that ran, in order, with
                                    input/output paths and SHA-256 hashes
  <run dir>/<NN-module>/changes.csv every module's change log (shared C2 format)
  run.run_config (contract C1)      extract date, age range, link keys,
                                    input fingerprints — optional but recommended
  run.intake_dir (optional)         data-intake's profiling outputs (issues.csv,
                                    issue_rows.csv, value_variants.csv,
                                    column_profile.csv), to carry unrouted
                                    issues into the unresolved list

Writes to <run dir>/: changes.csv (combined), unresolved_issues.csv,
cleaning_report.md, run_command.txt and an updated cleaning_state.json; and,
only if at least one module ran, the final clean workbook
<raw stem>_clean_<timestamp>.<ext> into the data folder's processed/.
Findings are flagged, never fixed. No personal-data values are written.
"""
import argparse
import ast
import datetime as dt
import json
import re
import shutil
import sys
from pathlib import Path

import pandas as pd

from _common import (MODULES, MODULE_DIR, fingerprint_problems, load_config,
                     load_run_config, processed_dir, rc_value, read_state, sha,
                     state_file)

# Old stage-skill names still accepted in routed issue lists -> module names.
MODULE_OF = {"schema-standardization": "schema", "schema-standardisation": "schema",
             "geolocation-validation": "places", "date-cleaning": "dates",
             "linelist-deduplication": "duplicates", "missing-value-imputation": "missingness"}

ap = argparse.ArgumentParser(description="clean-linelist: consistency and reconciliation")
ap.add_argument("--config", required=True)
ap.add_argument("--run-dir", required=True, help="the run folder the modules wrote to")
args = ap.parse_args()

cfg, _ = load_config(args.config)
checks = cfg.get("checks") or {}
run = cfg.get("run") or {}
RD = Path(args.run_dir)
if not state_file(RD).exists():
    sys.exit(f"STOP: {state_file(RD)} not found: no module has run in {RD}.")
state = read_state(RD)
run_cfg, rc_path = load_run_config(cfg)

raw_path = run.get("input") or state.get("raw_input")
if not raw_path or not Path(raw_path).exists():
    sys.exit("STOP: run.input (the raw workbook) is not set in the config or does not exist.")
RAW = Path(raw_path)
(RD / "run_command.txt").write_text("python " + " ".join(sys.argv) + "\n")

notes = []
fp_problems = fingerprint_problems(run_cfg) if run_cfg else []
if not run_cfg:
    notes.append("No run config (C1) was given: input fingerprints were not checked against data-intake.")
for p in fp_problems:
    notes.append(f"Fingerprint mismatch vs the run config (C1): {p}.")

# optional data-intake profiling outputs
INTAKE = Path(run["intake_dir"]) if run.get("intake_dir") else None
def intake_csv(name, columns):
    if INTAKE and (INTAKE / name).exists():
        return pd.read_csv(INTAKE / name, dtype=str, keep_default_na=False)
    return pd.DataFrame(columns=columns)

issues = intake_csv("issues.csv", ["issue_id", "table", "column", "issue_type", "routed_to", "n_rows"])
issue_rows = intake_csv("issue_rows.csv", ["issue_id", "row_id"])
variants = intake_csv("value_variants.csv", [])
cprof = intake_csv("column_profile.csv", [])

EXTRACT = rc_value(run_cfg, "context", "extract_date")
EXTRACT = pd.Timestamp(EXTRACT) if EXTRACT else None
age_range = rc_value(run_cfg, "cleaning_rules", "age_range") or [0, 120]
try:
    AGE_LO, AGE_HI = float(age_range[0]), float(age_range[1])
except (TypeError, ValueError, IndexError):
    notes.append(f"cleaning_rules.age_range in the run config is unreadable ({age_range!r}); using 0-120.")
    AGE_LO, AGE_HI = 0, 120
LINK_KEYS = checks.get("link_keys") or rc_value(run_cfg, "data", "link_keys") or []


def read_tables(path):
    path = Path(path)
    if path.suffix.lower() in (".xlsx", ".xls"):
        data = pd.read_excel(path, sheet_name=None, dtype=str, keep_default_na=False)
        keep = [t for t in data if not re.search(r"dictionar|codebook|metadata", t, re.I)]
        data = {t: data[t] for t in keep}
    else:
        data = {path.stem: pd.read_csv(path, dtype=str, keep_default_na=False)}
    for t, df in data.items():
        if "row_id" in df.columns:
            df.index = df["row_id"]
        else:
            df.index = [f"{t}:{i + 2}" for i in range(len(df))]
    return data


# ------------------------------------------------------- module chain status
recorded = {m.get("module"): m for m in (state.get("modules") or []) if isinstance(m, dict)}
raw_tables = read_tables(RAW)
rows_raw = {t: len(df) for t, df in raw_tables.items()}
stages = []
current, current_rows, prev_tables = RAW, rows_raw, raw_tables
logs = []
wanted = run.get("modules") or MODULES
for i, m in enumerate(MODULES, 1):
    rec = recorded.get(m, {})
    entry = {"order": i, "module": m, "rows_in": current_rows}
    if rec.get("status") == "done" and rec.get("output") and Path(rec["output"]).exists():
        out_tables = read_tables(rec["output"])
        entry.update(status="done", output=rec["output"], sha256=sha(rec["output"]),
                     rows_out={t: len(df) for t, df in out_tables.items()},
                     audit_only=bool(rec.get("audit_only")))
        if rec.get("output_sha256") and entry["sha256"] != rec["output_sha256"]:
            notes.append(f"Module {m}: its output file changed after it ran (SHA-256 mismatch).")
        ch = RD / MODULE_DIR[m] / "changes.csv"
        if ch.exists():
            logs.append(pd.read_csv(ch, dtype=str, keep_default_na=False).assign(order=i))
            entry["changes"] = len(logs[-1])
        else:
            notes.append(f"Module {m} wrote no changes.csv: shared-log contract not followed.")
            entry["changes"] = None
        # every row that disappeared must be logged as removed, and nothing else may disappear
        removed_logged = set(logs[-1].loc[logs[-1].action == "removed", "row_id"]) if entry["changes"] else set()
        lost = {str(r) for t, df in prev_tables.items() if t in out_tables for r in df.index} - \
               {str(r) for df in out_tables.values() for r in df.index}
        entry["rows_removed"] = len(lost)
        if lost - removed_logged:
            notes.append(f"Module {m}: {len(lost - removed_logged)} rows disappeared without a `removed` entry in changes.csv.")
        if removed_logged - lost:
            notes.append(f"Module {m}: {len(removed_logged - lost)} rows logged as removed are still in the data.")
        current, current_rows, prev_tables = Path(rec["output"]), entry["rows_out"], out_tables
    else:
        reason = rec.get("reason") or ("not selected in run.modules" if m not in wanted else "not run")
        entry.update(status=rec.get("status", "skipped"), reason=reason, rows_out=current_rows, changes=0)
    stages.append(entry)
n_done = sum(1 for s in stages if s["status"] == "done")
tables = prev_tables

# ------------------------------------------------------------ date parsing
MONTHS_RE = "jan|feb|mar|apr|may|jun|jul|aug|sep|oct|nov|dec"
conv = rc_value(run_cfg, "context", "date_convention")


def day_first_for(t, c):
    if conv in ("day_first", "month_first"):
        return conv == "day_first"
    if len(cprof) and "day_first" in cprof.columns:
        r = cprof[(cprof.table == t) & (cprof.column == c)]
        if len(r) and str(r.day_first.iloc[0]) == "False":
            return False
    return True


def parse(v, day_first):
    v = str(v).strip()
    if not v:
        return pd.NaT
    if re.fullmatch(r"\d{1,2}[/-]\d{1,2}[/-]\d{4}", v):
        a, b, y = re.split(r"[/-]", v)
        d, m = (a, b) if day_first else (b, a)
        return pd.to_datetime(f"{y}-{m}-{d}", errors="coerce")
    if re.fullmatch(r"\d{4}[/-]\d{1,2}[/-]\d{1,2}([ T]\d{2}:\d{2}(:\d{2})?)?", v):
        return pd.to_datetime(v[:10].replace("/", "-"), errors="coerce")
    if re.fullmatch(rf"\d{{1,2}} ({MONTHS_RE})[a-z]*\.? \d{{4}}", v, re.I):
        return pd.to_datetime(v, dayfirst=True, errors="coerce")
    return pd.NaT


def col(t, c):
    if t not in tables or c not in tables[t].columns:
        notes.append(f"Check skipped: column {t}.{c} not found in the current dataset.")
        return None
    return tables[t][c]


def dates(t, c):
    s = col(t, c)
    return None if s is None else s.map(lambda v: parse(v, day_first_for(t, c)))


def std_values(t, c):
    """Map values to profiling's suggested standard (only matters if the data were not standardised)."""
    s = col(t, c)
    if s is None:
        return None
    if len(variants) and {"table", "column", "value", "suggested_standard"} <= set(variants.columns):
        v = variants[(variants.table == t) & (variants.column == c) & variants.suggested_standard.notna()]
        m = {}
        for raw, st in zip(v.value, v.suggested_standard):
            try:
                m[ast.literal_eval(raw)] = st  # values were written with repr()
            except (ValueError, SyntaxError):
                pass
        return s.map(lambda x: m.get(x, x))
    return s


findings = []


def flag(idx, t, c, issue, action):
    findings.extend({"row_id": r, "table": t, "column": c, "issue": issue,
                     "source": "reconciliation", "suggested_action": action} for r in idx)


res = {"date_order": [], "pairs": [], "conditional": [], "ranges": [], "links": [], "totals": []}
blank = lambda s: s.str.strip() == ""  # noqa: E731

for t, a, b in checks.get("date_order") or []:
    da, db = dates(t, a), dates(t, b)
    if da is None or db is None:
        continue
    both = da.notna() & db.notna()
    bad = both & (db < da)
    unparsed = int(((~blank(tables[t][a])) & da.isna()).sum() + ((~blank(tables[t][b])) & db.isna()).sum())
    res["date_order"].append({"check": f"{t}: {a} ≤ {b}", "compared": int(both.sum()), "flagged": int(bad.sum()), "unparsed": unparsed})
    flag(bad[bad].index, t, f"{a}, {b}", f"{b} before {a}", "dates module, or check the source record")

for p in checks.get("pairs") or []:
    t, a, b = p["table"], p["column"], p["requires"]
    sa, sb = col(t, a), col(t, b)
    if sa is None or sb is None:
        continue
    for x, y, sx, sy in [(a, b, sa, sb)] + ([(b, a, sb, sa)] if p.get("both_ways") else []):
        m = ~blank(sx) & blank(sy)
        res["pairs"].append({"check": f"{t}: `{x}` filled but `{y}` blank", "flagged": int(m.sum())})
        flag(m[m].index, t, f"{x}, {y}", f"{x} filled but {y} blank", "check the source record")

for cnd in checks.get("conditional") or []:
    t, c = cnd["table"], cnd["column"]
    sv = std_values(t, c)
    target = cnd.get("requires_filled") or cnd.get("requires_blank")
    st = col(t, target)
    if sv is None or st is None:
        continue
    hit = sv.isin(cnd["values"])
    m = hit & (blank(st) if "requires_filled" in cnd else ~blank(st))
    what = "blank" if "requires_filled" in cnd else "filled"
    res["conditional"].append({"check": f"{t}: {c} in {cnd['values']} but {target} {what}", "flagged": int(m.sum())})
    flag(m[m].index, t, f"{c}, {target}", f"{c} in {cnd['values']} but {target} {what}", "check the source record")

for t, c in checks.get("ages") or []:
    s = col(t, c)
    if s is None:
        continue
    age = pd.to_numeric(s.str.extract(r"^\s*(-?\d+(?:\.\d+)?)")[0], errors="coerce")
    bad = age[(age < AGE_LO) | (age > AGE_HI)]
    res["ranges"].append({"check": f"{t}.{c} outside {AGE_LO:g}-{AGE_HI:g}", "flagged": len(bad)})
    flag(bad.index, t, c, "age out of range", "check the source record")

if EXTRACT is not None:
    date_cols = set()
    for t, df in tables.items():
        for c in df.columns:
            v = df[c][~blank(df[c])]
            if len(v) and v.map(lambda x: parse(x, True) is not pd.NaT).mean() >= 0.6:
                date_cols.add((t, c))
    for t, c in sorted(date_cols):
        fut = dates(t, c) > EXTRACT
        if fut.any():
            res["ranges"].append({"check": f"{t}.{c} after the extract date", "flagged": int(fut.sum())})
            flag(fut[fut].index, t, c, "date after the extract date", "dates module, or check the source record")


def link_share(tbls, frm, to):
    (t1, c1), (t2, c2) = frm.split(".", 1), to.split(".", 1)
    if t1 not in tbls or t2 not in tbls or c1 not in tbls[t1] or c2 not in tbls[t2]:
        return None
    a = set(tbls[t1][c1].str.strip()) - {""}
    b = set(tbls[t2][c2].str.strip()) - {""}
    return len(a & b) / min(len(a), len(b)) if a and b else None


# column_map.csv of the schema module (table, old_name, new_name)
cmap = {}
cm = RD / MODULE_DIR["schema"] / "column_map.csv"
if cm.exists() and recorded.get("schema", {}).get("status") == "done":
    m = pd.read_csv(cm, dtype=str, keep_default_na=False)
    if {"table", "old_name", "new_name"} <= set(m.columns):
        cmap = {f"{r.table}.{r.old_name.strip()}": f"{r.table}.{r.new_name}" for r in m.itertuples()}
for lk in LINK_KEYS:
    if not isinstance(lk, dict) or "from" not in lk or "to" not in lk:
        notes.append(f"Link key entry unreadable ({lk!r}); expected {{from: table.column, to: table.column}}.")
        continue
    before = link_share(raw_tables, lk["from"], lk["to"])
    frm, to = cmap.get(lk["from"], lk["from"]), cmap.get(lk["to"], lk["to"])
    after = link_share(tables, frm, to)
    res["links"].append({"link": f"{lk['from']} ↔ {lk['to']}", "before": before, "after": after})

exp = checks.get("expected_totals") or {}
for t, n in (exp.get("records") or {}).items():
    got = len(tables[t]) if t in tables else None
    res["totals"].append({"check": f"{t}: records", "expected": n, "found": got, "difference": None if got is None else got - n})
for bc in exp.get("by_category") or []:
    sv = std_values(bc["table"], bc["column"])
    if sv is None:
        continue
    vc = sv.value_counts()
    for v, n in bc["counts"].items():
        got = int(vc.get(v, 0))
        res["totals"].append({"check": f"{bc['table']}.{bc['column']} = {v}", "expected": n, "found": got, "difference": got - n})

# ------------------------------------------------------------- outputs
log_cols = ["row_id", "table", "column", "old_value", "new_value", "action", "rule", "module"]
log = pd.concat(logs, ignore_index=True) if logs else pd.DataFrame(columns=log_cols + ["order"])
log.to_csv(RD / "changes.csv", index=False)

done_modules = {s["module"] for s in stages if s["status"] == "done"}
unres = []
if len(issues):
    rows_by_issue = issue_rows.groupby("issue_id").row_id.apply(list).to_dict() if len(issue_rows) else {}
    for r in issues.itertuples():
        target = MODULE_OF.get(str(r.routed_to), str(r.routed_to))
        if target in done_modules:
            continue
        action = f"run the {target} module" if target in MODULES else f"route to {target}"
        for rid in rows_by_issue.get(getattr(r, "issue_id", None), []) or [f"(table-level, {getattr(r, 'n_rows', '?')} rows)"]:
            unres.append({"row_id": rid, "table": r.table, "column": r.column if isinstance(r.column, str) else "",
                          "issue": r.issue_type, "source": f"data-intake → {target}", "suggested_action": action})
if len(log):
    for r in log[log.action == "flagged"].itertuples():
        unres.append({"row_id": r.row_id, "table": r.table, "column": r.column, "issue": r.rule,
                      "source": f"module: {r.module}", "suggested_action": "check the source record"})
unres += findings
un = pd.DataFrame(unres, columns=["row_id", "table", "column", "issue", "source", "suggested_action"])
un.to_csv(RD / "unresolved_issues.csv", index=False)

clean_file = None
stamp = dt.datetime.now().strftime("%Y%m%d_%H%M%S")
applied = [s for s in stages if s["status"] == "done" and not s.get("audit_only")]
if applied:
    clean_file = processed_dir(cfg, RAW) / f"{RAW.stem}_clean_{stamp}{current.suffix}"
    shutil.copyfile(current, clean_file)

state.update({"run_finished": dt.datetime.now().astimezone().isoformat(timespec="seconds"),
              "raw_input": str(RAW), "raw_sha256": sha(RAW),
              "raw_fingerprint_ok": (not fp_problems) if run_cfg else None,
              "extract_date": str(EXTRACT.date()) if EXTRACT is not None else None,
              "reconciliation": stages, "flagged_records": len(findings),
              "current_dataset": str(current),
              "clean_dataset": str(clean_file) if clean_file else None,
              "clean_dataset_sha256": sha(clean_file) if clean_file else None})
json.dump(state, open(state_file(RD), "w"), indent=2, ensure_ascii=False)

# -------------------------------------------------------------- report
R = ["# Cleaning report: clean-linelist", ""]
if not applied:
    R += ["> **⚠ The data has NOT been cleaned.** No module applied changes (none ran, or all ran audit-only), "
          "so no clean dataset was written. The checks below describe the raw data.", ""]
elif n_done < len(MODULES):
    skipped = len(MODULES) - n_done
    R += [f"> **⚠ Partly cleaned.** {skipped} of the 5 modules did not run; "
          f"`{clean_file.name}` is only partly clean.", ""]
R += [f"Input: `{RAW}` (SHA-256 `{state['raw_sha256'][:12]}…`"
      + (f", matches the run config fingerprint: {'yes' if not fp_problems else 'NO'}" if run_cfg else ", no run config to check against")
      + f"). Extract date: {state['extract_date']}. "
      f"Clean dataset: {('`' + str(clean_file) + '`') if clean_file else 'none'}.", "",
      "## Modules", "", "| # | Module | Status | Rows in → out | Changes logged |", "|---|---|---|---|---|"]
for s in stages:
    io = f"{sum(s['rows_in'].values())} → {sum(s['rows_out'].values())}" if "rows_in" in s else ""
    status = s["status"] + (" (audit only)" if s.get("audit_only") else "") + (f" ({s['reason']})" if s.get("reason") else "")
    R.append(f"| {s['order']} | {s['module']} | {status} | {io} | {('no log' if s.get('changes') is None else s.get('changes', ''))} |")
R += ["", "## Consistency and reconciliation", "",
      f"Run on `{current}`. Dates were parsed only to compare them; values that could not be parsed are counted, not checked. "
      "Every finding is flagged, never fixed.", ""]
for key, title in [("date_order", "Date order"), ("pairs", "Fields that should go together"),
                   ("conditional", "Values that require another field"), ("ranges", "Ranges")]:
    if res[key]:
        cols = [c for c in res[key][0] if c != "check"]
        R += [f"**{title}**", "", "| Check | " + " | ".join(cols) + " |", "|---" * (len(cols) + 1) + "|"]
        R += [f"| {r['check']} | " + " | ".join(str(r[c]) for c in cols) + " |" for r in res[key]]
        R.append("")
R += ["**Links between tables**", "", "| Link (shared values, as a share of the smaller column) | Before cleaning | After |", "|---|---|---|"]
fmt = lambda x: "n/a" if x is None else f"{x:.0%}"  # noqa: E731
R += [f"| {k['link']} | {fmt(k['before'])} | {fmt(k['after'])} |" for k in res["links"]] or ["| none configured | | |"]
R += ["", "**Totals**", ""]
if res["totals"]:
    R += ["| Check | Expected | Found | Difference |", "|---|---|---|---|"]
    R += [f"| {r['check']} | {r['expected']} | {r['found']} | {r['difference']} |" for r in res["totals"]]
    R += ["", "Differences are reported, never corrected by changing data."]
else:
    R += ["No expected totals were given, so nothing was reconciled against them. Records in the current dataset: " +
          ", ".join(f"{t} {len(df)}" for t, df in tables.items()) + "."]
R += ["", "## Unresolved issues", "", f"`unresolved_issues.csv`: {len(un)} rows (one per record and issue).", "",
      "| Source | Rows |", "|---|---|"] + [f"| {k} | {v} |" for k, v in un.source.value_counts().items()]
if notes:
    R += ["", "## Notes", ""] + [f"- {n}" for n in dict.fromkeys(notes)]
R += ["", "## Before this data is used", ""]
if n_done < len(MODULES):
    R.append("- Run the skipped modules, then re-run this reconciliation.")
R += ["- Spot-check changed and removed records through `changes.csv` (by `row_id`).",
      "- The clean dataset holds personal data: keep it inside the data folder, out of version control, "
      "and do not share it unless anonymise-data has run on it.",
      "- Downstream skills read the clean dataset (contract C3) and never re-clean it: no re-deduplication, "
      "date repair or place matching on this file."]
(RD / "cleaning_report.md").write_text("\n".join(R) + "\n")
print(f"Modules done: {n_done}/5. Reconciliation flagged {len(findings)} records. Unresolved rows: {len(un)}. "
      f"Clean dataset: {clean_file or 'none'}.")
if fp_problems:
    sys.exit(2)
