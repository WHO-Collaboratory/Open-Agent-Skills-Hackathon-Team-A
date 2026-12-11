"""Fit an epidemiological delay distribution from a line list.

Frequentist engine of the estimate-delays skill: gamma / lognormal / Weibull
comparison with double interval censoring and right truncation. Writes into
the shared delay cache: each delay gets its own directory
<out>/<name>/ (default out: outputs/modelling/cache/delays), holding
delay_params.json (contract C6, read by the severity family) plus fits,
exclusions, sensitivity tables, figure and log.

Example (onset to death among confirmed fatal cases):
    python3 fit_delays.py --config severity_config.json \
        --start onset --end outcome_date --outcome death \
        --name onset_to_death --out outputs/modelling/cache/delays

Roles (onset, report, admission, outcome_date, ...) are mapped to the user's
columns in the config: see ../references/config.md.
"""
from __future__ import annotations

import argparse
import hashlib
import json
import sys
from pathlib import Path

import matplotlib
matplotlib.use("Agg")
import matplotlib.pyplot as plt
import numpy as np
import pandas as pd

sys.dont_write_bytecode = True  # keep the skill folder clean
sys.path.insert(0, str(Path(__file__).resolve().parent))
from epi_common import (add_age_group, best_delay_fit, delay_pmf, fit_delay,  # noqa: E402
                        frozen_from_fit,
                        load_config, load_linelist, reference_date, select_cases)


