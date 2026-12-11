"""schema-standardization: config-driven schema, vocabulary, unit, ID, numeric,
terminology and dictionary standardisation (standalone or stage 3 of
linelist-cleaning-pipeline).

Usage (from the project root):
    python .agents/skills/schema-standardization/scripts/standardize_schema.py \
        --input <workbook.xlsx> --config <schema_config.yaml> [--out-root DIR]

Rules driven solely by a user-confirmed YAML config (zero dataset hard-coding):
  S1  Column names: trimmed and renamed to confirmed standard names (`columns`),
      other columns to snake_case (`auto_snake_case`).
  S2  Controlled vocabularies: variants mapped to canonical codes (`value_maps`,
      case/whitespace/trailing-dot insensitive). Unmapped values are flagged and
      left unchanged.
  S3  Numbers with units: e.g. "34 yrs", "12y", "5 ans" become numeric values
      (`age_columns`, `age_units`). Unreadable text is flagged.
  S4  ID formats: whitespace and trailing ".0" removed (`id_columns`); leading
      zeros are preserved.
  S5  Guarded numeric casting: configured `numeric_columns` (`int` or `float`)
      cast safely with try/except; unreadable cells are flagged, never crashed.
  S6  Optional verified terminology columns (`terminology_columns`): appends
      user-confirmed ICD-10 / LOINC / SNOMED CT coded columns without inventing
      codes.
  S7  Dictionary & Frictionless metadata: updates configured dictionary sheet
      and writes `data_dictionary.csv` and `datapackage.json`.

Scope boundaries:
  Never removes or merges rows, never drops or pseudonymises columns, and never
  edits dates or place names. Those belong to their dedicated cleaning skills
  (`geolocation-validation`, `date-cleaning`, `linelist-deduplication`,
  `missing-value-imputation`, `data-anonymisation`).

Never edits the input. Writes a new timestamped folder:
  <out root>/schema-standardization/<yyyyMMdd_HHmmss>/
"""
import argparse
import csv
import datetime as dt
import hashlib
import json
import re
import shutil
import sys
from collections import Counter, defaultdict
from pathlib import Path

import openpyxl
import yaml
from openpyxl.styles import PatternFill

SKILL = "schema-standardization"
FILL = {
    "fixed": PatternFill("solid", fgColor="FFFFEB9C"),
    "flagged": PatternFill("solid", fgColor="FFF8CBAD"),
}
RAW_DIR_NAMES = {"raw", "processed", "input", "inputs", "original", "source"}


def default_out_root(p: Path) -> Path:
    p = Path(p).resolve()
    for ancestor in p.parents:
        if ancestor.name == "cleaned":
            return ancestor
    parent = p.parent
    base = parent.parent if parent.name.lower() in RAW_DIR_NAMES else parent
    return base / "cleaned"


def sha(p: Path) -> str:
    return hashlib.sha256(Path(p).read_bytes()).hexdigest()


def snake(s) -> str:
    return re.sub(r"_+", "_", re.sub(r"[^0-9a-z]+", "_", str(s).strip().lower())).strip("_")


def vkey(v) -> str:
    return re.sub(r"\s+", " ", str(v).strip().lower()).rstrip(".").strip()


def header_map(ws) -> dict[str, int]:
    return {(str(c.value).strip() if c.value is not None else ""): c.column for c in ws[1]}


def display_path(p: Path) -> str:
    try:
        return p.resolve().relative_to(Path.cwd().resolve()).as_posix()
    except ValueError:
        return p.name


def infer_frictionless_type(values: list) -> str:
    non_null = [v for v in values if v is not None and not (isinstance(v, str) and not v.strip())]
    if not non_null:
        return "string"
    if all(isinstance(v, bool) for v in non_null):
        return "boolean"
    if all(isinstance(v, (dt.date, dt.datetime)) for v in non_null):
        return "date"
    if all(isinstance(v, int) and not isinstance(v, bool) for v in non_null):
        return "integer"
    if all(isinstance(v, (int, float)) and not isinstance(v, bool) for v in non_null):
        return "number"
    return "string"


