"""Estimate the case fatality ratio (CFR): naive, resolved, delay-adjusted
(Nishiura) and, for line lists with outcome dates, a competing-outcomes model
(the headline) that uses every record: deaths, recoveries, pending cases and
records with an outcome date but no outcome type.

    python3 cfr.py --config severity_config.json --out outputs/severity_cfr
    python3 cfr.py --config cfg.json --delay-json outputs/delays/onset_to_death.json

Works on a line list (one row per case) or on aggregated counts by date
(data.format = "aggregate"). See ../references/config.md and methods.md.
"""
from __future__ import annotations

import argparse
import json
import sys
from pathlib import Path

import matplotlib
matplotlib.use("Agg")
import matplotlib.pyplot as plt
import numpy as np
import pandas as pd
from scipy import stats

sys.dont_write_bytecode = True  # keep the skill folder clean
sys.path.insert(0, str(Path(__file__).resolve().parent))
from epi_common import (add_age_group, best_delay_fit, beta_ci, delay_pmf, fit_delay,  # noqa: E402
                        frozen_from_fit, load_config, load_linelist, obs_cdf,
                        read_table, reference_date, wilson)

RELIABLE = 0.7  # min expected share of fatal outcomes already observed
MIN_CASES = 30  # min cases in a group or period to interpret its CFR
MIN_CLOSED = 10  # min closed outcomes (deaths + recoveries)


# ---------------------------------------------------------------- helpers
P_GRID = np.linspace(0.0005, 0.9995, 2000)


def competing(g: pd.DataFrame, Fd, Fr, ref: pd.Timestamp, w: str = "w") -> dict:
    """Competing-outcomes CFR p by maximum likelihood, delays fixed.

    Each case contributes p*a + (1-p)*b:
      death on day x      a = f_d(x)            b = 0
      recovery on day x   a = 0                 b = f_r(x)
      date, no type       a = f_d(x)            b = f_r(x)   (mixture)
      death, no date      a = F_d(t)            b = 0
      recovery, no date   a = 0                 b = F_r(t)
      pending             a = 1 - F_d(t)        b = 1 - F_r(t)  (censored)
    with t = days from anchor to the reference date and f, F the
    day-censored pmf and cdf. 95% CI from the profile likelihood."""
    g = g[g["anchor"].notna()]
    if g.empty:
        return {"co_cfr": np.nan, "co_lo": np.nan, "co_hi": np.nan}
    t = (ref - g["anchor"]).dt.days.to_numpy(dtype=float)
    od = g["outcome_date"] if "outcome_date" in g else pd.Series(pd.NaT, index=g.index)
    x = (od - g["anchor"]).dt.days.to_numpy(dtype=float)
    dated = np.isfinite(x) & (x >= 0) & (x <= t)
    x = np.where(dated, x, 0.0)
    fd, fr = delay_pmf(Fd, x), delay_pmf(Fr, x)
    Cd, Cr = obs_cdf(Fd, t), obs_cdf(Fr, t)
    oc = g["outcome_std"].to_numpy()
    death, rec = oc == "death", oc == "recovered"
    untyped = ~death & ~rec & dated
    pend = ~death & ~rec & ~dated
    a = np.select([death & dated, death, rec, untyped, pend], [fd, Cd, 0.0, fd, 1 - Cd])
    b = np.select([death, rec & dated, rec, untyped, pend], [0.0, fr, Cr, fr, 1 - Cr])
    a, b = np.maximum(a, 1e-300) * (a > 0), np.maximum(b, 1e-300) * (b > 0)
    wt = g[w].to_numpy(dtype=float)
    ll = (wt[:, None] * np.log(np.maximum(np.outer(a, P_GRID)
                                          + np.outer(b, 1 - P_GRID), 1e-300))).sum(0)
    i = int(ll.argmax())
    ok = P_GRID[2 * (ll[i] - ll) <= 3.841]
    return {"co_cfr": float(P_GRID[i]), "co_lo": float(ok.min()), "co_hi": float(ok.max()),
            "co_untyped_dated": float(wt[untyped].sum())}


