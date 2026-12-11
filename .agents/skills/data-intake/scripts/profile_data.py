"""Data intake, phase 2: describe every table and column and list suspected issues.

Usage (from the project root):
    python .agents/skills/data-intake/scripts/profile_data.py [--intake-dir DIR]

DIR is a phase-1 run folder (default: the newest folder under
outputs/data-management/intake/). The script reads its manifest.json and
run_config.yaml, checks the input fingerprints, and writes
column_profile.csv, value_variants.csv, issues.csv, issue_rows.csv and
profile_report.md into the same folder. It stops if the manifest is missing
or any fingerprint changed: phase 1 (validate_inputs.py) must run first.
Changes nothing. Values from personal-data columns never appear in the
outputs. Each issue is routed to the clean-linelist module that would fix it
(schema, places, dates, duplicates, missingness) or to anonymise-data.
"""
import argparse
import hashlib
import json
import re
import sys
import unicodedata
from collections import Counter
from pathlib import Path

import pandas as pd
import yaml
from rapidfuzz import fuzz

ap = argparse.ArgumentParser(description="Data intake, phase 2: profiling")
ap.add_argument("--intake-dir", help="phase-1 run folder (default: newest under outputs/data-management/intake/)")
args = ap.parse_args()

if args.intake_dir:
    OUT = Path(args.intake_dir)
else:
    base = Path("outputs/data-management/intake")
    runs = sorted([d for d in base.glob("*") if d.is_dir() and (d / "manifest.json").exists()]) if base.exists() else []
    if not runs:
        sys.exit(f"No run folder with a manifest.json under {base}/: run validate_inputs.py (phase 1) first.")
    OUT = runs[-1]
if not (OUT / "manifest.json").exists():
    sys.exit(f"No {OUT}/manifest.json: run validate_inputs.py (phase 1) first.")
with open(OUT / "run_command.txt", "a") as fh:
    fh.write("python " + " ".join(sys.argv) + "\n")

manifest = json.load(open(OUT / "manifest.json"))
cfg = yaml.safe_load(open(OUT / "run_config.yaml"))

# issue routing targets: clean-linelist modules and anonymise-data
R_SCHEMA = "clean-linelist:schema"
R_PLACES = "clean-linelist:places"
R_DATES = "clean-linelist:dates"
R_DUPES = "clean-linelist:duplicates"
R_MISSING = "clean-linelist:missingness"
R_CROSS = "clean-linelist"  # cross-module reconciliation (links, contradictions)

# ------------------------------------------------ inputs and fingerprints
for f in manifest["inputs"]:
    if not f["sha256"]:
        continue
    h = hashlib.sha256(Path(f["path"]).read_bytes()).hexdigest()
    if h != f["sha256"]:
        sys.exit(f"STOP: {f['path']} changed since intake phase 1. Re-run validate_inputs.py.")

extract = pd.Timestamp(cfg["context"]["extract_date"]["value"]) if cfg["context"]["extract_date"]["value"] else None
missing_tokens = {t.lower() for t in cfg["cleaning_rules"]["missing_value_tokens"]["value"]}
extra_placeholders = {"unknown", "99", "999"}  # skill: treated as missing, reported separately
age_lo, age_hi = cfg["cleaning_rules"]["age_range"]["value"]
personal = set(cfg["security"]["personal_data_columns"]["value"])
id_cols = {(t["sheet"], c) for t in cfg["data"]["tables"] for c in t["id_columns"]}
ref_names = []
bf = cfg["reference"]["boundary_file"]["value"]
if bf:
    g = json.load(open(bf))
    ref_names = [ft["properties"][cfg["reference"]["name_attribute"]["value"]] for ft in g["features"]]

tables = {}
for f in manifest["inputs"]:
    for t in f["tables"]:
        ext = Path(f["path"]).suffix.lower()
        if ext in (".xlsx", ".xls"):
            df = pd.read_excel(f["path"], sheet_name=t["sheet"], dtype=str, keep_default_na=False)
        else:
            sep = "\t" if ext == ".tsv" else ","
            df = pd.read_csv(f["path"], sep=sep, dtype=str, keep_default_na=False)
        df.index = [f"{t['sheet']}:{i + 2}" for i in range(len(df))]  # row_id = spreadsheet row
        tables[t["sheet"]] = df

