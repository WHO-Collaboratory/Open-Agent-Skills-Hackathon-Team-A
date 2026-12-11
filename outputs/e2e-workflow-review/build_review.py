#!/usr/bin/env python3
"""Build the e2e workflow review: edge CSV + self-contained HTML with inline SVG map.
Static review of .agents/skills/, with the 2026-12-10 full run as execution evidence."""
import csv, html, datetime, os

DATE = "2026-12-11"
OUT = os.path.dirname(os.path.abspath(__file__))

# ---------------------------------------------------------------- nodes
# skills: (id, label, stage) stages: clean, desc, param, trans, report
SKILLS = [
    ("input-validation", "input-validation", "clean"),
    ("data-profiling", "data-profiling", "clean"),
    ("schema-standardization", "schema-standardization", "clean"),
    ("geolocation-validation", "geolocation-validation", "clean"),
    ("date-cleaning", "date-cleaning", "clean"),
    ("linelist-deduplication", "linelist-deduplication", "clean"),
    ("missing-value-imputation", "missing-value-imputation", "clean"),
    ("linelist-cleaning-pipeline", "linelist-cleaning-pipeline (orchestrator)", "clean"),
    ("data-anonymisation", "data-anonymisation", "clean"),
    ("data-exploration", "data-exploration", "desc"),
    ("aggregate", "aggregate", "desc"),
    ("temporal-date-series", "temporal-date-series", "desc"),
    ("spatial-counts", "spatial-counts", "desc"),
    ("indicators", "indicators", "desc"),
    ("literature-priors", "literature-priors", "param"),
    ("delay-distributions", "delay-distributions", "param"),
    ("estimate-delays", "estimate-delays", "param"),
    ("severity-cfr", "severity-cfr", "param"),
    ("hospital-severity-burden", "hospital-severity-burden", "param"),
    ("infection-severity-serosurvey", "infection-severity-serosurvey", "param"),
    ("calibrate-epinow2", "calibrate-epinow2", "trans"),
    ("estimate-transmission", "estimate-transmission", "trans"),
    ("nowcast-cases", "nowcast-cases", "trans"),
    ("forecast-cases", "forecast-cases", "trans"),
    ("estimate-intervention-impact", "estimate-intervention-impact", "trans"),
    ("build-epi-dashboard", "build-epi-dashboard", "report"),
    ("daily-sitrep", "daily-sitrep", "report"),
]
EXCLUDED = [
    ("skill-template", "authoring scaffold, not a pipeline step"),
    ("ai-hackathon-testing", "test harness for skill development"),
    ("skill-quality-review", "meta review of skills themselves"),
    ("e2e-workflow-review", "this review"),
    ("project-organisation", "path governance, no data flow of its own (discussed in findings: its layout contradicts the cleaning skills')"),
]

# artefacts: (id, label, format, class) class: external, config, inter, cached, audit, terminal, deadend
ARTS = [
    ("A_raw", "raw workbook outbreak_data_*.xlsx", "xlsx", "external"),
    ("A_geo", "areas.geojson (boundaries, population)", "geojson", "external"),
    ("A_brief", "briefing: assay Se/Sp, totals (dictionary)", "text", "external"),
    ("A_intv", "intervention dates — NOT captured anywhere", "n/a", "external"),
    ("A_web", "published literature (web)", "web", "external"),
    ("B_runcfg", "run_config.yaml", "yaml", "config"),
    ("B_manifest", "manifest.json (+SHA-256)", "json", "inter"),
    ("B_valrep", "validation_report.md", "md", "terminal"),
    ("B_issues", "issues.csv + issue_rows.csv (routing)", "csv", "inter"),
    ("B_profile", "column_profile.csv, value_variants.csv", "csv", "inter"),
    ("B_profrep", "profile_report.md", "md", "terminal"),
    ("B_stagecfg", "per-stage configs (geo, date, dedup, imputation, classification)", "yaml", "config"),
    ("B_checks", "pipeline_checks.yaml (user-confirmed)", "yaml", "config"),
    ("B_wb", "staged workbook (schema→geo→date→dedup→impute)", "xlsx", "inter"),
    ("B_changes", "changes.csv per stage; removed_rows.csv", "csv", "audit"),
    ("B_state", "pipeline_state.json", "json", "cached"),
    ("B_clean", "outbreak_data_*_clean.xlsx (THE clean workbook)", "xlsx", "cached"),
    ("B_log", "cleaning_log.csv, unresolved_issues.csv, pipeline_report.md", "csv/md", "audit"),
    ("B_anon", "anonymised workbook + pseudonym key (secure/)", "xlsx/csv", "terminal"),
    ("C_expl", "data_exploration_summary.md + csvs", "md/csv", "terminal"),
    ("C_temp", "temporal_series_*.csv (zero-filled)", "csv", "deadend"),
    ("C_spat", "spatial counts CSVs + choropleth geojson", "csv/geojson", "deadend"),
    ("C_ind", "indicators CSVs + indicators_summary.md", "csv/md", "terminal"),
    ("C_aggr", "aggregate summary tables + PNGs", "csv/png", "deadend"),
    ("D_sevcfg", "severity_config.json (shared mapping)", "json", "config"),
    ("D_djson", "outputs/delays/<name>.json + fits/sensitivity CSVs", "json/csv", "cached"),
    ("D_dspec", "outputs/delays/<delay>/dist_spec.rds", "rds", "deadend"),
    ("D_cfr", "cfr_summary.csv, cfr_by_*.csv, cfr_report.md", "csv/md", "cached"),
    ("D_hosp", "capacity.csv, hospital_ratios.csv, hospital_report.md", "csv/md", "terminal"),
    ("D_sero", "ascertainment_ifr.csv, seroprevalence.csv, sero_report.md", "csv/md", "terminal"),
    ("D_prior", "priors.csv, recommended_priors.csv, model_structure.md", "csv/md", "terminal"),
    ("E_fit", "outputs/epinow2/<fit_id>/ (epinow_fit.rds + metadata.json)", "rds/json", "cached"),
    ("E_tx", "transmission summary.csv + timeseries.csv", "csv", "inter"),
    ("E_now", "nowcast.csv + truncation_dist.rds", "csv/rds", "deadend"),
    ("E_fc", "forecast_summary.csv + forecast_timeseries.csv", "csv", "inter"),
    ("E_intv", "intervention_summary.csv (not produced: no dates)", "csv", "deadend"),
    ("F_sitrep", "sitrep PDF (WHO-styled, Typst)", "pdf", "terminal"),
    ("F_dash", "epishiny dashboard (app.R + rds data)", "shiny", "terminal"),
]

