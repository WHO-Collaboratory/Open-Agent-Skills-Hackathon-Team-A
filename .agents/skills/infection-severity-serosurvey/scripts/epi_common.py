"""Shared helpers for the outbreak severity skills.

Identical copies live in severity-cfr, delay-distributions,
hospital-severity-burden and infection-severity-serosurvey so that each skill
works on its own. Edit all copies together.

Everything is driven by a JSON config that maps the user's columns and codes
onto standard roles (see references/config.md in any of the skills), so the
same code runs on any line list.
"""
from __future__ import annotations

import json
from pathlib import Path

import numpy as np
import pandas as pd
from scipy import optimize, stats

# --------------------------------------------------------------------------
# Standard roles. Only the roles a skill needs have to be mapped.
ROLES = [
    "id", "classification", "onset", "report", "test", "admission",
    "discharge", "outcome", "outcome_date", "hospital", "age", "sex", "area",
]
DATE_ROLES = ["onset", "report", "test", "admission", "discharge", "outcome_date"]

# Synonyms used only when the config does not list the codes explicitly.
# Whatever is guessed is written to the log so a person can check it.
DEFAULT_CODES = {
    "classification": {
        "confirmed": ["confirmed", "confirmed case", "lab confirmed", "positive"],
        "probable": ["probable", "probable case"],
        "suspected": ["suspected", "suspected case", "suspect", "pending"],
        "non_case": ["not a case", "non-case", "non case", "noncase", "discarded",
                     "ruled out", "negative", "excluded"],
    },
    "outcome": {
        "death": ["died", "dead", "death", "deceased", "fatal"],
        "recovered": ["recovered", "recovery", "alive", "survived", "discharged",
                      "cured", "discharged alive"],
        "pending": ["pending", "unknown", "under treatment", "in hospital",
                    "hospitalised", "hospitalized", "ongoing"],
    },
}


def load_config(path: str | Path) -> dict:
    with open(path) as fh:
        cfg = json.load(fh)
    cfg.setdefault("columns", {})
    cfg.setdefault("codes", {})
    return cfg


def read_table(path: str | Path, sheet: str | None = None) -> pd.DataFrame:
    path = Path(path)
    suf = path.suffix.lower()
    if suf in (".xlsx", ".xlsm", ".xls"):
        return pd.read_excel(path, sheet_name=sheet or 0)
    if suf in (".csv", ".txt"):
        return pd.read_csv(path)
    if suf == ".tsv":
        return pd.read_csv(path, sep="\t")
    if suf == ".parquet":
        return pd.read_parquet(path)
    raise ValueError(f"Unsupported file type: {path}")


def _norm(x) -> str:
    return str(x).strip().lower()


def _code_map(series: pd.Series, role: str, user_codes: dict, log: list) -> pd.Series:
    """Map raw codes onto standard categories, case-insensitively."""
    table = user_codes.get(role) or DEFAULT_CODES[role]
    source = "config" if user_codes.get(role) else "default synonyms (CHECK)"
    lookup = {_norm(v): cat for cat, vals in table.items() for v in vals}
    guessing = not user_codes.get(role)

    def match(v):
        if pd.isna(v) or str(v).strip() == "":
            return np.nan
        key = _norm(v)
        if key in lookup:
            return lookup[key]
        if guessing:  # partial match on whole words, e.g. "Alive - discharged"
            words = set(key.replace("-", " ").replace("/", " ").split())
            hits = {cat for syn, cat in lookup.items() if syn in words or
                    (" " in syn and syn in key)}
            if len(hits) == 1 and not words & {"not", "no", "non"}:
                return hits.pop()
        return "unmapped"

    raw = series.astype("object")
    mapped = raw.map(match)
    unmapped = sorted({str(v) for v, m in zip(raw, mapped) if m == "unmapped"})
    counts = pd.crosstab(raw.fillna("<blank>"), mapped.fillna("<blank>"))
    log.append(f"{role} codes mapped using {source}:\n{counts.to_string()}")
    if unmapped:
        log.append(f"WARNING: unmapped {role} values {unmapped}: excluded from "
                   f"the categories above. Add them to codes.{role} in the config.")
    return mapped