MONTHS = "jan|feb|mar|apr|may|jun|jul|aug|sep|oct|nov|dec"
DATE_PATTERNS = [
    (r"\d{4}-\d{2}-\d{2}( 00:00:00)?", "%Y-%m-%d"),
    (r"\d{4}/\d{2}/\d{2}", "%Y/%m/%d"),
    (r"\d{1,2}/\d{1,2}/\d{4}", "a/b/yyyy"),
    (r"\d{1,2}-\d{1,2}-\d{4}", "a-b-yyyy"),
    (rf"\d{{1,2}} ({MONTHS})[a-z]* \d{{4}}", "%d %B %Y"),
]
UNIT_RE = re.compile(r"^\s*(\d+(?:\.\d+)?)\s*([A-Za-zÀ-ÿ\.]+)\s*$")
OTHER_UNITS = re.compile(r"^(m|mo|mos|month|months|mois|d|day|days|jours?|w|wk|wks|weeks?|semaines?)\.?$", re.I)


def norm(s):
    s = unicodedata.normalize("NFKD", str(s)).encode("ascii", "ignore").decode()
    return re.sub(r"[^\w\s]", "", s).strip().lower()


def pattern(v):
    p = re.sub(r"[A-Za-zÀ-ÿ]", "a", re.sub(r"\d", "9", v))
    return re.sub(r"a{2,}", "a+", p)  # collapse words so patterns stay readable


def date_kind(v):
    for rx, kind in DATE_PATTERNS:
        if re.fullmatch(rx, v.strip(), re.I):
            return kind
    return None


def parse_date(v, day_first):
    v = v.strip()
    k = date_kind(v)
    if k is None:
        return pd.NaT
    if k in ("a/b/yyyy", "a-b-yyyy"):
        a, b, y = re.split(r"[/-]", v)
        d, m = (a, b) if day_first else (b, a)
        return pd.to_datetime(f"{y}-{m}-{d}", errors="coerce")
    return pd.to_datetime(v[:10] if k == "%Y-%m-%d" else v, format=None if k == "%d %B %Y" else k, errors="coerce")


def is_num(v):
    return bool(re.fullmatch(r"-?\d+(\.\d+)?", v.strip()))


profile, variants, issues = [], [], []
dup_summary, link_rows, ref_rows = [], [], []


issue_rows = []  # every affected row of every issue (row_ids only, no values)


def add_issue(t, c, kind, rows, examples, routed):
    rows = list(rows)
    iid = f"I{len(issues) + 1:03d}"
    issue_rows.extend({"issue_id": iid, "row_id": r} for r in rows)
    issues.append({
        "issue_id": iid, "table": t, "column": c, "issue_type": kind, "n_rows": len(rows),
        "example_values": "***" if f"{t}.{c}" in personal else "; ".join(map(str, examples[:5])),
        "example_row_ids": "; ".join(list(rows)[:5]), "routed_to": routed,
    })


