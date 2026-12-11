"""linelist-cleaning-pipeline: stage 8 (consistency and reconciliation) and
the final outputs.

Usage (from the project root), after stages 1-7:
    python .agents/skills/linelist-cleaning-pipeline/scripts/pipeline_checks.py \
        --scenario <scenario folder> [--checks <scenario>/cleaned/pipeline_checks.yaml]

Reads:
  cleaned/input-validation/   manifest.json, run_config.yaml
  cleaned/data-profiling/     issues.csv, issue_rows.csv, value_variants.csv, column_profile.csv
  cleaned/<stage>/changes.csv for every cleaning stage that ran
  cleaned/pipeline_state.json stages 3-7 as recorded by the agent (status, output)
  cleaned/pipeline_checks.yaml the confirmed checks (references/checks_template.yaml)
Writes to cleaned/: cleaning_log.csv, unresolved_issues.csv, pipeline_state.json,
pipeline_report.md, run_command.txt and, only if at least one cleaning stage
ran, <input name>_clean.<ext>.
Findings are flagged, never fixed. No personal-data values are written.
"""
import argparse
import datetime as dt
import hashlib
import json
import re
import shutil
import sys
from pathlib import Path

import pandas as pd
import yaml

ap = argparse.ArgumentParser()
ap.add_argument("--scenario", required=True)
ap.add_argument("--checks")
ap.add_argument("--skills-dir", default=".agents/skills")
args = ap.parse_args()

SCEN = Path(args.scenario)
OUT = SCEN / "cleaned"
IV, PR = OUT / "input-validation", OUT / "data-profiling"
CHECKS = Path(args.checks) if args.checks else OUT / "pipeline_checks.yaml"
for f in (IV / "manifest.json", IV / "run_config.yaml", PR / "issues.csv", CHECKS):
    if not f.exists():
        sys.exit(f"STOP: {f} is missing. Run stages 1-2 and write the checks file first.")
checks = yaml.safe_load(open(CHECKS))
if not checks.get("confirmed_by_user"):
    sys.exit("STOP: the checks have not been confirmed by the user (confirmed_by_user: false).")
(OUT / "run_command.txt").write_text("python " + " ".join(sys.argv) + "\n")

manifest = json.load(open(IV / "manifest.json"))
cfg = yaml.safe_load(open(IV / "run_config.yaml"))
issues = pd.read_csv(PR / "issues.csv")
issue_rows = pd.read_csv(PR / "issue_rows.csv") if (PR / "issue_rows.csv").exists() else pd.DataFrame(columns=["issue_id", "row_id"])
variants = pd.read_csv(PR / "value_variants.csv") if (PR / "value_variants.csv").exists() else pd.DataFrame()
cprof = pd.read_csv(PR / "column_profile.csv") if (PR / "column_profile.csv").exists() else pd.DataFrame()
data_inputs = [f for f in manifest["inputs"] if f["role"] == "data"]
RAW = Path(data_inputs[0]["path"])
RAW_TABLES = [t["sheet"] for f in data_inputs for t in f["tables"]]
EXTRACT = pd.Timestamp(cfg["context"]["extract_date"]["value"]) if cfg["context"]["extract_date"]["value"] else None
AGE_LO, AGE_HI = cfg["cleaning_rules"]["age_range"]["value"]


def sha(p):
    return hashlib.sha256(Path(p).read_bytes()).hexdigest()


def read_tables(path, sheets=None):
    path = Path(path)
    if path.suffix.lower() in (".xlsx", ".xls"):
        data = pd.read_excel(path, sheet_name=sheets, dtype=str, keep_default_na=False)
        data = data if isinstance(data, dict) else {sheets: data}
        if sheets is None:  # stage outputs: keep the data tables only (not the dictionary)
            keep = [t for t in data if t in RAW_TABLES] or \
                   [t for t in data if not re.search(r"dictionar|codebook|metadata", t, re.I)]
            data = {t: data[t] for t in keep}
    else:
        data = {path.stem: pd.read_csv(path, dtype=str, keep_default_na=False)}
    for t, df in data.items():
        if "row_id" in df.columns:
            df.index = df["row_id"]
        else:
            df.index = [f"{t}:{i + 2}" for i in range(len(df))]
    return data


# ------------------------------------------------------------ stage status
CLEANING = ["schema-standardisation", "geolocation-validation", "date-cleaning",
            "linelist-deduplication", "missing-value-imputation"]
