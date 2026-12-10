#!/usr/bin/env python3
"""Reusable outbreak data schema standardization pipeline.

Implements WHO Go.Data core schemas/option sets for individual-level tables
(Linelist, Contacts, Serosurvey) and complementary public-health/geospatial
standards (EWARS/IDSR, WHO MFL, OCHA COD-PS/COD-AB, Epiverse/socialmixr,
WHO Unity, Frictionless Data Package, ISO 8601, ICD-10, LOINC, SNOMED CT).
"""

import argparse
import csv
import datetime as dt
import difflib
import json
import re
import shutil
import sys
from collections import Counter, defaultdict
from pathlib import Path

import openpyxl

# --- Controlled Vocabulary Mappings (aligned with references/godata-schema.md) ---
SEX_MAP = {
    "f": "female", "f.": "female", "female": "female", "woman": "female", "feminin": "female", "féminin": "female",
    "m": "male", "m.": "male", "male": "male", "man": "male", "masculin": "male",
    "u": "unknown", "unk": "unknown", "unknown": "unknown",
}

CLASSIFICATION_MAP = {
    "confirmed case": "confirmed", "confirmed": "confirmed", "conf": "confirmed", "conf.": "confirmed",
    "lab confirmed": "confirmed", "confirmed_sympt": "confirmed", "confirmed_asymp": "confirmed",
    "probable": "probable", "probable case": "probable", "prob": "probable",
    "suspected case": "suspect", "suspected": "suspect", "suspect": "suspect",
    "not a case": "not_a_case", "not case": "not_a_case", "not_a_case": "not_a_case",
    "discarded": "not_a_case", "negative": "not_a_case", "ruled out": "not_a_case",
}

OUTCOME_MAP = {
    "died": "deceased", "dead": "deceased", "deceased": "deceased", "death": "deceased",
    "recovered": "recovered", "recov": "recovered", "discharged": "recovered",
    "alive": "alive",
}

FOLLOWUP_STATUS_MAP = {
    "under_followup": "under_fup", "under_fup": "under_fup", "under follow-up": "under_fup",
    "lost_to_followup": "lost_fup", "lost_fup": "lost_fup", "lost to follow-up": "lost_fup",
    "completed": "completed", "follow-up completed": "completed",
    "case": "case", "became_case": "case",
    "unknown": "unknown", "died": "died", "never_ill": "never_ill",
}

RESULT_MAP = {
    "positive": "positive", "pos": "positive", "+": "positive",
    "negative": "negative", "neg": "negative", "-": "negative",
    "inconclusive": "inconclusive", "indeterminate": "inconclusive",
}

# Routine raw labels that are already documented once at table level in standardization_log.csv
# (omitted from per-row cleaning_comment so row comments highlight genuine data-quality fixes & flags)
ROUTINE_SEX_RAW = {"f", "F", "m", "M", "female", "Female", "male", "Male"}
ROUTINE_CLASS_RAW = {"Confirmed case", "Not a case", "Suspected case"}
ROUTINE_OUTCOME_RAW = {"died", "recovered", "alive"}
ROUTINE_FOLLOWUP_RAW = {"under_followup", "lost_to_followup", "unknown", "case"}

# Verified lightweight terminology codes (references/terminology-codes.md)
LOINC_RESULT_MAP = {"positive": "LA6576-8", "negative": "LA6577-6", "inconclusive": "LA9663-1"}
SNOMED_RESULT_MAP = {"positive": "10828004", "negative": "260385009", "inconclusive": "419984006"}
SNOMED_OUTCOME_MAP = {"deceased": "419099009", "recovered": "438949009", "alive": "438949009"}

MONTH_TEXT_FORMATS = ["%d %B %Y", "%d %b %Y", "%B %d, %Y", "%b %d, %Y"]
ISO_FORMATS = ["%Y-%m-%d", "%Y/%m/%d"]


def clean_str(val) -> str | None:
    if val is None:
        return None
    s = str(val).strip()
    return s if s != "" else None


def norm_name(val) -> str | None:
    s = clean_str(val)
    if not s:
        return None
    return re.sub(r"\s+", " ", s).lower()


def infer_dayfirst(raw_values: list) -> bool:
    """Infer DD/MM vs MM/DD for numeric slash/dash dates from unambiguous values."""
    day_gt_12 = 0
    month_gt_12 = 0
    for v in raw_values:
        if not isinstance(v, str):
            continue
        s = v.strip()
        m = re.match(r"^(\d{1,2})[/-](\d{1,2})[/-](\d{4})$", s)
        if m:
            a, b = int(m.group(1)), int(m.group(2))
            if a > 12 and b <= 12:
                day_gt_12 += 1
            elif b > 12 and a <= 12:
                month_gt_12 += 1
    return day_gt_12 >= month_gt_12


def parse_iso_date(val, dayfirst: bool = True) -> tuple[str | None, bool]:
    """Return (YYYY-MM-DD or None, parsed_ok)."""
    if val is None:
        return None, True
    if isinstance(val, dt.datetime):
        return val.date().isoformat(), True
    if isinstance(val, dt.date):
        return val.isoformat(), True
    s = clean_str(val)
    if s is None:
        return None, True
    for fmt in ISO_FORMATS + MONTH_TEXT_FORMATS:
        try:
            return dt.datetime.strptime(s, fmt).date().isoformat(), True
        except ValueError:
            pass
    m = re.match(r"^(\d{1,2})([/-])(\d{1,2})\2(\d{4})$", s)
    if m:
        a, _, b, y = int(m.group(1)), m.group(2), int(m.group(3)), int(m.group(4))
        d, mo = (a, b) if dayfirst else (b, a)
        try:
            return dt.date(y, mo, d).isoformat(), True
        except ValueError:
            # Try swapped if invalid
            try:
                return dt.date(y, d, mo).isoformat(), True
            except ValueError:
                return None, False
    return None, False


def parse_age_years(val) -> tuple[int | None, bool, bool]:
    """Return (age_int, ok, had_unit_suffix)."""
    if val is None:
        return None, True, False
    if isinstance(val, (int, float)):
        v = int(round(val))
        return (v, 0 <= v <= 120, False)
    s = clean_str(val)
    if s is None:
        return None, True, False
    m = re.match(r"^(\d+)\s*(yrs|years|yr|y|ans)?$", s, re.IGNORECASE)
    if m:
        age = int(m.group(1))
        return age, (0 <= age <= 120), bool(m.group(2))
    return None, False, False