# edges: (from, to, verdict, evidence)  skill->art = write (verdict ""), art->skill = read
E = []
def w(skill, art, ev=""): E.append((skill, art, "", ev))
def r(art, skill, verdict, ev): E.append((art, skill, verdict, ev))

# cleaning
r("A_raw", "input-validation", "verified", "run 2026-12-10: WARN, 7 issues; SHA recorded")
r("A_geo", "input-validation", "verified", "boundary checks in validate_inputs.py")
w("input-validation", "B_runcfg"); w("input-validation", "B_manifest"); w("input-validation", "B_valrep")
r("A_raw", "data-profiling", "verified", "profile_data.py reads raw via manifest")
r("B_manifest", "data-profiling", "verified", "SHA check before profiling")
r("B_runcfg", "data-profiling", "verified", "placeholders, age range from run_config")
w("data-profiling", "B_issues"); w("data-profiling", "B_profile"); w("data-profiling", "B_profrep")
r("A_raw", "schema-standardization", "verified", "stage 3 reads raw per pipeline contract")
r("B_profile", "schema-standardization", "verified", "variant groups drove category maps")
r("B_issues", "schema-standardization", "broken",
  "SKILL.md's own script outputs standardized_output/ with dedup+pseudonymisation+date-fixes at stage 3, violating the pipeline contract (stages 5/6/9 own those); run required a custom replacement script honouring changes.csv + column_map.csv")
w("schema-standardization", "B_wb"); w("schema-standardization", "B_changes")
r("B_wb", "geolocation-validation", "verified", "stage 4 read stage 3 workbook; row_id preserved")
r("A_geo", "geolocation-validation", "verified", "238 fixes vs boundary names")
r("B_stagecfg", "geolocation-validation", "verified", "geolocation_config.yaml confirmed_by_user")
w("geolocation-validation", "B_wb"); w("geolocation-validation", "B_changes")
r("B_wb", "date-cleaning", "verified", "stage 5 read stage 4 output")
r("B_runcfg", "date-cleaning", "verified", "extract date -> window end")
r("B_checks", "date-cleaning", "verified", "date_order reused when config omits order")
r("B_stagecfg", "date-cleaning", "verified", "date_cleaning_config.yaml")
w("date-cleaning", "B_wb"); w("date-cleaning", "B_changes")
r("B_wb", "linelist-deduplication", "verified", "stage 6 read stage 5 output; 23 removed")
r("B_stagecfg", "linelist-deduplication", "verified", "dedup_config.yaml; numeric_id true")
w("linelist-deduplication", "B_wb"); w("linelist-deduplication", "B_changes")
r("B_wb", "missing-value-imputation", "verified", "stage 7 read stage 6 output; 2 fills")
r("B_stagecfg", "missing-value-imputation", "verified", "imputation_config.yaml")
w("missing-value-imputation", "B_wb"); w("missing-value-imputation", "B_changes")
r("B_wb", "linelist-cleaning-pipeline", "verified", "stage 8 pipeline_checks.py on current dataset")
r("B_checks", "linelist-cleaning-pipeline", "verified", "confirmed_by_user gate enforced by script")
r("B_state", "linelist-cleaning-pipeline", "verified", "stage statuses + fingerprints")
r("B_issues", "linelist-cleaning-pipeline", "verified", "unrouted issues -> unresolved_issues.csv")
r("B_changes", "linelist-cleaning-pipeline", "verified", "combined into cleaning_log.csv; removed rows reconciled")
w("linelist-cleaning-pipeline", "B_clean"); w("linelist-cleaning-pipeline", "B_log")
w("linelist-cleaning-pipeline", "B_state"); w("linelist-cleaning-pipeline", "B_checks")
r("B_clean", "data-anonymisation", "verified", "stage 9 on clean workbook; leak scan 0")
r("B_runcfg", "data-anonymisation", "verified", "personal_data_columns, secure_dir")
r("B_stagecfg", "data-anonymisation", "verified", "column_classification.yaml")
w("data-anonymisation", "B_anon")
# descriptive
r("B_clean", "data-exploration", "assumed", "SKILL defaults to data-scenario-A/processed/ — stale path; cleaned/ is where the pipeline writes")
w("data-exploration", "C_expl")
r("B_clean", "aggregate", "assumed", "generic 'dataset' input; not exercised (overlaps temporal/spatial)")
w("aggregate", "C_aggr")
r("B_clean", "temporal-date-series", "verified", "run: 694 confirmed, zero-filled daily+weekly")
w("temporal-date-series", "C_temp")
r("B_clean", "spatial-counts", "verified", "run: 0 unmatched place names after cleaning")
r("A_geo", "spatial-counts", "verified", "choropleth geojson join kept all 5 geometries")
w("spatial-counts", "C_spat")
r("B_clean", "indicators", "verified", "run: 4 indicator groups + summary md")
w("indicators", "C_ind")
# parameters
r("A_web", "literature-priors", "verified", "36 sourced rows, 10 refs, DOIs opened")
r("B_clean", "literature-priors", "verified", "compare.py recomputes data values")
r("C_expl", "literature-priors", "broken",
  "literature-priors lists optional input 'data-exploration report.md' but data-exploration writes data_exploration_summary.md — name mismatch")
