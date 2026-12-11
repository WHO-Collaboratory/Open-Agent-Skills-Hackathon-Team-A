"""geolocation-validation: check place names and coordinates against a boundary file.

Usage (from the project root):
    python .agents/skills/geolocation-validation/scripts/validate_geolocation.py \
        --input <workbook.xlsx> --config <geolocation_config.yaml> [--out-root DIR]

What it does (all driven by the confirmed config; nothing about one dataset is built in):
  B   boundary file: rings closed, coordinates inside WGS84, reported area vs
      area computed from the polygon, reported population vs a population table,
      legacy `crs` member. Flags only; the boundary file is never edited.
  N   place-name columns: values are standardised to the boundary names.
        exact after normalising case/spaces/accents/punctuation -> fixed, HIGH
        listed in the confirmed `aliases`                          -> fixed, HIGH
        one fuzzy candidate clearly ahead of the others            -> fixed, MEDIUM
        anything else (unknown, ambiguous, placeholder)            -> flagged
  P   point coordinates: text cast to numbers, lat/lon swapped only when the
      swap is certain (|lat| > 90 and |lon| <= 90), WGS84 bounds, and
      point-in-polygon against the row's area column (with swap / sign-flip
      diagnostics). Mismatches are flagged, never moved.

Never edits the input. Each run writes a new folder
<out root>/geolocation-validation/<yyyyMMdd_HHmmss>/ with the cleaned workbook
(row_id column added if missing, changed cells highlighted), changes.csv in the
pipeline's shared format, boundary_checks.csv, geolocation_report.md,
the config copy and run_command.txt.
"""
import argparse
import csv
import datetime as dt
import hashlib
import json
import math
import re
import shutil
import sys
import unicodedata
from collections import Counter, defaultdict
from pathlib import Path

import openpyxl
import yaml
from openpyxl.styles import PatternFill

try:
    from rapidfuzz import fuzz

    def ratio(a, b):
        return fuzz.ratio(a, b)
except ImportError:  # pragma: no cover
    from difflib import SequenceMatcher

    def ratio(a, b):
        return 100 * SequenceMatcher(None, a, b).ratio()

SKILL = "geolocation-validation"
FILL = {"fixed": PatternFill("solid", fgColor="FFFFEB9C"), "flagged": PatternFill("solid", fgColor="FFF8CBAD")}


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


def norm(s):
    s = unicodedata.normalize("NFKD", str(s)).encode("ascii", "ignore").decode().lower()
    return re.sub(r"[^a-z0-9]+", "", s)


def adjacent_swap(a, b):
    """True when b is a with two neighbouring letters exchanged."""
    if len(a) != len(b):
        return False
    d = [i for i in range(len(a)) if a[i] != b[i]]
    return len(d) == 2 and d[1] == d[0] + 1 and a[d[0]] == b[d[1]] and a[d[1]] == b[d[0]]


def header(ws):
    return {str(c.value).strip() if c.value is not None else "": c.column for c in ws[1]}


def num(v):
    if isinstance(v, bool):
        return None
    if isinstance(v, (int, float)):
        return float(v)
    if isinstance(v, str):
        try:
            return float(v.strip().replace(",", "."))
        except ValueError:
            return None
    return None


def in_ring(x, y, ring):
    inside, j = False, len(ring) - 1
    for i in range(len(ring)):
        xi, yi = ring[i][0], ring[i][1]
        xj, yj = ring[j][0], ring[j][1]
        if (yi > y) != (yj > y) and x < (xj - xi) * (y - yi) / (yj - yi) + xi:
            inside = not inside
        j = i
    return inside


def polygons(geom):
    if geom["type"] == "Polygon":
        return [geom["coordinates"]]
    if geom["type"] == "MultiPolygon":
        return geom["coordinates"]
    return []


def in_geom(x, y, geom):
    return any(in_ring(x, y, p[0]) and not any(in_ring(x, y, h) for h in p[1:]) for p in polygons(geom))


def ring_km2(ring):
    a = sum(ring[i][0] * ring[i + 1][1] - ring[i + 1][0] * ring[i][1] for i in range(len(ring) - 1))
    lat = sum(p[1] for p in ring[:-1]) / max(1, len(ring) - 1)
    return abs(a) * 0.5 * 110.574 * 111.320 * math.cos(math.radians(lat))