def estimates(g: pd.DataFrame, F, ref: pd.Timestamp, w: str = "w", Fr=None) -> dict:
    """Naive, resolved, delay-adjusted (Nishiura) and, if a recovery delay is
    given, competing-outcomes CFR for a set of cases (weighted)."""
    n = g[w].sum()
    d = g.loc[g.outcome_std == "death", w].sum()
    r = g.loc[g.outcome_std == "recovered", w].sum()
    t = (ref - g["anchor"]).dt.days.to_numpy(dtype=float)
    ok = np.isfinite(t)
    u = float((g[w].to_numpy()[ok] * obs_cdf(F, t[ok])).sum())
    d_ok = g.loc[(g.outcome_std == "death") & g["anchor"].notna(), w].sum()
    n_ok = g.loc[g["anchor"].notna(), w].sum()
    naive, resolved = wilson(d, n), wilson(d, d + r)
    adj = d_ok / u if u > 0 else np.nan
    lo, hi = beta_ci(d_ok, u)
    co = competing(g, F, Fr, ref, w) if Fr is not None else {}
    return {
        "cases": n, "deaths": d, "recovered": r, "pending": n - d - r, **co,
        "naive_cfr": naive[0], "naive_lo": naive[1], "naive_hi": naive[2],
        "resolved_cfr": resolved[0], "resolved_lo": resolved[1],
        "resolved_hi": resolved[2],
        "adjusted_cfr": adj, "adjusted_lo": lo, "adjusted_hi": hi,
        "expected_resolved_share": u / n_ok if n_ok else np.nan,
        "reliable": bool(n_ok and u / n_ok >= RELIABLE and d + r >= MIN_CLOSED
                         and n >= MIN_CASES),
    }


def get_delay(args, cfg, cases, ref, log):
    """Delay from anchor to death: file > config (literature) > fitted here."""
    if args.delay_json:
        fit = json.loads(Path(args.delay_json).read_text())
        log.append(f"Delay anchor->death from {args.delay_json}: {fit['dist']} "
                   f"mean {fit['mean']:.2f}")
        return fit, False
    if cfg.get("delay"):
        fit = cfg["delay"]
        log.append(f"Delay anchor->death from config: {fit} (source: "
                   f"{fit.get('source', 'NOT STATED - add a source')})")
        return fit, False
    dd = cases[(cases.outcome_std == "death") & cases["anchor"].notna()
               & cases.get("outcome_date", pd.Series(index=cases.index)).notna()]
    delay = (dd["outcome_date"] - dd["anchor"]).dt.days
    fit = fit_delay(delay, (ref - dd["anchor"]).dt.days, cfg.get("delay_dist", "gamma"))
    log.append(f"Delay anchor->death fitted here (right-truncation adjusted, "
               f"{fit['dist']}, n={fit['n']}): mean {fit['mean']:.2f}, median "
               f"{fit['median']:.2f}, p95 {fit['p95']:.2f}")
    return fit, True


def get_recovery_delay(args, cfg, cases, ref, log):
    """Delay from anchor to recovery: file > config > fitted here (best AIC).
    Returns (fit or None, fitted_here)."""
    if args.recovery_delay_json:
        fit = json.loads(Path(args.recovery_delay_json).read_text())
        log.append(f"Delay anchor->recovery from {args.recovery_delay_json}: "
                   f"{fit['dist']} mean {fit['mean']:.2f}")
        return fit, False
    if cfg.get("recovery_delay"):
        fit = cfg["recovery_delay"]
        log.append(f"Delay anchor->recovery from config: {fit} (source: "
                   f"{fit.get('source', 'NOT STATED - add a source')})")
        return fit, False
    if "outcome_date" not in cases:
        return None, False
    rr = cases[(cases.outcome_std == "recovered") & cases["anchor"].notna()
               & cases["outcome_date"].notna()]
    delay = (rr["outcome_date"] - rr["anchor"]).dt.days
    ok = delay >= 0
    if ok.sum() < MIN_CLOSED:
        log.append(f"Only {int(ok.sum())} recoveries with dates: competing-outcomes "
                   "model not fitted; headline falls back to the delay-adjusted "
                   "(Nishiura) CFR excluding records with an outcome date but no outcome.")
        return None, False
    fit, _ = best_delay_fit(delay[ok], (ref - rr.loc[ok.index[ok], "anchor"]).dt.days)
    log.append(f"Delay anchor->recovery fitted here (right-truncation adjusted, best "
               f"AIC {fit['dist']}, n={fit['n']}): mean {fit['mean']:.2f}, median "
               f"{fit['median']:.2f}, p95 {fit['p95']:.2f}")
    return fit, True


