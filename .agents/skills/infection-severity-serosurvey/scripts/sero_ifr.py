"""Seroprevalence, case ascertainment and infection fatality ratio (IFR).

    python3 sero_ifr.py --config sero_config.json --out outputs/sero_ifr \
        [--cfr-summary outputs/severity_cfr/cfr_summary.csv]

1. Seroprevalence corrected for assay sensitivity/specificity (Rogan-Gladen),
   overall and by group.
2. Ascertainment (share of infections detected as confirmed cases), main
   estimate by direct count:
       confirmed participants
       / (confirmed participants + test-corrected infected among the others).
   Confirmed cases are infected by definition, so their antibody result is not
   used: confirmed cases are often bled before they seroconvert (antibodies
   appear about two weeks after ONSET, which is later than after infection).
   If an exposure date is given (exposure_date), the infected share among the
   others is estimated only from those sampled at least late_sampling_days
   after exposure, who have had time to seroconvert.
   The older serology-ratio estimator (corrected infected among confirmed /
   among all) is reported as a LOWER bound: it is biased low whenever
   confirmed participants are bled before seroconverting. Timing tables,
   linkage, exclusion and assay sensitivity rows are always reported.
3. IFR = CFR x ascertainment for every row.
Uncertainty: bootstrap that resamples whole clusters (e.g. contacts named by
the same case) if a cluster column is given, with assay and CFR uncertainty.
See ../references/methods.md.
"""
from __future__ import annotations

import argparse
import sys
from pathlib import Path

import matplotlib
matplotlib.use("Agg")
import matplotlib.pyplot as plt
import numpy as np
import pandas as pd
from matplotlib.ticker import PercentFormatter

sys.dont_write_bytecode = True  # keep the skill folder clean
sys.path.insert(0, str(Path(__file__).resolve().parent))
from epi_common import load_config, load_linelist, read_table, wilson  # noqa: E402


def rg(p, se, sp):
    return np.clip((p + sp - 1) / (se + sp - 1), 0, 1)


def rg_count(g, se, sp):
    """Test-corrected number infected in a group."""
    return len(g) * rg(g.pos.mean(), se, sp) if len(g) else 0.0