def main() -> int:
    ap = argparse.ArgumentParser(description=SKILL + " (config-driven schema standardisation)")
    ap.add_argument("--input", required=True, help="Path to source .xlsx workbook")
    ap.add_argument("--config", required=True, help="Path to confirmed schema_config.yaml")
    ap.add_argument("--out-root", help="Output root directory (default: nearest cleaned/ directory)")
    ap.add_argument("--audit-only", action="store_true", help="Override config to run in audit-only mode")
    args = ap.parse_args()

    src = Path(args.input)
    if not src.exists():
        sys.exit(f"STOP: input file not found: {src}")
    if src.suffix.lower() not in {".xlsx", ".xlsm"}:
        sys.exit(f"STOP: expected an Excel (.xlsx) workbook, got: {src.name}")

    cfg_path = Path(args.config)
    if not cfg_path.exists():
        sys.exit(f"STOP: config file not found: {cfg_path}")
    cfg = yaml.safe_load(cfg_path.read_text(encoding="utf-8")) or {}
    if not isinstance(cfg, dict):
        sys.exit("STOP: config file must be a YAML mapping.")
    if not cfg.get("confirmed_by_user"):
        sys.exit("STOP: the schema config has not been confirmed by the user (confirmed_by_user: false).")

    out_root = Path(args.out_root) if args.out_root else default_out_root(src)
    cols_cfg = cfg.get("columns") or {}
    auto_snake = cfg.get("auto_snake_case", True)
    vmaps = {
        t: {c: {vkey(k): v for k, v in (m or {}).items()} for c, m in (cs or {}).items()}
        for t, cs in (cfg.get("value_maps") or {}).items()
    }
    ages_cfg = cfg.get("age_columns") or {}
    units = [re.escape(str(u)) for u in (cfg.get("age_units") or ["years", "year", "yrs", "yr", "y", "ans", "an", "a"])]
    age_re = re.compile(r"^(\d+(?:[.,]\d+)?)\s*(?:(" + "|".join(sorted(units, key=len, reverse=True)) + r")\.?)?$", re.I)
    ids_cfg = cfg.get("id_columns") or {}
    num_cfg = cfg.get("numeric_columns") or {}
    term_cfg = cfg.get("terminology_columns") or {}
    dict_cfg = cfg.get("dictionary") or {}
    table_stds = cfg.get("table_standards") or {}
    study_meta = cfg.get("study_metadata") or {}
    audit = bool(cfg.get("audit_only")) or bool(args.audit_only)

    hash_before = sha(src)
    wb = openpyxl.load_workbook(src)  # never saved back to src

    dict_sheet_name = dict_cfg.get("sheet") if isinstance(dict_cfg, dict) else None
    data_sheets = [
        s for s in wb.sheetnames
        if s != dict_sheet_name and not re.search(r"dictionar|codebook|metadata", s, re.I)
    ]

    configured_sheets = set(cols_cfg) | set(vmaps) | set(ages_cfg) | set(ids_cfg) | set(num_cfg) | set(term_cfg)
    for t in sorted(configured_sheets):
        if t not in wb.sheetnames:
            sys.exit(f"STOP: sheet '{t}' listed in config was not found in {src.name}.")

    now = dt.datetime.now().astimezone()
    cleaned_at = now.isoformat(timespec="seconds")
    changes: list[dict] = []
    counts: Counter = Counter()
    states: dict[tuple[str, int, str], str] = {}
    variants: dict[tuple[str, str, str | None], Counter] = defaultdict(Counter)

    def log(t: str, r, c: str, old, new, action: str, rule: str, conf: str, expl: str):
        changes.append({
            "row_id": f"{t}:{r}" if isinstance(r, int) else str(r),
            "table": t,
            "column": c,
            "old_value": "" if old is None else str(old),
            "new_value": "" if new is None else str(new),
            "action": action,
            "rule": rule,
            "skill": SKILL,
            "confidence": conf,
            "explanation": expl,
            "cleaned_at": cleaned_at,
        })

    def cells(t: str, col: str):
        ws = wb[t]
        h = header_map(ws)
        if col not in h:
            sys.exit(f"STOP: column '{t}.{col}' not found (use the raw column name in the config).")
        col_idx = h[col]
        for r in range(2, ws.max_row + 1):
            yield r, ws.cell(r, col_idx)

    # ------------------------------------------------------------ S1 column map
    cmap: list[tuple[str, str, str]] = []  # (table, old_raw, new)
    newname: dict[tuple[str, str], str] = {}  # (table, stripped old) -> new
    for t in data_sheets:
        ws = wb[t]
        seen: dict[str, str] = {}
        t_cols = cols_cfg.get(t) or {}
        for c in ws[1]:
            if c.value is None:
                continue
            raw, old = str(c.value), str(c.value).strip()
            new = t_cols.get(old) or t_cols.get(raw) or (snake(old) if auto_snake else old)
            if new in seen:
                sys.exit(f"STOP: {t}: columns '{seen[new]}' and '{old}' would both be named '{new}'.")
            seen[new] = old
            newname[(t, old)] = new
            cmap.append((t, raw, new))

    for t, m in cols_cfg.items():
        for old in (m or {}):
            if (t, str(old).strip()) not in newname:
                sys.exit(f"STOP: column '{t}.{old}' in config is not present in the workbook.")

    # ------------------------------------------------------------ S2 categories
    for t, cs in vmaps.items():
        for col, m in cs.items():
            col_s = str(col).strip()
            nc = newname[(t, col_s)]
            canon = set(m.values())
            for r, cell in cells(t, col_s):
                v = cell.value
                if v is None or (isinstance(v, str) and not v.strip()):
                    continue
                k = vkey(v)
                if k in m:
                    new = m[k]
                    variants[(t, nc, new)][str(v)] += 1
                    if str(v) != new:
                        counts[f"S2 {t}.{nc} standardised"] += 1
                        if audit:
                            states[(t, r, col_s)] = "flagged"
                            log(t, r, nc, v, f"(proposed) {new}", "flagged", "S2_VALUE_STANDARDISED", "HIGH",
                                "Variant of a confirmed canonical code.")
                        else:
                            cell.value = new
                            states[(t, r, col_s)] = "fixed"
                            log(t, r, nc, v, new, "fixed", "S2_VALUE_STANDARDISED", "HIGH",
                                "Variant of a confirmed canonical code (value_maps).")
                elif str(v) not in canon:
                    variants[(t, nc, None)][str(v)] += 1
                    counts[f"S2 {t}.{nc} not in map"] += 1
                    states[(t, r, col_s)] = "flagged"
                    log(t, r, nc, v, "", "flagged", "S2_UNMAPPED_VALUE", "",
                        f"'{v}' is not in confirmed value_maps for {nc}; left unchanged.")

    # ------------------------------------------------------------ S3 unit numbers
    for t, cs in ages_cfg.items():
        for col in (cs or []):
            col_s = str(col).strip()
            nc = newname[(t, col_s)]
            for r, cell in cells(t, col_s):
                v = cell.value
                if v is None or isinstance(v, bool):
                    continue
                if isinstance(v, (int, float)):
                    if isinstance(v, float) and v.is_integer() and not audit:
                        cell.value = int(v)
                    continue
                s = str(v).strip()
                if not s:
                    continue
                m = age_re.match(s)
                if m:
                    n = float(m[1].replace(",", "."))
                    n = int(n) if n.is_integer() else n
                    had_unit = bool(m[2])
                    rule = "S3_AGE_UNIT_REMOVED" if had_unit else "S3_TEXT_TO_NUMBER"
                    counts[f"S3 {t}.{nc} {'unit removed' if had_unit else 'text to number'}"] += 1
                    if audit:
                        if had_unit:
                            states[(t, r, col_s)] = "flagged"
                            log(t, r, nc, v, f"(proposed) {n}", "flagged", rule, "HIGH", "Numeric value written with unit.")
                    else:
                        cell.value = n
                        if had_unit:
                            states[(t, r, col_s)] = "fixed"
                            log(t, r, nc, v, n, "fixed", rule, "HIGH", f"Unit '{m[2]}' removed and value converted to number.")
                else:
                    counts[f"S3 {t}.{nc} not read"] += 1
                    states[(t, r, col_s)] = "flagged"
                    log(t, r, nc, v, "", "flagged", "S3_AGE_NOT_READ", "",
                        "Unreadable age/unit string; left unchanged for manual review.")

    # ------------------------------------------------------------ S4 IDs
    for t, cs in ids_cfg.items():
        for col in (cs or []):
            col_s = str(col).strip()
            nc = newname[(t, col_s)]
            for r, cell in cells(t, col_s):
                v = cell.value
                if v is None:
                    continue
                s = str(int(v)) if isinstance(v, float) and v.is_integer() else str(v).strip()
                s = re.sub(r"^(\d+)\.0+$", r"\1", s)
                if s != v:
                    is_plain_num = isinstance(v, (int, float)) and str(v) == s
                    if is_plain_num and not audit:
                        cell.value = s
                        continue
                    counts[f"S4 {t}.{nc} format"] += 1
                    if audit:
                        log(t, r, nc, repr(v), f"(proposed) {s}", "flagged", "S4_ID_FORMAT", "HIGH",
                            "Spaces or trailing '.0' in ID.")
                    else:
                        cell.value = s
                        states[(t, r, col_s)] = "fixed"
                        log(t, r, nc, repr(v), s, "fixed", "S4_ID_FORMAT", "HIGH",
                            "Removed whitespace or trailing '.0' from ID; leading zeros kept.")

    # ------------------------------------------------------------ S5 guarded numeric casts
    for t, cs in num_cfg.items():
        for col, target_type in (cs or {}).items():
            col_s = str(col).strip()
            nc = newname[(t, col_s)]
            if target_type not in {"int", "float"}:
                sys.exit(f"STOP: numeric_columns.{t}.{col} must be 'int' or 'float', got '{target_type}'.")
            for r, cell in cells(t, col_s):
                v = cell.value
                if v is None or isinstance(v, bool) or (isinstance(v, str) and not v.strip()):
                    continue
                if target_type == "int" and isinstance(v, int):
                    continue
                if target_type == "float" and isinstance(v, float):
                    continue
                try:
                    num = float(str(v).strip().replace(",", ""))
                    if target_type == "int":
                        if not num.is_integer():
                            raise ValueError("non-integer")
                        cast_val = int(num)
                    else:
                        cast_val = num
                except (ValueError, TypeError):
                    counts[f"S5 {t}.{nc} not read"] += 1
                    states[(t, r, col_s)] = "flagged"
                    log(t, r, nc, v, "", "flagged", "S5_NUMERIC_NOT_READ", "",
                        f"Could not cast '{v}' to {target_type}; left unchanged.")
                    continue
                counts[f"S5 {t}.{nc} cast to {target_type}"] += 1
                if audit:
                    states[(t, r, col_s)] = "flagged"
                    log(t, r, nc, v, f"(proposed) {cast_val}", "flagged", "S5_NUMERIC_CAST", "HIGH",
                        f"Cast text/number to {target_type}.")
                else:
                    cell.value = cast_val
                    states[(t, r, col_s)] = "fixed"
                    log(t, r, nc, v, cast_val, "fixed", "S5_NUMERIC_CAST", "HIGH",
                        f"Cast safely to {target_type}.")

    # ------------------------------------------------------------ highlight & S1 rename
    for (t, r, col_s), st in states.items():
        wb[t].cell(r, header_map(wb[t])[col_s]).fill = FILL[st]

    renamed = 0
    if not audit:
        for t in data_sheets:
            for c in wb[t][1]:
                if c.value is None:
                    continue
                new = newname[(t, str(c.value).strip())]
                if str(c.value) != new:
                    renamed += 1
                    log(t, f"{t}:header", new, c.value, new, "fixed", "S1_COLUMN_RENAMED", "HIGH",
                        "Column header standardised.")
                    c.value = new

        # Update existing dictionary sheet column names if configured
        if dict_sheet_name and dict_sheet_name in wb.sheetnames:
            ws = wb[dict_sheet_name]
            h = header_map(ws)
            tc = h.get(dict_cfg.get("table_column", "Sheet"))
            cc = h.get(dict_cfg.get("column_column", "Column"))
            if tc and cc:
                for r in range(2, ws.max_row + 1):
                    t_val, old_val = ws.cell(r, tc).value, ws.cell(r, cc).value
                    if t_val is not None and old_val is not None:
                        key = (str(t_val).strip(), str(old_val).strip())
                        if key in newname:
                            ws.cell(r, cc).value = newname[key]
                            counts["S7 dictionary entries renamed"] += 1

    # ------------------------------------------------------------ S6 optional verified terminology columns
    added_term_cols: dict[str, list[dict]] = defaultdict(list)
    if not audit:
        for t, specs in term_cfg.items():
            ws = wb[t]
            h = header_map(ws)
            for spec in (specs or []):
                raw_src = str(spec["source_column"]).strip()
                src_col = newname.get((t, raw_src), raw_src)
                if src_col not in h:
                    sys.exit(f"STOP: terminology source column '{t}.{raw_src}' not found.")
                new_col = str(spec["new_column"]).strip()
                if new_col in h:
                    sys.exit(f"STOP: terminology column '{t}.{new_col}' already exists.")
                system = str(spec.get("system", "Terminology"))
                code_map = {vkey(k): v for k, v in (spec.get("value_map") or {}).items()}
                src_idx = h[src_col]
                dst_idx = ws.max_column + 1
                ws.cell(1, dst_idx, new_col)
                h[new_col] = dst_idx
                coded_n = 0
                for r in range(2, ws.max_row + 1):
                    val = ws.cell(r, src_idx).value
                    if val is None or (isinstance(val, str) and not val.strip()):
                        continue
                    code = code_map.get(vkey(val))
                    if code is not None:
                        ws.cell(r, dst_idx, code)
                        coded_n += 1
                counts[f"S6 {t}.{new_col} ({system}) coded"] += coded_n
                log(t, f"{t}:header", new_col, "", f"{system} ({coded_n} rows)", "fixed",
                    "S6_TERMINOLOGY_ADDED", "HIGH", f"Appended confirmed {system} code column from {src_col}.")
                added_term_cols[t].append({"column": new_col, "system": system, "source": src_col, "codes": sorted(set(code_map.values()))})

    # Add row_id first to every data sheet that lacks it
    for t in data_sheets:
        ws = wb[t]
        if "row_id" not in header_map(ws):
            last = ws.max_row
            ws.insert_cols(1)
            ws.cell(1, 1, "row_id")
            for r in range(2, last + 1):
                ws.cell(r, 1, f"{t}:{r}")

    # ------------------------------------------------------------ write outputs
    stamp = now.strftime("%Y%m%d_%H%M%S")
    run_dir = out_root / SKILL / stamp
    run_dir.mkdir(parents=True, exist_ok=False)
    out_file = run_dir / src.name
    wb.save(out_file)

    with (run_dir / "column_map.csv").open("w", encoding="utf-8", newline="") as fh:
        w = csv.writer(fh)
        w.writerow(["table", "old_name", "new_name"])
        w.writerows(cmap)

    shared_fields = [
        "row_id", "table", "column", "old_value", "new_value",
        "action", "rule", "skill", "confidence", "explanation", "cleaned_at",
    ]
    with (run_dir / "changes.csv").open("w", encoding="utf-8", newline="") as fh:
        w = csv.DictWriter(fh, fieldnames=shared_fields)
        w.writeheader()
        w.writerows(changes)

    shutil.copyfile(cfg_path, run_dir / "schema_config.yaml")
    (run_dir / "run_command.txt").write_text("python " + " ".join(sys.argv) + "\n", encoding="utf-8")

    # ------------------------------------------------------------ S7 data_dictionary.csv & datapackage.json
    old_by_new = {(t, new): old for t, old, new in cmap}
    enum_by_new = {}
    for t, cs in vmaps.items():
        for col, m in cs.items():
            enum_by_new[(t, newname[(t, str(col).strip())])] = sorted(set(m.values()))
    expected_type_by_new = {}
    for t, cs in ages_cfg.items():
        for col in (cs or []):
            expected_type_by_new[(t, newname[(t, str(col).strip())])] = "number"
    for t, cs in num_cfg.items():
        for col, ttype in (cs or {}).items():
            expected_type_by_new[(t, newname[(t, str(col).strip())])] = "integer" if ttype == "int" else "number"
    term_by_new = {(t, item["column"]): item for t, items in added_term_cols.items() for item in items}

    dict_csv_rows = []
    dp_resources = []
    for t in data_sheets:
        ws = wb[t]
        rows = list(ws.iter_rows(values_only=True))
        if not rows:
            continue
        hdrs = [str(c).strip() for c in rows[0] if c is not None]
        data_rows = rows[1:]
        dp_fields = []
        std_label = table_stds.get(t, "Standardized tabular schema")
        for idx, col in enumerate(hdrs):
            col_vals = [r[idx] for r in data_rows if idx < len(r)]
            ftype = infer_frictionless_type(col_vals)
            fdef = {"name": col, "type": ftype}
            exp_t = expected_type_by_new.get((t, col))
            if exp_t and exp_t != ftype:
                fdef["expected_type"] = exp_t
            if ftype == "date":
                fdef["format"] = "%Y-%m-%d"
            if (t, col) in old_by_new:
                fdef["source_column"] = old_by_new[(t, col)]
            if (t, col) in enum_by_new:
                fdef["constraints"] = {"enum": enum_by_new[(t, col)]}
            if (t, col) in term_by_new:
                fdef["terminology"] = f"{term_by_new[(t, col)]['system']} ({', '.join(term_by_new[(t, col)]['codes'])})"
            dp_fields.append(fdef)
            dict_csv_rows.append({
                "table": t,
                "column": col,
                "original_column": old_by_new.get((t, col), "" if col != "row_id" else "(generated)"),
                "type": ftype,
                "expected_type": exp_t or ftype,
                "standard": std_label,
                "allowed_values_or_terminology": fdef.get("terminology") or (
                    json.dumps(fdef["constraints"]["enum"]) if "constraints" in fdef else ""
                ),
            })
        dp_resources.append({
            "name": snake(t),
            "title": t,
            "path": src.name,
            "sheet": t,
            "standard": std_label,
            "row_count": len(data_rows),
            "schema": {"fields": dp_fields},
        })

    with (run_dir / "data_dictionary.csv").open("w", encoding="utf-8", newline="") as fh:
        w = csv.DictWriter(fh, fieldnames=["table", "column", "original_column", "type", "expected_type", "standard", "allowed_values_or_terminology"])
        w.writeheader()
        w.writerows(dict_csv_rows)

    datapackage = {
        "profile": "data-package",
        "name": snake(src.stem) + "-standardized",
        "created": cleaned_at,
        "audit_only": audit,
        "source_file": src.name,
        "source_sha256": hash_before,
        "study_metadata": study_meta,
        "resources": dp_resources,
    }
    (run_dir / "datapackage.json").write_text(json.dumps(datapackage, indent=2) + "\n", encoding="utf-8")

    # ------------------------------------------------------------ verification re-read
    wb_in = openpyxl.load_workbook(src, read_only=True)
    wb2 = openpyxl.load_workbook(out_file, read_only=True)
    changed_cells = {(t, r, newname[(t, col_s)]) for (t, r, col_s) in states}
    changed_cells |= {
        (c["table"], int(c["row_id"].split(":")[1]), c["column"])
        for c in changes
        if not c["row_id"].endswith(":header") and ":" in c["row_id"]
    }
    type_touched = {
        (tt, str(cc).strip())
        for grp in (ages_cfg, ids_cfg)
        for tt, cs in grp.items()
        for cc in (cs or [])
    } | {
        (tt, str(cc).strip())
        for tt, cs in num_cfg.items()
        for cc in (cs or {})
    }

    ver, ok_all = [], True
    for t in data_sheets:
        a = list(wb_in[t].iter_rows(values_only=True))
        b = list(wb2[t].iter_rows(values_only=True))
        ha = [str(x).strip() if x is not None else "" for x in a[0]]
        hb = [str(x).strip() if x is not None else "" for x in b[0]]
        term_names = [item["column"] for item in added_term_cols.get(t, [])]
        expected_base = [(newname[(t, x)] if not audit else x) for x in ha if x]
        expected = (["row_id"] if "row_id" not in ha else []) + expected_base + term_names
        names_ok = hb[:len(expected)] == expected
        other = 0
        for i, (ra, rb) in enumerate(zip(a[1:], b[1:]), start=2):
            for j, x in enumerate(ha):
                if not x:
                    continue
                nx = newname[(t, x)] if not audit else x
                if (t, i, nx) in changed_cells or (t, x) in type_touched:
                    continue
                vb = rb[hb.index(nx)]
                if ra[j] != vb:
                    other += 1
        ok = len(a) == len(b) and names_ok and other == 0
        ok_all &= ok
        ver.append((t, len(a) - 1, len(b) - 1, names_ok, other))

    unchanged = sha(src) == hash_before

    # ------------------------------------------------------------ report
    lines = [
        f"# Schema standardisation report: {'AUDIT ONLY' if audit else 'CLEAN'}",
        "",
        f"Cleaning time: {cleaned_at}",
        "",
        f"- Input: `{display_path(src)}` (SHA-256 `{hash_before[:12]}...`, unchanged after run: {'yes' if unchanged else 'NO'})",
        f"- Output: `{display_path(out_file)}` (SHA-256 `{sha(out_file)[:12]}...`)",
        "- Scope: schema, column names, controlled vocabularies, units, ID formats, guarded numeric casts, optional terminology codes, and dictionary metadata.",
        "- Deferred to sibling skills: rows are never removed/merged, PII is never pseudonymised here, and dates/place names are untouched.",
        "",
        "## Column names",
        "",
        "| Table | Old name | New name |",
        "|---|---|---|",
    ]
    lines += [f"| {t} | `{o}` | `{n}` |" for t, o, n in cmap if o != n]
    lines += [
        "",
        f"{sum(1 for _, o, n in cmap if o == n)} columns already matched the target name.",
        "",
        "## Category values",
        "",
        "| Table.column | Value found | Standardised to | Rows |",
        "|---|---|---|---|",
    ]
    for (t, c, new), cnt in sorted(variants.items(), key=lambda x: (x[0][0], x[0][1], str(x[0][2]))):
        for raw, n in cnt.most_common():
            if raw != new:
                lines.append(f"| {t}.{c} | `{raw}` | {new or '(not in map: flagged)'} | {n} |")
    lines += [
        "",
        "## What was done",
        "",
        "| Rule | Count |",
        "|---|---|",
    ]
    lines += [f"| {k} | {v} |" for k, v in sorted(counts.items())] + [f"| S1 columns renamed | {renamed} |"]
    lines += [
        "",
        "## Verification (re-read from saved workbook)",
        "",
        "| Table | Rows in | Rows out | Column names as mapped | Other cells changed |",
        "|---|---|---|---|---|",
    ]
    lines += [f"| {t} | {a} | {b} | {'yes' if n else 'NO'} | {o} |" for t, a, b, n, o in ver]
    lines += [
        "",
        "## Review before use",
        "",
        "- Flagged values (`S2_UNMAPPED_VALUE`, `S3_AGE_NOT_READ`, `S5_NUMERIC_NOT_READ`) were left unchanged; confirm their meaning and add confirmed mappings to `schema_config.yaml`.",
        "- Downstream stages and checks must use the new column names listed in `column_map.csv` and `datapackage.json`.",
    ]
    if not unchanged:
        lines.insert(2, "> **STOP: the input file changed during the run.**")

    (run_dir / "schema_report.md").write_text("\n".join(lines) + "\n", encoding="utf-8")
    n_fix = sum(1 for c in changes if c["action"] == "fixed")
    n_flag = sum(1 for c in changes if c["action"] == "flagged")
    print(f"{'AUDIT' if audit else 'CLEAN'}: {renamed} columns renamed, {n_fix - renamed} values/cols fixed, {n_flag} flags. Output: {out_file}")
    if not unchanged or not ok_all:
        return 2
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
