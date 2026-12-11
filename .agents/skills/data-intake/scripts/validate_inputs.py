"""Data intake, phase 1: pre-flight checks before profiling and cleaning.

Usage (from the project root):
    python .agents/skills/data-intake/scripts/validate_inputs.py FILE [FILE ...]
        [--extract-date YYYY-MM-DD] [--out-root DIR]

Creates one run folder, outputs/data-management/intake/<yyyyMMdd_HHmmss>/
(or <out-root>/<timestamp>/), and writes run_config.yaml, manifest.json,
validation_report.md and run_command.txt there. Phase 2 (profile_data.py)
writes into the same folder. Never changes the inputs and never writes data
values from personal-data columns.
"""
import argparse
import datetime as dt
import hashlib
import json
import os
import re
import stat
import subprocess
import sys
import unicodedata
from pathlib import Path

import pandas as pd
import yaml

def data_root(p):
    """Folder holding the input data; if it is named raw, processed, input, original or source, its parent."""
    d = Path(p).parent
    return d.parent if d.name.lower() in {"raw", "processed", "input", "inputs", "original", "source"} else d


ap = argparse.ArgumentParser(description="Data intake, phase 1: input validation")
ap.add_argument("inputs", nargs="+", help="data, dictionary and reference files")
ap.add_argument("--extract-date", help="YYYY-MM-DD, if the user gave it")
ap.add_argument("--out-root", help="default: outputs/data-management/intake")
args = ap.parse_args()

ROOT = data_root(args.inputs[0])
OUT_ROOT = Path(args.out_root) if args.out_root else Path("outputs/data-management/intake")
STAMP = dt.datetime.now().strftime("%Y%m%d_%H%M%S")
OUT = OUT_ROOT / STAMP
OUTPUT_DIR = "outputs/data-management/"
SECURE_DIR = (ROOT / "secure").as_posix() + "/"
OUT_SRC = "user" if args.out_root else "default"
OUT.mkdir(parents=True, exist_ok=True)
(OUT / "run_command.txt").write_text("python " + " ".join(sys.argv) + "\n")

DATA_EXT = {".xlsx", ".xls", ".csv", ".tsv"}
REF_EXT = {".geojson"}
DICT_SHEET = re.compile(r"dictionar|codebook|metadata|variables", re.I)
PLACE_COL = re.compile(r"district|county|region|area|village|province|commune|ward|sub.?county", re.I)
ID_COL = re.compile(r"(^|[\s_])(id|code|identifier|number|no)($|[\s_])|_id$|^id", re.I)
PERSONAL_COL = re.compile(r"name|nom|nombre|phone|tel|mobile|address|adresse|email|passport|national.?id|birth|dob", re.I)
PERSONAL_DESC = re.compile(r"name of|phone|address|date of birth|national id", re.I)
CLOUD = re.compile(r"dropbox|onedrive|google drive|icloud|mobile documents", re.I)
FOREIGN_WORDS = {
    "fr": {"ans", "feminin", "féminin", "masculin", "homme", "femme", "décédé", "decede", "oui", "non", "guéri"},
    "es": {"años", "anos", "femenino", "masculino", "fallecido", "si", "sí"},
    "pt": {"anos", "feminino", "masculino", "óbito", "obito", "sim", "não"},
}

issues = []


def issue(sev, file, table, column, msg):
    issues.append({"severity": sev, "file": file, "table": table, "column": column, "message": msg})


def norm(s):
    s = unicodedata.normalize("NFKD", str(s)).encode("ascii", "ignore").decode()
    return re.sub(r"[\s_\-\.]+", " ", s).strip().lower()


def sha256(path):
    h = hashlib.sha256()
    with open(path, "rb") as f:
        for chunk in iter(lambda: f.read(1 << 20), b""):
            h.update(chunk)
    return h.hexdigest()


def pv(value, source):
    return {"value": value, "source": source}


# ---------------------------------------------------------------- 2. inputs
paths = [Path(p) for p in args.inputs]
hash_start = {}
files, tables, frames = [], [], {}
dictionary = None