for t, df in tables.items():
    for c in df.columns:
        s = df[c]
        stripped = s.str.strip()
        is_missing = stripped.str.lower().isin(missing_tokens)
        is_placeholder = stripped.str.lower().isin(extra_placeholders) & ~is_missing
        missing_all = is_missing | is_placeholder
        vals = s[~missing_all]
        n, nv = len(s), len(vals)
        key = f"{t}.{c}"
        pats = Counter(vals.map(pattern))
        share_date = vals.map(lambda v: date_kind(v) is not None).mean() if nv else 0
        share_num = vals.map(is_num).mean() if nv else 0
        share_num_unit = vals.map(lambda v: is_num(v) or bool(UNIT_RE.match(v))).mean() if nv else 0
        if (t, c) in id_cols:
            ctype, fit = "identifier", 1.0
        elif key in personal:
            ctype, fit = "personal name", 1.0
        elif share_date >= 0.6:
            ctype, fit = "date", share_date
        elif share_num_unit >= 0.8:
            ctype, fit = "numeric", share_num
        elif vals.nunique() <= max(20, 0.05 * max(nv, 1)):
            ctype, fit = "category", 1.0
        else:
            ctype, fit = "free text", 1.0
        row = {
            "table": t, "column": c, "inferred_type": ctype, "share_fitting_type": round(float(fit), 3),
            "n": n, "n_missing": int(missing_all.sum()), "share_missing": round(float(missing_all.mean()), 3),
            "placeholders_found": "; ".join(f"{k}={v}" for k, v in Counter(stripped[is_missing | is_placeholder].str.lower().replace("", "<blank>")).items()),
            "n_distinct": int(vals.nunique()),
            "top_values": "***" if key in personal else "; ".join(f"{k} ({v})" for k, v in vals.value_counts().head(10).items()),
            "n_patterns": len(pats),
            "patterns": "***" if key in personal else "; ".join(f"{k} ({v})" for k, v in pats.most_common(8)),
            "min": "", "max": "",
        }
        if is_placeholder.any():
            add_issue(t, c, "possible placeholder values (unknown/99/999) — check whether they are real answers",
                      s.index[is_placeholder], stripped[is_placeholder].unique(), R_MISSING)
        if missing_all.mean() >= 0.05 and (t, c) not in id_cols:
            add_issue(t, c, f"missing values: {missing_all.mean():.0%} of rows", s.index[missing_all], [], R_MISSING)

        # ------------------------------------------------------ dates
        if ctype == "date":
            kinds = Counter(vals.map(date_kind).dropna())
            day_first = None
            for amb in ("a/b/yyyy", "a-b-yyyy"):
                sub = vals[vals.map(date_kind) == amb]
                if len(sub):
                    a = sub.str.split(r"[/-]").map(lambda x: int(x[0]))
                    b = sub.str.split(r"[/-]").map(lambda x: int(x[1]))
                    if (a > 12).any() and not (b > 12).any():
                        day_first = True
                    elif (b > 12).any() and not (a > 12).any():
                        day_first = False
                    else:
                        add_issue(t, c, f"day/month order unclear in pattern {amb}", sub.index, sub.unique(), R_DATES)
            conv = cfg["context"]["date_convention"]["value"]
            if conv in ("day_first", "month_first"):
                day_first = conv == "day_first"
            parsed = vals.map(lambda v: parse_date(v, day_first if day_first is not None else True))
            unparsed = vals[parsed.isna()]
            if len(unparsed):
                add_issue(t, c, "values that are not dates", unparsed.index, unparsed.unique(), R_DATES)
            if len(kinds) > 1:
                add_issue(t, c, f"mixed date formats ({len(kinds)}): " + ", ".join(f"{k}={v}" for k, v in kinds.items()),
                          vals.index, [vals[vals.map(date_kind) == k].iloc[0] for k in kinds], R_DATES)
            p = parsed.dropna()
            if len(p):
                lo, hi = p.quantile(0.01), p.quantile(0.99)
                far = p[(p < lo - pd.Timedelta(days=90)) | (p > hi + pd.Timedelta(days=90))]
                if len(far):
                    add_issue(t, c, "dates far from the bulk of the column (possible year typo)", far.index,
                              vals[far.index].tolist(), R_DATES)
                if extract is not None:
                    fut = p[p > extract]
                    if len(fut):
                        add_issue(t, c, f"dates after the extract date {extract.date()}", fut.index, vals[fut.index].tolist(), R_DATES)
                ok = p.drop(far.index, errors="ignore")
                row["min"], row["max"] = str(ok.min().date()), str(ok.max().date())
            row["date_formats"] = "; ".join(f"{k} ({v})" for k, v in kinds.items())
            row["day_first"] = day_first

        # ---------------------------------------------------- numbers
        if ctype == "numeric":
            with_unit = vals[~vals.map(is_num)]
            m = with_unit.str.extract(UNIT_RE)
            suffixes = Counter(m[1].dropna().str.lower())
            nums = pd.to_numeric(pd.concat([vals[vals.map(is_num)], m[0].dropna()]), errors="coerce")
            if len(nums):
                row["min"], row["max"] = nums.min(), nums.max()
            if len(with_unit):
                add_issue(t, c, "numbers with units: " + ", ".join(f"{k}={v}" for k, v in suffixes.most_common()),
                          with_unit.index, with_unit.unique(), R_SCHEMA)
                other = [k for k in suffixes if OTHER_UNITS.match(k)]
                if other:
                    add_issue(t, c, f"units other than years: {other}", with_unit.index, other, R_SCHEMA)
            if re.search(r"\bage\b", norm(c)):
                bad = nums[(nums < age_lo) | (nums > age_hi)]
                if len(bad):
                    add_issue(t, c, f"ages outside {age_lo}-{age_hi}", bad.index, bad.tolist(), R_SCHEMA)
            non = vals[~vals.map(is_num) & ~vals.str.match(UNIT_RE)]
            if len(non):
                add_issue(t, c, "non-numeric values in a numeric column", non.index, non.unique(), R_SCHEMA)

        # -------------------------------------------------- identifiers
        if ctype == "identifier":
            blank = int(missing_all.sum())
            rep = vals[vals.duplicated(keep=False)]
            dec = vals[vals.str.fullmatch(r"\d+\.0+")]
            lead = vals[vals.str.fullmatch(r"0\d+")]
            lens = vals.str.replace(r"\.0+$", "", regex=True).str.lstrip("0").str.len()
            share_len = lens.map(lens.value_counts(normalize=True))
            odd_len = vals[share_len < 0.05]
            if blank:
                add_issue(t, c, "blank identifiers", s.index[missing_all], [], R_DUPES)
            if len(rep):
                add_issue(t, c, f"repeated identifiers ({rep.nunique()} IDs used more than once)", rep.index, rep.unique(), R_DUPES)
            if len(dec):
                add_issue(t, c, "identifiers with a decimal ending (.0)", dec.index, dec.unique(), R_DUPES)
            if len(lead):
                add_issue(t, c, "identifiers with leading zeros", lead.index, lead.unique(), R_DUPES)
            if len(odd_len):
                add_issue(t, c, "identifiers with an unusual length", odd_len.index, odd_len.unique(), R_DUPES)

        # --------------------------------------------- category variants
        if ctype == "category" and nv:
            counts = vals.value_counts()
            anchor_set = {v for v, k in counts.items() if k >= 0.05 * nv}
            groups = {}  # head value -> members; built in order of frequency

            def exact_link(x, y):
                # same after normalising, abbreviation (prefix), or whole-word part
                x, y = norm(x), norm(y)
                if not x or not y:
                    return False
                short, long_ = sorted((x, y), key=len)
                return x == y or long_.startswith(short) or (len(short) >= 4 and re.search(rf"\b{re.escape(short)}\b", long_))

            def fuzzy_link(x, y):
                # typo: same first letter, similar spelling, similar length
                x, y = norm(x), norm(y)
                if not x or not y or x[0] != y[0]:
                    return False
                d, r = abs(len(x) - len(y)), fuzz.ratio(x, y)
                return (d <= 1 and r >= 80) or (min(len(x), len(y)) >= 6 and d <= 2 and r >= 85)

            for v, k in counts.items():
                target = None
                for head, members in groups.items():
                    if head is None:
                        continue
                    if any(exact_link(v, m) for m, _ in members) or (
                            v not in anchor_set and any(fuzzy_link(v, m) for m, _ in members)):
                        target = head
                        break
                if target is None:
                    target = v if v in anchor_set else None
                groups.setdefault(target, []).append((v, k))
            groups = {h: m for h, m in groups.items() if h is None or len(m) > 1 or h in anchor_set}
            for target, members in groups.items():
                if target is None or len(members) == 1:
                    continue
                clean = max((m for m in members if m[0] == m[0].strip()), key=lambda m: m[1])[0]
                for v, k in members:
                    variants.append({"table": t, "column": c, "group": norm(clean), "value": repr(v), "count": k, "suggested_standard": clean})
                if len(members) > 1:
                    idx = s.index[s.isin([m[0] for m in members if m[0] != clean])]
                    add_issue(t, c, f"{len(members)} spellings of '{clean}'", idx, [m[0] for m in members if m[0] != clean],
                              R_PLACES if ref_names and norm(clean) in {norm(x) for x in ref_names} else R_SCHEMA)
            unmatched = groups.get(None, [])
            for v, k in unmatched:
                variants.append({"table": t, "column": c, "group": "(unmatched)", "value": repr(v), "count": k, "suggested_standard": ""})
            if unmatched and anchor_set:
                idx = s.index[s.isin([u[0] for u in unmatched])]
                add_issue(t, c, f"{len(unmatched)} rare values not matched to a frequent value (need a codebook)", idx,
                          [u[0] for u in unmatched], R_SCHEMA)
        profile.append(row)

    # ---------------------------------------------------- duplicates
    ids = [c for c in df.columns if (t, c) in id_cols]
    full = df[df.duplicated(keep=False)]
    excl = df[df.drop(columns=ids).duplicated(keep=False)] if ids else full
    n_full = int(df.duplicated().sum())
    n_excl = int(df.drop(columns=ids).duplicated().sum()) if ids else n_full
    dup_summary.append({"table": t, "rows": len(df), "identical_rows": n_full, "identical_except_ids": n_excl,
                        "examples": "; ".join(excl.index[:4])})
    if n_full:
        add_issue(t, None, "rows identical in every column", full.index, [], R_DUPES)
    if ids and n_excl > n_full:
        add_issue(t, None, f"rows identical except for {ids}", excl.index, [], R_DUPES)

