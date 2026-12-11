"""Hospital severity and burden from a case line list.

    python3 hospital_burden.py --config severity_config.json --out outputs/modelling/hospital

Estimates:
- the case hospitalisation ratio (CHR);
- the hospital fatality ratio (HFR): naive, resolved, delay-adjusted and
  competing-risks (Aalen-Johansen), with sensitivity analyses;
- onset-to-admission delay and length of stay;
- daily bed occupancy per hospital against capacity, in three scenarios
  (which patients occupy outbreak beds);
- reporting delay of admissions (how incomplete the last days are);
- weekly admissions by case class, admission rates per 100,000 (if a
  population table is given), and referral flows.
See ../references/config.md and ../references/methods.md.
"""
from __future__ import annotations

import argparse
import sys
from pathlib import Path

import matplotlib
matplotlib.use("Agg")
import matplotlib.dates as mdates
import matplotlib.pyplot as plt
import numpy as np
import pandas as pd
from scipy import stats

sys.dont_write_bytecode = True  # keep the skill folder clean
sys.path.insert(0, str(Path(__file__).resolve().parent))
from epi_common import (add_age_group, best_delay_fit, fit_delay, frozen_from_fit,  # noqa: E402
                        load_config, load_linelist, obs_cdf, read_table,
                        reference_date, wilson)


def ratio_row(label, k, n, **extra):
    p, lo, hi = wilson(k, n)
    return {"measure": label, "numerator": k, "denominator": n, "estimate": p,
            "lo": lo, "hi": hi, **extra}


def beta_ci(d: float, u: float) -> tuple[float, float]:
    """Approximate 95% CI for p = d/u where u is an effective denominator.
    Ported from estimate-severity/scripts/cfr.py: guards d == 0 and
    u - d <= 0, where a raw stats.beta.ppf call returns NaN."""
    if u <= 0:
        return (np.nan, np.nan)
    lo = stats.beta.ppf(0.025, d, u - d + 1) if d > 0 else 0.0
    hi = stats.beta.ppf(0.975, d + 1, u - d) if u - d > 0 else 1.0
    return (float(lo), float(hi))


def aalen_johansen(time, event):
    """Competing-risks cumulative incidence of death and recovery.
    time: days from admission to outcome or censoring; event: 'death',
    'recovered' or 'censored'. Returns (CIF death, CIF recovery) at the last
    time. HFR = CIF_d / (CIF_d + CIF_r), i.e. the share of eventual outcomes
    that are deaths, assuming patients still in hospital resemble those with
    the same length of follow-up."""
    t = np.asarray(time, dtype=float)
    e = np.asarray(event)
    s, cd, cr = 1.0, 0.0, 0.0
    for u in np.unique(t[e != "censored"]):
        n = (t >= u).sum()
        dd = ((t == u) & (e == "death")).sum()
        dr = ((t == u) & (e == "recovered")).sum()
        cd += s * dd / n
        cr += s * dr / n
        s *= 1 - (dd + dr) / n
    return cd, cr