def geom_km2(geom):
    return sum(ring_km2(p[0]) - sum(ring_km2(h) for h in p[1:]) for p in polygons(geom))


# ------------------------------------------------------------------ inputs
ap = argparse.ArgumentParser(description=SKILL)
ap.add_argument("--input", required=True)
ap.add_argument("--config", required=True)
ap.add_argument("--out-root")
args = ap.parse_args()

src = Path(args.input)
cfg = yaml.safe_load(open(args.config))
if not cfg.get("confirmed_by_user"):
    sys.exit("STOP: the geolocation config has not been confirmed by the user (confirmed_by_user: false).")
OUT_ROOT = Path(args.out_root) if args.out_root else default_out_root(src)
manifest_p = OUT_ROOT / "input-validation" / "manifest.json"
manifest = json.load(open(manifest_p)) if manifest_p.exists() else {}
AUDIT = bool(cfg.get("audit_only"))
bpath = Path(cfg["boundaries"]["file"])
if not bpath.is_absolute() and not bpath.exists():
    bpath = Path(args.config).parent / bpath
NAME_PROP = cfg["boundaries"]["name_property"]
AREA_PROP = cfg["boundaries"].get("area_property")
POP_PROP = cfg["boundaries"].get("population_property")
AREA_TOL = float(cfg["boundaries"].get("area_tolerance_km2", 5))
NAME_COLS = {t: list(cs) for t, cs in (cfg.get("place_name_columns") or {}).items()}
ALIASES = {norm(k): v for k, v in (cfg.get("aliases") or {}).items()}
FUZZY_MIN = float(cfg.get("fuzzy_min_ratio", 85))
FUZZY_MARGIN = float(cfg.get("fuzzy_margin", 10))
POINTS = cfg.get("points") or []
POP = cfg.get("population_table")

gj = json.load(open(bpath))
features = gj.get("features", [])
if not features:
    sys.exit(f"STOP: no features in {bpath}.")
canon = {}
for f in features:
    n = (f.get("properties") or {}).get(NAME_PROP)
    if n is None:
        sys.exit(f"STOP: a feature has no '{NAME_PROP}' property.")
    canon[norm(n)] = str(n)
for k, v in ALIASES.items():
    if v not in canon.values():
        sys.exit(f"STOP: alias target '{v}' is not a boundary name.")

hash_before, bhash = sha(src), sha(bpath)
wb = openpyxl.load_workbook(src)  # never saved back to src
for t in list(NAME_COLS) + [p["table"] for p in POINTS] + ([POP["table"]] if POP else []):
    if t not in wb.sheetnames:
        sys.exit(f"STOP: sheet {t} not found in {src}.")

now = dt.datetime.now().astimezone()
cleaned_at = now.isoformat(timespec="seconds")
changes, counts, states = [], Counter(), {}  # states[(sheet,row,col)] = fixed|flagged


def row_id(ws, h, r):
    return ws.cell(r, h["row_id"]).value if "row_id" in h else f"{ws.title}:{r}"


def log(rid, t, c, old, new, action, rule, conf, expl):
    changes.append({"row_id": rid, "table": t, "column": c, "old_value": "" if old is None else str(old),
                    "new_value": "" if new is None else str(new), "action": action, "rule": rule, "skill": SKILL,
                    "confidence": conf, "explanation": expl, "cleaned_at": cleaned_at})


def mark(t, r, c, st):
    if states.get((t, r, c)) != "fixed":
        states[(t, r, c)] = st