# ------------------------------------------------- links between tables
refn_all = {norm(x) for x in ref_names}


def is_place(t, c):
    v = tables[t][c].str.strip()
    v = v[v != ""]
    return bool(ref_names) and len(v) and v.map(norm).isin(refn_all).mean() >= 0.5


text_cols = [(r["table"], r["column"]) for r in profile
             if r["inferred_type"] in ("personal name", "category", "free text", "identifier") and not is_place(r["table"], r["column"])]
for i, (t1, c1) in enumerate(text_cols):
    for t2, c2 in text_cols[i + 1:]:
        if t1 == t2:
            continue
        a = set(tables[t1][c1].str.strip()) - {""}
        b = set(tables[t2][c2].str.strip()) - {""}
        if min(len(a), len(b)) < 3:
            continue
        ab, ba = len(a & b) / len(a), len(a & b) / len(b)
        if max(ab, ba) >= 0.3:
            link_rows.append({"from": f"{t1}.{c1}", "to": f"{t2}.{c2}", "share_from_in_to": round(ab, 3), "share_to_in_from": round(ba, 3)})
            for frm, to, share in ((f"{t1}.{c1}", f"{t2}.{c2}", ab), (f"{t2}.{c2}", f"{t1}.{c1}", ba)):
                if 0.5 <= share < 0.98:
                    tt, cc = frm.split(".", 1)
                    other = b if frm == f"{t1}.{c1}" else a
                    miss = tables[tt][cc][~tables[tt][cc].str.strip().isin(other) & (tables[tt][cc].str.strip() != "")]
                    add_issue(tt, cc, f"{1 - share:.0%} of distinct values not found in {to} (possible spelling problems in a link)",
                              miss.index, miss.unique(), R_CROSS)