# ---------------------------------------------------------------- line list
def run_linelist(args, cfg, out):
    df, log = load_linelist(cfg)
    ref = reference_date(cfg, df, log)
    if "outcome" not in cfg["columns"]:
        sys.exit("An outcome column is required for a CFR.")
    df = add_age_group(df, cfg.get("age_breaks"))

    # Anchor date for the delay (onset by default); impute from a fallback
    # date using the median delay between them when the anchor is missing.
    anchor = cfg.get("anchor", "onset")
    if anchor not in df:
        sys.exit(f"Anchor date role '{anchor}' is not mapped.")
    df["anchor"] = df[anchor]
    df["anchor_imputed"] = False
    fb = cfg.get("anchor_fallback", "report")
    if fb in df and fb != anchor:
        lag = (df[fb] - df[anchor]).dt.days
        med = int(np.nanmedian(lag)) if lag.notna().any() else 0
        miss = df["anchor"].isna() & df[fb].notna()
        df.loc[miss, "anchor"] = df.loc[miss, fb] - pd.Timedelta(days=med)
        df.loc[miss, "anchor_imputed"] = True
        # Onset window for imputed dates (used by the cfrnow fit): from the
        # fallback date minus the 90th percentile lag, to the fallback date.
        p90 = int(np.nanpercentile(lag[lag >= 0], 90)) if (lag >= 0).any() else med
        df["anchor_lower"] = df["anchor"]
        df["anchor_upper"] = df["anchor"]
        df.loc[miss, "anchor_lower"] = df.loc[miss, fb] - pd.Timedelta(days=p90)
        df.loc[miss, "anchor_upper"] = df.loc[miss, fb]
        log.append(f"Missing {anchor} imputed for {int(miss.sum())} records as "
                   f"{fb} minus {med} days (median {anchor}->{fb})")
    log.append(f"Records with no usable anchor date (excluded from the "
               f"delay-adjusted CFR only): {int(df['anchor'].isna().sum())}")

    primary = cfg.get("include_classes", ["confirmed"])
    df["w"] = 1.0
    cases = df[df.class_std.isin(primary)].copy()
    log.append(f"Primary analysis classes {primary}: {len(cases)} cases, "
               f"{int((cases.outcome_std == 'death').sum())} deaths")
    fit, internal = get_delay(args, cfg, cases, ref, log)
    F = frozen_from_fit(fit)
    rfit, r_internal = get_recovery_delay(args, cfg, cases, ref, log)
    Fr = frozen_from_fit(rfit) if rfit else None

    # Follow-up. Keep two groups apart: records with no outcome and no
    # outcome date (truly pending), and records with an outcome date but no
    # outcome type (resolved, type unknown). Compare the second group's delays
    # with deaths' and recoveries' to judge what they probably are.
    p95 = float(F.ppf(0.95))
    has_od = cases["outcome_date"].notna() if "outcome_date" in cases else \
        pd.Series(False, index=cases.index)
    pend = cases.outcome_std == "pending"
    truly = pend & ~has_od
    untyped = pend & has_od
    old = truly & ((ref - cases["anchor"]).dt.days > p95)
    log.append(f"Follow-up: {int(pend.sum())} records without an outcome type = "
               f"{int(truly.sum())} truly pending (no outcome date) + {int(untyped.sum())} "
               f"with an outcome date but no outcome type. Truly pending older than "
               f"{p95:.0f} days (p95 of delay to death): {int(old.sum())}. Those are "
               "unlikely to die now: unrecorded recoveries or loss to follow-up.")
    if untyped.any():
        def med(mask):
            dd = (cases.loc[mask, "outcome_date"] - cases.loc[mask, "anchor"]).dt.days
            return float(dd.median()) if dd.notna().any() else np.nan
        md, mr, mu = (med((cases.outcome_std == "death") & has_od),
                      med((cases.outcome_std == "recovered") & has_od), med(untyped))
        log.append(f"Records with an outcome date but no type: median {anchor}->outcome "
                   f"{mu:.0f} days, against {md:.0f} for deaths and {mr:.0f} for "
                   "recoveries. The competing-outcomes headline treats each as a "
                   "death or recovery weighted by how well its delay fits each; the "
                   "Nishiura estimate cannot, so it is shown with them excluded and "
                   "counted both ways.")

    # ---- headline + sensitivity analyses
    head = estimates(cases, F, ref, Fr=Fr)
    rows = [{"analysis": f"Primary: {'+'.join(primary)}", **head}]
    if untyped.any():
        rows.append({"analysis": f"Nishiura excluding {int(untyped.sum())} records with "
                                 "an outcome date but no outcome",
                     **estimates(cases[~untyped], F, ref)})
    extra = [c for c in ("probable", "suspected") if c not in primary
             and (df.class_std == c).any()]
    if extra:
        wide = df[df.class_std.isin(primary + extra)].copy()
        rows.append({"analysis": f"Sensitivity: {'+'.join(primary + extra)} (all)",
                     **estimates(wide, F, ref, Fr=Fr)})
        # Weight unconfirmed records by test positivity among tested records.
        if (df.class_std == "non_case").any() and (df.class_std == "confirmed").any():
            by = "area" if "area" in df and cfg.get("positivity_by_area", True) else None
            tested = df[df.class_std.isin(["confirmed", "non_case"])]
            if by:
                pos = tested.groupby(by)["class_std"].apply(
                    lambda s: (s == "confirmed").mean())
                wide["w"] = np.where(wide.class_std.isin(extra),
                                     wide[by].map(pos).fillna(
                                         (tested.class_std == "confirmed").mean()), 1.0)
            else:
                wide["w"] = np.where(wide.class_std.isin(extra),
                                     (tested.class_std == "confirmed").mean(), 1.0)
            rows.append({"analysis": "Sensitivity: unconfirmed weighted by test "
                                     f"positivity{' by ' + by if by else ''}",
                         **estimates(wide, F, ref, Fr=Fr)})
            log.append("Test positivity among tested records"
                       + (f" by {by}:\n{pos.round(3).to_string()}" if by else
                          f": {(tested.class_std == 'confirmed').mean():.3f}"))

    # Missing anchor dates: complete cases only (no imputation).
    if cases["anchor_imputed"].any():
        rows.append({"analysis": "Sensitivity: complete cases only (no imputed "
                                 f"{anchor} dates)",
                     **estimates(cases[~cases["anchor_imputed"]], F, ref, Fr=Fr)})
    # Records with an outcome date but no outcome: unrecorded deaths or
    # recoveries? Give both extremes.
    if "outcome_date" in cases:
        blank = (cases.outcome_std == "pending") & cases.outcome_date.notna()
        if blank.any():
            for lab, val in (("deaths", "death"), ("recoveries", "recovered")):
                c2 = cases.copy()
                c2.loc[blank, "outcome_std"] = val
                rows.append({"analysis": f"Sensitivity: {int(blank.sum())} records with an "
                                         f"outcome date but no outcome counted as {lab}",
                             **estimates(c2, F, ref, Fr=Fr)})
            log.append("Note: in the Nishiura columns, 'counted as recoveries' equals the "
                       "primary Nishiura estimate, because Nishiura already counts those "
                       "records as non-deaths. Report the competing-outcomes column.")
    # Without the right-truncation correction of the delay (shows its effect).
    if internal:
        dd0 = cases[(cases.outcome_std == "death") & cases["anchor"].notna()
                    & cases["outcome_date"].notna()]
        F0 = frozen_from_fit(fit_delay((dd0["outcome_date"] - dd0["anchor"]).dt.days,
                                       None, fit["dist"]))
        rows.append({"analysis": "Sensitivity: delay fitted without right-truncation "
                                 "correction", **estimates(cases, F0, ref, Fr=Fr)})

    # ---- bootstrap CI for the primary delay-adjusted CFR (incl. delay refit)
    rng = np.random.default_rng(cfg.get("seed", 1))
    boot = []
    for _ in range(args.n_boot):
        s = cases.sample(len(cases), replace=True, random_state=rng.integers(1e9))
        try:
            if internal:
                dd = s[(s.outcome_std == "death") & s["anchor"].notna()
                       & s["outcome_date"].notna()]
                fb_ = fit_delay((dd["outcome_date"] - dd["anchor"]).dt.days,
                                (ref - dd["anchor"]).dt.days, fit["dist"])
                Fb = frozen_from_fit(fb_)
            else:
                Fb = F
            Frb = Fr
            if Fr is not None and r_internal:
                rr = s[(s.outcome_std == "recovered") & s["anchor"].notna()
                       & s["outcome_date"].notna()]
                dr = (rr["outcome_date"] - rr["anchor"]).dt.days
                okr = (dr >= 0).to_numpy()
                Frb = frozen_from_fit(fit_delay(dr[okr], (ref - rr["anchor"]).dt.days[okr],
                                                rfit["dist"]))
            e = estimates(s, Fb, ref, Fr=Frb)
            boot.append((e["adjusted_cfr"], e.get("co_cfr", np.nan)))
        except Exception:  # noqa: BLE001
            pass
    if boot:
        bb = np.array(boot)
        rows[0]["adjusted_boot_lo"], rows[0]["adjusted_boot_hi"] = np.percentile(
            bb[:, 0], [2.5, 97.5])
        log.append(f"Bootstrap ({len(boot)} resamples, delays refitted: {internal}) "
                   f"95% CI for primary Nishiura CFR: "
                   f"{rows[0]['adjusted_boot_lo']:.3f}-{rows[0]['adjusted_boot_hi']:.3f}")
        if Fr is not None and np.isfinite(bb[:, 1]).any():
            rows[0]["co_boot_lo"], rows[0]["co_boot_hi"] = np.nanpercentile(
                bb[:, 1], [2.5, 97.5])
            log.append(f"Bootstrap 95% CI for primary competing-outcomes CFR "
                       f"(the headline): {rows[0]['co_boot_lo']:.3f}-"
                       f"{rows[0]['co_boot_hi']:.3f}")
    if Fr is not None:
        sub = [r for r in rows if r["analysis"].startswith("Sensitivity: ")
               and "outcome date but no outcome" in r["analysis"]]
        lo_b = min([rows[0]["co_cfr"]] + [r["adjusted_cfr"] for r in rows[1:2]] +
                   [r["co_cfr"] for r in sub])
        hi_b = max([rows[0]["co_cfr"]] + [r["co_cfr"] for r in sub])
        log.append(f"HEADLINE: competing-outcomes CFR {rows[0]['co_cfr']:.3f} "
                   f"(profile 95% CI {rows[0]['co_lo']:.3f}-{rows[0]['co_hi']:.3f}). "
                   f"Range across ways of treating untyped outcomes: "
                   f"{lo_b:.3f}-{hi_b:.3f}.")
        rows[0]["range_lo"], rows[0]["range_hi"] = lo_b, hi_b
    summary = pd.DataFrame(rows)

    # ---- strata and time
    strata = [s for s in cfg.get("strata", ["age_group", "sex", "area"]) if s in cases]
    srows = []
    for s in strata:
        for lev, g in cases.groupby(s, observed=True):
            srows.append({"stratum": s, "level": str(lev), **estimates(g, F, ref, Fr=Fr)})
    by_stratum = pd.DataFrame(srows)
    for s in strata:  # chi-square test of heterogeneity on resolved cases
        sub = cases[cases.outcome_std.isin(["death", "recovered"])]
        tab = pd.crosstab(sub[s], sub.outcome_std)
        if tab.shape[0] > 1 and tab.shape[1] == 2:
            chi = stats.chi2_contingency(tab)
            log.append(f"Resolved CFR differs by {s}? chi2={chi[0]:.2f}, "
                       f"df={chi[2]}, p={chi[1]:.3f} (small groups: interpret with care)")

    unit = cfg.get("time_unit", "M")
    cases["period"] = cases["anchor"].dt.to_period(unit).astype(str)
    by_period = pd.DataFrame([{"period": p, **estimates(g, F, ref, Fr=Fr)}
                              for p, g in cases.dropna(subset=["anchor"]).groupby("period")])

    if rfit:
        (out / "recovery_delay_used.json").write_text(json.dumps(rfit, indent=2, default=float))
    if args.export_linelist:
        export_linelist(cases, ref, Path(args.export_linelist), log, strata)
    finish(out, summary, by_stratum, by_period, fit, log, cfg)