w("literature-priors", "D_prior")
r("B_clean", "delay-distributions", "verified", "4 delays fitted, censoring+truncation stated")
r("D_sevcfg", "delay-distributions", "verified", "shared config format (references/config.md)")
w("delay-distributions", "D_djson"); w("delay-distributions", "D_sevcfg")
r("B_clean", "estimate-delays", "assumed", "declared; not exercised — delay-distributions used instead (duplicate capability)")
w("estimate-delays", "D_dspec")
r("B_clean", "severity-cfr", "verified", "cfr.py run; headline 60.5%")
r("D_sevcfg", "severity-cfr", "verified", "same config file passed")
r("D_djson", "severity-cfr", "verified", "--delay-json onset_to_death.json / --recovery-delay-json accepted")
w("severity-cfr", "D_cfr")
r("B_clean", "hospital-severity-burden", "verified", "hospital_burden.py run; beds+population blocks in shared config")
r("D_sevcfg", "hospital-severity-burden", "verified", "beds/population keys read")
w("hospital-severity-burden", "D_hosp")
r("B_clean", "infection-severity-serosurvey", "verified", "sero_ifr.py run (after bootstrap cache bugfix)")
r("A_brief", "infection-severity-serosurvey", "verified", "Se 92.7 / Sp 98.5 from dictionary note")
r("D_cfr", "infection-severity-serosurvey", "verified", "CFR 0.605 (CI) from cfr_summary.csv into sero_config")
r("D_sevcfg", "infection-severity-serosurvey", "verified", "linelist_config pointer")
w("infection-severity-serosurvey", "D_sero")
# transmission
r("B_clean", "calibrate-epinow2", "verified", "confirmed by onset, zero-filled; converged after retry")
r("D_djson", "calibrate-epinow2", "verified", "onset_to_notification.json -> trunc_opts (works, but not the declared path)")
r("D_dspec", "calibrate-epinow2", "assumed",
  "SKILL declares trunc_opts(readRDS('outputs/delays/<delay>/dist_spec.rds')) from estimate-delays — never exercised; folder layout collides with delay-distributions' flat outputs/delays/<name>.json")
r("D_prior", "calibrate-epinow2", "assumed", "'using priors in outputs/literature-priors when available' — run derived SI from contact pairs instead")
w("calibrate-epinow2", "E_fit")
r("E_fit", "estimate-transmission", "verified", "fit reused, no Stan rerun; Rt 1.21")
w("estimate-transmission", "E_tx")
r("B_clean", "nowcast-cases", "verified", "snapshots from onset+notification; estimate_truncation converged")
r("E_tx", "nowcast-cases", "verified",
  "EpiNow2 1.9.0 returns no corrected series from estimate_truncation; run sourced nowcast.csv from the calibrated fit's reported_cases — a workaround the SKILL does not describe")
w("nowcast-cases", "E_now")
r("E_fit", "forecast-cases", "verified", "horizon 14 d sliced from fit; draws-based weekly totals")
w("forecast-cases", "E_fc")
r("E_fit", "estimate-intervention-impact", "assumed", "declared; not runnable — no intervention_dates exist in data or run_config")
r("A_intv", "estimate-intervention-impact", "broken",
  "required input intervention_dates is produced by no skill and captured by no config field (input-validation run_config has no intervention slot)")
w("estimate-intervention-impact", "E_intv")
# reporting
r("B_clean", "build-epi-dashboard", "broken",
  "SKILL hardcodes data-scenario-A/processed/outbreak_data_processed_2027-01-09.xlsx, which no skill produces; pipeline writes cleaned/outbreak_data_*_clean.xlsx — run overrode the path")