def main() -> None:
    ap = argparse.ArgumentParser(description=__doc__,
                                 formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("--config", required=True)
    ap.add_argument("--start", required=True, help="role of the start date, e.g. onset")
    ap.add_argument("--end", required=True, help="role of the end date, e.g. outcome_date")
    ap.add_argument("--outcome", default=None,
                    help="keep only this standard outcome (death / recovered)")
    ap.add_argument("--include", default=None,
                    help="comma-separated case classes (default: config include_classes "
                         "or confirmed)")
    ap.add_argument("--no-truncation", action="store_true",
                    help="do not adjust for right truncation (only for closed outbreaks)")
    ap.add_argument("--by", default=None, help="also fit by this column (e.g. area)")
    ap.add_argument("--dists", default="gamma,lognormal,weibull")
    ap.add_argument("--n-boot", type=int, default=200)
    ap.add_argument("--mature", default="45,60,75",
                    help="check: observed delays among records whose start date is at "
                         "least this many days before the reference date")
    ap.add_argument("--split-date", default=None,
                    help="also fit before / from this date (e.g. an intervention start)")
    ap.add_argument("--compare-include", default="confirmed,probable,suspected",
                    help="sensitivity: also fit with these classes")
    ap.add_argument("--name", default=None)
    ap.add_argument("--out", default="outputs/modelling/cache/delays",
                    help="cache root; files go into <out>/<name>/")
    a = ap.parse_args()

    cfg = load_config(a.config)
    name = a.name or f"{a.start}_to_{a.end}"
    out = Path(a.out) / name
    out.mkdir(parents=True, exist_ok=True)
    src_path = Path(cfg["data"]["path"])
    input_sha256 = (hashlib.sha256(src_path.read_bytes()).hexdigest()
                    if src_path.exists() else None)
    df, log = load_linelist(cfg)
    log.insert(0, f"Input SHA-256: {input_sha256}")
    ref = reference_date(cfg, df, log)
    include = (a.include.split(",") if a.include
               else cfg.get("include_classes", ["confirmed"]))
    full = df.copy()
    df = select_cases(df, include)
    df = add_age_group(df, cfg.get("age_breaks"))
    log.append(f"Classes included: {include}; {len(df)} records")
    for r in (a.start, a.end):
        if r not in df:
            sys.exit(f"Role '{r}' is not mapped in the config columns.")
    if a.outcome:
        df = df[df["outcome_std"] == a.outcome]
        log.append(f"Restricted to outcome = {a.outcome}: {len(df)} records")

    df["delay"] = (df[a.end] - df[a.start]).dt.days
    df["tmax"] = (ref - df[a.start]).dt.days
    usable = df[df["delay"].notna() & (df["delay"] >= 0)]
    # Mutually exclusive categories: each record is counted once, and the
    # rows add up to the records eligible for this delay.
    ms, me = df[a.start].isna(), df[a.end].isna()
    cat = np.select([ms & me, ms, me, df["delay"] < 0],
                    ["missing both dates", f"missing {a.start} only",
                     f"missing {a.end} only", "negative delay (end before start)"],
                    "usable")
    excl = (pd.Series(cat).value_counts().reindex(
        ["usable", "missing both dates", f"missing {a.start} only", f"missing {a.end} only",
         "negative delay (end before start)"], fill_value=0).rename("records")
        .rename_axis("category").reset_index())
    excl.loc[len(excl)] = ["TOTAL eligible", len(df)]
    excl.to_csv(out / f"{name}_exclusions.csv", index=False)
    log.append(f"Records eligible for this delay, by mutually exclusive category "
               f"(adds up to {len(df)}):\n{excl.to_string(index=False)}")
    tmax = None if a.no_truncation else usable["tmax"]
    dists = a.dists.split(",")
    best, fits = best_delay_fit(usable["delay"], tmax, dists)
    if "error" in best:
        sys.exit(f"Fit failed: {best['error']}")

    # Bootstrap uncertainty for the best distribution.
    rng = np.random.default_rng(cfg.get("seed", 1))
    boots = []
    for _ in range(a.n_boot):
        s = usable.sample(len(usable), replace=True, random_state=rng.integers(1e9))
        try:
            boots.append(fit_delay(s["delay"], None if a.no_truncation else s["tmax"],
                                   best["dist"]))
        except Exception:  # noqa: BLE001
            pass
    for k in ("mean", "median", "p95"):
        vals = [b[k] for b in boots]
        best[f"{k}_lo"], best[f"{k}_hi"] = (np.percentile(vals, [2.5, 97.5]).tolist()
                                            if vals else (np.nan, np.nan))
    best.update({"name": name, "start": a.start, "end": a.end, "outcome": a.outcome,
                 "classes": include, "reference_date": str(ref.date()),
                 "empirical_mean": float(usable["delay"].mean()),
                 "empirical_median": float(usable["delay"].median()),
                 "input_sha256": input_sha256,
                 "engine": "frequentist (estimate-delays/scripts/fit_delays.py)"})

    pd.DataFrame(fits).to_csv(out / f"{name}_fits.csv", index=False)

    # ---- sensitivity analyses and checks (always run; report them)
    trunc = None if a.no_truncation else "tmax"

    def summ(label, f, note=""):
        return {"analysis": label, "n": f["n"], "dist": f["dist"], "mean": f["mean"],
                "mean_lo": f.get("mean_lo", np.nan), "mean_hi": f.get("mean_hi", np.nan),
                "median": f["median"], "p95": f["p95"], "note": note}

    def fit_ci(g, n_boot=None):
        """Fit the best family to a subset, with a bootstrap CI on the mean."""
        tm = None if a.no_truncation else g["tmax"]
        f = fit_delay(g["delay"], tm, best["dist"])
        ms_ = []
        for _ in range(n_boot or max(a.n_boot // 2, 50)):
            s_ = g.sample(len(g), replace=True, random_state=rng.integers(1e9))
            try:
                ms_.append(fit_delay(s_["delay"], None if a.no_truncation else s_["tmax"],
                                     best["dist"])["mean"])
            except Exception:  # noqa: BLE001
                pass
        f["mean_lo"], f["mean_hi"] = (np.percentile(ms_, [2.5, 97.5]).tolist()
                                      if ms_ else (np.nan, np.nan))
        return f

    sens = [summ("Main", best)]
    rng = np.random.default_rng(cfg.get("seed", 1) + 1)
    if not a.no_truncation:
        f0 = fit_delay(usable["delay"], None, best["dist"])
        sens.append(summ("No right-truncation correction", f0,
                         f"correction changes the mean by {best['mean'] - f0['mean']:+.1f} d"))
    for x in [int(v) for v in a.mature.split(",") if v]:
        g = usable[usable["tmax"] >= x]
        if len(g) >= 10:
            sens.append({"analysis": f"Observed, start >= {x} d before reference date",
                         "n": len(g), "dist": "empirical", "mean": g["delay"].mean(),
                         "mean_lo": float(np.percentile([g["delay"].sample(len(g), replace=True,
                                    random_state=rng.integers(1e9)).mean()
                                    for _ in range(200)], 2.5)),
                         "mean_hi": float(np.percentile([g["delay"].sample(len(g), replace=True,
                                    random_state=rng.integers(1e9)).mean()
                                    for _ in range(200)], 97.5)),
                         "median": g["delay"].median(), "p95": g["delay"].quantile(0.95),
                         "note": "long follow-up: little truncation; compare with Main"})
    if a.split_date:
        sd = pd.Timestamp(a.split_date)
        for lab, g in (("before", usable[usable[a.start] < sd]),
                       ("from", usable[usable[a.start] >= sd])):
            try:
                f = fit_ci(g)
                sens.append(summ(f"Start date {lab} {sd.date()}", f,
                                 "compare CIs; overlapping CIs = no clear difference, "
                                 "not 'no effect'"))
            except ValueError as e:
                sens.append({"analysis": f"Start date {lab} {sd.date()}", "n": len(g),
                             "note": str(e)})
    comp = [c for c in a.compare_include.split(",") if c]
    if comp and set(comp) != set(include):
        g = select_cases(full, comp)
        if a.outcome:
            g = g[g["outcome_std"] == a.outcome]
        g = g.assign(delay=(g[a.end] - g[a.start]).dt.days,
                     tmax=(ref - g[a.start]).dt.days)
        g = g[g["delay"].notna() & (g["delay"] >= 0)]
        try:
            f = fit_ci(g)
            sens.append(summ(f"Classes {'+'.join(c for c in comp if (full.class_std == c).any())}", f))
        except ValueError:
            pass
    sens = pd.DataFrame(sens)
    sens.to_csv(out / f"{name}_sensitivity.csv", index=False)
    # Contract C6: frequentist parameters for the severity family
    # (estimate-severity --delay-json, hospital-burden).
    (out / "delay_params.json").write_text(json.dumps(best, indent=2))

    rows = []
    if a.by and a.by in df:
        for lev, g in usable.groupby(a.by, observed=True):
            try:
                f = fit_ci(g)
                rows.append({a.by: lev, **{k: f[k] for k in
                                           ("n", "mean", "mean_lo", "mean_hi", "median",
                                            "p95")},
                             "reliable": f["n"] >= 30})
            except ValueError as e:
                rows.append({a.by: lev, "n": len(g), "note": str(e)})
        pd.DataFrame(rows).to_csv(out / f"{name}_by_{a.by}.csv", index=False)

    # Figure
    f = frozen_from_fit(best)
    mx = int(max(usable["delay"].max(), f.ppf(0.99))) + 1
    fig, (ax, ax2) = plt.subplots(1, 2, figsize=(12, 4.2),
                                  gridspec_kw={"width_ratios": [1.2, 1]})
    ax.hist(usable["delay"], bins=np.arange(-0.5, mx + 1), density=True, alpha=0.45,
            color="#7f8c8d", label=f"Observed (n={len(usable)})")
    x = np.arange(0, mx + 1)
    ax.step(x - 0.5, delay_pmf(f, x), where="post", color="#c0392b",
            label=f"{best['dist']} fit"
                  + (" (right-truncation adjusted)" if best["truncation_adjusted"] else ""))
    ax.axvline(best["mean"], ls="--", color="#c0392b", lw=1)
    nice = {"outcome_date": a.outcome or "outcome", "onset": "onset",
            "report": "report", "admission": "admission", "discharge": "discharge",
            "test": "test"}
    s_lab, e_lab = nice.get(a.start, a.start), nice.get(a.end, a.end)
    ax.axvline(best["p95"], ls=":", color="#c0392b", lw=1)
    ax.set_xlabel(f"Days from {s_lab} to {e_lab}")
    ax.set_ylabel("Probability")
    ax.set_title(f"{s_lab.capitalize()} to {e_lab}: mean {best['mean']:.1f} days "
                 f"(95% CI {best['mean_lo']:.1f}–{best['mean_hi']:.1f}), "
                 f"median {best['median']:.1f}, 95th pct {best['p95']:.1f}", fontsize=9)
    ax.legend(fontsize=8, frameon=False)
    ax.grid(alpha=0.2)
    # Delay by start date with the observable limit: recent records can only
    # have short delays (right truncation).
    ax2.scatter(usable[a.start], usable["delay"], s=8, alpha=0.4, color="#2c3e50")
    dates = pd.date_range(usable[a.start].min(), ref)
    ax2.plot(dates, (ref - dates).days, color="#c0392b", ls="--", lw=1,
             label="Longest delay observable by the reference date")
    if a.split_date:
        ax2.axvline(pd.Timestamp(a.split_date), color="#7f8c8d", ls=":", lw=1,
                    label=f"Split date {a.split_date}")
    ax2.set_ylim(0, mx)
    ax2.set_xlabel(f"Date of {s_lab}")
    ax2.set_ylabel("Delay (days)")
    ax2.set_title("Delays by start date", fontsize=9)
    ax2.legend(fontsize=7, frameon=False, loc="upper left")
    ax2.tick_params(axis="x", rotation=45, labelsize=7)
    ax2.grid(alpha=0.2)
    fig.tight_layout()
    fig.savefig(out / f"{name}.png", dpi=150)

    (out / f"{name}_log.txt").write_text("\n\n".join(log) + "\n")
    print("\n\n".join(log))
    print("\nModel comparison (lowest AIC first):")
    print(pd.DataFrame(fits)[["dist", "n", "mean", "median", "p95", "aic"]]
          .round(2).to_string(index=False))
    print(f"\nBest: {best['dist']}  mean {best['mean']:.2f} "
          f"[{best['mean_lo']:.2f}, {best['mean_hi']:.2f}]  median {best['median']:.2f}  "
          f"p95 {best['p95']:.2f}")
    if rows:
        print(pd.DataFrame(rows).round(2).to_string(index=False))
    print("\nSENSITIVITY AND CHECKS\n", sens.round(2).to_string(index=False))
    print(f"\nWritten to {out}/")


if __name__ == "__main__":
    main()