def main() -> None:
    ap = argparse.ArgumentParser(description=__doc__,
                                 formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("--config", required=True)
    ap.add_argument("--n-boot", type=int, default=300)
    ap.add_argument("--out", default="outputs/modelling/hospital")
    a = ap.parse_args()
    cfg = load_config(a.config)
    out = Path(a.out)
    out.mkdir(parents=True, exist_ok=True)
    rng = np.random.default_rng(cfg.get("seed", 1))
    df, log = load_linelist(cfg)
    ref = reference_date(cfg, df, log)
    df = add_age_group(df, cfg.get("age_breaks"))
    include = cfg.get("include_classes", ["confirmed"])

    # ---------------------------------------------------------------- admitted
    # Admitted = admission date or hospital recorded (either may be the only
    # field filled in).
    adm_flag = pd.Series(False, index=df.index)
    for r in ("admission", "hospital"):
        if r in df:
            adm_flag |= df[r].notna()
    if not adm_flag.any():
        sys.exit("No admission date or hospital column mapped/filled: cannot run.")
    df["admitted"] = adm_flag
    if "admission" not in df:
        df["admission"] = pd.NaT

    cases = df[df.class_std.isin(include)].copy()
    log.append(f"Classes for severity ratios: {include}; {len(cases)} cases, "
               f"{int(cases.admitted.sum())} admitted")

    # Onset -> admission delay (used for the mature CHR and for imputation).
    oa_fit = None
    if "onset" in df:
        oa = cases[cases.admitted & cases.onset.notna() & cases.admission.notna()]
        try:
            oa_fit, _ = best_delay_fit((oa.admission - oa.onset).dt.days,
                                       (ref - oa.onset).dt.days)
            log.append(f"Onset->admission ({oa_fit['dist']}, truncation-adjusted, "
                       f"n={oa_fit['n']}): mean {oa_fit['mean']:.1f}, median "
                       f"{oa_fit['median']:.1f}, p95 {oa_fit['p95']:.1f} days")
        except ValueError as e:
            log.append(f"Onset->admission not fitted: {e}")

    # Impute missing admission dates for admitted patients (occupancy only).
    df["adm_date"] = df["admission"]
    df["adm_imputed"] = False
    miss = df.admitted & df.admission.isna()
    if miss.any():
        lag = int(round(oa_fit["median"])) if oa_fit else 0
        src = df["onset"] if "onset" in df else pd.Series(pd.NaT, index=df.index)
        fill = src + pd.Timedelta(days=lag)
        if "report" in df:
            fill = fill.fillna(df["report"])
        df.loc[miss, "adm_date"] = fill[miss]
        df.loc[miss & df.adm_date.notna(), "adm_imputed"] = True
        log.append(f"Admitted without an admission date: {int(miss.sum())}; "
                   f"{int(df.adm_imputed.sum())} imputed as onset + {lag} days "
                   f"(or report date); {int((miss & df.adm_date.isna()).sum())} have no "
                   "date at all and are left out of occupancy.")
    cases = df[df.class_std.isin(include)].copy()
    adm = cases[cases.admitted].copy()

    # ---------------------------------------------------------------- ratios
    rows = []
    if oa_fit:
        mature = cases[(ref - cases.onset).dt.days > oa_fit["p95"]]
        rows.append(ratio_row("CHR (cases past p95 onset->admission)",
                              int(mature.admitted.sum()), len(mature)))
    rows.append(ratio_row("CHR (all cases, naive)", int(cases.admitted.sum()), len(cases)))

    d = int((adm.outcome_std == "death").sum())
    r = int((adm.outcome_std == "recovered").sum())
    rows.append(ratio_row("HFR naive (deaths / admitted)", d, len(adm)))
    rows.append(ratio_row("HFR resolved (deaths / deaths+recovered)", d, d + r))
    nad = cases[~cases.admitted]
    rows.append(ratio_row("CFR among cases never admitted",
                          int((nad.outcome_std == "death").sum()), len(nad)))
    rows.append(ratio_row("Share of deaths that occurred without admission",
                          int((nad.outcome_std == "death").sum()),
                          int((cases.outcome_std == "death").sum())))

    # Length of stay by outcome (needed for the competing-risks HFR and occupancy).
    end_col = "discharge" if "discharge" in df else "outcome_date"
    los_rows, med_los = [], {}
    for oc in ("death", "recovered"):
        g = adm[(adm.outcome_std == oc) & adm.admission.notna() & adm[end_col].notna()]
        try:
            f = fit_delay((g[end_col] - g.admission).dt.days,
                          (ref - g.admission).dt.days)
            los_rows.append({"outcome": oc, **{k: f[k] for k in
                             ("n", "dist", "mean", "median", "p95")},
                             "observed_median": (g[end_col] - g.admission).dt.days.median()})
            med_los[oc] = f["median"]
        except ValueError as e:
            los_rows.append({"outcome": oc, "n": len(g), "note": str(e)})
    los = pd.DataFrame(los_rows)
    if end_col == "outcome_date":
        log.append("No discharge date mapped: length of stay uses the outcome date "
                   "(assumes discharge on recovery and death in hospital).")
    p95_stay = float(los.p95.max()) if "p95" in los and los.p95.notna().any() else 60.0

    # Stay end for every admitted record (used by HFR and occupancy).
    def stay_ends(g):
        end = g[end_col].copy()
        known = g.outcome_std.isin(["death", "recovered"])
        imp = known & end.isna() & g.adm_date.notna()
        end[imp] = g.adm_date[imp] + pd.to_timedelta(
            g.outcome_std[imp].map(med_los).fillna(np.nanmedian(list(med_los.values()))
                                                   if med_los else 7).round(), unit="D")
        pend = ~known & end.isna() & g.adm_date.notna()
        stale = pend & ((ref - g.adm_date).dt.days > p95_stay)
        end[stale] = g.adm_date[stale] + pd.Timedelta(
            days=round(np.nanmedian(list(med_los.values())) if med_los else 7))
        end[pend & ~stale] = ref + pd.Timedelta(days=1)  # still in hospital
        return end, int(imp.sum()), int(stale.sum()), int((pend & ~stale).sum())

    # Delay-adjusted HFR (admission -> death, Nishiura method).
    dd = adm[(adm.outcome_std == "death") & adm.admission.notna()
             & adm.outcome_date.notna()]
    try:
        ad_fit = fit_delay((dd.outcome_date - dd.admission).dt.days,
                           (ref - dd.admission).dt.days)
        F = frozen_from_fit(ad_fit)
        t = (ref - adm.adm_date).dt.days.dropna().to_numpy()
        u = float(obs_cdf(F, t).sum())
        d_ok = int(((adm.outcome_std == "death") & adm.adm_date.notna()).sum())
        nish_lo, nish_hi = beta_ci(d_ok, u)
        rows.append({"measure": "HFR delay-adjusted (Nishiura)", "numerator": d_ok,
                     "denominator": u,
                     "estimate": d_ok / u if u > 0 else np.nan,
                     "lo": nish_lo, "hi": nish_hi})
        log.append(f"Admission->death (gamma, truncation-adjusted, n={ad_fit['n']}): "
                   f"mean {ad_fit['mean']:.1f}, p95 {ad_fit['p95']:.1f} days")
    except ValueError as e:
        log.append(f"Delay-adjusted HFR not estimated: {e}")

    # Competing-risks HFR (Aalen-Johansen from admission), with bootstrap.
    def aj_hfr(g, blank_as=None):
        g = g[g.adm_date.notna()].copy()
        if blank_as and "outcome_date" in g:
            b = (g.outcome_std == "pending") & g.outcome_date.notna()
            g.loc[b, "outcome_std"] = blank_as
        end, *_ = stay_ends(g)
        ev = np.where(g.outcome_std.isin(["death", "recovered"]), g.outcome_std, "censored")
        tt = np.where(ev == "censored", (ref - g.adm_date).dt.days,
                      (end - g.adm_date).dt.days)
        cd, cr = aalen_johansen(np.clip(tt, 0, None), ev)
        return cd / (cd + cr) if cd + cr else np.nan

    def aj_row(label, g, blank_as=None):
        est = aj_hfr(g, blank_as)
        bs = [aj_hfr(g.sample(len(g), replace=True, random_state=rng.integers(1e9)),
                     blank_as) for _ in range(a.n_boot)]
        lo, hi = np.nanpercentile(bs, [2.5, 97.5])
        return {"measure": label, "numerator": np.nan, "denominator": len(g),
                "estimate": est, "lo": lo, "hi": hi}

    rows.append(aj_row("HFR competing-risks (Aalen-Johansen)", adm))
    # Headline HFR is a RANGE across the two adjusted methods: AJ keeps
    # long-pending patients at risk (may overstate if they are unrecorded
    # discharges); Nishiura counts every non-death as a survivor (understates
    # if blank outcomes are deaths). Neither is clearly right.
    adj = [r for r in rows if r["measure"] in ("HFR delay-adjusted (Nishiura)",
                                                "HFR competing-risks (Aalen-Johansen)")]
    if len(adj) == 2:
        adj.sort(key=lambda r: r["estimate"])
        lo_m, hi_m = adj[0]["estimate"], adj[1]["estimate"]
        name = lambda r: "Nishiura" if "Nishiura" in r["measure"] else "Aalen-Johansen"
        rows.append({"measure": "HFR headline range (Nishiura to Aalen-Johansen)",
                     "numerator": np.nan, "denominator": np.nan, "estimate": np.nan,
                     "range_lo": lo_m, "range_hi": hi_m,
                     "lo": adj[0]["lo"], "hi": adj[1]["hi"]})
        log.append(f"HEADLINE HFR: report as a range across methods, {lo_m:.1%} "
                   f"({name(adj[0])}) to {hi_m:.1%} ({name(adj[1])}); widest 95% CI "
                   f"{rows[-1]['lo']:.1%}-{rows[-1]['hi']:.1%}. Nishiura counts every "
                   "patient without a recorded death as a survivor; AJ keeps "
                   "long-pending patients at risk. Which is closer depends on whether "
                   "blank/pending outcomes are unrecorded deaths or unrecorded "
                   "discharges: a person must check with the hospitals.")
    # Sensitivity analyses.
    if "outcome_date" in adm:
        nb = int(((adm.outcome_std == "pending") & adm.outcome_date.notna()).sum())
        if nb:
            for lab, v in (("deaths", "death"), ("recoveries", "recovered")):
                rows.append(aj_row(f"Sensitivity: HFR (AJ), {nb} blank outcomes "
                                   f"with a date as {lab}", adm, v))
    wide_cls = [c for c in ("confirmed", "probable", "suspected")
                if (df.class_std == c).any()]
    if set(wide_cls) != set(include):
        wadm = df[df.class_std.isin(wide_cls) & df.admitted]
        rows.append(aj_row(f"Sensitivity: HFR (AJ), {'+'.join(wide_cls)}", wadm))
    ratios = pd.DataFrame(rows)

    # ---------------------------------------------------------------- strata
    pop = None
    pc = cfg.get("population")
    if pc:
        pt = read_table(pc["path"], pc.get("sheet"))
        pop = pt.groupby(pc["area_col"])[pc["pop_col"]].sum()
    srows = []
    for s in [s for s in cfg.get("strata", ["age_group", "sex", "area"]) if s in cases]:
        for lev, g in cases.groupby(s, observed=True):
            ga = g[g.admitted]
            dd_ = int((ga.outcome_std == "death").sum())
            rr_ = int((ga.outcome_std == "recovered").sum())
            chr_, hfr = wilson(int(g.admitted.sum()), len(g)), wilson(dd_, dd_ + rr_)
            row = {"stratum": s, "level": str(lev), "cases": len(g),
                   "admitted": int(g.admitted.sum()), "chr": chr_[0], "chr_lo": chr_[1],
                   "chr_hi": chr_[2], "hfr_resolved": hfr[0], "hfr_lo": hfr[1],
                   "hfr_hi": hfr[2], "reliable": len(g) >= 30 and dd_ + rr_ >= 10}
            if s == "area" and pop is not None and lev in pop.index:
                row["admissions_per_100k"] = 1e5 * g.admitted.sum() / pop[lev]
            srows.append(row)
    strata = pd.DataFrame(srows)
    if pop is not None:
        log.append(f"Admissions per 100,000 residents (all areas): "
                   f"{1e5 * cases.admitted.sum() / pop.sum():.0f}")

    # ---------------------------------------------------------------- reporting delay
    rep_p90 = None
    if "report" in df:
        lag = (df.loc[df.admitted, "report"] - df.loc[df.admitted, "admission"]).dt.days
        lag = lag[lag >= 0]
        if len(lag) >= 20:
            rep_p90 = float(lag.quantile(0.9))
            log.append(f"Admission -> line-list report: median {lag.median():.0f} days, "
                       f"90th percentile {rep_p90:.0f} days. Admissions in the last "
                       f"{rep_p90:.0f} days before {ref.date()} are incomplete: recent "
                       "occupancy and admission counts are underestimates.")

    # ---------------------------------------------------------------- occupancy
    beds = {}
    b = cfg.get("beds")
    if isinstance(b, dict) and "path" in b:
        bt = read_table(b["path"], b.get("sheet"))
        beds = dict(zip(bt[b["hospital_col"]], bt[b["beds_col"]]))
    elif isinstance(b, dict):
        beds = b
    allad = df[df.admitted & df.adm_date.notna()].copy()
    allad["end"], n_imp, n_stale, n_in = stay_ends(allad)
    log.append(f"Occupancy: {n_imp} known outcomes without a date given the median "
               f"stay; {n_stale} pending patients admitted more than {p95_stay:.0f} days "
               f"ago (p95 stay) given the median stay (probably missing follow-up); "
               f"{n_in} pending patients counted as still in hospital.")
    log.append("DIRECTION OF OCCUPANCY ERROR IS UNCERTAIN. Pushing it up: admissions "
               "in the incomplete reporting period are missing. Pushing it down: the "
               f"{n_in} pending patients counted as still in hospital may include "
               "unrecorded discharges or deaths. Say 'current occupancy is uncertain in "
               "both directions'; do not say it is probably higher or lower unless a "
               "hospital census confirms it.")
    allad["h"] = allad["hospital"].fillna("Unknown") if "hospital" in allad else "All"
    # Ruled-out patients leave outbreak beds at their negative test (main scenario).
    end_main = allad["end"].copy()
    if "test" in allad:
        nc = (allad.class_std == "non_case") & allad.test.notna()
        end_main[nc] = np.minimum(allad.loc[nc, "end"],
                                  allad.loc[nc, "test"] + pd.Timedelta(days=1))
    unconf = [c for c in ("probable", "suspected") if (df.class_std == c).any()]
    scen = {
        "lower": (allad.class_std.isin(include), allad["end"],
                  f"{'+'.join(include)} only"),
        "main": (allad.class_std.isin(include + unconf + ["non_case"]), end_main,
                 f"{'+'.join(include + unconf)}; ruled-out patients until their negative test"),
        "upper": (allad.class_std.notna(), allad["end"], "all admitted alerts, whole stay"),
    }
    days = pd.date_range(allad.adm_date.min(), ref)
    occ = {}
    for sname, (mask, ends, _) in scen.items():
        g = allad[mask]
        e = ends[mask]
        occ[sname] = pd.DataFrame({h: [((gg.adm_date <= d) & (e[gg.index] > d)).sum()
                                       for d in days]
                                   for h, gg in g.groupby("h")}, index=days).fillna(0)
        occ[sname]["Total"] = occ[sname].sum(axis=1)
    hs = sorted(set().union(*[set(o.columns) for o in occ.values()]) - {"Total"}) + ["Total"]
    for o in occ.values():
        for h in hs:
            if h not in o:
                o[h] = 0
    cap_rows = []
    for h in hs:
        cap = sum(beds.values()) if h == "Total" and beds else beds.get(h)
        for sname in scen:
            o = occ[sname][h]
            cap_rows.append({"hospital": h, "scenario": sname, "beds": cap,
                             "peak": int(o.max()), "peak_date": o.idxmax().date(),
                             "current": int(o.iloc[-1]),
                             "days_over_capacity": int((o > cap).sum()) if cap else None,
                             "over_in_last_7_days": int((o.iloc[-7:] > cap).sum())
                             if cap else None})
    capacity = pd.DataFrame(cap_rows)
    occ_long = pd.concat({k: v for k, v in occ.items()}, names=["scenario", "date"])

    # ---------------------------------------------------------------- weekly + flows
    wk = df[df.admitted & df.adm_date.notna()].copy()
    wk["week"] = wk.adm_date.dt.to_period("W-SUN").dt.start_time
    weekly = pd.crosstab(wk.week, wk.class_std)
    flows = (pd.crosstab(adm["area"], adm["hospital"].fillna("Unknown"), margins=True)
             if {"area", "hospital"} <= set(adm.columns) else pd.DataFrame())

    # ---------------------------------------------------------------- write
    ratios.to_csv(out / "hospital_ratios.csv", index=False)
    strata.to_csv(out / "hospital_by_stratum.csv", index=False)
    los.to_csv(out / "length_of_stay.csv", index=False)
    occ_long.to_csv(out / "occupancy_daily.csv")
    capacity.to_csv(out / "capacity.csv", index=False)
    weekly.to_csv(out / "weekly_admissions_by_class.csv")
    flows.to_csv(out / "admission_flows.csv")
    (out / "hospital_log.txt").write_text(
        "\n\n".join(log + ["Occupancy scenarios: " + "; ".join(
            f"{k} = {v[2]}" for k, v in scen.items())]) + "\n")

    # Occupancy figure: main line, lower-upper band, capacity, incomplete period.
    from matplotlib.lines import Line2D
    from matplotlib.patches import Patch
    ncol = min(3, len(hs))
    nrow = int(np.ceil(len(hs) / ncol))
    first = days[(occ["upper"]["Total"].to_numpy() > 0).argmax()]
    fig, axes = plt.subplots(nrow, ncol, figsize=(4.2 * ncol, 3.0 * nrow), sharex=True,
                             squeeze=False)
    for ax, h in zip(axes.flat, hs):
        sl = slice(first - pd.Timedelta(days=7), None)
        lo, mid, hi = (occ[s].loc[sl, h] for s in ("lower", "main", "upper"))
        cap = sum(beds.values()) if h == "Total" and beds else beds.get(h)
        ax.fill_between(mid.index, lo, hi, color="#95a5a6", alpha=0.35, lw=0)
        ax.plot(mid.index, mid, color="#2c3e50", lw=1.3)
        title = str(h)
        if cap:
            ax.axhline(cap, color="#c0392b", ls="--", lw=1)
            ax.fill_between(mid.index, cap, mid, where=mid > cap, color="#c0392b",
                            alpha=0.3, lw=0)
            title += f"  (peak {int(mid.max())}/{cap}, {int((mid > cap).sum())} d over)"
        if rep_p90:
            ax.axvspan(ref - pd.Timedelta(days=rep_p90), ref, color="#f1c40f", alpha=0.15,
                       lw=0)
        ax.set_title(title, fontsize=9, fontweight="bold" if h == "Total" else None)
        ax.set_ylim(bottom=0)
        ax.xaxis.set_major_formatter(mdates.DateFormatter("%b\n%Y"))
        ax.tick_params(labelsize=7)
        ax.grid(alpha=0.2)
    for ax in axes.flat[len(hs):]:
        ax.set_visible(False)
    for ax in axes[:, 0]:
        ax.set_ylabel("Patients in hospital", fontsize=8)
    handles = [Line2D([], [], color="#2c3e50", label=f"Main: {scen['main'][2]}"),
               Patch(color="#95a5a6", alpha=0.35, label="Range: lower (confirmed only) to "
                                                         "upper (all alerts)"),
               Line2D([], [], color="#c0392b", ls="--", label="Outbreak beds"),
               Patch(color="#c0392b", alpha=0.3, label="Over capacity (main)")]
    if rep_p90:
        handles.append(Patch(color="#f1c40f", alpha=0.15,
                             label="Incomplete: admissions not yet reported"))
    fig.legend(handles=handles, loc="lower center", ncol=3, fontsize=7.5, frameon=False)
    fig.suptitle(f"Daily bed occupancy by outbreak patients, to {ref.date()}", fontsize=11)
    fig.tight_layout(rect=(0, 0.08, 1, 1))
    fig.savefig(out / "occupancy.png", dpi=150)

    # Severity figure: ratios, by area, weekly admissions.
    show = ratios[~ratios.measure.str.startswith("CHR (all")].iloc[::-1]
    fig, axes = plt.subplots(1, 3, figsize=(18, 6),
                             gridspec_kw={"width_ratios": [1.3, 1, 1]})
    ax = axes[0]
    import textwrap
    for yi, r in enumerate(show.itertuples()):
        m, v, lo, hi = r.measure, r.estimate, r.lo, r.hi
        if "headline range" in m:  # bar from the lower to the higher method
            rl, rh = r.range_lo, r.range_hi
            ax.plot([lo, hi], [yi, yi], color="#c0392b", lw=1, alpha=0.6)
            ax.plot([rl, rh], [yi, yi], color="#c0392b", lw=6, solid_capstyle="butt")
            ax.text(min(hi, 1) + 0.02, yi, f"{rl:.0%}-{rh:.0%}", va="center",
                    fontsize=7, fontweight="bold")
            continue
        c = "#7f8c8d" if ("Share" in m or "never" in m or "Sensitivity" in m) else \
            "#2c3e50" if "CHR" in m else "#c0392b"
        ax.errorbar(v, yi, xerr=[[max(v - lo, 0)], [max(hi - v, 0)]], fmt="o", color=c,
                    capsize=3)
        ax.text(min(hi, 1) + 0.02, yi, f"{v:.0%}", va="center", fontsize=7)
    ax.set_yticks(range(len(show)), [textwrap.fill(m, 42) for m in show.measure],
                  fontsize=6.5)
    ax.set_xlim(0, 1.18)
    ax.set_xlabel("Proportion (95% CI)")
    ax.set_title("Hospital severity (grey = context / sensitivity)", fontsize=10)
    ax.grid(axis="x", alpha=0.2)
    sstr = strata[strata.stratum == cfg.get("hospital_plot_stratum", "area")] \
        if len(strata) else strata
    ax = axes[1]
    if len(sstr):
        y = np.arange(len(sstr))
        for key, lab, c, dy in [("chr", "Admitted (CHR)", "#2c3e50", 0.15),
                                ("hfr", "Died in hospital (HFR, resolved)", "#c0392b",
                                 -0.15)]:
            est = sstr["chr" if key == "chr" else "hfr_resolved"]
            ax.errorbar(est, y + dy, xerr=[(est - sstr[f"{key}_lo"]).clip(lower=0),
                                           (sstr[f"{key}_hi"] - est).clip(lower=0)],
                        fmt="o", color=c, capsize=3, label=lab)
        ax.set_yticks(y, [f"{l} (n={n})" for l, n in zip(sstr.level, sstr.cases)],
                      fontsize=8)
        ax.set_xlim(0, 1)
        ax.set_xlabel("Proportion (95% CI)")
        ax.set_title(f"By {sstr.stratum.iloc[0]}", fontsize=10)
        ax.legend(fontsize=7, loc="upper center", bbox_to_anchor=(0.5, -0.12), ncol=2,
                  frameon=False)
        ax.grid(axis="x", alpha=0.2)
    ax = axes[2]
    cols = {"confirmed": "#2c3e50", "probable": "#8e44ad", "suspected": "#e67e22",
            "non_case": "#bdc3c7"}
    bottom = np.zeros(len(weekly))
    for c in [c for c in cols if c in weekly]:
        ax.bar(weekly.index, weekly[c], bottom=bottom, width=6, color=cols[c],
               label=c.replace("_", "-"))
        bottom += weekly[c].to_numpy()
    if rep_p90:
        ax.axvspan(ref - pd.Timedelta(days=rep_p90), ref, color="#f1c40f", alpha=0.15, zorder=0,
                   lw=0, label="incomplete")
    ax.set_title("Weekly admissions by case class", fontsize=10)
    ax.xaxis.set_major_formatter(mdates.DateFormatter("%b\n%Y"))
    ax.tick_params(labelsize=7)
    ax.legend(fontsize=7, frameon=False, loc="upper left")
    ax.grid(axis="y", alpha=0.2)
    fig.tight_layout()
    fig.savefig(out / "hospital_severity.png", dpi=150)

    pd.set_option("display.width", 220)
    print("\n\n".join(log))
    print("\nRATIOS\n", ratios.round(3).to_string(index=False))
    print("\nBY STRATUM\n", strata.round(3).to_string(index=False))
    print("\nLENGTH OF STAY\n", los.round(2).to_string(index=False))
    print("\nCAPACITY (scenarios: " + "; ".join(f"{k} = {v[2]}" for k, v in scen.items())
          + ")\n", capacity.to_string(index=False))
    print("\nWEEKLY ADMISSIONS (last 6 weeks)\n", weekly.tail(6).to_string())
    if len(flows):
        print("\nRESIDENCE x HOSPITAL\n", flows.to_string())
    print(f"\nWritten to {out}/")


if __name__ == "__main__":
    main()
