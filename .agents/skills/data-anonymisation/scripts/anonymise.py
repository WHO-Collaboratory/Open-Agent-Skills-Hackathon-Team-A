"""Data anonymisation: drop direct identifiers, pseudonymise link keys with
HMAC, keep links between tables, check k-anonymity, store the key securely,
and scan the outputs for leaks.

Usage (from the project root):
    python .agents/skills/data-anonymisation/scripts/anonymise.py INPUT.xlsx \
        --classification <out root>/data-anonymisation/column_classification.yaml \
        [--out-root DIR] [--secure-dir DIR]

<data root> is the folder holding INPUT (its parent if that folder is named
raw, processed, input, original or source). Defaults:
    outputs -> <data root>/cleaned/data-anonymisation/
    keys    -> <data root>/secure/   (git-ignored, owner-only)
The secret comes from PSEUDONYM_SECRET, or <secure>/secret.txt, or is
generated there. It is never printed. The `external` level (generalisation
and suppression) is not implemented here: follow SKILL.md steps 6 and 8.
"""
import argparse
import hashlib
import hmac
import os
import re
import secrets
import subprocess
import sys
import unicodedata
from pathlib import Path

import pandas as pd
import yaml


def data_root(p):
    """Folder holding cleaned/ and secure/: the parent of an enclosing cleaned/
    folder (stage outputs live in cleaned/<stage>/<run>/), else the nearest
    data-scenario* folder, else the input's folder (its parent if raw/...)."""
    p = Path(p).resolve()
    for a in p.parents:
        if a.name == "cleaned":
            return a.parent
    for a in p.parents:
        if a.name.lower().startswith("data-scenario"):
            return a
    d = p.parent
    return d.parent if d.name.lower() in {"raw", "processed", "input", "inputs", "original", "source"} else d


ap = argparse.ArgumentParser(description="Data anonymisation")
ap.add_argument("input")
ap.add_argument("--classification", required=True)
ap.add_argument("--out-root")
ap.add_argument("--secure-dir")
args = ap.parse_args()

src = Path(args.input)
ROOT = data_root(src)
OUT = (Path(args.out_root) if args.out_root else ROOT / "cleaned") / "data-anonymisation"
SECURE = Path(args.secure_dir) if args.secure_dir else ROOT / "secure"
plan = yaml.safe_load(open(args.classification))
if not plan.get("confirmed_by_user"):
    sys.exit("STOP: the column classification has not been confirmed by the user (confirmed_by_user: false).")
LEVEL, K = plan.get("sharing_level", "internal"), int(plan.get("k", 5))
if LEVEL != "internal":
    sys.exit("STOP: only the internal level is implemented in this script; follow SKILL.md steps 6 and 8 for external.")
DROP = plan.get("drop") or {}
LINK = plan.get("link_keys") or {}
RID_P = plan.get("record_ids_pseudonymise") or {}
RID_K = plan.get("record_ids_keep") or {}
QUASI = plan.get("quasi_identifiers") or {}
KG = plan.get("k_groups") or {}
OUT.mkdir(parents=True, exist_ok=True)
(OUT / "run_command.txt").write_text("python " + " ".join(sys.argv) + "\n")


def norm(v):
    v = unicodedata.normalize("NFKD", str(v)).encode("ascii", "ignore").decode()
    return re.sub(r"\s+", " ", v).strip().lower()


# ------------------------------------------------------ secure folder (step 7)
if subprocess.run(["git", "rev-parse", "--is-inside-work-tree"], capture_output=True).returncode == 0:
    if subprocess.run(["git", "check-ignore", "-q", SECURE.as_posix() + "/"]).returncode != 0:
        top = Path(subprocess.run(["git", "rev-parse", "--show-toplevel"], capture_output=True, text=True).stdout.strip())
        with open(top / ".gitignore", "a") as fh:
            fh.write("\n# Pseudonym keys and secrets (data-anonymisation); never commit\nsecure/\n")
SECURE.mkdir(parents=True, exist_ok=True)
os.chmod(SECURE, 0o700)
secret = os.environ.get("PSEUDONYM_SECRET")
secret_src = "environment variable PSEUDONYM_SECRET"
if not secret:
    sf = SECURE / "secret.txt"
    if sf.exists():
        secret, secret_src = sf.read_text().strip(), f"{sf} (existing)"
    else:
        secret, secret_src = secrets.token_hex(32), f"generated this run, saved in {sf}"
        sf.write_text(secret + "\n")
        os.chmod(sf, 0o600)
key = secret.encode()