# ------------------------------------------------------- N place names
def resolve(raw):
    """Return (canonical|None, rule, confidence, note)."""
    k = norm(raw)
    if not k:
        return None, "UNKNOWN_PLACE_NAME", "", "no letters or digits"
    if k in canon:
        return canon[k], "GEO_NAME_FORMAT", "HIGH", "same name after normalising case, spaces and punctuation"
    if k in ALIASES:
        return ALIASES[k], "GEO_NAME_ALIAS", "HIGH", "listed in the confirmed aliases"
    swaps = [c for c in canon if adjacent_swap(k, c)]
    if len(swaps) == 1:
        return canon[swaps[0]], "GEO_NAME_FUZZY", "MEDIUM", "two adjacent letters swapped"
    scored = sorted(((ratio(k, c), c) for c in canon), reverse=True)
    best = scored[0]
    second = scored[1][0] if len(scored) > 1 else 0
    if best[0] >= FUZZY_MIN and best[0] - second >= FUZZY_MARGIN:
        return canon[best[1]], "GEO_NAME_FUZZY", "MEDIUM", f"closest boundary name (similarity {best[0]:.0f}, next {second:.0f})"
    if best[0] >= FUZZY_MIN:
        return None, "AMBIGUOUS_PLACE_NAME", "", f"two boundary names are equally close ({best[0]:.0f} vs {second:.0f})"
    return None, "UNKNOWN_PLACE_NAME", "", f"no boundary name is close enough (best similarity {best[0]:.0f})"


variants = defaultdict(Counter)  # (rule, canonical|None) -> Counter(raw)
std_value = {}  # (table, row, col) -> standardised name for later point checks
for t, cols in NAME_COLS.items():
    ws, h = wb[t], header(wb[t])
    for c in cols:
        if c not in h:
            sys.exit(f"STOP: column {t}.{c} not found.")
        memo = {}
        for r in range(2, ws.max_row + 1):
            cell = ws.cell(r, h[c])
            v = cell.value
            if v is None or (isinstance(v, str) and not v.strip()):
                continue
            sv = str(v)
            if sv in canon.values():
                std_value[(t, r, c)] = sv
                continue
            res = memo.setdefault(sv, resolve(sv))
            new, rule, conf, note = res
            variants[(rule, new)][sv] += 1
            rid = row_id(ws, h, r)
            if new:
                counts[f"{rule} ({conf})"] += 1
                std_value[(t, r, c)] = new
                expl = f"'{sv}' is not a boundary name; standardised to '{new}' ({note})."
                if AUDIT:
                    mark(t, r, c, "flagged")
                    log(rid, t, c, sv, f"(proposed) {new}", "flagged", rule, conf, expl)
                else:
                    cell.value = new
                    mark(t, r, c, "fixed")
                    log(rid, t, c, sv, new, "fixed", rule, conf, expl)
            else:
                counts[rule] += 1
                mark(t, r, c, "flagged")
                log(rid, t, c, sv, "", "flagged", rule, "", f"'{sv}' left unchanged: {note}. Confirm with the data owner or add an alias.")

# ------------------------------------------------------- B boundary file
pop_by_area = {}
if POP:
    ws, h = wb[POP["table"]], header(wb[POP["table"]])
    ac, vc = POP["area_column"], POP["value_column"]
    for c in (ac, vc):
        if c not in h:
            sys.exit(f"STOP: column {POP['table']}.{c} not found.")
    for r in range(2, ws.max_row + 1):
        a = std_value.get((POP["table"], r, ac)) or ws.cell(r, h[ac]).value
        v = num(ws.cell(r, h[vc]).value)
        if a is not None and v is not None:
            key = canon.get(norm(a), str(a))
            pop_by_area[key] = pop_by_area.get(key, 0) + v

bchecks = []
if "crs" in gj:
    log(bpath.name, "boundaries", "crs", "present", "", "flagged", "LEGACY_CRS", "",
        "Top-level 'crs' member is deprecated in RFC 7946 (GeoJSON is WGS84 lon/lat). Informational.")