for p in paths:
    entry = {"path": str(p), "role": None, "sha256": None}
    files.append(entry)
    if not p.exists() or p.stat().st_size == 0:
        issue("STOP", str(p), None, None, "File missing or empty")
        continue
    hash_start[str(p)] = entry["sha256"] = sha256(p)
    ext = p.suffix.lower()
    if ext in REF_EXT:
        entry["role"] = "reference"
        continue
    if ext not in DATA_EXT:
        issue("WARN", str(p), None, None, f"Unsupported extension {ext}; skipped")
        continue
    entry["role"] = "data"
    # ------------------------------------------------------------ 3. files
    try:
        if ext in {".xlsx", ".xls"}:
            sheets = pd.read_excel(p, sheet_name=None, dtype=str, keep_default_na=False, header=None)
        else:
            sep = "\t" if ext == ".tsv" else ","
            sheets = {p.stem: pd.read_csv(p, sep=sep, dtype=str, keep_default_na=False, header=None)}
    except Exception as e:  # noqa: BLE001
        issue("STOP", str(p), None, None, f"Cannot be read: {type(e).__name__}")
        continue
    for sheet, raw in sheets.items():
        # header detection: first row with mostly non-blank cells
        hdr = 0
        for i in range(min(10, len(raw))):
            if (raw.iloc[i] != "").mean() >= 0.5:
                hdr = i
                break
        if hdr > 0:
            issue("WARN", str(p), sheet, None, f"Header found on row {hdr + 1}, not row 1")
        df = raw.iloc[hdr + 1:].reset_index(drop=True)
        df.columns = [str(c) for c in raw.iloc[hdr]]
        if DICT_SHEET.search(sheet):
            entry.setdefault("dictionary_sheets", []).append(sheet)
            dictionary = df
            continue
        frames[(str(p), sheet)] = df

# ------------------------------------------------------- 4. table structure
if dictionary is not None:
    dcols = {norm(c): c for c in dictionary.columns}
    d_sheet = dcols.get("sheet") or dictionary.columns[0]
    d_col = dcols.get("column") or dictionary.columns[1]
    d_desc = dcols.get("description") or dictionary.columns[2]
    dict_rows = dictionary[[d_sheet, d_col, d_desc]].copy()
    dict_rows.columns = ["table", "column", "description"]
else:
    dict_rows = pd.DataFrame(columns=["table", "column", "description"])
    issue("WARN", None, None, None, "No data dictionary found")


def table_desc(sheet):
    r = dict_rows[(dict_rows.table == sheet) & (dict_rows.column == "")]
    return " ".join(r.description).lower()


def col_desc(sheet, col):
    r = dict_rows[(dict_rows.table == sheet) & (dict_rows.column.map(norm) == norm(col))]
    return " ".join(r.description)


def infer_type(cols, desc):
    c = " ".join(norm(x) for x in cols) + " " + desc
    rules = [
        ("case_linelist", r"classification|onset|case type|case_type"),
        ("survey", r"participant|survey|serosurvey|sampled"),
        ("contacts", r"\bcontact\b.*\b(case|traced)|traced"),
        ("facilities", r"hospital.*(beds|latitude)|facility"),
        ("population", r"population.*age|age group.*population|census"),
        ("aggregated_counts", r"\balerts\b|\bcounts?\b|investigated"),
    ]
    for name, pat in rules:
        if re.search(pat, c):
            return name
    return "other"


for (f, sheet), df in frames.items():
    cols = list(df.columns)
    n = len(df)
    for c in cols:
        if c.strip() == "" or c.lower() == "nan":
            issue("WARN", f, sheet, c, "Blank column name")
        elif c != c.strip():
            issue("WARN", f, sheet, c, f"Column name has leading/trailing spaces: {c!r}")
    seen = {}
    for c in cols:
        seen.setdefault(norm(c), []).append(c)
    for k, v in seen.items():
        if len(v) > 1:
            issue("WARN", f, sheet, None, f"Columns differ only by case/punctuation: {v}")
    if n == 0:
        issue("WARN", f, sheet, None, "Empty table")
    blank_cols = [c for c in cols if (df[c].str.strip() == "").all()] if n else []
    for c in blank_cols:
        issue("WARN", f, sheet, c, "Column is entirely empty")
    blank_rows = int((df.apply(lambda r: (r.str.strip() == "").all(), axis=1)).sum()) if n else 0
    if blank_rows:
        issue("WARN", f, sheet, None, f"{blank_rows} fully empty rows")
    ids = [c for c in cols if ID_COL.search(c) or "identifier" in col_desc(sheet, c).lower()]
    tables.append({
        "file": f, "sheet": sheet, "type": infer_type(cols, table_desc(sheet)),
        "id_columns": ids, "n_rows": n, "n_cols": len(cols), "columns": cols,
    })