def code(v):
    if pd.isna(v) or str(v).strip() == "":
        return v
    return "P-" + hmac.new(key, norm(v).encode(), hashlib.sha256).hexdigest()[:12]


# ------------------------------------------------------------- transform
if src.suffix.lower() in (".xlsx", ".xls"):
    sheets = pd.read_excel(src, sheet_name=None)
else:
    sheets = {src.stem: pd.read_csv(src)}
for spec in (DROP, LINK, RID_P, RID_K, QUASI, KG):
    for t, cols in spec.items():
        missing = [c for c in cols if t not in sheets or c not in sheets[t].columns]
        if missing:
            sys.exit(f"STOP: classification names columns not in the data: {t}: {missing}")
orig = {t: df.copy() for t, df in sheets.items()}
log, mapping = [], {}


def logrow(t, c, cls, action, detail, n):
    log.append({"table": t, "column": c, "class": cls, "action": action, "detail": detail, "rows_affected": n})


for t, df in list(sheets.items()):
    for c in list(df.columns):
        n = int(df[c].notna().sum())
        if c in DROP.get(t, []):
            df.drop(columns=c, inplace=True)
            logrow(t, c, "direct identifier / free text", "dropped", "", n)
        elif c in LINK.get(t, []) or c in RID_P.get(t, []):
            for v in df[c].dropna().unique():
                mapping.setdefault(code(v), set()).add(str(v))
            df[c] = df[c].map(code)
            cls = "link key" if c in LINK.get(t, []) else "record identifier"
            logrow(t, c, cls, "pseudonymised", "HMAC-SHA256 of normalised value, 12 hex chars, prefix P-", n)
        elif c in RID_K.get(t, []):
            logrow(t, c, "record identifier", "kept", "carries no meaning", 0)
        elif c in QUASI.get(t, []):
            logrow(t, c, "quasi-identifier", "kept", f"sharing level {LEVEL}: not generalised", 0)
        else:
            logrow(t, c, "other", "kept", "", 0)
ds = plan.get("dictionary_sheet")
if ds and ds in sheets:
    d = sheets[ds]
    tc, cc, dc = d.columns[:3]
    coded = {t: set(LINK.get(t, [])) | set(RID_P.get(t, [])) for t in sheets}
    dropped = {t: set(DROP.get(t, [])) for t in sheets}
    m1 = d.apply(lambda r: r[cc] in coded.get(r[tc], set()), axis=1)
    m2 = d.apply(lambda r: r[cc] in dropped.get(r[tc], set()), axis=1)
    d.loc[m1, dc] = "[Pseudonymised code] " + d.loc[m1, dc].astype(str)
    sheets[ds] = d[~m2]
    logrow(ds, dc, "other", "kept", f"{int(m1.sum())} descriptions marked as pseudonymised, {int(m2.sum())} removed", int(m1.sum() + m2.sum()))

# -------------------------------------------------------------- key file
kf = SECURE / "pseudonym_key.csv"
pd.DataFrame([{"code": c, "original_value": v} for c, vs in sorted(mapping.items()) for v in sorted(vs)]).to_csv(kf, index=False)
os.chmod(kf, 0o600)
collisions = sum(1 for vs in mapping.values() if len({norm(v) for v in vs}) > 1)

# ------------------------------------------------------- k-anonymity (8)
krows = []
for t, cols in KG.items():
    g = sheets[t].groupby(cols, dropna=False).size()
    small = g[g < K]
    krows.append({"table": t, "quasi_identifiers": ", ".join(cols), "groups": len(g),
                  "groups_below_k": len(small), "records_in_small_groups": int(small.sum()), "records": len(sheets[t])})

# ------------------------------------------------------------- write data
out_file = OUT / f"{src.stem}_anon{src.suffix}"
if src.suffix.lower() in (".xlsx", ".xls"):
    with pd.ExcelWriter(out_file) as xw:
        for t, df in sheets.items():
            df.to_excel(xw, sheet_name=t, index=False)
else:
    next(iter(sheets.values())).to_csv(out_file, index=False)
pd.DataFrame(log).to_csv(OUT / "transformation_log.csv", index=False)


# ---------------------------------------------------------- verification (9)
def share(a, b):
    a = set(a.dropna()) - {""}
    return len(a & set(b.dropna())) / len(a) if a else float("nan")