def load_linelist(cfg: dict, log: list | None = None) -> tuple[pd.DataFrame, list]:
    """Read the line list, rename columns to roles, parse dates, map codes,
    remove duplicates. Columns not mapped to a role are kept unchanged."""
    log = [] if log is None else log
    src = cfg["data"]
    df = read_table(src["path"], src.get("sheet"))
    log.append(f"Read {len(df)} rows from {src['path']}"
               + (f" [{src['sheet']}]" if src.get("sheet") else ""))

    cols = {k: v for k, v in cfg["columns"].items() if v}
    missing = [v for v in cols.values() if v not in df.columns]
    if missing:
        raise KeyError(f"Columns in config not found in data: {missing}. "
                       f"Available: {list(df.columns)}")
    df = df.rename(columns={v: k for k, v in cols.items()})

    dayfirst = cfg.get("dayfirst", False)
    for r in DATE_ROLES:
        if r in df:
            df[r] = pd.to_datetime(df[r], errors="coerce", dayfirst=dayfirst)
            df[r] = df[r].dt.normalize()

    # Duplicates: by key columns if given, else identical in all columns
    # except the ignore list (default: the id column).
    dd = cfg.get("dedupe", {})
    if dd.get("enabled", True):
        to_role = {v: k for k, v in cols.items()}  # original name -> role
        if dd.get("key"):
            subset = [to_role.get(k, k) for k in dd["key"]]
        else:
            ignore = {to_role.get(k, k) for k in dd.get("ignore", ["id"])}
            subset = [c for c in df.columns if c not in ignore]
        n0 = len(df)
        df = df.drop_duplicates(subset=subset).copy()
        log.append(f"Duplicates removed: {n0 - len(df)} (matching on "
                   f"{'key ' + str(dd['key']) if dd.get('key') else 'all columns except ' + str(sorted(set(dd.get('ignore', ['id']))))})"
                   f"; {len(df)} rows remain")
    if "id" in df and df["id"].notna().any():
        nd = df["id"].dropna().duplicated().sum()
        if nd:
            log.append(f"WARNING: {nd} repeated ids remain after de-duplication "
                       "(records differ in other fields). Check with data management.")

    codes = cfg.get("codes", {})
    if "classification" in df:
        df["class_std"] = _code_map(df["classification"], "classification", codes, log)
    else:
        df["class_std"] = "confirmed"
        log.append("No classification column: every record treated as a confirmed case.")
    if "outcome" in df:
        df["outcome_std"] = _code_map(df["outcome"], "outcome", codes, log)
        df["outcome_std"] = df["outcome_std"].fillna("pending")
    _date_checks(df, log)
    return df, log


def _date_checks(df: pd.DataFrame, log: list) -> None:
    pairs = [("onset", "report"), ("onset", "admission"), ("onset", "outcome_date"),
             ("admission", "outcome_date"), ("admission", "discharge")]
    for a, b in pairs:
        if a in df and b in df:
            n = int(((df[b] - df[a]).dt.days < 0).sum())
            if n:
                log.append(f"WARNING: {n} records with {b} before {a}; these "
                           "delays are excluded from delay fits.")
    for r in DATE_ROLES:
        if r in df:
            log.append(f"Missing {r}: {int(df[r].isna().sum())} of {len(df)}")
    if "outcome_std" in df and "outcome_date" in df:
        a = int(((df.outcome_std == "pending") & df.outcome_date.notna()).sum())
        b = int((df.outcome_std.isin(["death", "recovered"]) & df.outcome_date.isna()).sum())
        if a:
            log.append(f"CHECK: {a} records have an outcome date but no outcome. They are "
                       "treated as pending; they may be unrecorded deaths or recoveries. "
                       "Report this and run the sensitivity analysis.")
        if b:
            log.append(f"CHECK: {b} records have an outcome but no outcome date "
                       "(excluded from delay fits).")
    if "admission" in df and "hospital" in df:
        n = int((df.hospital.notna() & df.admission.isna()).sum())
        if n:
            log.append(f"CHECK: {n} records name a hospital but have no admission date.")


def select_cases(df: pd.DataFrame, include: list[str]) -> pd.DataFrame:
    return df[df["class_std"].isin(include)].copy()


