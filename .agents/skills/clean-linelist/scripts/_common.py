"""Shared helpers for the clean-linelist module scripts.

One copy, imported by every module script (library convention: shared helpers
exist once, not as synced copies).

Paths
-----
Cleaned workbooks go, timestamped, to the data folder's ``processed/``
subfolder next to ``raw/`` (project-organisation). Logs and reports go to one
shared run folder, ``outputs/data-management/cleaning/<yyyyMMdd_HHmmss>/``,
with one subfolder per module (``01-schema`` … ``05-missingness``).

Fingerprints and the module chain (contract C1)
-----------------------------------------------
Before touching anything, every module (a) re-hashes the input files named in
the run config written by ``data-intake`` and stops if any changed, and
(b) checks that its ``--input`` matches the output hash the previous module
recorded in ``cleaning_state.json``. After writing, it appends its own entry
(input/output SHA-256, rows, change counts) to the state file, so the next
module — and the final reconciliation — can verify the whole chain.
"""
import datetime as dt
import hashlib
import json
import sys
from pathlib import Path

import yaml

# Module order is fixed; the config can select a subset, never reorder.
MODULES = ["schema", "places", "dates", "duplicates", "missingness"]
MODULE_DIR = {"schema": "01-schema", "places": "02-places", "dates": "03-dates",
              "duplicates": "04-duplicates", "missingness": "05-missingness"}

# Contract C2: the shared change-log format (references/change-log.md).
SHARED_COLUMNS = ["row_id", "table", "column", "old_value", "new_value",
                  "action", "rule", "module", "confidence", "explanation", "cleaned_at"]
ACTIONS = {"fixed", "flagged", "removed", "imputed"}


def sha(p):
    return hashlib.sha256(Path(p).read_bytes()).hexdigest()


def header(ws):
    """Column name (trimmed) -> 1-based column index, from an openpyxl sheet."""
    return {str(c.value).strip() if c.value is not None else "": c.column for c in ws[1]}


def load_config(path, module=None):
    """Read the single cleaning config; return (whole config, module section)."""
    p = Path(path)
    if not p.exists():
        sys.exit(f"STOP: config {p} not found. Draft it from "
                 "references/cleaning_config_template.yaml and confirm it with the user.")
    cfg = yaml.safe_load(open(p))
    if not isinstance(cfg, dict):
        sys.exit(f"STOP: {p} is not a YAML mapping.")
    if not cfg.get("confirmed_by_user"):
        sys.exit("STOP: the cleaning config has not been confirmed by the user "
                 "(confirmed_by_user: false). Show the draft and ask once; never confirm it yourself.")
    if module is None:
        return cfg, None
    section = cfg.get(module)
    if not isinstance(section, dict):
        sys.exit(f"STOP: the config has no '{module}:' section. Draft it from "
                 "references/cleaning_config_template.yaml (one section per module).")
    return cfg, section


def run_settings(cfg):
    r = cfg.get("run")
    if not isinstance(r, dict):
        sys.exit("STOP: the config has no 'run:' section (input workbook, run_config, "
                 "data_dir, out_root). See references/cleaning_config_template.yaml.")
    return r


def processed_dir(cfg, src):
    """Where cleaned workbooks go: <data folder>/processed/, next to raw/."""
    r = run_settings(cfg)
    if r.get("data_dir"):
        d = Path(r["data_dir"]) / "processed"
    else:
        parent = Path(src).resolve().parent
        if parent.name.lower() in {"raw", "input", "inputs", "original", "source"}:
            d = parent.parent / "processed"
        elif parent.name.lower() == "processed":
            d = parent
        else:
            d = parent / "processed"
    d.mkdir(parents=True, exist_ok=True)
    return d


def make_run_dir(cfg, arg, stamp):
    """The shared run folder for logs and reports. ``--run-dir`` (the pipeline's
    shared folder) wins; a module run on its own creates a new timestamped one."""
    if arg:
        rd = Path(arg)
    else:
        rd = Path(run_settings(cfg).get("out_root") or "outputs/data-management/cleaning") / stamp
    rd.mkdir(parents=True, exist_ok=True)
    return rd


def module_dir(rd, module):
    d = rd / MODULE_DIR[module]
    if d.exists():
        sys.exit(f"STOP: {d} already exists: the {module} module already ran in this run folder. "
                 "Use a new run folder (or a new --run-dir) rather than overwriting its outputs.")
    d.mkdir(parents=True)
    return d


def load_run_config(cfg):
    """Contract C1 from data-intake. Returns ({} , None) when not configured."""
    p = run_settings(cfg).get("run_config")
    if not p:
        return {}, None
    p = Path(p)
    if not p.exists():
        sys.exit(f"STOP: run.run_config points to {p}, which does not exist. "
                 "Run data-intake first, or remove the key to run without C1 (not recommended).")
    rc = yaml.safe_load(open(p))
    return (rc if isinstance(rc, dict) else {}), p


def fingerprint_problems(run_cfg):
    """Re-hash every input file the run config fingerprints; list mismatches."""
    problems = []
    for f in ((run_cfg.get("data") or {}).get("files")) or []:
        if not isinstance(f, dict) or not f.get("path") or not f.get("sha256"):
            continue
        p = Path(f["path"])
        if not p.exists():
            problems.append(f"{p}: missing")
        elif sha(p) != f["sha256"]:
            problems.append(f"{p}: SHA-256 no longer matches the run config")
    return problems


def require_fingerprints(run_cfg, rc_path):
    if not run_cfg:
        return ["no run config (C1) given: input fingerprints were not checked"]
    problems = fingerprint_problems(run_cfg)
    if problems:
        sys.exit("STOP: input files no longer match the fingerprints in "
                 f"{rc_path} (contract C1):\n  - " + "\n  - ".join(problems) +
                 "\nRe-run data-intake on the current files before cleaning.")
    return []


def rc_value(run_cfg, *keys):
    """run_config values are {value, source} pairs: rc_value(rc, 'context', 'extract_date')."""
    node = run_cfg
    for k in keys:
        if not isinstance(node, dict):
            return None
        node = node.get(k)
    if isinstance(node, dict) and "value" in node:
        return node["value"]
    return node


def data_tables(run_cfg):
    """[{file, sheet, type, ...}] from the run config, or []."""
    t = (run_cfg.get("data") or {}).get("tables")
    return t if isinstance(t, list) else []


def state_file(rd):
    return rd / "cleaning_state.json"


def read_state(rd):
    p = state_file(rd)
    return json.load(open(p)) if p.exists() else {}


def verify_chain(rd, src):
    """The module's input must be the previous module's recorded output."""
    st = read_state(rd)
    mods = st.get("modules") or []
    if not mods:
        return None
    last = mods[-1]
    if last.get("output_sha256") and sha(src) != last["output_sha256"]:
        sys.exit(f"STOP: {src} is not the output of the previous module "
                 f"({last.get('module')}: {last.get('output')}). Pass that file as --input, "
                 "or start a new run folder for an independent run.")
    return last


def append_state(rd, cfg, entry):
    st = read_state(rd)
    if not st:
        r = run_settings(cfg)
        st = {"run_started": dt.datetime.now().astimezone().isoformat(timespec="seconds"),
              "raw_input": r.get("input"), "run_config": r.get("run_config"), "modules": []}
        if r.get("input") and Path(r["input"]).exists():
            st["raw_sha256"] = sha(r["input"])
    st.setdefault("modules", []).append(entry)
    json.dump(st, open(state_file(rd), "w"), indent=2, ensure_ascii=False)
    return st