# ----------------------------------------------- reference place names
if ref_names:
    refn = {norm(x) for x in ref_names}
    for t, df in tables.items():
        for c in df.columns:
            v = df[c].str.strip()
            v = v[v != ""]
            if not len(v) or v.map(norm).isin(refn).mean() < 0.5:
                continue
            exact = v.isin(ref_names)
            normd = ~exact & v.map(norm).isin(refn)
            none = ~exact & ~normd
            ref_rows.append({"table": t, "column": c, "exact": int(exact.sum()), "after_normalising": int(normd.sum()), "no_match": int(none.sum())})
            if none.any():
                add_issue(t, c, "place names not in the reference list", v.index[none], v[none].unique(), R_PLACES)

# -------------------------------------------------------------- outputs
pd.DataFrame(profile).to_csv(OUT / "column_profile.csv", index=False)
pd.DataFrame(variants).to_csv(OUT / "value_variants.csv", index=False)
iss = pd.DataFrame(issues).sort_values("n_rows", ascending=False)
iss.to_csv(OUT / "issues.csv", index=False)
pd.DataFrame(issue_rows, columns=["issue_id", "row_id"]).to_csv(OUT / "issue_rows.csv", index=False)

prof = pd.DataFrame(profile)
L = ["# Data profile", "",
     f"Inputs: {', '.join(f['path'] for f in manifest['inputs'])} (fingerprints match intake phase 1). "
     f"Extract date {extract.date() if extract is not None else 'unknown'}. "
     "Values from personal-data columns are not shown.", "",
     "## Tables", "", "| Table | Rows | Columns | Columns with issues | Identical rows | Identical except IDs |", "|---|---|---|---|---|---|"]