def export_linelist(cases, ref, path, log, strata):
    """Analysis line list for the optional cfrnow cross-check
    (scripts/cfr_cfrnow.R): dates, outcome type and grouping columns only,
    never names or ids. Exact dates with age group, sex and area can still
    re-identify people, so write it to a temporary location outside the
    outputs; cfr_cfrnow.R deletes it after fitting."""
    g = cases[cases["anchor"].notna()].copy()
    od = g["outcome_date"] if "outcome_date" in g else pd.Series(pd.NaT, index=g.index)
    oc = g["outcome_std"]
    typ = np.where(oc.eq("death"), "death", np.where(oc.eq("recovered"), "recovered",
                   np.where(od.notna(), "untyped", "pending")))
    lo = g["anchor_lower"] if "anchor_lower" in g else g["anchor"]
    hi = g["anchor_upper"] if "anchor_upper" in g else g["anchor"]
    e = pd.DataFrame({
        "onset_date": g["anchor"].dt.date, "onset_lower": lo.dt.date,
        "onset_upper": hi.dt.date, "onset_imputed": g["anchor_imputed"].to_numpy(),
        "outcome_type": typ, "outcome_date": od.dt.date})
    for s in strata:
        if s in g:
            e[s] = g[s].astype(str).to_numpy()
    e = e.sample(frac=1, random_state=1).reset_index(drop=True)  # drop row order
    path.parent.mkdir(parents=True, exist_ok=True)
    e.to_csv(path, index=False)
    log.append(f"Temporary record-level file for the cfrnow cross-check: {len(e)} cases "
               f"(no names or ids; reference date {ref.date()}). Written outside the "
               "outputs; it is deleted by cfr_cfrnow.R after fitting. Do not share it.")