def add_age_group(df: pd.DataFrame, breaks: list[float] | None) -> pd.DataFrame:
    if "age" not in df:
        return df
    breaks = breaks or [0, 5, 15, 65]
    edges = list(breaks) + [np.inf]
    labels = [f"{int(a)}-{int(b) - 1}" if np.isfinite(b) else f"{int(a)}+"
              for a, b in zip(edges[:-1], edges[1:])]
    df["age_group"] = pd.cut(pd.to_numeric(df["age"], errors="coerce"), edges,
                             right=False, labels=labels)
    return df


def reference_date(cfg: dict, df: pd.DataFrame, log: list) -> pd.Timestamp:
    """Last date for which data are complete (the extract date minus one day
    unless the config says otherwise)."""
    if cfg.get("reference_date"):
        ref = pd.Timestamp(cfg["reference_date"])
        log.append(f"Reference (data-complete-to) date from config: {ref.date()}")
    else:
        dates = [df[r].max() for r in DATE_ROLES if r in df]
        ref = max(d for d in dates if pd.notna(d))
        log.append(f"WARNING: no reference_date in config; using latest date in "
                   f"the data ({ref.date()}). Set it to the extract date.")
    return ref


# --------------------------------------------------------------------------
# Statistics
def wilson(k: float, n: float, z: float = 1.96) -> tuple[float, float, float]:
    if n <= 0:
        return (np.nan, np.nan, np.nan)
    p = k / n
    den = 1 + z ** 2 / n
    centre = (p + z ** 2 / (2 * n)) / den
    half = z * np.sqrt(p * (1 - p) / n + z ** 2 / (4 * n ** 2)) / den
    return (p, max(0.0, centre - half), min(1.0, centre + half))


def beta_ci(d: float, u: float) -> tuple[float, float]:
    """Approximate 95% CI for p = d/u where u is an effective (delay-adjusted)
    denominator. Guarded for d = 0, d = u and u <= 0."""
    if not np.isfinite(u) or u <= 0:
        return (np.nan, np.nan)
    d = min(max(d, 0.0), u)
    lo = stats.beta.ppf(0.025, d, u - d + 1) if d > 0 else 0.0
    hi = stats.beta.ppf(0.975, d + 1, u - d) if u - d > 0 else 1.0
    return (float(lo), float(hi))


DISTS = {
    "gamma": stats.gamma,
    "lognormal": stats.lognorm,
    "weibull": stats.weibull_min,
}


def _frozen(dist: str, theta: np.ndarray):
    a, b = np.exp(theta)
    if dist == "gamma":
        return stats.gamma(a, scale=b)
    if dist == "lognormal":  # theta = (log sdlog, log median)
        return stats.lognorm(a, scale=b)
    if dist == "weibull":
        return stats.weibull_min(a, scale=b)
    raise ValueError(dist)


def _partial_mean(F, x):
    """E[X; X <= x] for a frozen gamma, lognormal or Weibull distribution."""
    from scipy.special import gamma as G, gammainc
    x = np.clip(np.asarray(x, dtype=float), 0, None)
    name = F.dist.name
    if name == "gamma":
        a, scale = F.args[0], F.kwds.get("scale", 1.0)
        return a * scale * stats.gamma.cdf(x, a + 1, scale=scale)
    if name == "lognorm":
        s, scale = F.args[0], F.kwds.get("scale", 1.0)
        mu = np.log(scale)
        with np.errstate(divide="ignore"):
            z = (np.log(np.where(x > 0, x, 1e-300)) - mu - s ** 2) / s
        return np.where(x > 0, np.exp(mu + s ** 2 / 2) * stats.norm.cdf(z), 0.0)
    if name == "weibull_min":
        k, scale = F.args[0], F.kwds.get("scale", 1.0)
        return scale * G(1 + 1 / k) * gammainc(1 + 1 / k, (x / scale) ** k)
    raise ValueError(f"Unsupported distribution {name}")


def _int_cdf(F, x):
    """G(x) = integral of F from 0 to x (0 for x <= 0)."""
    x = np.asarray(x, dtype=float)
    xc = np.clip(x, 0, None)
    return np.where(x > 0, xc * F.cdf(xc) - _partial_mean(F, xc), 0.0)


def delay_pmf(F, d):
    """P(whole-day delay = d) when both dates are recorded to the day
    (double interval censoring, uniform time within each day). Centred on d,
    unlike treating the delay as lying in [d, d+1)."""
    d = np.asarray(d, dtype=float)
    return _int_cdf(F, d + 1) - 2 * _int_cdf(F, d) + _int_cdf(F, d - 1)