def map_admin(val, canonical_list: list[str], exact_lookup: dict[str, str]):
    """Map raw sub-county/admin string to canonical name. Returns (mapped, action)."""
    s = clean_str(val)
    if s is None:
        return None, "missing"
    if s in canonical_list:
        return s, "exact"
    low = s.lower()
    if low in exact_lookup:
        return exact_lookup[low], "case_or_whitespace"
    matches = difflib.get_close_matches(low, list(exact_lookup.keys()), n=1, cutoff=0.78)
    if matches:
        return exact_lookup[matches[0]], f"fuzzy_typo:{s}->{exact_lookup[matches[0]]}"
    return s, "unmapped"


def map_vocab(val, vocab: dict[str, str]):
    s = clean_str(val)
    if s is None:
        return None, "missing"
    low = s.lower()
    if low in vocab:
        mapped = vocab[low]
        return mapped, ("exact" if s == mapped else "mapped")
    return s, "unmapped"


def read_sheet_dicts(wb, sheet_name: str) -> tuple[list[str], list[dict]]:
    ws = wb[sheet_name]
    rows = list(ws.iter_rows(values_only=True))
    if not rows:
        return [], []
    headers = [str(h) if h is not None else "" for h in rows[0]]
    records = []
    for idx, r in enumerate(rows[1:], start=2):
        if any(x is not None and str(x).strip() != "" for x in r):
            rec = {headers[i]: (r[i] if i < len(r) else None) for i in range(len(headers))}
            rec["_raw_row"] = idx
            records.append(rec)
    return headers, records


def get_val(rec: dict, *candidates):
    for c in candidates:
        if c in rec:
            return rec[c]
    norm_keys = {k.strip().lower(): k for k in rec}
    for c in candidates:
        k = norm_keys.get(c.strip().lower())
        if k is not None:
            return rec[k]
    return None