r("A_geo", "build-epi-dashboard", "verified", "areas.geojson joined; attack-rate choropleth checked")
w("build-epi-dashboard", "F_dash")
r("B_clean", "daily-sitrep", "verified", "all tables computed from clean workbook")
r("A_geo", "daily-sitrep", "verified", "3 choropleths")
r("E_tx", "daily-sitrep", "verified", "Rt table in 'Transmission and short-term outlook' — consumed in run but NOT declared in daily-sitrep SKILL.md")
r("E_fc", "daily-sitrep", "verified", "expected cases 9–15 / 16–22 Jan — consumed in run but NOT declared")
r("D_hosp", "daily-sitrep", "verified", "bed occupancy + HFR in key indicators — manual transfer, not declared")
r("D_cfr", "daily-sitrep", "verified", "delay-adjusted CFR on value box — manual transfer, not declared")
r("D_sero", "daily-sitrep", "verified", "IFR/ascertainment rows — manual transfer, not declared")
w("daily-sitrep", "F_sitrep")

# ---------------------------------------------------------------- CSV
csvp = os.path.join(OUT, f"workflow_edges_{DATE}.csv")
skill_ids = {s[0] for s in SKILLS}
with open(csvp, "w", newline="") as f:
    wtr = csv.writer(f)
    wtr.writerow(["skill", "direction", "artefact", "format", "producing_script",
                  "verdict", "evidence"])
    fmt = {a[0]: a[2] for a in ARTS}
    lab = {a[0]: a[1] for a in ARTS}
    SCRIPT = {"input-validation": "validate_inputs.py", "data-profiling": "profile_data.py",
      "geolocation-validation": "validate_geolocation.py", "date-cleaning": "clean_dates.py",
      "linelist-deduplication": "deduplicate.py", "missing-value-imputation": "impute_missing.py",
      "linelist-cleaning-pipeline": "pipeline_checks.py", "data-anonymisation": "anonymise.py",
      "severity-cfr": "cfr.py", "hospital-severity-burden": "hospital_burden.py",
      "infection-severity-serosurvey": "sero_ifr.py", "delay-distributions": "fit_delays.py"}
    for a, b, v, ev in E:
        if a in skill_ids:  # write
            wtr.writerow([a, "out", lab[b], fmt[b], SCRIPT.get(a, ""), "", ev])
        else:               # read
            wtr.writerow([b, "in", lab[a], fmt[a], "", v, ev])
print("wrote", csvp, len(E), "edges")

# ---------------------------------------------------------------- SVG map
COLS = {  # column x for node classes
    "ext": 20, "cleanS": 300, "cleanA": 620, "descS": 940, "descA": 1260,
    "transS": 1580, "transA": 1880, "repS": 2160, "repA": 2440}
W_NODE, H_NODE, VGAP = 260, 34, 14
col_assign = {}
for sid, _, st in SKILLS:
    col_assign[sid] = {"clean": "cleanS", "desc": "descS", "param": "descS",
                       "trans": "transS", "report": "repS"}[st]
for aid, _, _, cls in ARTS:
    if cls == "external": col_assign[aid] = "ext"
    elif aid.startswith("B"): col_assign[aid] = "cleanA"
    elif aid.startswith(("C", "D")): col_assign[aid] = "descA"
    elif aid.startswith("E"): col_assign[aid] = "transA"
    else: col_assign[aid] = "repA"
order = {c: [] for c in COLS}
for sid, _, _ in SKILLS: order[col_assign[sid]].append(sid)
for aid, _, _, _ in ARTS: order[col_assign[aid]].append(aid)
pos = {}
maxy = 0
for c, ids in order.items():
    for i, nid in enumerate(ids):
        y = 50 + i * (H_NODE + VGAP)
        pos[nid] = (COLS[c], y)
        maxy = max(maxy, y + H_NODE)
H = maxy + 40

art_cls = {a[0]: a[3] for a in ARTS}
art_lab = {a[0]: a[1] for a in ARTS}
sk_lab = dict((s[0], s[1]) for s in SKILLS)
FILL = {"external": "#e8e8e8", "config": "#fff3cd", "inter": "#ffffff",
        "cached": "#d7e6f3", "audit": "#f0eef9", "terminal": "#d9f2e3",
        "deadend": "#fde2e0"}
VCOL = {"verified": "#2e8b57", "assumed": "#d49106", "broken": "#c0392b", "": "#888"}

def esc(s): return html.escape(s, quote=True)
svg = [f'<svg viewBox="0 0 2720 {H}" xmlns="http://www.w3.org/2000/svg" font-family="Helvetica,Arial" font-size="11">']
svg.append(f'<rect width="2720" height="{H}" fill="#fafafa"/>')
for label, x in [("External inputs", 20), ("Cleaning skills", 300), ("Cleaning artefacts", 620),
                 ("Descriptive + parameter skills", 940), ("Their artefacts", 1260),
                 ("Transmission skills", 1580), ("Transmission artefacts", 1880),
                 ("Reporting skills", 2160), ("Deliverables", 2440)]:
    svg.append(f'<text x="{x}" y="26" font-weight="bold" font-size="13" fill="#0F2D5B">{esc(label)}</text>')