# ----------------------------------------------------- 5. dictionary check
comparison = []
if dictionary is not None:
    for (f, sheet), df in frames.items():
        dcols = [c for c in dict_rows[dict_rows.table == sheet].column if c != ""]
        dnorm = {norm(c): c for c in dcols}
        used = set()
        for c in df.columns:
            if c in dcols:
                comparison.append({"table": sheet, "data_column": c, "dictionary_column": c, "match": "exact"})
                used.add(c)
            elif norm(c) in dnorm:
                comparison.append({"table": sheet, "data_column": c, "dictionary_column": dnorm[norm(c)], "match": "near"})
                used.add(dnorm[norm(c)])
                issue("WARN", f, sheet, c, f"Dictionary spells it {dnorm[norm(c)]!r}")
            else:
                comparison.append({"table": sheet, "data_column": c, "dictionary_column": None, "match": "undocumented"})
                issue("WARN", f, sheet, c, "Column not in the dictionary")
        for c in dcols:
            if c not in used:
                comparison.append({"table": sheet, "data_column": None, "dictionary_column": c, "match": "missing"})
                issue("WARN", f, sheet, c, "Dictionary column not found in the data")
    for t in sorted(set(dict_rows.table) - {s for _, s in frames}):
        issue("WARN", None, t, None, "Dictionary describes a table that is not in the data")

# -------------------------------------------------------- 6. reference files
references = []
place_names = []
for entry in files:
    if entry["role"] != "reference":
        continue
    p = entry["path"]
    ref = {"path": p}
    try:
        g = json.load(open(p))
    except Exception as e:  # noqa: BLE001
        issue("WARN", p, None, None, f"GeoJSON does not parse: {type(e).__name__}")
        continue
    feats = g.get("features", [])
    ref["n_features"] = len(feats)
    ref["crs"] = (g.get("crs") or {}).get("properties", {}).get("name")
    if not ref["crs"]:
        ref["crs"] = "assumed WGS84 (none given)"
        issue("WARN", p, None, None, "No CRS given; assumed WGS84")
    gtypes = sorted({(f.get("geometry") or {}).get("type") for f in feats}, key=str)
    ref["geometry_types"] = gtypes
    if any(t not in ("Polygon", "MultiPolygon") for t in gtypes):
        issue("WARN", p, None, None, f"Non-polygon geometries: {gtypes}")
    empty = sum(1 for f in feats if not (f.get("geometry") or {}).get("coordinates"))
    if empty:
        issue("WARN", p, None, None, f"{empty} features without geometry")

    def coords(c):
        if isinstance(c[0], (int, float)):
            yield c
        else:
            for x in c:
                yield from coords(x)

    out_of_range = 0
    for f in feats:
        geo = f.get("geometry") or {}
        if geo.get("coordinates"):
            out_of_range += sum(1 for x, y, *_ in coords(geo["coordinates"]) if not (-180 <= x <= 180 and -90 <= y <= 90))
    ref["coordinates_out_of_range"] = out_of_range
    props = pd.DataFrame([f.get("properties", {}) for f in feats])
    ref["attributes"] = list(props.columns)
    name_attr = [c for c in props.columns if props[c].map(lambda v: isinstance(v, str)).all() and props[c].is_unique]
    ref["name_attribute"] = name_attr[0] if name_attr else None
    ref["numeric_attributes"] = [c for c in props.columns if pd.api.types.is_numeric_dtype(props[c])]
    if ref["name_attribute"]:
        place_names = list(props[ref["name_attribute"]])
        matches = []
        for (f, sheet), df in frames.items():
            for c in df.columns:
                vals = df[c][df[c].str.strip() != ""]
                if not len(vals):
                    continue
                share_norm = vals.map(norm).isin({norm(x) for x in place_names}).mean()
                if PLACE_COL.search(c) or share_norm >= 0.5:
                    matches.append({
                        "table": sheet, "column": c,
                        "share_exact": round(float(vals.isin(place_names).mean()), 3),
                        "share_after_normalising": round(float(share_norm), 3),
                    })
        ref["place_columns"] = matches
    else:
        issue("WARN", p, None, None, "No place-name attribute found")
    references.append(ref)