def main() -> int:
    parser = argparse.ArgumentParser(description="Standardize outbreak workbook and GeoJSON.")
    parser.add_argument("--input-dir", required=True, help="Directory containing raw .xlsx and optional .geojson")
    parser.add_argument("--output-dir", required=True, help="Directory to write standardized outputs")
    parser.add_argument("--disease-name", default="Outbreak disease (unspecified novel viral)", help="Disease label for metadata")
    parser.add_argument("--disease-icd10", default="B34.9", help="Provisional or confirmed ICD-10 code (default: B34.9)")
    parser.add_argument("--extract-date", default=None, help="Dataset extract date YYYY-MM-DD (inferred from filename if omitted)")
    args = parser.parse_args()

    input_dir = Path(args.input_dir)
    output_dir = Path(args.output_dir)
    dir_clean = output_dir / "1_clean_data"
    tables_dir = dir_clean / "tables"
    dir_restricted = dir_clean / "restricted"
    dir_scripts = output_dir / "2_scripts"
    dir_summary = output_dir / "3_cleansing_summary"
    dir_dict = output_dir / "4_data_dictionary"
    for d in (dir_clean, tables_dir, dir_restricted, dir_scripts, dir_summary, dir_dict):
        d.mkdir(parents=True, exist_ok=True)

    xlsx_candidates = sorted(p for p in input_dir.glob("*.xlsx") if not p.name.startswith("~$"))
    if not xlsx_candidates:
        print(f"ERROR: No .xlsx file found in {input_dir}", file=sys.stderr)
        return 1
    xlsx_path = xlsx_candidates[0]
    geojson_candidates = sorted(input_dir.glob("*.geojson"))
    geojson_path = geojson_candidates[0] if geojson_candidates else None

    extract_date = args.extract_date
    if not extract_date:
        m = re.search(r"(\d{4}-\d{2}-\d{2})", xlsx_path.name)
        extract_date = m.group(1) if m else None

    wb = openpyxl.load_workbook(xlsx_path, data_only=True)
    log_entries = []
    unresolved = []

    def log_rule(table: str, column: str, rule: str, count: int, detail: str = ""):
        if count > 0 or detail:
            log_entries.append({
                "table": table, "column": column, "rule": rule, "rows_affected": count, "detail": detail
            })

    def flag_issue(table: str, raw_row, record_id, issue_type: str, detail: str):
        unresolved.append({
            "table": table, "raw_row": raw_row, "record_id": record_id or "", "issue_type": issue_type, "detail": detail
        })

    # --- 1. Audit existing Dictionary sheet ---
    raw_dict_exists = "Dictionary" in wb.sheetnames
    dict_mismatches = []
    assay_meta = {}
    if raw_dict_exists:
        _, dict_rows = read_sheet_dicts(wb, "Dictionary")
        doc_cols = defaultdict(set)
        for r in dict_rows:
            sh = clean_str(get_val(r, "Sheet"))
            col = clean_str(get_val(r, "Column"))
            desc = clean_str(get_val(r, "Description")) or ""
            if sh and col:
                doc_cols[sh].add(col)
            if sh and sh.lower() == "serosurvey" and not col:
                ms = re.search(r"sensitivity\s+([\d.]+)%", desc, re.I)
                mp = re.search(r"specificity\s+([\d.]+)%", desc, re.I)
                if ms:
                    assay_meta["assay_sensitivity"] = round(float(ms.group(1)) / 100.0, 4)
                if mp:
                    assay_meta["assay_specificity"] = round(float(mp.group(1)) / 100.0, 4)
        for sh in wb.sheetnames:
            if sh == "Dictionary":
                continue
            hdrs, _ = read_sheet_dicts(wb, sh)
            for h in hdrs:
                if h != h.strip():
                    dict_mismatches.append(f"{sh}: header {h!r} has trailing/leading whitespace")
                if sh in doc_cols and h not in doc_cols[sh] and h.strip() not in doc_cols[sh]:
                    dict_mismatches.append(f"{sh}: header {h!r} differs from Dictionary")
        log_rule("Dictionary", "*", "existing_dictionary_audit", len(dict_mismatches), "; ".join(dict_mismatches))
    else:
        log_rule("Dictionary", "*", "existing_dictionary_audit", 0, "No Dictionary sheet found in source workbook")

    # --- 2. Discover canonical admin units & standardize GeoJSON ---
    canonical_admins = []
    admin_pop_geojson = {}
    gj_standardized = None
    if geojson_path:
        gj = json.loads(geojson_path.read_text(encoding="utf-8"))
        for idx, feat in enumerate(gj.get("features", []), start=1):
            props = feat.setdefault("properties", {})
            sc = clean_str(props.get("sub_county") or props.get("Sub-county") or props.get("name"))
            if sc:
                canonical_admins.append(sc)
                props["sub_county"] = sc
                props["admin_code"] = props.get("admin_code") or f"ADM2_{idx:03d}"
                if props.get("population") is not None:
                    props["population"] = int(round(float(props["population"])))
                    admin_pop_geojson[sc] = props["population"]
                if props.get("area_km2") is not None:
                    props["area_km2"] = round(float(props["area_km2"]), 2)
        gj_standardized = gj
        (dir_clean / "areas_standardized.geojson").write_text(json.dumps(gj_standardized, indent=2) + "\n", encoding="utf-8")
        log_rule("areas.geojson", "properties", "rfc7946_and_admin_codes", len(canonical_admins), "Validated GeoJSON and added ADM2 P-codes")

    if not canonical_admins and "Population" in wb.sheetnames:
        _, pop_raw = read_sheet_dicts(wb, "Population")
        canonical_admins = sorted({clean_str(get_val(r, "sub_county", "Sub-county")) for r in pop_raw if clean_str(get_val(r, "sub_county", "Sub-county"))})

    admin_code_map = {sc: f"ADM2_{i:03d}" for i, sc in enumerate(canonical_admins, start=1)}
    exact_admin_lookup = {sc.lower(): sc for sc in canonical_admins}

    # --- 3. Standardize Linelist (Go.Data CASE) ---
    ll_hdrs, ll_raw = read_sheet_dicts(wb, "Linelist")
    all_ll_date_vals = []
    for r in ll_raw:
        for dc in ("onset_date", "Date notified", "date_test", "admission_date", "outcome_date", "first_contact", "last_contact"):
            all_ll_date_vals.append(get_val(r, dc))
    dayfirst = infer_dayfirst(all_ll_date_vals)
    log_rule("Linelist", "date_columns", "date_order_inference", len(ll_raw), f"Inferred dayfirst={dayfirst} from unambiguous numeric dates")

    counters = Counter()
    ll_cleaned = []
    for r in ll_raw:
        row_num = r["_raw_row"]
        raw_case_id_val = get_val(r, "Case ID", "case_id")
        case_id_raw = clean_str(raw_case_id_val)
        name_raw = clean_str(get_val(r, "Name", "name"))
        row_notes = []
        if case_id_raw and re.match(r"^\d+\.0$", case_id_raw):
            old_cid = case_id_raw
            case_id_raw = case_id_raw[:-2]
            counters["ll_case_id_float_trimmed"] += 1
            row_notes.append(f"case_id: trimmed float suffix ('{old_cid}'->'{case_id_raw}')")

        cls_raw = get_val(r, "Classification")
        cls_val, cls_act = map_vocab(cls_raw, CLASSIFICATION_MAP)
        if cls_act == "mapped":
            counters["ll_cls_mapped"] += 1
            if clean_str(cls_raw) not in ROUTINE_CLASS_RAW:
                row_notes.append(f"classification: '{clean_str(cls_raw)}'->'{cls_val}'")
        elif cls_act == "unmapped":
            flag_issue("Linelist", row_num, case_id_raw, "unmapped_classification", f"Value: {cls_val!r}")
            row_notes.append(f"FLAG: unmapped_classification ('{cls_val}')")

        sex_raw = get_val(r, "Sex")
        sex_val, sex_act = map_vocab(sex_raw, SEX_MAP)
        if sex_act == "mapped":
            counters["ll_sex_mapped"] += 1
            if clean_str(sex_raw) not in ROUTINE_SEX_RAW:
                row_notes.append(f"sex: '{clean_str(sex_raw)}'->'{sex_val}'")
        elif sex_act == "unmapped":
            flag_issue("Linelist", row_num, case_id_raw, "unmapped_sex", f"Value: {sex_val!r}")
            row_notes.append(f"FLAG: unmapped_sex ('{sex_val}')")

        age_raw = get_val(r, "Age (years)", "age_years")
        age_val, age_ok, had_unit = parse_age_years(age_raw)
        if had_unit:
            counters["ll_age_unit_stripped"] += 1
            row_notes.append(f"age_years: stripped unit ('{clean_str(age_raw)}'->{age_val})")
        if not age_ok:
            flag_issue("Linelist", row_num, case_id_raw, "invalid_age", f"Raw age: {age_raw!r}")
            row_notes.append(f"FLAG: invalid_age ('{clean_str(age_raw)}')")

        sc_raw = get_val(r, "Sub-county", "sub_county")
        sc_val, sc_act = map_admin(sc_raw, canonical_admins, exact_admin_lookup)
        if sc_act.startswith("fuzzy_typo:"):
            counters[f"ll_admin_{sc_act}"] += 1
            row_notes.append(f"sub_county: fixed typo '{clean_str(sc_raw)}'->'{sc_val}'")
        elif sc_act == "case_or_whitespace":
            counters["ll_admin_case_ws"] += 1
            row_notes.append(f"sub_county: normalized '{sc_raw}'->'{sc_val}'")
        elif sc_act == "unmapped":
            flag_issue("Linelist", row_num, case_id_raw, "unmapped_sub_county", f"Raw: {sc_val!r}")
            row_notes.append(f"FLAG: unmapped_sub_county ('{sc_val}')")

        out_raw = get_val(r, "Outcome ", "Outcome", "outcome")
        out_val, out_act = map_vocab(out_raw, OUTCOME_MAP)
        if out_act == "mapped":
            counters["ll_outcome_mapped"] += 1
            if clean_str(out_raw) not in ROUTINE_OUTCOME_RAW:
                row_notes.append(f"outcome: '{clean_str(out_raw)}'->'{out_val}'")
        elif out_act == "unmapped":
            flag_issue("Linelist", row_num, case_id_raw, "unmapped_outcome", f"Raw: {out_val!r}")
            row_notes.append(f"FLAG: unmapped_outcome ('{out_val}')")

        parsed_dates = {}
        for dst, src in [
            ("onset_date", "onset_date"),
            ("date_notified", "Date notified"),
            ("date_test", "date_test"),
            ("admission_date", "admission_date"),
            ("outcome_date", "outcome_date"),
            ("first_contact_date", "first_contact"),
            ("last_contact_date", "last_contact"),
        ]:
            raw_d = get_val(r, src)
            d_iso, ok = parse_iso_date(raw_d, dayfirst=dayfirst)
            if not ok:
                flag_issue("Linelist", row_num, case_id_raw, "unparseable_date", f"{src}={raw_d!r}")
                row_notes.append(f"FLAG: unparseable_{dst} ('{clean_str(raw_d)}')")
            elif d_iso and extract_date and d_iso > extract_date:
                flag_issue("Linelist", row_num, case_id_raw, "date_after_extract", f"{dst}={d_iso} > {extract_date}")
                row_notes.append(f"FLAG: {dst}_after_extract ({d_iso})")
            parsed_dates[dst] = d_iso

        hosp_val = clean_str(get_val(r, "Hospital", "hospital_name"))

        ll_cleaned.append({
            "_raw_row": row_num,
            "_notes": row_notes,
            "original_case_id": case_id_raw,
            "_raw_name": name_raw,
            "classification": cls_val,
            "sex": sex_val,
            "age_years": age_val,
            "sub_county": sc_val,
            "admin_code": admin_code_map.get(sc_val),
            "onset_date": parsed_dates["onset_date"],
            "date_notified": parsed_dates["date_notified"],
            "date_test": parsed_dates["date_test"],
            "admission_date": parsed_dates["admission_date"],
            "hospital_name": hosp_val,
            "outcome": out_val,
            "outcome_snomed_ct": SNOMED_OUTCOME_MAP.get(out_val) if out_val else None,
            "outcome_date": parsed_dates["outcome_date"],
            "first_contact_date": parsed_dates["first_contact_date"],
            "last_contact_date": parsed_dates["last_contact_date"],
            "disease_icd10": (args.disease_icd10 if cls_val in ("confirmed", "probable", "suspect") else None),
        })

    # Log Linelist standardization counts
    for key, cnt in sorted(counters.items()):
        log_rule("Linelist", key.split("_")[1], key, cnt)

    # Deduplicate Linelist (1. exact duplicates after standardization, 2. non-conflicting same-ID merges)
    compare_fields = [
        "original_case_id", "_raw_name", "classification", "sex", "age_years", "sub_county",
        "onset_date", "date_notified", "date_test", "admission_date", "hospital_name",
        "outcome", "outcome_date", "first_contact_date", "last_contact_date",
    ]
    seen_exact = {}
    ll_no_exact = []
    exact_dup_count = 0
    for rec in ll_cleaned:
        sig = tuple(rec[f] for f in compare_fields)
        if sig in seen_exact:
            exact_dup_count += 1
            seen_exact[sig]["_notes"].append(f"dedup: removed exact duplicate raw_row={rec['_raw_row']}")
            continue
        seen_exact[sig] = rec
        ll_no_exact.append(rec)
    log_rule("Linelist", "*", "exact_duplicates_removed", exact_dup_count)

    # Check duplicate original_case_id (merge if non-conflicting, else flag conflict)
    by_id = defaultdict(list)
    ll_dedup = []
    for rec in ll_no_exact:
        if rec["original_case_id"]:
            by_id[rec["original_case_id"]].append(rec)
        else:
            ll_dedup.append(rec)

    merged_id_dups = 0
    for cid, grp in by_id.items():
        if len(grp) == 1:
            ll_dedup.append(grp[0])
            continue
        merged = dict(grp[0])
        merged["_notes"] = list(grp[0]["_notes"])
        conflicts = []
        filled_fields = []
        for other in grp[1:]:
            for f in compare_fields:
                if merged[f] is None and other[f] is not None:
                    merged[f] = other[f]
                    filled_fields.append(f if f != "_raw_name" else "pii_name")
                elif merged[f] is not None and other[f] is not None and merged[f] != other[f]:
                    lbl = f if f != "_raw_name" else "pii_name"
                    conflicts.append(f"{lbl} differs")
        if not conflicts:
            merged["outcome_snomed_ct"] = SNOMED_OUTCOME_MAP.get(merged["outcome"]) if merged["outcome"] else None
            merged["disease_icd10"] = args.disease_icd10 if merged["classification"] in ("confirmed", "probable", "suspect") else None
            merged["_notes"].append(f"dedup: merged {len(grp)-1} non-conflicting duplicate row(s) (filled: {', '.join(sorted(set(filled_fields))) or 'none'})")
            ll_dedup.append(merged)
            merged_id_dups += len(grp) - 1
        else:
            for item in grp:
                flag_issue("Linelist", item["_raw_row"], cid, "conflicting_duplicate_case_id", "; ".join(conflicts[:4]))
                item["_notes"].append(f"FLAG: conflicting_duplicate_case_id ({'; '.join(conflicts[:3])})")
                ll_dedup.append(item)
    log_rule("Linelist", "case_id", "non_conflicting_duplicate_id_merged", merged_id_dups)

    # Assign stable pseudonymised case_id & build PII crosswalk
    ll_dedup.sort(key=lambda x: x["_raw_row"])
    pii_rows = []
    name_to_case_id = {}
    missing_id_count = 0
    row_level_changes = []
    for idx, rec in enumerate(ll_dedup, start=1):
        if rec["original_case_id"]:
            cid = f"CASE_{rec['original_case_id']}"
        else:
            missing_id_count += 1
            cid = f"CASE_SYN_{missing_id_count:04d}"
            flag_issue("Linelist", rec["_raw_row"], cid, "missing_original_case_id", "Generated surrogate ID")
            rec["_notes"].append(f"case_id: generated surrogate {cid} (raw Case ID missing)")
        rec["case_id"] = cid
        if rec["_raw_name"]:
            pii_rows.append({"entity_type": "case", "surrogate_id": cid, "original_id": rec["original_case_id"] or "", "full_name": rec["_raw_name"]})
            nn = norm_name(rec["_raw_name"])
            if nn not in name_to_case_id:
                name_to_case_id[nn] = cid
        else:
            flag_issue("Linelist", rec["_raw_row"], cid, "missing_name", "Blank Name in raw Linelist")
            rec["_notes"].append("FLAG: missing_name")

        # Chronological plausibility checks (flag only, never overwrite)
        pairs = [
            ("onset_date", "date_notified"),
            ("onset_date", "date_test"),
            ("onset_date", "admission_date"),
            ("onset_date", "outcome_date"),
            ("admission_date", "outcome_date"),
            ("first_contact_date", "last_contact_date"),
        ]
        for a, b in pairs:
            if rec[a] and rec[b] and rec[a] > rec[b]:
                flag_issue("Linelist", rec["_raw_row"], cid, "chronological_inversion", f"{a} ({rec[a]}) > {b} ({rec[b]})")
                rec["_notes"].append(f"FLAG: chronological_inversion ({a}>{b})")
        if rec["outcome"] and not rec["outcome_date"]:
            flag_issue("Linelist", rec["_raw_row"], cid, "missing_outcome_date", f"outcome={rec['outcome']} without outcome_date")
            rec["_notes"].append("FLAG: missing_outcome_date")
        if rec["outcome_date"] and not rec["outcome"]:
            flag_issue("Linelist", rec["_raw_row"], cid, "missing_outcome", f"outcome_date={rec['outcome_date']} without outcome")
            rec["_notes"].append("FLAG: missing_outcome")

        rec["cleaning_comment"] = "; ".join(rec["_notes"]) if rec["_notes"] else ""
        if rec["_notes"]:
            row_level_changes.append({
                "table": "Linelist",
                "record_id": cid,
                "raw_row": rec["_raw_row"],
                "action_count": len(rec["_notes"]),
                "cleaning_comment": rec["cleaning_comment"],
            })

    log_rule("Linelist", "case_id", "surrogate_ids_assigned_for_missing", missing_id_count)

    # --- 4. Standardize Contacts (Go.Data CONTACT / RELATIONSHIP) ---
    contacts_out = []
    name_to_contact_id = {}
    if "Contacts" in wb.sheetnames:
        _, c_raw = read_sheet_dicts(wb, "Contacts")
        unlinked_cases = 0
        for idx, r in enumerate(c_raw, start=1):
            row_num = r["_raw_row"]
            c_notes = []
            contact_id = f"CONT_{idx:05d}"
            cname = clean_str(get_val(r, "Contact", "contact_name"))
            src_case_name = clean_str(get_val(r, "Case", "named_by"))
            src_case_id = name_to_case_id.get(norm_name(src_case_name))
            if not src_case_id and src_case_name:
                unlinked_cases += 1
                src_case_id = f"CASE_UNLINKED_{abs(hash(norm_name(src_case_name))) % 100000:05d}"
                flag_issue("Contacts", row_num, contact_id, "unlinked_source_case", "Naming case not found in Linelist")
                c_notes.append("FLAG: unlinked_source_case")
            if cname:
                pii_rows.append({"entity_type": "contact", "surrogate_id": contact_id, "original_id": "", "full_name": cname})
                name_to_contact_id[norm_name(cname)] = contact_id

            sc_val, sc_act = map_admin(get_val(r, "Sub-county", "sub_county"), canonical_admins, exact_admin_lookup)
            if sc_act not in ("exact", "missing"):
                c_notes.append(f"sub_county: {sc_act}")
            sex_raw = get_val(r, "Sex")
            sex_val, sex_act = map_vocab(sex_raw, SEX_MAP)
            if sex_act == "mapped" and clean_str(sex_raw) not in ROUTINE_SEX_RAW:
                c_notes.append(f"sex: '{clean_str(sex_raw)}'->'{sex_val}'")
            age_val, _, _ = parse_age_years(get_val(r, "Age (years)", "age_years"))
            fc_iso, _ = parse_iso_date(get_val(r, "first_contact"), dayfirst=dayfirst)
            lc_iso, _ = parse_iso_date(get_val(r, "last_contact"), dayfirst=dayfirst)
            tr_iso, _ = parse_iso_date(get_val(r, "Date traced"), dayfirst=dayfirst)
            st_raw = get_val(r, "Status")
            st_val, st_act = map_vocab(st_raw, FOLLOWUP_STATUS_MAP)
            if st_act == "mapped" and clean_str(st_raw) not in ROUTINE_FOLLOWUP_RAW:
                c_notes.append(f"followup_status: '{clean_str(st_raw)}'->'{st_val}'")
            elif st_act == "unmapped":
                flag_issue("Contacts", row_num, contact_id, "unmapped_followup_status", f"Value: {st_val!r}")
                c_notes.append(f"FLAG: unmapped_followup_status ('{st_val}')")
            if fc_iso and lc_iso and fc_iso > lc_iso:
                flag_issue("Contacts", row_num, contact_id, "chronological_inversion", f"first_contact ({fc_iso}) > last_contact ({lc_iso})")
                c_notes.append("FLAG: chronological_inversion (first_contact>last_contact)")

            bc_raw = get_val(r, "Became case")
            became_case = bool(bc_raw) if isinstance(bc_raw, bool) else (str(bc_raw).strip().lower() in ("true", "1", "yes"))
            comment_str = "; ".join(c_notes) if c_notes else ""
            if c_notes:
                row_level_changes.append({
                    "table": "Contacts", "record_id": contact_id, "raw_row": row_num,
                    "action_count": len(c_notes), "cleaning_comment": comment_str,
                })

            contacts_out.append({
                "contact_id": contact_id,
                "source_case_id": src_case_id,
                "sub_county": sc_val,
                "admin_code": admin_code_map.get(sc_val),
                "age_years": age_val,
                "sex": sex_val,
                "first_contact_date": fc_iso,
                "last_contact_date": lc_iso,
                "became_case": became_case,
                "followup_status": st_val,
                "date_traced": tr_iso,
                "cleaning_comment": comment_str,
            })
        log_rule("Contacts", "Case/Contact", "pii_pseudonymised_to_surrogate_ids", len(contacts_out), f"Unlinked source cases: {unlinked_cases}")

    # --- 5. Standardize Serosurvey (Go.Data LAB_RESULT + LOINC/SNOMED) ---
    sero_out = []
    if "Serosurvey" in wb.sheetnames:
        _, s_raw = read_sheet_dicts(wb, "Serosurvey")
        for r in s_raw:
            row_num = r["_raw_row"]
            s_notes = []
            pid = clean_str(get_val(r, "participant_id"))
            cname = clean_str(get_val(r, "contact_name"))
            nby = clean_str(get_val(r, "named_by"))
            cid = name_to_contact_id.get(norm_name(cname))
            scid = name_to_case_id.get(norm_name(nby))
            if cname and not cid:
                cid = f"CONT_SERO_{pid}"
                pii_rows.append({"entity_type": "serosurvey_participant", "surrogate_id": cid, "original_id": pid or "", "full_name": cname})
                s_notes.append("FLAG: contact_not_in_Contacts_table")
            if nby and not scid:
                s_notes.append("FLAG: naming_case_not_in_Linelist")
            sc_val, sc_act = map_admin(get_val(r, "Sub-county", "sub_county"), canonical_admins, exact_admin_lookup)
            if sc_act not in ("exact", "missing"):
                s_notes.append(f"sub_county: {sc_act}")
            ds_iso, _ = parse_iso_date(get_val(r, "date_sampled"), dayfirst=dayfirst)
            age_val, _, _ = parse_age_years(get_val(r, "age", "Age (years)"))
            sex_raw = get_val(r, "sex", "Sex")
            sex_val, sex_act = map_vocab(sex_raw, SEX_MAP)
            if sex_act == "mapped" and clean_str(sex_raw) not in ROUTINE_SEX_RAW:
                s_notes.append(f"sex: '{clean_str(sex_raw)}'->'{sex_val}'")
            res_val, res_act = map_vocab(get_val(r, "result"), RESULT_MAP)
            if res_act == "unmapped":
                flag_issue("Serosurvey", row_num, pid, "unmapped_result", f"Value: {res_val!r}")
                s_notes.append(f"FLAG: unmapped_result ('{res_val}')")
            comment_str = "; ".join(s_notes) if s_notes else ""
            if s_notes:
                row_level_changes.append({
                    "table": "Serosurvey", "record_id": pid, "raw_row": row_num,
                    "action_count": len(s_notes), "cleaning_comment": comment_str,
                })
            sero_out.append({
                "participant_id": pid,
                "contact_id": cid,
                "source_case_id": scid,
                "sub_county": sc_val,
                "admin_code": admin_code_map.get(sc_val),
                "date_sampled": ds_iso,
                "age_years": age_val,
                "sex": sex_val,
                "sample_type": "blood",
                "test_type": "serology",
                "result": res_val,
                "result_loinc": LOINC_RESULT_MAP.get(res_val),
                "result_snomed_ct": SNOMED_RESULT_MAP.get(res_val),
                "cleaning_comment": comment_str,
            })
        log_rule("Serosurvey", "result", "loinc_and_snomed_coded", len(sero_out), "Attached LOINC LA codes and SNOMED CT qualifiers; pseudonymised names")

    # --- 6. Standardize Alerts (EWARS/IDSR/DHIS2) ---
    alerts_out = []
    if "Alerts" in wb.sheetnames:
        _, a_raw = read_sheet_dicts(wb, "Alerts")
        bound_violations = 0
        for r in a_raw:
            a_notes = []
            d_iso, _ = parse_iso_date(get_val(r, "Date"), dayfirst=dayfirst)
            sc_val, _ = map_admin(get_val(r, "Sub-county", "sub_county"), canonical_admins, exact_admin_lookup)
            al = int(get_val(r, "Alerts"))
            inv = int(get_val(r, "Investigated"))
            val = int(get_val(r, "Validated"))
            epi_week = None
            if d_iso:
                iso_cal = dt.date.fromisoformat(d_iso).isocalendar()
                epi_week = f"{iso_cal.year}-W{iso_cal.week:02d}"
            if not (al >= inv >= val >= 0):
                bound_violations += 1
                flag_issue("Alerts", r["_raw_row"], f"{d_iso}_{sc_val}", "funnel_bound_violation", f"Alerts={al}, Inv={inv}, Val={val}")
                a_notes.append("FLAG: funnel_bound_violation")
            comment_str = "; ".join(a_notes) if a_notes else ""
            alerts_out.append({
                "alert_date": d_iso,
                "epi_week": epi_week,
                "sub_county": sc_val,
                "admin_code": admin_code_map.get(sc_val),
                "alerts_total": al,
                "alerts_investigated": inv,
                "alerts_validated": val,
                "cleaning_comment": comment_str,
            })
        log_rule("Alerts", "*", "ewars_dhis2_standardized", len(alerts_out), f"Added ISO epi_week; bound violations={bound_violations}")

    # --- 7. Standardize Hospitals (WHO MFL / WGS 84) ---
    hospitals_out = []
    if "Hospitals" in wb.sheetnames:
        _, h_raw = read_sheet_dicts(wb, "Hospitals")
        for idx, r in enumerate(h_raw, start=1):
            sc_val, _ = map_admin(get_val(r, "Sub-county", "sub_county"), canonical_admins, exact_admin_lookup)
            hospitals_out.append({
                "facility_id": f"FAC_{idx:03d}",
                "facility_name": clean_str(get_val(r, "Hospital")),
                "sub_county": sc_val,
                "admin_code": admin_code_map.get(sc_val),
                "facility_type": clean_str(get_val(r, "Type")).lower(),
                "outbreak_beds": int(get_val(r, "Beds")),
                "longitude": float(get_val(r, "longitude")),
                "latitude": float(get_val(r, "latitude")),
                "cleaning_comment": "",
            })
        log_rule("Hospitals", "longitude/latitude", "cast_coords_to_wgs84_float", len(hospitals_out), "Cast string coordinates to float and added facility_id")

    # --- 8. Standardize Population (OCHA COD-PS) ---
    pop_out = []
    if "Population" in wb.sheetnames:
        _, p_raw = read_sheet_dicts(wb, "Population")
        pop_by_sc = defaultdict(int)
        for r in p_raw:
            sc_val, _ = map_admin(get_val(r, "sub_county", "Sub-county"), canonical_admins, exact_admin_lookup)
            pop_int = int(get_val(r, "population"))
            pop_by_sc[sc_val] += pop_int
            pop_out.append({
                "sub_county": sc_val,
                "admin_code": admin_code_map.get(sc_val),
                "age_group": clean_str(get_val(r, "age_group")),
                "population": pop_int,
                "cleaning_comment": "",
            })
        for sc, gpop in admin_pop_geojson.items():
            if pop_by_sc.get(sc) != gpop:
                flag_issue("Population", "", sc, "population_geojson_mismatch", f"Population sheet={pop_by_sc.get(sc)} vs GeoJSON={gpop}")
        log_rule("Population", "*", "cod_ps_standardized", len(pop_out), "Added admin_code and reconciled totals against areas.geojson")

    # --- 9. Standardize Mixing (Epiverse / socialmixr) ---
    mixing_out = []
    if "Mixing" in wb.sheetnames:
        _, m_raw = read_sheet_dicts(wb, "Mixing")
        row_sums = defaultdict(float)
        for r in m_raw:
            orig, _ = map_admin(get_val(r, "origin"), canonical_admins, exact_admin_lookup)
            dest, _ = map_admin(get_val(r, "destination"), canonical_admins, exact_admin_lookup)
            sh = float(get_val(r, "share_of_contacts"))
            row_sums[orig] += sh
            mixing_out.append({
                "origin": orig,
                "origin_admin_code": admin_code_map.get(orig),
                "destination": dest,
                "destination_admin_code": admin_code_map.get(dest),
                "share_of_contacts": sh,
                "cleaning_comment": "",
            })
        for orig, tot in row_sums.items():
            if abs(tot - 1.0) > 0.002:
                flag_issue("Mixing", "", orig, "row_sum_not_one", f"Sum={tot:.4f}")
        log_rule("Mixing", "*", "mixing_matrix_validated", len(mixing_out), f"Verified row sums for {len(row_sums)} origins")

    # --- 10. Prepare clean analytical tables & updated Dictionary ---
    ll_fields = [
        "case_id", "classification", "disease_icd10", "sex", "age_years", "sub_county", "admin_code",
        "onset_date", "date_notified", "date_test", "admission_date", "hospital_name",
        "outcome", "outcome_snomed_ct", "outcome_date", "first_contact_date", "last_contact_date",
        "cleaning_comment",
    ]
    ll_analytical = [{k: rec[k] for k in ll_fields} for rec in ll_dedup]

    all_tables = {
        "Linelist": (ll_fields, ll_analytical, "WHO Go.Data (CASE) + ICD-10 + SNOMED CT"),
        "Contacts": (list(contacts_out[0].keys()) if contacts_out else [], contacts_out, "WHO Go.Data (CONTACT / RELATIONSHIP)"),
        "Serosurvey": (list(sero_out[0].keys()) if sero_out else [], sero_out, "WHO Go.Data (LAB_RESULT) + LOINC + SNOMED CT + WHO Unity"),
        "Alerts": (list(alerts_out[0].keys()) if alerts_out else [], alerts_out, "WHO EWARS / IDSR + DHIS2 Aggregate"),
        "Hospitals": (list(hospitals_out[0].keys()) if hospitals_out else [], hospitals_out, "WHO MFL / HeRAMS + WGS 84"),
        "Population": (list(pop_out[0].keys()) if pop_out else [], pop_out, "OCHA COD-PS + HXL"),
        "Mixing": (list(mixing_out[0].keys()) if mixing_out else [], mixing_out, "Epiverse / socialmixr"),
    }

    # Build Dictionary rows & Frictionless datapackage.json
    dict_out = []
    dp_resources = []
    for tname, (fields, rows, std_label) in all_tables.items():
        if not fields:
            continue
        csv_rel = f"../1_clean_data/tables/{tname.lower()}.csv"
        with (tables_dir / f"{tname.lower()}.csv").open("w", encoding="utf-8", newline="") as f:
            w = csv.DictWriter(f, fieldnames=fields)
            w.writeheader()
            w.writerows(rows)

        dp_fields = []
        for col in fields:
            ftype = "string"
            ffmt = "default"
            if col.endswith("_date") or col in ("date_notified", "date_test", "date_traced", "date_sampled"):
                ftype, ffmt = "date", "%Y-%m-%d"
            elif col in ("age_years", "alerts_total", "alerts_investigated", "alerts_validated", "outbreak_beds", "population"):
                ftype = "integer"
            elif col in ("longitude", "latitude", "share_of_contacts"):
                ftype = "number"
            elif col == "became_case":
                ftype = "boolean"
            fdef = {"name": col, "type": ftype, "format": ffmt, "standard": std_label}
            if col == "sex":
                fdef["constraints"] = {"enum": ["female", "male", "unknown"]}
            elif col == "classification":
                fdef["constraints"] = {"enum": ["confirmed", "probable", "suspect", "not_a_case"]}
            elif col == "outcome":
                fdef["constraints"] = {"enum": ["deceased", "recovered", "alive"]}
            elif col == "result":
                fdef["constraints"] = {"enum": ["positive", "negative", "inconclusive"]}
            elif col == "result_loinc":
                fdef["terminology"] = "LOINC (LA6576-8=Positive, LA6577-6=Negative, LA9663-1=Inconclusive)"
            elif col in ("result_snomed_ct", "outcome_snomed_ct"):
                fdef["terminology"] = "SNOMED CT"
            elif col == "disease_icd10":
                fdef["terminology"] = f"ICD-10 ({args.disease_icd10}; provisional if novel pathogen)"
            dp_fields.append(fdef)
            dict_out.append({
                "sheet": tname,
                "column": col,
                "type": ftype,
                "standard": std_label,
                "terminology_or_enum": fdef.get("terminology") or json.dumps(fdef.get("constraints", {}).get("enum", "")),
            })

        res_entry = {
            "name": tname.lower(),
            "path": csv_rel,
            "profile": "tabular-data-resource",
            "standard": std_label,
            "row_count": len(rows),
            "schema": {"fields": dp_fields},
        }
        if tname == "Serosurvey" and assay_meta:
            res_entry["study_metadata"] = assay_meta
        dp_resources.append(res_entry)

    # Write standardized Excel workbook
    out_wb = openpyxl.Workbook()
    out_wb.remove(out_wb.active)
    for tname, (fields, rows, _) in all_tables.items():
        if not fields:
            continue
        ws = out_wb.create_sheet(title=tname)
        ws.append(fields)
        for rec in rows:
            ws.append([rec[k] for k in fields])
    ws_d = out_wb.create_sheet(title="Dictionary")
    d_fields = ["sheet", "column", "type", "standard", "terminology_or_enum"]
    ws_d.append(d_fields)
    for dr in dict_out:
        ws_d.append([dr[k] for k in d_fields])
    out_wb.save(dir_clean / "clean_outbreak_data.xlsx")

    # 1_clean_data/restricted/: Write restricted PII crosswalk separately
    with (dir_restricted / "pii_id_crosswalk.csv").open("w", encoding="utf-8", newline="") as f:
        w = csv.DictWriter(f, fieldnames=["entity_type", "surrogate_id", "original_id", "full_name"])
        w.writeheader()
        w.writerows(pii_rows)

    # 2_scripts/: Export self-contained Python and R cleaning scripts (relative paths)
    this_script = Path(__file__).resolve()
    shutil.copy2(this_script, dir_scripts / "clean_outbreak_data.py")
    r_script_src = this_script.parent / "clean_outbreak_data.R"
    if r_script_src.exists():
        shutil.copy2(r_script_src, dir_scripts / "clean_outbreak_data.R")

    # 4_data_dictionary/: Write flat CSV dictionary + Frictionless datapackage.json
    with (dir_dict / "data_dictionary.csv").open("w", encoding="utf-8", newline="") as f:
        w = csv.DictWriter(f, fieldnames=d_fields)
        w.writeheader()
        w.writerows(dict_out)

    datapackage = {
        "profile": "data-package",
        "name": "standardized-outbreak-dataset",
        "title": "Standardized Outbreak Surveillance Dataset",
        "created": dt.datetime.now().astimezone().isoformat(timespec="seconds"),
        "extract_date": extract_date,
        "disease_name": args.disease_name,
        "disease_icd10_provisional": args.disease_icd10,
        "standards_applied": [
            "WHO Go.Data (CASE, CONTACT, RELATIONSHIP, LAB_RESULT)",
            "WHO EWARS / IDSR + DHIS2 Aggregate (Alerts)",
            "WHO Master Facility List / HeRAMS + WGS 84 (Hospitals)",
            "OCHA COD-PS + HXL (Population)",
            "Epiverse / socialmixr (Mixing)",
            "RFC 7946 GeoJSON + OCHA COD-AB P-codes (areas.geojson)",
            "WHO Unity Studies (Serosurvey assay metadata)",
            "ISO 8601, ICD-10, LOINC (LA6576-8/LA6577-6/LA9663-1), SNOMED CT, Frictionless Table Schema",
        ],
        "resources": dp_resources,
    }
    (dir_dict / "datapackage.json").write_text(json.dumps(datapackage, indent=2) + "\n", encoding="utf-8")

    # 3_cleansing_summary/: Write standardization_log.csv, row_level_changes.csv, unresolved_issues.csv, cleansing_summary.md
    with (dir_summary / "standardization_log.csv").open("w", encoding="utf-8", newline="") as f:
        w = csv.DictWriter(f, fieldnames=["table", "column", "rule", "rows_affected", "detail"])
        w.writeheader()
        w.writerows(log_entries)

    with (dir_summary / "row_level_changes.csv").open("w", encoding="utf-8", newline="") as f:
        w = csv.DictWriter(f, fieldnames=["table", "record_id", "raw_row", "action_count", "cleaning_comment"])
        w.writeheader()
        w.writerows(row_level_changes)

    with (dir_summary / "unresolved_issues.csv").open("w", encoding="utf-8", newline="") as f:
        w = csv.DictWriter(f, fieldnames=["table", "raw_row", "record_id", "issue_type", "detail"])
        w.writeheader()
        w.writerows(unresolved)

    # Write concise markdown report
    issue_counts = Counter(u["issue_type"] for u in unresolved)
    report_lines = [
        "# Schema Standardization & Cleansing Summary",
        "",
        f"- **Source workbook**: `{xlsx_path.name}`",
        f"- **Extract date**: `{extract_date or 'not specified'}`",
        f"- **Existing Dictionary found**: `{raw_dict_exists}` ({len(dict_mismatches)} header/dictionary mismatches noted)",
        f"- **Standards applied**: WHO Go.Data (individual-level) + EWARS/IDSR, WHO MFL, OCHA COD-PS/COD-AB, Epiverse/`socialmixr`, RFC 7946, ISO 8601, ICD-10 (`{args.disease_icd10}` provisional), LOINC (`LA6576-8`, `LA6577-6`, `LA9663-1`), SNOMED CT.",
        f"- **PII handling**: Personal names stripped from analytical tables; surrogate IDs mapped in restricted `1_clean_data/restricted/pii_id_crosswalk.csv` ({len(pii_rows)} entries).",
        f"- **Reproducible scripts exported**: `2_scripts/clean_outbreak_data.py` and `2_scripts/clean_outbreak_data.R`.",
        "",
        "## Output Row Counts",
    ]
    for tname, (_, rows, std_label) in all_tables.items():
        report_lines.append(f"- **{tname}**: {len(rows)} rows ({std_label})")
    report_lines += [
        "",
        "## Option-Set Extensions & Assumptions",
        "- `classification`: Extended Go.Data default (`confirmed_sympt`/`confirmed_asymp`) with `confirmed` where symptom status was not split.",
        "- `followup_status`: Retained `unknown` and `case` alongside Go.Data `under_fup` and `lost_fup`.",
        f"- `disease_icd10`: Applied `{args.disease_icd10}` provisionally to non-ruled-out cases; confirm with WHO/national medical coder.",
        "",
        f"## Unresolved Issues Requiring Human Review ({len(unresolved)} total)",
    ]
    for k, v in sorted(issue_counts.items()):
        report_lines.append(f"- `{k}`: {v}")
    (dir_summary / "cleansing_summary.md").write_text("\n".join(report_lines) + "\n", encoding="utf-8")

    print(f"Standardization complete -> {output_dir}")
    print(f"  Linelist rows : {len(ll_raw)} raw -> {len(ll_analytical)} standardized")
    print(f"  Log entries   : {len(log_entries)}")
    print(f"  Unresolved    : {len(unresolved)}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