for f in features:
    p, g = f.get("properties") or {}, f.get("geometry") or {}
    name = str(p.get(NAME_PROP))
    polys = polygons(g)
    closed = all(r[0][:2] == r[-1][:2] for poly in polys for r in poly)
    in_bounds = all(abs(pt[0]) <= 180 and abs(pt[1]) <= 90 for poly in polys for r in poly for pt in r)
    calc = round(geom_km2(g), 2) if polys else None
    rep = p.get(AREA_PROP) if AREA_PROP else None
    pg = p.get(POP_PROP) if POP_PROP else None
    ps = pop_by_area.get(name) if POP else None
    row = {"area": name, "geometry_type": g.get("type"), "parts": len(polys), "rings_closed": closed,
           "coords_in_wgs84": in_bounds, "area_reported_km2": rep, "area_computed_km2": calc,
           "population_boundary": pg, "population_table": ps, "status": "ok"}
    probs = []
    if not polys:
        probs.append(("UNSUPPORTED_GEOMETRY", f"geometry type {g.get('type')} is not a polygon"))
    if not closed:
        probs.append(("OPEN_RING", "a polygon ring is not closed"))
    if not in_bounds:
        probs.append(("BOUNDARY_OUT_OF_WGS84", "a vertex lies outside lon ±180 / lat ±90"))
    if rep is not None and calc is not None and abs(calc - float(rep)) > AREA_TOL:
        probs.append(("AREA_MISMATCH", f"reported {rep} km² vs computed {calc} km² (tolerance {AREA_TOL})"))
    if pg is not None and ps is not None and round(float(pg)) != round(ps):
        probs.append(("POPULATION_MISMATCH", f"boundary file {pg:.0f} vs population table {ps:.0f}"))
    if POP and ps is None:
        probs.append(("POPULATION_MISSING", "no rows for this area in the population table"))
    for rule, why in probs:
        counts[f"B {rule}"] += 1
        log(name, "boundaries", NAME_PROP, "", "", "flagged", rule, "", f"{name}: {why}.")
    row["status"] = "; ".join(r for r, _ in probs) or "ok"
    bchecks.append(row)
if POP:
    for a in pop_by_area:
        if a not in canon.values():
            counts["B POPULATION_AREA_NOT_IN_BOUNDARIES"] += 1
            log(a, POP["table"], POP["area_column"], a, "", "flagged", "POPULATION_AREA_NOT_IN_BOUNDARIES", "",
                f"'{a}' has population rows but no boundary.")


# ------------------------------------------------------------- P points
def areas_at(x, y):
    return [str(f["properties"][NAME_PROP]) for f in features if in_geom(x, y, f.get("geometry") or {})]