prev = json.load(open(OUT / "pipeline_state.json")) if (OUT / "pipeline_state.json").exists() else {}
recorded = {s["skill"].replace("ization", "isation"): s for s in prev.get("stages", []) if isinstance(s, dict) and "skill" in s}
def installed_as(s):
    """Folder name the skill is installed under; British and US spellings (-isation/-ization) both count."""
    for v in dict.fromkeys([s, s.replace("isation", "ization"), s.replace("ization", "isation")]):
        if (Path(args.skills_dir) / v / "SKILL.md").exists():
            return v
    return None


installed = lambda s: installed_as(s) is not None  # noqa: E731

raw_tables = read_tables(RAW, RAW_TABLES)
rows_raw = {t: len(df) for t, df in raw_tables.items()}
stages, notes = [], []
stages.append({"stage": 1, "skill": "input-validation", "status": "done", "output": str(IV)})
stages.append({"stage": 2, "skill": "data-profiling", "status": "done", "output": str(PR)})
current, current_rows = RAW, rows_raw
prev_tables = raw_tables
logs = []
for i, s in enumerate(CLEANING, 3):
    rec = recorded.get(s, {})
    entry = {"stage": i, "skill": s, "rows_in": current_rows}
    if rec.get("status") == "done" and rec.get("output") and Path(rec["output"]).exists():
        out_tables = read_tables(rec["output"])
        entry.update(status="done", output=rec["output"], sha256=sha(rec["output"]),
                     rows_out={t: len(df) for t, df in out_tables.items()})
        # changes.csv sits next to the stage's output (timestamped run folder)
        # or directly in cleaned/<skill>/
        ch = next((c for c in (Path(rec["output"]).parent / "changes.csv", OUT / s / "changes.csv") if c.exists()),
                  OUT / s / "changes.csv")
        if ch.exists():
            logs.append(pd.read_csv(ch, dtype=str, keep_default_na=False).assign(stage=i))
            entry["changes"] = len(logs[-1])
        else:
            notes.append(f"Stage {i} ({s}) wrote no changes.csv: contract not followed.")
            entry["changes"] = None
        # every row that disappeared must be logged as removed, and nothing else may disappear
        removed_logged = set(logs[-1].loc[logs[-1].action == "removed", "row_id"]) if entry["changes"] else set()
        lost = {str(r) for t, df in prev_tables.items() if t in out_tables for r in df.index} - \
               {str(r) for df in out_tables.values() for r in df.index}
        entry["rows_removed"] = len(lost)
        if lost - removed_logged:
            notes.append(f"Stage {i} ({s}): {len(lost - removed_logged)} rows disappeared without a `removed` entry in changes.csv.")
        if removed_logged - lost:
            notes.append(f"Stage {i} ({s}): {len(removed_logged - lost)} rows logged as removed are still in the data.")
        current, current_rows, prev_tables = Path(rec["output"]), entry["rows_out"], out_tables
    else:
        inst = installed_as(s)
        reason = rec.get("reason") or ("skill not installed" if not inst else
                                       f"installed as `{inst}` but not run" if inst != s else "not run")
        entry.update(status=rec.get("status", "skipped"), reason=reason, rows_out=current_rows, changes=0)
    entry["issues_routed"] = int((issues.routed_to == s).sum())
    stages.append(entry)
n_done = sum(1 for s in stages if s["skill"] in CLEANING and s["status"] == "done")
tables = read_tables(current) if current != RAW else raw_tables

# ------------------------------------------------------------ date parsing
MONTHS = "jan|feb|mar|apr|may|jun|jul|aug|sep|oct|nov|dec"
conv = cfg["context"]["date_convention"]["value"]


def day_first_for(t, c):
    if conv in ("day_first", "month_first"):
        return conv == "day_first"
    if len(cprof) and "day_first" in cprof:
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
    if re.fullmatch(rf"\d{{1,2}} ({MONTHS})[a-z]*\.? \d{{4}}", v, re.I):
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
    if len(variants):
        v = variants[(variants.table == t) & (variants.column == c) & variants.suggested_standard.notna()]
        m = {}
        for raw, st in zip(v.value, v.suggested_standard):
            try:
                m[eval(raw, {}, {})] = st  # values were written with repr()
            except Exception:  # noqa: BLE001
                pass
        return s.map(lambda x: m.get(x, x))
    return s