nrm = lambda s: s.map(lambda v: norm(v) if pd.notna(v) else v)  # noqa: E731
link_rows = []
for t1, c1, t2, c2 in plan.get("links") or []:
    before, after = share(nrm(orig[t1][c1]), nrm(orig[t2][c2])), share(sheets[t1][c1], sheets[t2][c2])
    link_rows.append({"link": f"{t1}.{c1} → {t2}.{c2}", "before": before, "after": after, "same": abs(before - after) < 1e-9})
rows_ok = all(len(sheets[t]) == len(orig[t]) for t in sheets)

idvals = {norm(v) for spec in (LINK, RID_P, DROP) for t, cols in spec.items() for c in cols for v in orig[t][c].dropna().unique()}
idvals = {v for v in idvals if len(v) >= 4}
pattern = re.compile("|".join(re.escape(v) for v in sorted(idvals, key=len, reverse=True))) if idvals else None


def scan_text(p):
    return len(set(pattern.findall(norm(p.read_text(errors="ignore"))))) if pattern else 0


hits = {}
written = pd.read_excel(out_file, sheet_name=None, dtype=str) if out_file.suffix.lower() in (".xlsx", ".xls") \
    else {"data": pd.read_csv(out_file, dtype=str)}
cells = {norm(v) for df in written.values() for c in df.columns for v in df[c].dropna()}
hits[out_file.name] = len(idvals & cells) + sum(1 for c in cells if pattern and len(c) > 30 and pattern.search(c))


def report(leak_lines):
    L = [f"# Anonymisation report: sharing level **{LEVEL}**", "",
         f"Input: `{src}`. Output: `{out_file}`. Every table keeps its rows: {'yes' if rows_ok else 'NO'}.", "",
         "## What was done", "", "| Table | Column | Class | Action |", "|---|---|---|---|"]
    L += [f"| {r['table']} | {r['column']} | {r['class']} | {r['action']} |" for r in log if not (r["class"] == "other" and r["action"] == "kept")]
    L += ["", "Columns not listed were kept unchanged.", "",
          f"Pseudonyms: HMAC-SHA256 with a secret ({secret_src}), on the value lowercased, trimmed and without accents. "
          f"{len(mapping)} distinct codes; {collisions} codes cover values that differ after normalising (expected 0).", "",
          "## Links between tables", "", "| Link (share of the first column's values found in the second) | Before | After | Same |", "|---|---|---|---|"]
    L += [f"| {r['link']} | {r['before']:.1%} | {r['after']:.1%} | {'yes' if r['same'] else 'NO'} |" for r in link_rows] or ["| none declared | | | |"]
    L += ["", f"## Re-identification risk (k = {K})", "",
          "| Table | Quasi-identifiers | Groups | Groups below k | Records in those groups | Records |", "|---|---|---|---|---|---|"]
    L += [f"| {r['table']} | {r['quasi_identifiers']} | {r['groups']} | {r['groups_below_k']} | {r['records_in_small_groups']} | {r['records']} |" for r in krows]
    L += ["", "At the internal level this is reported only. Records in small groups can be recognised by someone who knows "
          "the person, so this file is still personal data: share it only within the team. For external sharing, "
          "generalise and suppress (SKILL.md steps 6 and 8).", "",
          "## Leak scan", "", f"Every output file searched for the {len(idvals)} original identifier values (4+ characters).", ""]
    L += leak_lines
    L += ["", "## Key storage", "",
          f"- `{kf}` (code → original value) and the secret, owner-only permissions, folder git-ignored.",
          "- Keep the secret and reuse it for the next extract (`PSEUDONYM_SECRET`), so people keep the same codes. "
          "If it is lost, codes cannot be matched across extracts; if it leaks, every code can be re-identified.", "",
          "## To check before sharing", "",
          "- The column classification (`column_classification.yaml`).",
          "- Kept record IDs cannot be linked to people outside the team's systems.",
          "- Small counts in any table or figure made from this file."]
    return L


rep = OUT / "anonymisation_report.md"
rep.write_text("\n".join(report(["(pending)"])) + "\n")
for p in (OUT / "transformation_log.csv", OUT / "run_command.txt", Path(args.classification), rep):
    hits[p.name] = scan_text(p)
total = sum(hits.values())
lines = ["| File | Identifier values found |", "|---|---|"] + [f"| {k} | {v} |" for k, v in hits.items()]
lines += ["", "**Result: zero hits.**" if total == 0 else f"**Result: {total} hits — do not share.**"]
rep.write_text("\n".join(report(lines)) + "\n")
print(f"Leak-scan hits: {total}. Links preserved: {all(r['same'] for r in link_rows)}. Outputs in {OUT}/")
sys.exit(1 if total else 0)