point_stats = []
for P in POINTS:
    t = P["table"]
    ws, h = wb[t], header(wb[t])
    lonc, latc, ac = P["lon"], P["lat"], P.get("area")
    for c in [lonc, latc] + ([ac] if ac else []):
        if c not in h:
            sys.exit(f"STOP: column {t}.{c} not found.")
    st = Counter()
    for r in range(2, ws.max_row + 1):
        lc, tc = ws.cell(r, h[lonc]), ws.cell(r, h[latc])
        if all(ws.cell(r, ci).value in (None, "") for ci in h.values()):
            continue
        st["rows"] += 1
        rid = row_id(ws, h, r)
        lon, lat = num(lc.value), num(tc.value)
        if lon is None or lat is None:
            st["unreadable"] += 1
            counts["P UNREADABLE_COORDINATES"] += 1
            for c in (lonc, latc):
                mark(t, r, c, "flagged")
            log(rid, t, f"{lonc}, {latc}", f"{lonc}={lc.value}; {latc}={tc.value}", "", "flagged", "UNREADABLE_COORDINATES", "",
                "Missing or non-numeric coordinate; left unchanged.")
            continue
        new_lon, new_lat = lon, lat
        if abs(lat) > 90 and abs(lon) <= 90 and abs(lat) <= 180:
            new_lon, new_lat = lat, lon
            st["swapped"] += 1
            counts["P GEO_LATLON_SWAP (HIGH)"] += 1
            expl = f"{latc} {lat} is outside ±90 while {lonc} {lon} is a valid latitude; the two were swapped."
            if AUDIT:
                log(rid, t, f"{lonc}, {latc}", f"{lonc}={lon}; {latc}={lat}", f"(proposed) {lonc}={new_lon}; {latc}={new_lat}",
                    "flagged", "GEO_LATLON_SWAP", "HIGH", expl)
                new_lon, new_lat = lon, lat
            else:
                log(rid, t, f"{lonc}, {latc}", f"{lonc}={lon}; {latc}={lat}", f"{lonc}={new_lon}; {latc}={new_lat}",
                    "fixed", "GEO_LATLON_SWAP", "HIGH", expl)
                for c in (lonc, latc):
                    mark(t, r, c, "fixed")
        for cell, c, val in ((lc, lonc, new_lon), (tc, latc, new_lat)):
            raw = cell.value
            if isinstance(raw, str):
                st["cast"] += 1
                counts["P GEO_TEXT_TO_NUMBER"] += 1
                expl = "Coordinate stored as text; converted to a number."
                if AUDIT:
                    log(rid, t, c, f"'{raw}' (text)", f"(proposed) {val}", "flagged", "GEO_TEXT_TO_NUMBER", "HIGH", expl)
                else:
                    mark(t, r, c, "fixed")
                    log(rid, t, c, f"'{raw}' (text)", val, "fixed", "GEO_TEXT_TO_NUMBER", "HIGH", expl)
            if not AUDIT and raw != val:
                cell.value = val
        lon, lat = new_lon, new_lat
        if abs(lon) > 180 or abs(lat) > 90:
            st["out_of_bounds"] += 1
            counts["P OUT_OF_WGS84_BOUNDS"] += 1
            for c in (lonc, latc):
                mark(t, r, c, "flagged")
            log(rid, t, f"{lonc}, {latc}", f"{lonc}={lon}; {latc}={lat}", "", "flagged", "OUT_OF_WGS84_BOUNDS", "",
                "Coordinates outside lon ±180 / lat ±90.")
            continue
        found = areas_at(lon, lat)
        if not ac:
            if not found:
                st["outside_all"] += 1
                counts["P POINT_OUTSIDE_ALL_AREAS"] += 1
                for c in (lonc, latc):
                    mark(t, r, c, "flagged")
                log(rid, t, f"{lonc}, {latc}", f"{lonc}={lon}; {latc}={lat}", "", "flagged", "POINT_OUTSIDE_ALL_AREAS", "",
                    "Point is outside every boundary.")
            continue
        claimed = std_value.get((t, r, ac)) or ws.cell(r, h[ac]).value
        claimed = canon.get(norm(claimed), claimed) if claimed is not None else None
        if claimed in found:
            st["matched"] += 1
            continue
        st["mismatch"] += 1
        hints = []
        for label, (x, y) in (("swapped lon/lat", (lat, lon)), ("longitude sign flipped", (-lon, lat)),
                              ("latitude sign flipped", (lon, -lat))):
            if abs(x) <= 180 and abs(y) <= 90 and claimed in areas_at(x, y):
                hints.append(label)
        rule = "POINT_OUTSIDE_CLAIMED_AREA" if found else "POINT_OUTSIDE_ALL_AREAS"
        counts[f"P {rule}"] += 1
        for c in (lonc, latc, ac):
            mark(t, r, c, "flagged")
        expl = (f"Point falls in {', '.join(found) if found else 'no boundary'}, but {ac} says '{claimed}'."
                + (f" It would match with {' or '.join(hints)}; check the source." if hints else "")
                + " Not moved: either the coordinates or the area name may be wrong.")
        log(rid, t, f"{lonc}, {latc}, {ac}", f"{lonc}={lon}; {latc}={lat}; {ac}={claimed}", "", "flagged", rule, "", expl)
    point_stats.append((t, dict(st)))

# ------------------------------------------------------------------ write
stamp = now.strftime("%Y%m%d_%H%M%S")
run_dir = OUT_ROOT / SKILL / stamp
run_dir.mkdir(parents=True, exist_ok=False)
out_file = run_dir / src.name
for (t, r, c), st in states.items():
    if st in FILL:
        wb[t].cell(r, header(wb[t])[c]).fill = FILL[st]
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
with open(run_dir / "changes.csv", "w", newline="") as fh:
    wr = csv.DictWriter(fh, fieldnames=cols)
    wr.writeheader()
    wr.writerows(changes)
with open(run_dir / "boundary_checks.csv", "w", newline="") as fh:
    wr = csv.DictWriter(fh, fieldnames=list(bchecks[0].keys()))
    wr.writeheader()
    wr.writerows(bchecks)
shutil.copyfile(args.config, run_dir / "geolocation_config.yaml")
(run_dir / "run_command.txt").write_text("python " + " ".join(sys.argv) + "\n")