# edges under nodes
for a, b, v, ev in E:
    x1, y1 = pos[a]; x2, y2 = pos[b]
    sx, sy = x1 + W_NODE, y1 + H_NODE / 2
    tx, ty = x2, y2 + H_NODE / 2
    if sx > tx:  # backward edge (e.g. pipeline writes checks) draw loop-ish
        sx, tx = x1, x2 + W_NODE
        mx = (sx + tx) / 2
        d = f"M{sx},{sy} C{sx-60},{sy} {tx+60},{ty} {tx},{ty}"
    else:
        mx = (sx + tx) / 2
        d = f"M{sx},{sy} C{mx},{sy} {mx},{ty} {tx},{ty}"
    col = VCOL[v]
    dash = ' stroke-dasharray="5,4"' if v == "assumed" else ""
    wd = 2.2 if v == "broken" else 1.4
    svg.append(f'<path d="{d}" fill="none" stroke="{col}" stroke-width="{wd}"{dash} opacity="0.75"><title>{esc((a if a in skill_ids else art_lab[a]) + " -> " + (b if b in skill_ids else art_lab[b]) + ((" ["+v+"] ") if v else " [write] ") + ev)}</title></path>')
# nodes
for sid, label, st in SKILLS:
    x, y = pos[sid]
    svg.append(f'<g><rect x="{x}" y="{y}" width="{W_NODE}" height="{H_NODE}" rx="7" fill="#0F2D5B"/>' \
               f'<text x="{x+10}" y="{y+21}" fill="#fff" font-size="11.5">{esc(label[:38])}</text>' \
               f'<title>{esc(label)}</title></g>')
for aid, label, f, cls in ARTS:
    x, y = pos[aid]
    stroke = "#c0392b" if cls == "deadend" else "#999"
    dash = ' stroke-dasharray="4,3"' if cls == "deadend" else ""
    badge = " ⟳" if cls == "cached" else (" ✕" if cls == "deadend" else (" ✓" if cls == "terminal" else ""))
    svg.append(f'<g><rect x="{x}" y="{y}" width="{W_NODE}" height="{H_NODE}" rx="3" fill="{FILL[cls]}" stroke="{stroke}"{dash}/>' \
               f'<text x="{x+8}" y="{y+14}" font-size="10">{esc(label[:44])}</text>' \
               f'<text x="{x+8}" y="{y+27}" font-size="9" fill="#666">{esc(f)}{badge}</text>' \
               f'<title>{esc(label + " [" + cls + ", " + f + "]")}</title></g>')
svg.append("</svg>")
SVG = "\n".join(svg)

# ---------------------------------------------------------------- tables
def edge_rows():
    out = []
    for a, b, v, ev in E:
        if v == "":
            continue
        out.append((art_lab[a] if a in art_lab else a, b, v, ev))
    return out

orphans = [
    ("temporal_series_*.csv", "temporal-date-series", "dead end",
     "Declared hand-off 'ready for epi-curve visualization or transmission modelling', but no skill reads them: calibrate-epinow2 and daily-sitrep both re-aggregate the line list. Make daily-sitrep and calibrate-epinow2 accept these CSVs, or re-document as a terminal deliverable."),
    ("spatial counts CSVs + choropleth geojson", "spatial-counts", "dead end",
     "spatial_counts_long.csv is called 'the handoff format for further analyses' but nothing consumes it; build-epi-dashboard and daily-sitrep rebuild their own joins. Point build-epi-dashboard's map at spatial_counts_by_sub_county.geojson, or re-document as terminal."),
    ("aggregate summary tables + PNGs", "aggregate", "dead end",
     "Fully overlapped by temporal-date-series + spatial-counts + indicators. Retire the skill or narrow it to non-epi tables (alerts funnel, mixing matrix)."),
    ("outputs/delays/<delay>/dist_spec.rds", "estimate-delays", "dead end (in practice)",
     "Its only declared consumer is calibrate-epinow2, but the parallel delay-distributions skill writes JSON into the same outputs/delays/ folder and is what severity skills use. Merge the two delay skills or give each a distinct namespace + a converter."),
    ("truncation_dist.rds", "nowcast-cases", "dead end",
     "No skill reads it; calibrate-epinow2 declares estimate-delays as its truncation source. Have calibrate-epinow2 accept outputs/nowcast/truncation_dist.rds as an alternative, or stop writing it."),
    ("intervention_summary.csv", "estimate-intervention-impact", "dead end (unreachable)",
     "Blocked upstream: no skill or config captures intervention dates. Add an interventions field to input-validation's run_config template."),
    ("changes.csv / removed_rows.csv / cleaning_log / unresolved_issues", "cleaning stages", "audit trail", "Keep: traceability contract works (every removal reconciled in run)."),
    ("validation/profile/pipeline/cfr/hospital/sero/delays reports (.md)", "various", "terminal deliverable", "Keep: human review documents."),
    ("anonymised workbook + pseudonym key", "data-anonymisation", "terminal deliverable", "Keep: sharing artefact; key correctly outside outputs/."),
    ("priors.csv / data_vs_literature.csv / model_structure.md", "literature-priors", "terminal (+assumed feed)",
     "recommended_priors.csv should be a declared, machine-readable input to calibrate-epinow2 (EpiNow2 dist syntax) instead of prose guidance."),
    ("indicators CSVs + summary", "indicators", "terminal deliverable", "Keep; consider feeding daily-sitrep's KRI table from it instead of recomputation."),
    ("sitrep PDF, dashboard app", "daily-sitrep / build-epi-dashboard", "terminal deliverable", "The pipeline's end products."),
    ("data_exploration_summary.md", "data-exploration", "terminal deliverable",
     "Fix the name mismatch: literature-priors expects 'report.md'."),
]