for d in dup_summary:
    ncols = iss[(iss.table == d["table"]) & iss.column.notna()].column.nunique()
    L.append(f"| {d['table']} | {d['rows']} | {len(tables[d['table']].columns)} | {ncols} | {d['identical_rows']} | {d['identical_except_ids']} |")
L += ["", "## Top issues by table", ""]
for t in tables:
    sub = iss[iss.table == t]
    if not len(sub):
        L += [f"**{t}**: no issues found.", ""]
        continue
    L += [f"**{t}**", "", "| Column | Issue | Rows | Examples | Routed to |", "|---|---|---|---|---|"]
    L += [f"| {r.column if isinstance(r.column, str) else '(table)'} | {r.issue_type} | {r.n_rows} | {str(r.example_values)[:80]} | {r.routed_to} |" for r in sub.itertuples()]
    L.append("")
L += ["## Date columns", "", "| Column | Formats | Day first? | Range (excluding outliers) | Missing |", "|---|---|---|---|---|"]
for r in prof[prof.inferred_type == "date"].itertuples():
    L.append(f"| {r.table}.{r.column} | {r.date_formats} | {r.day_first} | {r.min} → {r.max} | {r.share_missing:.0%} |")
L += ["", "## Links between tables (shared values)", "", "| From | To | Share of From found in To | Share of To found in From |", "|---|---|---|---|"]
L += [f"| {r['from']} | {r['to']} | {r['share_from_in_to']:.0%} | {r['share_to_in_from']:.0%} |" for r in link_rows]
if ref_rows:
    L += ["", "## Place names against the reference boundary file", "", "| Column | Exact | After normalising | No match |", "|---|---|---|---|"]
    L += [f"| {r['table']}.{r['column']} | {r['exact']} | {r['after_normalising']} | {r['no_match']} |" for r in ref_rows]
L += ["", "## Cleaning modules needed", ""]
for target, sub in iss.groupby("routed_to"):
    L.append(f"- **{target}**: {len(sub)} issues, e.g. " + "; ".join(f"{r.table}.{r.column if isinstance(r.column, str) else ''} {r.issue_type}" for r in sub.head(3).itertuples()))
L += ["", "## Notes", "",
      "- Variant groups and suggested standards are guesses; confirm them before clean-linelist (schema module) applies them.",
      "- Values `unknown`, `99`, `999` were counted as missing but listed separately: check whether they are real answers.",
      "- Personal-data columns are profiled by counts only.",
      "- Next: the agent adds missingness explanations and the readiness verdict, then writes proposed_cleaning_config.yaml (see the skill's references/profiling.md)."]
(OUT / "profile_report.md").write_text("\n".join(L) + "\n")
print(f"{len(prof)} columns profiled, {len(iss)} issues. Outputs in {OUT}/")