# ---------------------------------------------------------------- aggregate
def run_aggregate(args, cfg, out):
    log = []
    src = cfg["data"]
    df = read_table(src["path"], src.get("sheet"))
    c = cfg["columns"]
    df = df.rename(columns={c["date"]: "date", c["cases"]: "cases", c["deaths"]: "deaths"})
    df["date"] = pd.to_datetime(df["date"], dayfirst=cfg.get("dayfirst", False))
    group = c.get("group")
    ref = pd.Timestamp(cfg.get("reference_date", df["date"].max()))
    log.append(f"Aggregate data: {len(df)} rows, {df.cases.sum():.0f} cases, "
               f"{df.deaths.sum():.0f} deaths, reference date {ref.date()}")
    if not (args.delay_json or cfg.get("delay")):
        sys.exit("Aggregate data need a delay distribution from case date to "
                 "death date: pass --delay-json or set config.delay with a source.")
    fit, _ = get_delay(args, cfg, None, ref, log)
    F = frozen_from_fit(fit)

    def agg_est(g, at=ref):
        """Real-time estimator: deaths reported by `at` over cases expected to
        have reached their outcome by `at` (Nishiura et al. 2009)."""
        g = g[g.date <= at]
        n, d = g.cases.sum(), g.deaths.sum()
        u = (g.cases * obs_cdf(F, (at - g.date).dt.days.to_numpy())).sum()
        lo, hi = beta_ci(min(d, u), u)
        nv = wilson(min(d, n), n)
        return {"cases": n, "deaths": d, "naive_cfr": nv[0], "naive_lo": nv[1],
                "naive_hi": nv[2], "adjusted_cfr": d / u if u else np.nan,
                "adjusted_lo": lo, "adjusted_hi": hi,
                "expected_resolved_share": u / n if n else np.nan,
                "reliable": bool(n and u / n >= RELIABLE and d >= MIN_CLOSED
                                 and n >= MIN_CASES)}

    summary = pd.DataFrame([{"analysis": "All", **agg_est(df)}])
    by_stratum = (pd.DataFrame([{"stratum": group, "level": k, **agg_est(g)}
                                for k, g in df.groupby(group)]) if group else pd.DataFrame())
    # Deaths are usually counted by date of death, so a period's deaths do not
    # belong to that period's cases. Report the cumulative estimate as it
    # would have been at the end of each period instead.
    unit = cfg.get("time_unit", "M")
    ends = df.date.dt.to_period(unit).drop_duplicates().sort_values()
    by_period = pd.DataFrame([{"period": f"to end {p}",
                               **agg_est(df, min(p.end_time.normalize(), ref))}
                              for p in ends])
    log.append("Aggregate data: by-period rows are cumulative real-time estimates "
               "at the end of each period. Resolved CFR is not available (no "
               "recoveries in aggregate data).")
    finish(out, summary, by_stratum, by_period, fit, log, cfg)