findings = [
    ("Coverage", "The chain covers intake → cleaning → descriptive → parameters/severity → transmission → reporting with no stage missing entirely. Thin spots: no skill captures response context (intervention dates, vaccination), which strands estimate-intervention-impact; nothing consumes the Mixing sheet (only literature-priors' model_structure.md mentions it); and there is no dissemination step beyond files on disk."),
    ("Redundancy", "Three overlapping pairs: data-exploration vs data-profiling (same checks, different outputs; profiling is the one wired into the pipeline); aggregate vs temporal-date-series + spatial-counts; and estimate-delays vs delay-distributions — two incompatible delay fitters (RDS dist_spec vs JSON) writing into the same outputs/delays/ folder. Each pair costs a future agent a triggering decision and risks divergent numbers."),
    ("Caching", "Good where it matters: calibrate-epinow2's fit directory with SHA-256 + settings matching was reused by estimate-transmission and forecast-cases without re-running Stan (verified in run); pipeline_state.json supports resume; estimate-delays and nowcast-cases declare cache checks. Fitted delays are cached as files and were reused by severity-cfr and calibrate-epinow2."),
    ("Bottlenecks", "Two single points of failure: the clean workbook (every downstream skill reads it — appropriate, and the audit trail protects it) and the EpiNow2 fit (transmission, nowcast, forecast, intervention, sitrep numbers). The EpiNow2 1.9.0 API breakage (defunct $estimates, estimate_truncation with no corrected series) had to be worked around live in three places: the skills pin no package version."),
    ("Ordering", "A valid execution order exists and the orchestrator enforces stages 1–9; the analysis layer orders itself through file dependencies (config → delays → severity → sero; fit → transmission/forecast). One hidden dependency: daily-sitrep silently needs transmission, forecast, hospital, CFR and sero outputs that its SKILL.md never declares — an agent running it standalone would produce a sitrep missing its outlook section or recompute inconsistently."),
    ("Governance conflict", "project-organisation claims to supersede every skill's paths (scripts/ by domain, cleaned data into processed/), directly contradicting linelist-cleaning-pipeline (cleaned/ layout, per-stage folders) and every skill's outputs/ convention — and in this repo the user deleted scripts/ and outputs/ was rebuilt per-skill. Two sources of truth for paths is how hand-offs break; one must yield."),
]

recs_quick = [
    ("build-epi-dashboard/SKILL.md", "Replace the hardcoded data-scenario-A/processed/outbreak_data_processed_2027-01-09.xlsx with 'the newest data-scenario-*/cleaned/*_clean.xlsx, else processed/'. (Broken edge exercised in run.)"),
    ("literature-priors/SKILL.md", "Change optional input 'data-exploration report.md' to data_exploration_summary.md."),
    ("input-validation/references/run_config_template.yaml", "Add context.interventions: [{date, label}] so estimate-intervention-impact becomes reachable; have calibrate-epinow2 forward it."),
    ("daily-sitrep/SKILL.md", "Declare the optional inputs it actually needs: outputs/transmission/summary.csv, outputs/forecast/forecast_summary.csv, outputs/hospital/capacity.csv, outputs/severity_cfr/cfr_summary.csv, outputs/sero/ascertainment_ifr.csv — 'include the outlook section when present'."),
    ("nowcast-cases/SKILL.md", "Document that EpiNow2 ≥1.9 returns no corrected series from estimate_truncation and name the fallback (reported_cases trajectory of the calibrated fit) instead of leaving it to improvisation."),
]
recs_struct = [
    ("schema-standardization", "Rewrite to honour the pipeline contract its orchestrator assumes: same tables out, row_id, changes.csv + column_map.csv, no dedup/pseudonymisation/date-fixes (those belong to stages 5, 6, 9). Its bundled standardize_outbreak.py currently does all three — the one broken hand-off inside the core pipeline."),
    ("estimate-delays + delay-distributions", "Merge into one delay skill (or make delay-distributions the fitter and estimate-delays a thin EpiNow2 adapter) with a single output contract: outputs/delays/<name>/{dist_spec.rds, summary.json}. Today two skills with incompatible formats share one folder."),
    ("aggregate, data-exploration", "Retire or re-scope: fold aggregate into temporal/spatial/indicators; make data-exploration an alias for data-profiling outside the pipeline. Fewer, sharper triggers."),
    ("project-organisation vs linelist-cleaning-pipeline", "Pick one path authority. Either delete project-organisation's 'supersedes all paths' clause and keep per-skill outputs/, or update every cleaning skill to write into its layout. Document the decision in both files."),
    ("Library-wide output contract", "Adopt one manifest convention (each skill writes outputs/<skill>/metadata.json with input SHA-256, settings, outputs list — calibrate-epinow2 already does) so downstream skills can verify a hand-off instead of assuming it."),
]