# -------------------------------------------------------------- verification
wb2 = openpyxl.load_workbook(out_file, read_only=True)
ver = []
for t, cs in NAME_COLS.items():
    ws = wb2[t]
    hdr = [str(c.value).strip() if c.value is not None else "" for c in next(ws.iter_rows(max_row=1))]
    for c in cs:
        i = hdr.index(c)
        vals = Counter(row[i] for row in ws.iter_rows(min_row=2, values_only=True) if row[i] not in (None, ""))
        off = sum(n for v, n in vals.items() if str(v) not in canon.values())
        ver.append((f"{t}.{c}", sum(vals.values()), off))
unchanged = sha(src) == hash_before and sha(bpath) == bhash

# ------------------------------------------------------------------ report
n_fixed = sum(1 for c in changes if c["action"] == "fixed")
n_flag = sum(1 for c in changes if c["action"] == "flagged")
L = [f"# Geolocation validation report: {'AUDIT ONLY (no values changed)' if AUDIT else 'CLEAN (fixes applied)'}", "",
     f"Cleaning time: {cleaned_at}", "",
     f"- Input: `{src}` (SHA-256 `{hash_before[:12]}…`)",
     f"- Boundaries: `{bpath}` (SHA-256 `{bhash[:12]}…`), {len(features)} areas named by `{NAME_PROP}`",
     f"- Inputs unchanged after the run: {'yes' if unchanged else 'NO'}",
     f"- Output: `{out_file}` (SHA-256 `{sha(out_file)[:12]}…`)", "",
     "## Boundary checks", "", "| Area | Closed | Reported km² | Computed km² | Population (boundary / table) | Status |", "|---|---|---|---|---|---|"]
L += [f"| {b['area']} | {'yes' if b['rings_closed'] else 'NO'} | {b['area_reported_km2']} | {b['area_computed_km2']} | "
      f"{b['population_boundary']} / {b['population_table']} | {b['status']} |" for b in bchecks]
L += ["", "## Place-name variants", "", "| Value found | Standardised to | Rule | Rows |", "|---|---|---|---|"]
for (rule, new), cnt in sorted(variants.items(), key=lambda x: (x[0][0], str(x[0][1]))):
    for raw, n in cnt.most_common():
        L.append(f"| `{raw}` | {new or '(left unchanged)'} | {rule} | {n} |")
L += ["", "## Points", "", "| Table | Rows | Matched area | Mismatch | Text→number | Swapped | Unreadable | Out of bounds |",
      "|---|---|---|---|---|---|---|---|"]
L += [f"| {t} | {s.get('rows', 0)} | {s.get('matched', 0)} | {s.get('mismatch', 0) + s.get('outside_all', 0)} | {s.get('cast', 0)} | "
      f"{s.get('swapped', 0)} | {s.get('unreadable', 0)} | {s.get('out_of_bounds', 0)} |" for t, s in point_stats] or ["| none configured | | | | | | | |"]
L += ["", "## What was done", "", f"{n_fixed} values changed and {n_flag} flags in `changes.csv`.", "", "| Rule | Count |", "|---|---|"]
L += [f"| {k} | {v} |" for k, v in sorted(counts.items())] or ["| none | 0 |"]
L += ["", "## Verification (re-read from the saved workbook)", "", "| Column | Filled cells | Not a boundary name |", "|---|---|---|"]
L += [f"| {k} | {n} | {o} |" for k, n, o in ver] or ["| none configured | | |"]
L += ["", "## Review before use", "",
      "- Check every MEDIUM (fuzzy) standardisation in the variants table; add confirmed spellings to `aliases` and re-run.",
      "- Values left unchanged (unknown or ambiguous) need the data owner; they are in `changes.csv` as flagged.",
      "- Point/area mismatches are never moved: decide whether the coordinates or the area name is wrong.",
      "- Boundary area and population mismatches concern the reference file, not the line list."]
if not unchanged:
    L.insert(2, "> **STOP: an input file changed during the run.**")
(run_dir / "geolocation_report.md").write_text("\n".join(L) + "\n")
print(f"{'AUDIT' if AUDIT else 'CLEAN'}: {n_fixed} values changed, {n_flag} flags. Output: {out_file}")
if not unchanged:
    sys.exit(2)