def obs_cdf(F, t):
    """P(whole-day delay <= t) under double interval censoring. Use this for
    'has the end event been observed by the reference date?' (t = days from
    the start date to the reference date)."""
    t = np.asarray(t, dtype=float)
    return np.where(t >= 0, _int_cdf(F, t + 1) - _int_cdf(F, t), 0.0)


def fit_delay(delays, tmax=None, dist: str = "gamma") -> dict:
    """Fit a delay distribution to whole-day delays.

    Both dates are recorded to the day, so the true delay behind an observed
    d lies between d-1 and d+1 days (double interval censoring). If tmax is
    given (days from the start date to the reference date for each record),
    the likelihood is conditioned on the end event having been observed by
    then (right truncation), which removes the bias towards short delays in
    an ongoing outbreak.
    """
    d = np.asarray(delays, dtype=float)
    ok = np.isfinite(d) & (d >= 0)
    t = None
    if tmax is not None:
        t = np.asarray(tmax, dtype=float)
        ok &= np.isfinite(t) & (t >= d)
        t = t[ok]
    d = d[ok]
    if len(d) < 10:
        raise ValueError(f"Only {len(d)} usable delays: too few to fit.")
    m, v = max(d.mean(), 0.5), max(d.var(), 1.0)

    def start():
        if dist == "gamma":
            return np.log([m ** 2 / v, v / m])
        if dist == "lognormal":
            s = np.sqrt(np.log(1 + v / m ** 2))
            return np.log([s, m / np.exp(s ** 2 / 2)])
        return np.log([1.5, m * 1.1])

    def nll(theta):
        f = _frozen(dist, theta)
        ll = np.log(np.clip(delay_pmf(f, d), 1e-300, None))
        if t is not None:
            ll -= np.log(np.clip(obs_cdf(f, t), 1e-300, None))
        return -ll.sum()

    res = optimize.minimize(nll, start(), method="Nelder-Mead",
                            options={"xatol": 1e-6, "fatol": 1e-6, "maxiter": 4000})
    f = _frozen(dist, res.x)
    a, b = np.exp(res.x)
    return {
        "dist": dist, "param1": float(a), "param2": float(b),
        "param_names": {"gamma": "shape,scale", "lognormal": "sdlog,median",
                        "weibull": "shape,scale"}[dist],
        "n": int(len(d)), "truncation_adjusted": t is not None,
        "censoring": "double interval (both dates to the day)",
        "mean": float(f.mean()), "sd": float(f.std()),
        "median": float(f.median()), "p05": float(f.ppf(0.05)),
        "p95": float(f.ppf(0.95)),
        "loglik": float(-res.fun), "aic": float(2 * res.fun + 4),
        "converged": bool(res.success),
    }


def frozen_from_fit(fit: dict):
    """Rebuild a scipy distribution from a fit dict, or from a
    {dist, mean, sd} spec (e.g. a literature value)."""
    dist = fit["dist"]
    if "param1" in fit:
        return _frozen(dist, np.log([fit["param1"], fit["param2"]]))
    m, s = fit["mean"], fit["sd"]
    if dist == "gamma":
        return stats.gamma((m / s) ** 2, scale=s ** 2 / m)
    if dist == "lognormal":
        sl = np.sqrt(np.log(1 + (s / m) ** 2))
        return stats.lognorm(sl, scale=m / np.exp(sl ** 2 / 2))
    if dist == "weibull":
        from scipy.special import gamma as G
        k = optimize.brentq(lambda k: G(1 + 2 / k) / G(1 + 1 / k) ** 2 - 1 - (s / m) ** 2,
                            0.1, 50)
        return stats.weibull_min(k, scale=m / G(1 + 1 / k))
    raise ValueError(dist)


def best_delay_fit(delays, tmax=None, dists=("gamma", "lognormal", "weibull")):
    fits = []
    for dname in dists:
        try:
            fits.append(fit_delay(delays, tmax, dname))
        except Exception as e:  # noqa: BLE001
            fits.append({"dist": dname, "error": str(e), "aic": np.inf})
    fits.sort(key=lambda f: f["aic"])
    return fits[0], fits