findings = []


def flag(idx, t, c, issue, action):
    findings.extend({"row_id": r, "table": t, "column": c, "issue": issue,
                     "source": "stage 8: consistency", "suggested_action": action} for r in idx)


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
    flag(bad[bad].index, t, f"{a}, {b}", f"{b} before {a}", "date-cleaning, or check the source record")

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
    res["ranges"].append({"check": f"{t}.{c} outside {AGE_LO}-{AGE_HI}", "flagged": len(bad)})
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
            flag(fut[fut].index, t, c, "date after the extract date", "date-cleaning, or check the source record")


def link_share(tbls, frm, to):
    (t1, c1), (t2, c2) = frm.split(".", 1), to.split(".", 1)
    if t1 not in tbls or t2 not in tbls or c1 not in tbls[t1] or c2 not in tbls[t2]:
        return None
    a = set(tbls[t1][c1].str.strip()) - {""}
    b = set(tbls[t2][c2].str.strip()) - {""}
    return len(a & b) / min(len(a), len(b)) if a and b else None


# column_map.csv of stage 3 (table, old_name, new_name): next to its output, else cleaned/<skill>/
cmap = {}
st3 = recorded.get("schema-standardisation", {})
cands = ([Path(st3["output"]).parent / "column_map.csv"] if st3.get("status") == "done" and st3.get("output") else []) + \
        [OUT / v / "column_map.csv" for v in ("schema-standardisation", "schema-standardization")]
cm = next((c for c in cands if c.exists()), None)
if cm is not None and st3.get("status") == "done":
    m = pd.read_csv(cm, dtype=str, keep_default_na=False)
    if {"table", "old_name", "new_name"} <= set(m.columns):
        cmap = {f"{r.table}.{r.old_name.strip()}": f"{r.table}.{r.new_name}" for r in m.itertuples()}
    else:  # older two-column map without the table
        cmap = {f"{t}.{r.iloc[0]}": f"{t}.{r.iloc[1]}" for t in raw_tables for _, r in m.iterrows()}
for lk in cfg["data"]["link_keys"]:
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
log_cols = ["row_id", "table", "column", "old_value", "new_value", "action", "rule", "skill"]
log = pd.concat(logs, ignore_index=True) if logs else pd.DataFrame(columns=log_cols + ["stage"])
log.to_csv(OUT / "cleaning_log.csv", index=False)

done_skills = {s["skill"] for s in stages if s["status"] == "done"}
unres = []
open_issues = issues[~issues.routed_to.isin(done_skills)]
rows_by_issue = issue_rows.groupby("issue_id").row_id.apply(list).to_dict() if len(issue_rows) else {}
for r in open_issues.itertuples():
    action = "review the link; names may need correction" if r.routed_to == "linelist-cleaning-pipeline" else f"run {r.routed_to}"
    for rid in rows_by_issue.get(getattr(r, "issue_id", None), []) or [f"(table-level, {r.n_rows} rows)"]:
        unres.append({"row_id": rid, "table": r.table, "column": r.column if isinstance(r.column, str) else "",
                      "issue": r.issue_type, "source": f"data-profiling → {r.routed_to}", "suggested_action": action})
if len(log):
    for r in log[log.action == "flagged"].itertuples():
        unres.append({"row_id": r.row_id, "table": r.table, "column": r.column, "issue": r.rule,
                      "source": f"stage {r.stage}: {r.skill}", "suggested_action": "check the source record"})
unres += findings
un = pd.DataFrame(unres, columns=["row_id", "table", "column", "issue", "source", "suggested_action"])
un.to_csv(OUT / "unresolved_issues.csv", index=False)

clean_file = None
if n_done:
    clean_file = OUT / f"{RAW.stem}_clean{current.suffix}"
    shutil.copyfile(current, clean_file)
stages.append({"stage": 8, "skill": "consistency and reconciliation", "status": "done", "flagged_records": len(findings)})
stages.append(recorded.get("data-anonymisation") or {"stage": 9, "skill": "data-anonymisation", "status": "skipped",
                                                     "reason": "no shareable copy requested"})