# ------------------------------------------------------------- 7. context
extract_date, extract_src = (args.extract_date, "user") if args.extract_date else (None, None)
for entry in ([] if extract_date else files):
    m = re.search(r"(20\d{2}-\d{2}-\d{2})", Path(entry["path"]).name)
    if m:
        extract_date, extract_src = m.group(1), "inferred"
        break
if not extract_date:
    issue("WARN", None, None, None, "No extract date: later date checks will be weaker")

words = set()
for df in frames.values():
    for c in df.columns:
        for v in df[c].unique()[:5000]:
            words.update(re.findall(r"[a-zA-Zéèóãíñ]+", str(v).lower()))
languages = ["en"] + [lang for lang, lex in FOREIGN_WORDS.items() if len(words & lex) >= 2]

# ---------------------------------------------------------- 8. personal data
personal = []
for (f, sheet), df in frames.items():
    for c in df.columns:
        vals = df[c][df[c].str.strip() != ""]
        if not len(vals):
            continue
        namelike = vals.str.fullmatch(r"[A-Za-zÀ-ÿ'\-]+(\s+[A-Za-zÀ-ÿ'\-]+)+").mean()
        unique = vals.nunique() / len(vals)
        by_name = bool(PERSONAL_COL.search(c)) and not ID_COL.search(c)
        by_desc = bool(PERSONAL_DESC.search(col_desc(sheet, c)))
        by_shape = namelike >= 0.8 and unique >= 0.3 and vals.nunique() >= 20  # few values = facilities/places
        if by_name or by_desc or by_shape:
            personal.append({
                "table": sheet, "column": c, "n_values": int(len(vals)),
                "detected_by": [k for k, v in {"column name": by_name, "dictionary": by_desc, "value shape": by_shape}.items() if v],
            })
if personal:
    issue("WARN", None, None, None, f"{len(personal)} columns appear to hold personal data")

# link keys: personal-name columns sharing values across tables
link_keys = []
pcols = [(d["table"], d["column"]) for d in personal]
lookup = {s: df for (_, s), df in frames.items()}
for i, (t1, c1) in enumerate(pcols):
    for t2, c2 in pcols[i + 1:]:
        if t1 == t2:
            continue
        a = set(lookup[t1][c1].map(norm)) - {""}
        b = set(lookup[t2][c2].map(norm)) - {""}
        share = len(a & b) / min(len(a), len(b))
        if share >= 0.3:
            link_keys.append({"from": f"{t1}.{c1}", "to": f"{t2}.{c2}", "kind": "name", "share_shared": round(share, 3)})

# ------------------------------------------------------------ 9. security
security_checks = []


def check(name, ok, detail):
    security_checks.append({"check": name, "result": "OK" if ok else "WARN", "detail": detail})
    if not ok:
        issue("WARN", None, None, None, f"Security: {name}: {detail}")


in_git = subprocess.run(["git", "rev-parse", "--is-inside-work-tree"], capture_output=True, text=True).returncode == 0
if in_git:
    for d in (OUTPUT_DIR, SECURE_DIR):
        ignored = subprocess.run(["git", "check-ignore", "-q", d]).returncode == 0
        risky = bool(personal) and not ignored
        check(f"git ignores {d}", not risky,
              "ignored" if ignored else "NOT ignored: files written there with personal data could be committed")
else:
    check("git", True, "not a git repository")