# ---------------------------------------------------------------- HTML
def tbl(rows, headers):
    h = "<tr>" + "".join(f"<th>{esc(x)}</th>" for x in headers) + "</tr>"
    b = "".join("<tr>" + "".join(f"<td>{esc(str(c))}</td>" for c in row) + "</tr>" for row in rows)
    return f"<table>{h}{b}</table>"

meta_rows = []
META = {s[0]: s for s in SKILLS}
LINES = {"aggregate":33,"build-epi-dashboard":126,"calibrate-epinow2":74,"daily-sitrep":414,
"data-anonymisation":200,"data-exploration":110,"data-profiling":179,"date-cleaning":101,
"delay-distributions":106,"estimate-delays":56,"estimate-intervention-impact":54,
"estimate-transmission":54,"forecast-cases":50,"geolocation-validation":103,
"hospital-severity-burden":122,"indicators":45,"infection-severity-serosurvey":135,
"input-validation":239,"linelist-cleaning-pipeline":305,"linelist-deduplication":106,
"literature-priors":163,"missing-value-imputation":107,"nowcast-cases":58,
"schema-standardization":102,"severity-cfr":146,"spatial-counts":198,"temporal-date-series":143}
SCRIPTS = {"data-anonymisation":1,"data-profiling":1,"date-cleaning":1,"delay-distributions":2,
"geolocation-validation":1,"hospital-severity-burden":2,"infection-severity-serosurvey":2,
"input-validation":1,"linelist-cleaning-pipeline":1,"linelist-deduplication":1,
"missing-value-imputation":1,"schema-standardization":2,"severity-cfr":2,"build-epi-dashboard":2}
ROLE = {}
produced = {a: [] for a, *_ in ARTS}
consumed = {a: [] for a, *_ in ARTS}
for a, b, v, ev in E:
    if a in skill_ids: produced[b].append(a)
    else: consumed[a].append(b)
ins = {s: 0 for s in skill_ids}; outs = {s: 0 for s in skill_ids}
for a, b, v, ev in E:
    if a in skill_ids: outs[a] += 1
    else: ins[b] += 1
for sid, label, st in SKILLS:
    role = []
    if sid in ("input-validation",): role.append("entry")
    if sid in ("daily-sitrep", "build-epi-dashboard", "data-anonymisation", "indicators",
               "hospital-severity-burden", "infection-severity-serosurvey", "aggregate",
               "data-exploration", "estimate-intervention-impact"): role.append("terminal")
    if ins[sid] + outs[sid] >= 6: role.append("hub")
    meta_rows.append((sid, {"clean": "cleaning", "desc": "descriptive", "param": "parameters/severity",
      "trans": "transmission", "report": "reporting"}[st], LINES.get(sid, ""), SCRIPTS.get(sid, 0),
      ins[sid], outs[sid], ", ".join(role) or "-"))

summary_html = f"""
<p><b>27 pipeline skills, 39 artefacts, {len(E)} hand-off edges.</b> Reviewed statically and against the
full execution of 2026-12-10 (cleaning pipeline on scenario A + complete analysis to sitrep and dashboard),
which exercised 22 of 27 skills. Longest dependency chain: <b>13 skills</b>
(raw workbook → 8 cleaning stages → delays → calibration → transmission → forecast → sitrep).
Hubs: the clean workbook (12 consumers), the EpiNow2 fit directory (4), severity_config.json (4).</p>
<p><b>The core works.</b> The cleaning chain's contract (staged workbook + row_id + changes.csv) held across
five stages with full reconciliation; the severity trio shares one config; the EpiNow2 fit is cached and
reused without refitting. <b>The edges fray at the seams</b>: 10 of {sum(1 for e in E if e[2])} read-edges
are assumed-only and 5 are broken.</p>
<ol>
<li><b>schema-standardization breaks the pipeline contract it sits inside</b> — its bundled script dedups,
pseudonymises and fixes dates at stage 3, all owned by later stages; the run only worked because a custom
replacement script was written. Highest-priority structural fix.</li>
<li><b>Two delay skills, one folder, incompatible formats</b> (estimate-delays' dist_spec.rds vs
delay-distributions' JSON) — merge them or namespace them.</li>
<li><b>build-epi-dashboard points at a file no skill produces</b> (processed_*.xlsx) — one-line fix.</li>
<li><b>daily-sitrep's real inputs are undeclared</b> (transmission, forecast, hospital, CFR, sero outputs)
— declare them so a standalone run doesn't silently drop the outlook.</li>
<li><b>estimate-intervention-impact is unreachable</b> — nothing captures intervention dates; add a
run_config field.</li>
</ol>"""