# ---------------------------------------------------------------- outputs
def finish(out, summary, by_stratum, by_period, fit, log, cfg):
    summary.to_csv(out / "cfr_summary.csv", index=False)
    by_stratum.to_csv(out / "cfr_by_stratum.csv", index=False)
    by_period.to_csv(out / "cfr_by_period.csv", index=False)
    (out / "delay_used.json").write_text(json.dumps(fit, indent=2, default=float))
    (out / "cfr_log.txt").write_text("\n\n".join(log) + "\n")

    fig, axes = plt.subplots(1, 2, figsize=(12, 4.5),
                             gridspec_kw={"width_ratios": [1.2, 1]})
    ax = axes[0]
    x = np.arange(len(by_period))
    main = "co" if "co_cfr" in by_period else "adjusted"
    series = [("naive", "Naive (deaths / all cases)", "#7f8c8d", -0.15),
              (main, "Competing outcomes (headline)" if main == "co"
               else "Delay-adjusted (headline)", "#c0392b", 0.0),
              ("resolved", "Resolved (deaths / closed)", "#2c3e50", 0.15)]
    for key, lab, col, dx in series:
        if f"{key}_cfr" not in by_period:
            continue
        y = by_period[f"{key}_cfr"]
        ax.errorbar(x + dx, y, yerr=[(y - by_period[f"{key}_lo"]).clip(lower=0),
                                     (by_period[f"{key}_hi"] - y).clip(lower=0)],
                    fmt="o", ms=4, color=col, label=lab, capsize=2)
    for i, ok in enumerate(by_period["reliable"]):
        if not ok:
            ax.axvspan(i - 0.4, i + 0.4, color="#f1c40f", alpha=0.15, lw=0)
    ax.set_xticks(x, by_period["period"], rotation=45, ha="right")
    ax.set_ylim(0, 1)
    ax.set_ylabel("Case fatality ratio")
    ax.set_title("CFR by period of onset\n(shaded = too few outcomes to interpret)",
                 fontsize=10)
    ax.legend(fontsize=8, loc="upper center", bbox_to_anchor=(0.5, -0.28), ncol=3,
              frameon=False)

    ax = axes[1]
    s = summary.iloc[0]
    labels, vals, los, his = [], [], [], []
    for key, lab in [("naive", "Naive"), ("adjusted", "Nishiura"),
                     ("co", "Competing outcomes\n(headline)"), ("resolved", "Resolved")]:
        if f"{key}_cfr" in s and pd.notna(s[f"{key}_cfr"]):
            labels.append(lab)
            vals.append(s[f"{key}_cfr"])
            los.append(s[f"{key}_lo"])
            his.append(s[f"{key}_hi"])
    vals, los, his = map(np.array, (vals, los, his))
    ax.barh(labels, vals, xerr=[vals - los, his - vals], color="#bdc3c7",
            edgecolor="#2c3e50", capsize=4)
    for i, (v, h) in enumerate(zip(vals, his)):  # label right of the CI, not on it
        ax.text(min(h + 0.02, 0.9), i, f"{v:.0%}", va="center", fontsize=9)
    ax.set_xlim(0, 1)
    ax.set_xlabel("Case fatality ratio (95% CI)")
    ax.set_title(f"Overall CFR, {summary.iloc[0]['analysis']}", fontsize=10)
    fig.tight_layout()
    fig.savefig(out / "cfr_figure.png", dpi=150)

    pd.set_option("display.width", 220)
    print("\n\n".join(log))
    cols = [c for c in ["analysis", "cases", "deaths", "recovered", "pending",
                        "naive_cfr", "resolved_cfr", "adjusted_cfr", "adjusted_lo",
                        "adjusted_hi", "co_cfr", "co_lo", "co_hi", "co_boot_lo",
                        "co_boot_hi", "expected_resolved_share"] if c in summary]
    print("\nSUMMARY\n", summary[cols].round(3).to_string(index=False))
    if len(by_stratum):
        print("\nBY STRATUM\n", by_stratum[[c for c in ["stratum", "level", "cases", "deaths",
              "naive_cfr", "resolved_cfr", "adjusted_cfr", "co_cfr", "co_lo", "co_hi",
              "reliable"] if c in by_stratum]].round(3).to_string(index=False))
    print("\nBY PERIOD\n", by_period[[c for c in ["period", "cases", "deaths", "naive_cfr",
          "resolved_cfr", "adjusted_cfr", "co_cfr", "co_lo", "co_hi",
          "expected_resolved_share", "reliable"] if c in by_period]]
          .round(3).to_string(index=False))
    print(f"\nWritten to {out}/")


def main() -> None:
    ap = argparse.ArgumentParser(description=__doc__,
                                 formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("--config", required=True)
    ap.add_argument("--delay-json", default=None,
                    help="delay fit from the delay-distributions skill")
    ap.add_argument("--recovery-delay-json", default=None,
                    help="onset->recovery fit from the delay-distributions skill")
    ap.add_argument("--export-linelist", default=None,
                    help="temporary CSV path (outside the outputs) for the optional "
                         "cfrnow cross-check; record-level, delete after use")
    ap.add_argument("--n-boot", type=int, default=200)
    ap.add_argument("--out", default="outputs/severity_cfr")
    a = ap.parse_args()
    cfg = load_config(a.config)
    out = Path(a.out)
    out.mkdir(parents=True, exist_ok=True)
    if cfg["data"].get("format", "linelist") == "aggregate":
        run_aggregate(a, cfg, out)
    else:
        run_linelist(a, cfg, out)


if __name__ == "__main__":
    main()