cwd = str(Path.cwd().resolve())
synced = [p for p in [cwd] + [str(Path(e["path"]).resolve()) for e in files] if CLOUD.search(p)]
check("cloud-synced folder", not synced, "none" if not synced else "inputs or outputs are in a synced folder")
world = [e["path"] for e in files if Path(e["path"]).exists() and os.stat(e["path"]).st_mode & stat.S_IROTH]
check("input file permissions", not world,
      "owner/group only" if not world else f"{len(world)} input files readable by every user on this machine")
sd = Path(SECURE_DIR)
if sd.exists():
    check("secure folder permissions", not (sd.stat().st_mode & (stat.S_IRWXG | stat.S_IRWXO)), "checked")
else:
    check("secure folder", True, "does not exist yet (created by anonymise-data)")
changed = [p for p, h in hash_start.items() if sha256(p) != h]
check("input integrity (SHA-256 unchanged)", not changed, "unchanged" if not changed else f"changed: {changed}")
if changed:
    issue("STOP", None, None, None, "An input changed during the run")

# --------------------------------------------------------------- 10. status
status = "STOP" if any(i["severity"] == "STOP" for i in issues) or not frames else (
    "WARN" if issues else "PASS")

# ------------------------------------------------------------- run config
ref0 = references[0] if references else {}
run_config = {
    "context": {
        "disease": pv(None, None),
        "geography": pv(None, None),
        "extract_date": pv(extract_date, extract_src),
        "study_period": {"start": pv(None, None), "end": pv(extract_date, "inferred" if extract_date else None)},
        "data_languages": pv(languages, "inferred"),
        "date_convention": pv("infer", "default"),
    },
    "data": {
        "files": [{k: v for k, v in e.items() if k != "dictionary_sheets"} for e in files],
        "tables": [{k: t[k] for k in ("file", "sheet", "type", "id_columns", "n_rows", "n_cols")} for t in tables],
        "link_keys": link_keys,
        "required_columns": pv([], "default"),
        "expected_totals": pv({}, None),
    },
    "reference": {
        "boundary_file": pv(ref0.get("path"), "inferred" if ref0 else None),
        "name_attribute": pv(ref0.get("name_attribute"), "inferred" if ref0 else None),
        "admin_level": pv(None, None),  # e.g. district, sub-county; from the user or the dictionary, never from the boundary file's attributes
        "codebook": pv("default", "default"),
    },
    "cleaning_rules": {
        "missing_value_tokens": pv(["", "NA", "N/A", "null", "none", "-", "?"], "default"),
        "age_range": pv([0, 120], "default"),
        "date_order": pv(None, None),
        "duplicate_keys": pv("all_except_ids", "default"),
        "on_uncertain": pv("flag", "default"),
    },
    "security": {
        "sharing_level": pv("internal", "default"),
        "output_dir": pv(OUTPUT_DIR, OUT_SRC),
        "secure_dir": pv(SECURE_DIR, "default"),
        "personal_data_columns": pv([f"{d['table']}.{d['column']}" for d in personal], "inferred"),
        "external_services_allowed": pv(False, "default"),
        "access": pv(None, None),
        "retention": pv(None, None),
    },
}
with open(OUT / "run_config.yaml", "w") as fh:
    fh.write("# Run configuration (contract C1) written by data-intake. Confirm every value whose source is inferred or default.\n")
    yaml.safe_dump(run_config, fh, sort_keys=False, allow_unicode=True)

manifest = {
    "status": status,
    "checked_at": dt.datetime.now().isoformat(timespec="seconds"),
    "inputs": [{**e, "tables": [t for t in tables if t["file"] == e["path"]]} for e in files],
    "dictionary_comparison": comparison,
    "reference_files": references,
    "personal_data_columns": personal,
    "link_keys": link_keys,
    "security_checks": security_checks,
    "issues": sorted(issues, key=lambda i: {"STOP": 0, "WARN": 1}[i["severity"]]),
}
json.dump(manifest, open(OUT / "manifest.json", "w"), indent=2, ensure_ascii=False)

# ---------------------------------------------------------------- report
L = [f"# Input validation: **{status}**", "",
     f"Checked {manifest['checked_at']}. Inputs were read only; their SHA-256 fingerprints are in `manifest.json`.", "",
     "## Inputs", "", "| File | Role | Table | Type (inferred) | Rows | Columns | ID columns |", "|---|---|---|---|---|---|---|"]