state = {"run_finished": dt.datetime.now().isoformat(timespec="seconds"), "scenario_folder": str(SCEN),
         "raw_input": str(RAW), "raw_sha256": data_inputs[0]["sha256"], "raw_unchanged": sha(RAW) == data_inputs[0]["sha256"],
         "extract_date": str(EXTRACT.date()) if EXTRACT is not None else None, "stages": stages,
         "current_dataset": str(current), "clean_dataset": str(clean_file) if clean_file else None,
         "clean_dataset_sha256": sha(clean_file) if clean_file else None}
json.dump(state, open(OUT / "pipeline_state.json", "w"), indent=2, ensure_ascii=False)

# -------------------------------------------------------------- report
R = ["# Pipeline report: linelist-cleaning-pipeline", ""]
if n_done == 0:
    R += ["> **⚠ The data has NOT been cleaned.** All 5 cleaning stages (3–7) were skipped, so no clean dataset was "
          "written. The checks below describe the raw data.", ""]
elif n_done < len(CLEANING):
    R += [f"> **⚠ Partly cleaned.** {len(CLEANING) - n_done} of the 5 cleaning stages were skipped; "
          f"`{clean_file.name}` is only partly clean.", ""]
R += [f"Input: `{RAW}` (SHA-256 `{state['raw_sha256'][:12]}…`, unchanged: {'yes' if state['raw_unchanged'] else 'NO'}). "
      f"Extract date: {state['extract_date']} ({cfg['context']['extract_date']['source']}). "
      f"Clean dataset: {('`' + str(clean_file) + '`') if clean_file else 'none'}.", "",
      "## Stages", "", "| # | Stage | Status | Rows in → out | Changes logged | Issues routed |", "|---|---|---|---|---|---|"]
for s in stages:
    io = f"{sum(s['rows_in'].values())} → {sum(s['rows_out'].values())}" if "rows_in" in s else ""
    status = s["status"] + (f" ({s['reason']})" if s.get("reason") else "")
    R.append(f"| {s['stage']} | {s['skill']} | {status} | {io} | {('' if 'changes' not in s else ('no log' if s['changes'] is None else s['changes']))} | {s.get('issues_routed', '')} |")
R += ["", "## Input-validation warnings", ""]
R += [f"- {(i['table'] + '.') if i['table'] else ''}{i['column'] or ''} {i['message']}".strip() for i in manifest["issues"]] or ["- none"]
R += ["", "## Stage 8: consistency and reconciliation", "",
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
R += [f"| {k['link']} | {fmt(k['before'])} | {fmt(k['after'])} |" for k in res["links"]]
R += ["", "**Totals**", ""]
if res["totals"]:
    R += ["| Check | Expected | Found | Difference |", "|---|---|---|---|"]
    R += [f"| {r['check']} | {r['expected']} | {r['found']} | {r['difference']} |" for r in res["totals"]]
    R += ["", "Differences are reported, never corrected by changing data."]
else:
    R += ["No expected totals were given, so nothing was reconciled. Records in the current dataset: " +
          ", ".join(f"{t} {len(df)}" for t, df in tables.items()) + "."]
R += ["", "## Unresolved issues", "", f"`unresolved_issues.csv`: {len(un)} rows (one per record and issue).", "",
      "| Source | Rows |", "|---|---|"] + [f"| {k} | {v} |" for k, v in un.source.value_counts().items()]
if notes:
    R += ["", "## Notes", ""] + [f"- {n}" for n in dict.fromkeys(notes)]
R += ["", "## Before this data is used", ""]
if n_done < len(CLEANING):
    R.append("- Install and run the skipped cleaning stages, then re-run the pipeline.")
R += ["- Confirm the inferred link keys and personal-data columns in `input-validation/validation_report.md`.",
      "- Spot-check changed and removed records through `cleaning_log.csv` (by `row_id`).",
      "- `cleaned/` holds personal data: keep it out of version control and do not share it unless anonymised."]
anon = recorded.get("data-anonymisation") or {}
if anon.get("status") == "done":
    R += [f"- Shareable copy (stage 9): `{anon.get('output', 'cleaned/data-anonymisation/')}`. Read its "
          "`anonymisation_report.md` (re-identification risk, leak scan) before sharing; the key is in `secure/`."]
(OUT / "pipeline_report.md").write_text("\n".join(R) + "\n")
print(f"Cleaning stages done: {n_done}/5. Stage 8 flagged {len(findings)} records. Unresolved rows: {len(un)}. "
      f"Clean dataset: {clean_file or 'none'}.")