def main() -> None:
    ap = argparse.ArgumentParser(description=__doc__,
                                 formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("--config", required=True)
    ap.add_argument("--cfr-summary", default=None,
                    help="cfr_summary.csv from the severity-cfr skill (first row used)")
    ap.add_argument("--n-boot", type=int, default=2000)
    ap.add_argument("--out", default="outputs/sero_ifr")
    a = ap.parse_args()
    cfg = load_config(a.config)
    out = Path(a.out)
    out.mkdir(parents=True, exist_ok=True)
    rng = np.random.default_rng(cfg.get("seed", 1))
    log = []

    # ---------------------------------------------------------------- serosurvey
    sc = cfg["serosurvey"]
    sero = read_table(sc["path"], sc.get("sheet"))
    # Copy mapped columns into their roles; keep the originals for linkage keys.
    for role, col in sc["columns"].items():
        if col:
            if col not in sero:
                sys.exit(f"Serosurvey column '{col}' not found: {list(sero.columns)}")
            sero[role] = sero[col]
    pos_codes = {str(c).lower() for c in sc.get("positive", ["positive", "pos", "1", "true"])}
    neg_codes = {str(c).lower() for c in sc.get("negative", ["negative", "neg", "0", "false"])}
    r = sero["result"].astype(str).str.strip().str.lower()
    sero["pos"] = np.where(r.isin(pos_codes), 1, np.where(r.isin(neg_codes), 0, np.nan))
    if sero["pos"].isna().any():
        log.append(f"WARNING: {int(sero['pos'].isna().sum())} results not recognised as "
                   "positive/negative: excluded. Set serosurvey.positive / negative.")
    sero = sero.dropna(subset=["pos"]).copy()
    if sc.get("dedupe_on"):
        n0 = len(sero)
        sero = sero.drop_duplicates(subset=sc["dedupe_on"])
        log.append(f"Duplicate participants removed: {n0 - len(sero)}")
    if "sampled" in sero:
        sero["sampled"] = pd.to_datetime(sero["sampled"], errors="coerce")
    assay = cfg["assay"]
    se0, sp0 = assay["sensitivity"], assay["specificity"]
    log.append(f"Participants: {len(sero)}, seropositive {int(sero.pos.sum())}. "
               f"Assay Se={se0}, Sp={sp0} (source: "
               f"{assay.get('source', 'NOT STATED - add a source')})")
    if not (assay.get("sensitivity_n") and assay.get("specificity_n")):
        log.append("Assay validation sample sizes not given: Se/Sp treated as exact in "
                   "the CIs; see the assay sensitivity rows instead.")
    if se0 + sp0 <= 1:
        sys.exit("Se + Sp must exceed 1 for the correction to be defined.")
    if sero.pos.mean() <= 1 - sp0:
        log.append("CHECK: raw positivity is at or below the false-positive rate "
                   "(1 - Sp): corrected prevalence is 0; infection is rare or absent.")

    # Extra tables joined to the participants (e.g. contact tracing records).
    for ex in cfg.get("extra_links", []):
        other = read_table(ex["path"], ex.get("sheet"))
        keep = ex["other_on"] + ex["columns"]
        other = other[keep].drop_duplicates(ex["other_on"])
        n0 = len(sero)
        sero = sero.merge(other, left_on=ex["sero_on"], right_on=ex["other_on"],
                          how="left", suffixes=("", "_x"))
        matched = sero[ex["columns"][0]].notna().sum()
        log.append(f"Linked to {ex.get('sheet', ex['path'])}: {matched} of {n0} matched; "
                   f"columns {ex['columns']}")

    # Exposure date (e.g. last contact with the naming case): used to check
    # whether participants were bled late enough to have antibodies.
    exp_col = cfg.get("exposure_date")
    late = int(cfg.get("late_sampling_days", 21))
    if exp_col:
        if exp_col not in sero:
            sys.exit(f"exposure_date column '{exp_col}' not found in the serosurvey or "
                     "extra_links columns.")
        sero["_days_exp"] = (sero["sampled"] - pd.to_datetime(sero[exp_col], errors="coerce")).dt.days
        n_na = int(sero["_days_exp"].isna().sum())
        log.append(f"Exposure date '{exp_col}': days from exposure to sampling known for "
                   f"{len(sero) - n_na} of {len(sero)} participants; range "
                   f"{sero['_days_exp'].min():.0f} to {sero['_days_exp'].max():.0f} days. "
                   f"Late-sampled = at least {late} days.")
        if (sero["_days_exp"] < 0).any():
            log.append(f"CHECK: {int((sero['_days_exp'] < 0).sum())} participants were "
                       "sampled before their recorded exposure date.")

    # ---------------------------------------------------------------- line list link
    sero = sero.drop(columns=[c for c in ("class_std", "onset", "outcome_std",
                                          "outcome_date") if c in sero])
    sero["class_std"] = np.nan
    if cfg.get("link"):
        lk = cfg["link"]
        ll, llog = load_linelist(cfg["linelist_config"] if isinstance(
            cfg.get("linelist_config"), dict) else load_config(cfg["linelist_config"]))
        log.append("Line list: " + "; ".join(x for x in llog[:2]))
        cols = lk["linelist_on"] + ["class_std"] + [c for c in ("onset", "outcome_std",
                                                               "outcome_date") if c in ll]
        right = ll[cols].drop_duplicates(lk["linelist_on"])
        dupkeys = int(ll[lk["linelist_on"]].dropna().duplicated().sum())
        if dupkeys:
            log.append(f"CHECK: {dupkeys} line-list records share a linkage key with "
                       "another record: links for those keys are ambiguous.")
        m = sero.drop(columns=["class_std"]).merge(
            right, left_on=lk["sero_on"], right_on=lk["linelist_on"], how="left",
            suffixes=("", "_ll"))
        sero["class_std"] = m["class_std"].to_numpy()
        if "onset" in m:
            sero["onset"] = pd.to_datetime(m["onset"]).to_numpy()
        for c in ("outcome_std", "outcome_date"):
            if c in m:
                sero[c] = m[c].to_numpy()
        # Sample date vs death date: a sample taken after a recorded death is
        # impossible. It means a wrong link, a wrong date, or a sample taken
        # from someone else. Never assume the dead were not bled.
        if {"outcome_std", "outcome_date", "sampled"} <= set(sero.columns):
            dead = sero[sero.outcome_std.eq("death")].copy()
            dd = (pd.to_datetime(dead.outcome_date) - dead.sampled).dt.days
            cats = pd.Series(np.select([dd.isna(), dd < 0, dd == 0], [
                "death date or sample date missing", "death BEFORE sampling (impossible)",
                "died on the sampling day"], "died after sampling"), index=dead.index)
            tab = pd.crosstab(dead["class_std"].fillna("not in line list"), cats)
            log.append(f"CHECK sample date vs death date ({len(dead)} participants linked "
                       f"to a recorded death; keys never printed):\n{tab.to_string()}")
            nbad = int((dd < 0).sum())
            if nbad:
                log.append(f"CHECK: {nbad} participants have a death date BEFORE their "
                           "sample date. Report this as a data-integrity problem (wrong "
                           "link, wrong date, or sample from another person). It must be "
                           "resolved before the IFR is used. Do NOT conclude that "
                           "survivor bias is limited.")
            sero["_sampled_after_death"] = False
            sero.loc[dead.index[(dd < 0).to_numpy()], "_sampled_after_death"] = True
        tab = pd.crosstab(sero["class_std"].fillna("not in line list"),
                          sero["pos"].map({1: "sero+", 0: "sero-"}))
        log.append(f"Participants linked to the line list (keys never printed):\n"
                   f"{tab.to_string()}")
    elif sc["columns"].get("case_flag"):
        flag = sero["case_flag"].astype(str).str.lower().isin(
            ["true", "1", "yes", "y", "confirmed"])
        sero["class_std"] = np.where(flag, "confirmed", np.nan)
    sero["confirmed"] = sero["class_std"].eq("confirmed")
    nf = cfg.get("notified_flag")
    if nf and nf in sero:
        nflag = sero[nf].astype(str).str.lower().isin(["true", "1", "yes", "y"])
        unl = int((nflag & sero["class_std"].isna()).sum())
        if unl:
            log.append(f"CHECK: {unl} participants are flagged as notified cases "
                       f"({nf}) but have no line-list match. Counted as not confirmed in "
                       "the main analysis; see the sensitivity row.")
    else:
        nflag = pd.Series(False, index=sero.index)

    n_conf = int(sero.confirmed.sum())
    lag = int(cfg.get("seroconversion_days", 14))
    timing = pd.DataFrame()
    if n_conf:
        n_cneg = int((sero.confirmed & (sero.pos == 0)).sum())
        log.append(f"Confirmed participants: {n_conf}; seronegative {n_cneg} (about "
                   f"{(1 - se0) * n_conf:.0f} expected from assay sensitivity).")
        if {"onset", "sampled"} <= set(sero.columns):
            c = sero[sero.confirmed & sero.onset.notna() & sero.sampled.notna()].copy()
            c["days"] = (c.sampled - c.onset).dt.days
            bins = [-1000, 6, 13, 20, 27, 10000]
            labs = ["<7", "7-13", "14-20", "21-27", "28+"]
            c["bin"] = pd.cut(c.days, bins, labels=labs)
            timing = c.groupby("bin", observed=False).agg(n=("pos", "size"),
                                                          positive=("pos", "sum"))
            timing["share_positive"] = timing.positive / timing.n.replace(0, np.nan)
            early = int((c.days < lag).sum())
            log.append(f"Seropositivity among confirmed participants by days from onset "
                       f"to sampling:\n{timing.to_string()}\n{early} confirmed "
                       f"participants were sampled less than {lag} days after onset, "
                       "before antibodies are expected.")
        elif n_cneg > 2 * (1 - se0) * n_conf + 3:
            log.append("CHECK: more seronegative confirmed cases than the assay explains, "
                       "and no dates to test whether sampling was too early.")

    # Seropositivity by days from exposure to sampling, confirmed vs others.
    # If confirmed participants reach their plateau later than the others, the
    # serology-ratio estimator is biased low (see methods.md).
    timing_exp = pd.DataFrame()
    if exp_col:
        e = sero[sero["_days_exp"].notna()].copy()
        e["group"] = np.where(e.confirmed, "confirmed", "not confirmed")
        e["bin"] = pd.cut(e["_days_exp"], [-1000, 13, 17, 20, 24, 28, 10000],
                          labels=["<14", "14-17", "18-20", "21-24", "25-28", "29+"])
        timing_exp = (e.groupby(["group", "bin"], observed=False)
                      .agg(n=("pos", "size"), positive=("pos", "sum")))
        timing_exp["share_positive"] = timing_exp.positive / timing_exp.n.replace(0, np.nan)
        log.append("Seropositivity by days from exposure to sampling (raw):\n"
                   f"{timing_exp.to_string()}\nIf positivity among confirmed participants "
                   "is still rising where the others have levelled off, confirmed cases "
                   "seroconvert later relative to sampling and the serology-ratio estimator "
                   "is biased low. The main estimator does not use serology of confirmed cases.")

    # ---------------------------------------------------------------- ascertainment
    def asc_direct(g, se, sp, late_days=None):
        rest = g[~g.confirmed]
        ref = rest
        if late_days is not None and "_days_exp" in g:
            ref = rest[rest["_days_exp"] >= late_days]
        if not len(ref):
            return np.nan
        inf = g.confirmed.sum() + rg_count(ref, se, sp) / len(ref) * len(rest)
        return g.confirmed.sum() / inf if inf else np.nan

    def asc_main(g, se, sp):
        den = rg_count(g, se, sp)
        return min(rg_count(g[g.confirmed], se, sp) / den, 1.0) if den else np.nan

    late_main = late if exp_col else None
    main_fn = lambda g, se, sp: asc_direct(g, se, sp, late_main)  # noqa: E731

    def asc_notified(g, se, sp):
        k = g.confirmed | g["_nflag"] | g.class_std.isin(["suspected", "probable"])
        return main_fn(g.assign(confirmed=k), se, sp)

    sero["_nflag"] = nflag.to_numpy()
    main_label = ("Main: confirmed counted as infected; others from serology"
                  + (f" in those sampled >= {late} d after exposure" if exp_col else
                     " (no exposure date: others bled too early are missed, so this "
                     "leans high)"))
    scen = [(main_label, sero, main_fn, se0, sp0)]
    if exp_col:
        scen.append(("Sensitivity: others from serology in all, no timing restriction",
                     sero, lambda g, se, sp: asc_direct(g, se, sp, None), se0, sp0))
        for d in sorted({lag, late + 4} - {late}):
            scen.append((f"Sensitivity: late-sampled threshold {d} d",
                         sero, lambda g, se, sp, d=d: asc_direct(g, se, sp, d), se0, sp0))
    scen.append(("Lower bound: serology in confirmed / serology in all (biased low if "
                 "confirmed are bled before seroconverting)", sero, asc_main, se0, sp0))
    if nflag.any() or sero.class_std.isin(["suspected", "probable"]).any():
        scen.append(("Sensitivity: suspected/probable and unlinked notified counted as "
                     "confirmed", sero, asc_notified, se0, sp0))
    if "_sampled_after_death" in sero and sero["_sampled_after_death"].any():
        scen.append(("Sensitivity: exclude participants sampled after their recorded death",
                     sero[~sero["_sampled_after_death"]], main_fn, se0, sp0))
    for ex in cfg.get("sensitivity_excludes", []):
        g = sero[~sero[ex["column"]].isin(ex["values"])]
        scen.append((f"Sensitivity: {ex['label']}", g, main_fn, se0, sp0))
        sub = sero[sero[ex["column"]].isin(ex["values"])]
        if len(sub):
            log.append(f"Excluded group '{ex['label']}': {len(sub)} participants, "
                       f"{int(sub.pos.sum())} seropositive.")
    grid = assay.get("grid", {"sensitivity": [round(se0 - 0.03, 3), round(min(se0 + 0.03, 0.999), 3)],
                              "specificity": [round(sp0 - 0.01, 3), round(min(sp0 + 0.01, 0.999), 3)]})
    for v in grid.get("sensitivity", []):
        scen.append((f"Assay: Se = {v}", sero, main_fn, v, sp0))
    for v in grid.get("specificity", []):
        scen.append((f"Assay: Sp = {v}", sero, main_fn, se0, v))

    # CFR for the IFR.
    cfr = None
    if a.cfr_summary:
        s = pd.read_csv(a.cfr_summary).iloc[0]
        k = "co" if pd.notna(s.get("co_cfr", np.nan)) else "adjusted"
        lo, hi = ((s[f"{k}_boot_lo"], s[f"{k}_boot_hi"])
                  if pd.notna(s.get(f"{k}_boot_lo", np.nan)) else (s[f"{k}_lo"], s[f"{k}_hi"]))
        cfr = {"estimate": s[f"{k}_cfr"], "lo": lo, "hi": hi,
               "source": f"{a.cfr_summary} ({s['analysis']}, "
                         f"{'competing-outcomes' if k == 'co' else 'Nishiura'} headline)"}
    elif cfg.get("cfr"):
        cfr = cfg["cfr"]
    if cfr:
        lg = lambda p: np.log(p / (1 - p))  # noqa: E731
        sd = (lg(cfr["hi"]) - lg(cfr["lo"])) / (2 * 1.96)
        cfr_draw = 1 / (1 + np.exp(-(lg(cfr["estimate"]) + sd * rng.standard_normal(a.n_boot))))
        log.append(f"CFR used: {cfr['estimate']:.3f} ({cfr['lo']:.3f}-{cfr['hi']:.3f}); "
                   f"source: {cfr.get('source', 'NOT STATED')}")
    else:
        log.append("No CFR given: IFR not computed (ask the user; do not invent one).")

    # Cluster bootstrap.
    clus = "cluster" if "cluster" in sero else None
    if clus:
        log.append(f"Bootstrap resamples whole clusters ({sero[clus].nunique()} clusters "
                   f"by '{sc['columns'].get('cluster')}').")

    _groups = {}

    def resample(g):
        if not clus:
            return g.iloc[rng.integers(0, len(g), len(g))]
        # Positions of each cluster, computed once per frame. The cache keeps a
        # reference to the frame and checks identity, so a recycled id() of a
        # freed temporary frame can never return another frame's clusters.
        hit = _groups.get(id(g))
        if hit is None or hit[0] is not g:
            codes = pd.factorize(g[clus])[0]
            order = np.argsort(codes, kind="stable")
            bounds = np.searchsorted(codes[order], np.arange(codes.max() + 2))
            hit = (g, [order[bounds[i]:bounds[i + 1]] for i in range(codes.max() + 1)],
                   np.flatnonzero(codes < 0))
            _groups[id(g)] = hit
        _, parts, nan_idx = hit
        pick = rng.integers(0, len(parts), len(parts))
        return g.iloc[np.concatenate([parts[i] for i in pick] + [nan_idx])]

    def draws(n):
        if assay.get("sensitivity_n") and assay.get("specificity_n"):
            se_ = rng.beta(se0 * assay["sensitivity_n"] + 1,
                           (1 - se0) * assay["sensitivity_n"] + 1, n)
            sp_ = rng.beta(sp0 * assay["specificity_n"] + 1,
                           (1 - sp0) * assay["specificity_n"] + 1, n)
            return se_, sp_
        return np.full(n, np.nan), np.full(n, np.nan)

    nb_scen = min(a.n_boot, 500)  # fewer resamples for sensitivity rows
    rows = []
    for i, (label, g, fn, se, sp) in enumerate(scen):
        nb = a.n_boot if i == 0 else nb_scen
        se_d, sp_d = draws(nb)
        est = fn(g, se, sp)
        bs = []
        for j in range(nb):
            s = resample(g)
            bs.append(fn(s, se if np.isnan(se_d[j]) else se_d[j],
                         sp if np.isnan(sp_d[j]) else sp_d[j]))
        bs = np.array(bs, dtype=float)
        row = {"analysis": label, "n": len(g), "ascertainment": est,
               "asc_lo": np.nanpercentile(bs, 2.5), "asc_hi": np.nanpercentile(bs, 97.5)}
        if cfr:
            ifr_d = cfr_draw[:nb] * bs
            row.update({"ifr": cfr["estimate"] * est, "ifr_lo": np.nanpercentile(ifr_d, 2.5),
                        "ifr_hi": np.nanpercentile(ifr_d, 97.5)})
        rows.append(row)
    asc = pd.DataFrame(rows)
    if (asc.ascertainment >= 0.999).any():
        log.append("CHECK: some rows hit the cap of 100% ascertainment: corrected "
                   "infections among confirmed exceed those among all participants.")

    # ---------------------------------------------------------------- prevalence
    if "age" in sero:
        edges = list(cfg.get("age_breaks", [0, 5, 15, 65])) + [np.inf]
        labs = [f"{int(x)}-{int(y) - 1}" if np.isfinite(y) else f"{int(x)}+"
                for x, y in zip(edges[:-1], edges[1:])]
        sero["age_group"] = pd.cut(sero["age"], edges, right=False, labels=labs)
    strata = [s for s in sc.get("strata", ["area", "age_group", "sex"]) if s in sero]
    prow = []
    for name, lev in [("All", "All")] + [(s, l) for s in strata
                                         for l in sero[s].dropna().unique()]:
        g = sero if name == "All" else sero[sero[name] == lev]
        raw = wilson(g.pos.sum(), len(g))
        bs = [rg(resample(g).pos.mean(), se0, sp0) for _ in range(nb_scen)]
        prow.append({"stratum": name, "level": str(lev), "n": len(g),
                     "positive": int(g.pos.sum()), "raw_prev": raw[0], "raw_lo": raw[1],
                     "raw_hi": raw[2], "corrected_prev": rg(g.pos.mean(), se0, sp0),
                     "corrected_lo": np.percentile(bs, 2.5),
                     "corrected_hi": np.percentile(bs, 97.5),
                     "interpretable": len(g) >= 100 and g.pos.sum() >= 10})
    prev = pd.DataFrame(prow)

    prev.to_csv(out / "seroprevalence.csv", index=False)
    asc.to_csv(out / "ascertainment_ifr.csv", index=False)
    if len(timing):
        timing.to_csv(out / "seropositivity_by_days_since_onset.csv")
    if len(timing_exp):
        timing_exp.to_csv(out / "seropositivity_by_days_since_exposure.csv")
    (out / "sero_log.txt").write_text("\n\n".join(log) + "\n")

    # ---------------------------------------------------------------- figure
    # Layout: top row = timing + seroprevalence; bottom row (full width) =
    # IFR by analysis, so its long labels fit without truncation.
    import textwrap
    top = 1 + (len(timing) > 0) + (len(timing_exp) > 0)
    fig = plt.figure(figsize=(5 * top + 3, 0.32 * len(prev) + 0.45 * len(asc) + 5))
    gs = fig.add_gridspec(2, top, height_ratios=[max(len(prev), 6), max(len(asc), 4) * 1.1],
                          width_ratios=[0.8] * (top - 1) + [1.2])
    axes = [fig.add_subplot(gs[0, i]) for i in range(top)] + [fig.add_subplot(gs[1, :])]
    k = 0
    if len(timing):
        ax = axes[k]; k += 1
        x = np.arange(len(timing))
        ci = [wilson(p, n) if n else (np.nan,) * 3 for p, n in zip(timing.positive, timing.n)]
        est = np.array([c[0] for c in ci])
        ax.bar(x, est, color="#7f8c8d")
        ax.errorbar(x, est, yerr=[est - [c[1] for c in ci], [c[2] for c in ci] - est],
                    fmt="none", ecolor="black", capsize=3)
        ax.axhline(se0, ls="--", color="#c0392b", lw=1, label=f"Assay sensitivity ({se0:.0%})")
        ax.set_xticks(x, [f"{l}\n(n={n})" for l, n in zip(timing.index, timing.n)], fontsize=8)
        ax.set_xlabel("Days from onset to blood sample")
        ax.set_ylabel("Seropositive")
        ax.yaxis.set_major_formatter(PercentFormatter(1, decimals=0))
        ax.set_ylim(0, 1.05)
        ax.set_title("Confirmed participants: antibodies by timing", fontsize=10)
        ax.legend(fontsize=8, frameon=False)
    if len(timing_exp):
        ax = axes[k]; k += 1
        for grp, col in [("confirmed", "#c0392b"), ("not confirmed", "#2c3e50")]:
            if grp not in timing_exp.index.get_level_values(0):
                continue
            t = timing_exp.loc[grp]
            ok = t.n.to_numpy() > 0
            x = np.arange(len(t))[ok]
            ci = np.array([wilson(p, n) for p, n in zip(t.positive[ok], t.n[ok])])
            ax.errorbar(x + (0.08 if grp == "confirmed" else -0.08), ci[:, 0],
                        yerr=[ci[:, 0] - ci[:, 1], ci[:, 2] - ci[:, 0]], fmt="o-",
                        color=col, capsize=3, label=grp.capitalize())
        n_early = sum(lo_ < late for lo_ in [-1000, 14, 18, 21, 25, 29])
        ax.axvspan(-0.5, n_early - 0.5, color="#bdc3c7", alpha=0.25, zorder=0,
                   label=f"Bins starting before {late} d (not used for others)")
        labs = list(timing_exp.index.get_level_values(1).unique())
        ax.set_xticks(np.arange(len(labs)), labs, fontsize=8)
        ax.set_xlabel("Days from exposure to blood sample")
        ax.set_ylabel("Seropositive (raw)")
        ax.yaxis.set_major_formatter(PercentFormatter(1, decimals=0))
        ax.set_ylim(0, 1.05)
        ax.set_title("Antibodies by time since exposure, 95% CI", fontsize=10)
        ax.legend(fontsize=8, frameon=False, loc="upper left")
    ax = axes[k]; k += 1
    blocks = prev.stratum.ne(prev.stratum.shift()).cumsum().to_numpy()
    y = -(np.arange(len(prev)) + 0.6 * (blocks - 1)).astype(float)
    ax.errorbar(prev.raw_prev, y + 0.15, xerr=[prev.raw_prev - prev.raw_lo,
                prev.raw_hi - prev.raw_prev], fmt="o", color="#7f8c8d",
                label="Raw seropositive", capsize=2)
    ax.errorbar(prev.corrected_prev, y - 0.15,
                xerr=[(prev.corrected_prev - prev.corrected_lo).clip(lower=0),
                      (prev.corrected_hi - prev.corrected_prev).clip(lower=0)],
                fmt="s", color="#c0392b", label="Corrected for test error", capsize=2)
    ax.set_yticks(y, [f"{l} (n={n})" if s != "All" else f"All (n={n})"
                      for s, l, n in zip(prev.stratum, prev.level, prev.n)], fontsize=8)
    ax.xaxis.set_major_formatter(PercentFormatter(1, decimals=0))
    ax.set_xlim(left=0)
    ax.set_title("Seroprevalence among participants (95% CI)", fontsize=10)
    ax.legend(fontsize=8, frameon=False, loc="lower right")
    ax.grid(axis="x", alpha=0.2)
    ax = axes[k]
    key = "ifr" if cfr else "ascertainment"
    lo, hi = ("ifr_lo", "ifr_hi") if cfr else ("asc_lo", "asc_hi")
    yy = np.arange(len(asc))[::-1]
    for yi, row in zip(yy, asc.itertuples()):
        v, l_, h_ = getattr(row, key), getattr(row, lo), getattr(row, hi)
        c = "#c0392b" if yi == yy[0] else "#7f8c8d"
        ax.errorbar(v, yi, xerr=[[max(v - l_, 0)], [max(h_ - v, 0)]], fmt="o", color=c,
                    capsize=3)
        ax.text(min(h_, 1) + 0.015, yi, f"{v:.0%} ({l_:.0%}-{h_:.0%})", va="center",
                fontsize=7.5, bbox=dict(facecolor="white", edgecolor="none", pad=0.5),
                zorder=5)
    ax.set_yticks(yy, [textwrap.fill(s, 45) for s in asc.analysis], fontsize=7.5)
    if cfr:
        ax.axvline(cfr["estimate"], ls="--", color="#2c3e50", lw=1, zorder=1,
                   label=f"CFR used {cfr['estimate']:.0%} (IFR cannot exceed it)")
        ax.legend(fontsize=8, frameon=False, loc="upper right")
    ax.xaxis.set_major_formatter(PercentFormatter(1, decimals=0))
    ax.set_xlim(0, 1.15)
    ax.set_ylim(-0.7, len(asc) - 0.3)
    ax.set_title(("IFR" if cfr else "Ascertainment") + " by analysis, 95% CI (red = main)",
                 fontsize=10)
    ax.grid(axis="x", alpha=0.2)
    fig.tight_layout()
    fig.savefig(out / "seroprevalence.png", dpi=150, bbox_inches="tight")

    pd.set_option("display.width", 220)
    print("\n\n".join(log))
    print("\nSEROPREVALENCE\n", prev.round(3).to_string(index=False))
    print("\nASCERTAINMENT AND IFR\n", asc.round(3).to_string(index=False))
    print(f"\nWritten to {out}/")


if __name__ == "__main__":
    main()