for e in files:
    ts = [t for t in tables if t["file"] == e["path"]]
    if not ts:
        L.append(f"| `{e['path']}` | {e['role']} | | | | | |")
    for t in ts:
        L.append(f"| `{e['path']}` | {e['role']} | {t['sheet']} | {t['type']} | {t['n_rows']} | {t['n_cols']} | {', '.join(t['id_columns']) or '–'} |")
    for s in e.get("dictionary_sheets", []):
        L.append(f"| `{e['path']}` | dictionary | {s} | | | | |")
L += ["", "## Run parameters to confirm", "",
      "Values marked **inferred** or **default** were not given by the user. Full list in `run_config.yaml`.", "",
      "| Parameter | Value | Source |", "|---|---|---|"]


def flat(d, prefix=""):
    for k, v in d.items():
        if isinstance(v, dict) and "source" in v:
            yield prefix + k, v
        elif isinstance(v, dict):
            yield from flat(v, prefix + k + ".")


for k, v in flat(run_config):
    if v["source"] in ("inferred", "default"):
        val = v["value"]
        if k == "security.personal_data_columns":
            val = f"{len(val)} columns (listed below)"
        L.append(f"| {k} | {val} | **{v['source']}** |")
L.append("| data.tables[].type, id_columns | see Inputs table | **inferred** |")
L.append(f"| data.link_keys | {len(link_keys)} links (listed below) | **inferred** |")
L += ["", "## Dictionary comparison (non-exact only)", ""]
non_exact = [c for c in comparison if c["match"] != "exact"]
if non_exact:
    L += ["| Table | In data | In dictionary | Match |", "|---|---|---|---|"]
    L += [f"| {c['table']} | `{c['data_column']!r}` | `{c['dictionary_column']!r}` | {c['match']} |" for c in non_exact]
else:
    L.append("All columns match the dictionary exactly." if dictionary is not None else "No dictionary.")
L += ["", "## Reference files", ""]
for r in references:
    L += [f"- `{r['path']}`: {r['n_features']} features, {', '.join(r['geometry_types'])}, CRS {r['crs']}, "
          f"{r['coordinates_out_of_range']} coordinates out of range.",
          f"  - Place-name attribute: `{r['name_attribute']}`. Numeric attributes: {', '.join(r['numeric_attributes'])}.",
          f"  - Place names: {', '.join(place_names)}.", "",
          "  | Data column | Exact match | After normalising |", "  |---|---|---|"]
    L += [f"  | {m['table']}.{m['column']} | {m['share_exact']:.0%} | {m['share_after_normalising']:.0%} |" for m in r.get("place_columns", [])]
L += ["", "## Personal data (column names and counts only)", "", "| Column | Non-blank values | Detected by |", "|---|---|---|"]
L += [f"| {d['table']}.{d['column']} | {d['n_values']} | {', '.join(d['detected_by'])} |" for d in personal]
L += ["", "Inferred links between tables (by shared values):", ""]
L += [f"- {k['from']} ↔ {k['to']}: {k['share_shared']:.0%} of values shared" for k in link_keys] or ["- none"]
L += ["", "## Security checks", "", "| Check | Result | Detail |", "|---|---|---|"]
L += [f"| {s['check']} | {s['result']} | {s['detail']} |" for s in security_checks]
L += ["", "## Issues", "", "| Severity | Table | Column | Message |", "|---|---|---|---|"]
L += [f"| {i['severity']} | {i['table'] or ''} | {('`' + repr(i['column']) + '`') if i['column'] else ''} | {i['message']} |" for i in manifest["issues"]]
L += ["", "## Assumptions", "",
      f"- Extract date {extract_date} taken from the file name ({extract_src}); confirm it." if extract_date else "- No extract date.",
      "- Table types, ID columns, the place-name attribute, links and personal-data columns are inferred from names, the dictionary and value shapes.",
      "- Values were not judged. Phase 2 (profile_data.py) profiles them into this same run folder."]
(OUT / "validation_report.md").write_text("\n".join(L) + "\n")
print(f"Status: {status}. {len(issues)} issues. Outputs in {OUT}/")