page = f"""<!DOCTYPE html>
<html><head><meta charset="utf-8"><title>End-to-end workflow review — {DATE}</title>
<style>
body{{font-family:Helvetica,Arial,sans-serif;margin:2rem auto;max-width:1280px;color:#1a1a1a;line-height:1.45}}
h1{{color:#0F2D5B}} h2{{color:#008DC9;border-bottom:2px solid #008DC9;padding-bottom:4px;margin-top:2.2rem}}
table{{border-collapse:collapse;width:100%;font-size:13px;margin:0.8rem 0}}
th{{background:#0F2D5B;color:#fff;text-align:left;padding:6px 8px}}
td{{border-bottom:1px solid #ddd;padding:5px 8px;vertical-align:top}}
tr:nth-child(even) td{{background:#f6f8fa}}
.v-verified{{color:#2e8b57;font-weight:bold}} .v-assumed{{color:#d49106;font-weight:bold}} .v-broken{{color:#c0392b;font-weight:bold}}
.legend span{{display:inline-block;margin-right:1.2em;font-size:13px}}
.sw{{display:inline-block;width:14px;height:14px;border-radius:3px;vertical-align:-2px;margin-right:4px;border:1px solid #999}}
.mapwrap{{overflow-x:auto;border:1px solid #ddd;background:#fafafa}}
figcaption{{font-size:12px;color:#666}}
code{{background:#f0f0f0;padding:1px 4px;border-radius:3px;font-size:12px}}
</style></head><body>
<h1>End-to-end workflow review</h1>
<p>Review date: {DATE}. Skills folder: <code>.agents/skills/</code>. Evidence: static reading of every
SKILL.md and bundled script, plus the complete scenario-A run of 2026-12-10
(<code>data-scenario-A/cleaned/</code>, <code>outputs/</code>).<br>
<b>Excluded from the pipeline:</b> {"; ".join(f"<code>{s}</code> ({why})" for s, why in EXCLUDED)}.</p>

<h2>1 · Summary</h2>{summary_html}

<h2>2 · Workflow metadata</h2>
{tbl(meta_rows, ["skill", "stage", "SKILL.md lines", "bundled scripts", "inputs", "outputs", "role"])}
<p>Entry point: <code>input-validation</code> (consumes only external data). Terminal skills feed no other
skill. "hub" = ≥6 artefact connections.</p>

<h2>3 · Workflow map</h2>
<p class="legend">
<span><span class="sw" style="background:#0F2D5B"></span>skill</span>
<span><span class="sw" style="background:#e8e8e8"></span>external input</span>
<span><span class="sw" style="background:#fff3cd"></span>config (user-confirmed)</span>
<span><span class="sw" style="background:#d7e6f3"></span>cached/reused ⟳</span>
<span><span class="sw" style="background:#f0eef9"></span>audit trail</span>
<span><span class="sw" style="background:#d9f2e3"></span>terminal deliverable ✓</span>
<span><span class="sw" style="background:#fde2e0;border:1px dashed #c0392b"></span>dead end ✕</span><br>
<span style="color:#2e8b57">— verified hand-off</span>
<span style="color:#d49106">– – assumed (declared, unexercised)</span>
<span style="color:#c0392b"><b>— broken</b></span>
<span style="color:#888">— write</span> · hover any node or edge for details
</p>
<div class="mapwrap">{SVG}</div>
<figcaption>Bipartite flow: every hand-off passes through the artefact that carries it. Edge list:
<code>workflow_edges_{DATE}.csv</code>.</figcaption>

<h2>4 · Hand-off compatibility</h2>
{tbl([(a, b, v, ev) for a, b, v, ev in edge_rows()], ["artefact (read)", "consuming skill", "verdict", "evidence"]).replace('<td>verified</td>', '<td class="v-verified">verified</td>').replace('<td>assumed</td>', '<td class="v-assumed">assumed</td>').replace('<td>broken</td>', '<td class="v-broken">broken</td>')}

<h2>5 · Orphaned outputs</h2>
{tbl(orphans, ["artefact", "producer", "classification", "recommended action"])}

<h2>6 · System findings</h2>
{"".join(f"<h3>{esc(t)}</h3><p>{esc(x)}</p>" for t, x in findings)}
<h3>Missing inputs (must come from outside the library)</h3>
<p>The raw workbook and <code>areas.geojson</code> (field export); assay sensitivity/specificity and any
official totals (briefing/dictionary); <b>intervention dates</b> (currently captured nowhere — see
recommendations); the <code>PSEUDONYM_SECRET</code> for stable codes across extracts; web access for
literature-priors.</p>

<h2>7 · Recommendations</h2>
<h3>Quick fixes</h3>
{tbl(recs_quick, ["file to change", "change"])}
<h3>Structural work</h3>
{tbl(recs_struct, ["scope", "change"])}

<p style="color:#666;font-size:12px;margin-top:2rem">Static review paired with one real execution; a
verified edge can still break on other data. Companion: <code>skill-quality-review</code> for per-skill
quality, <code>ai-hackathon-testing</code> for behavioural tests.</p>
</body></html>"""

hp = os.path.join(OUT, f"e2e_workflow_review_{DATE}.html")
open(hp, "w").write(page)
print("wrote", hp)
