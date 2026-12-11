#!/usr/bin/env python3
"""compare_priors.py - data-based parameter values for the outbreak-priors skill.

Computes, from the cleaned workbook (clean-linelist output, contract C3),
the aggregate values that are compared with literature priors in
outputs/modelling/priors/data_vs_literature.csv:

- delays: onset->notification, onset->test, onset->admission,
  onset->death, onset->recovery (median, IQR, mean, sd, and method-of-moments
  gamma / lognormal parameterisations)
- incubation-period proxy: exposure window (first/last contact with the
  probable source case) -> onset, using the window midpoint (interval-censored
  data; a proper fit is estimate-delays' job)
- serial interval: onset(infector) -> onset(infectee) for contacts that
  became cases, linked by name IN MEMORY ONLY (no personal value is printed)
- secondary cases per case (mean -> crude R proxy; variance -> crude
  negative-binomial overdispersion k by method of moments)
- severity: naive CFR, CFR among resolved outcomes, hospitalisation ratio,
  by the case-classification denominators stated in the output
- serosurvey positivity: raw, Rogan-Gladen corrected (sens 92.7 %, spec 98.5 %
  from the data dictionary), and restricted to samples taken >= 14 days after
  the participant's last contact (antibodies appear ~2 weeks after infection)
- epidemic growth rate, doubling time and the R it implies
- contact-tracing performance after its start on 2026-12-02

Privacy: name columns are used only as join keys inside this process; no
personal value (name, id, single-row data) is ever written to the outputs.
All outputs are aggregates.

Usage:
  python compare_priors.py \
      --workbook data-scenario-A/processed/outbreak_data_2027-01-09_clean_20261211_113312.xlsx \
      --out outputs/modelling/priors/data_derived_values.csv
"""

from __future__ import annotations

import argparse
import math
from pathlib import Path

import numpy as np
import pandas as pd

EXTRACT_DATE = pd.Timestamp("2027-01-09")
TRACING_START = pd.Timestamp("2026-12-02")
SERO_SENS = 0.927  # from the data dictionary (test validation)
SERO_SPEC = 0.985  # from the data dictionary (test validation)
SEROCONVERSION_DAYS = 14  # antibodies appear ~2 weeks after infection (dictionary)

# clean-linelist's schema module has used two column vocabularies across runs;
# map both to the canonical names this script uses.
COLUMN_ALIASES = {
    "date_of_onset": ["date_of_onset", "onset_date"],
    "date_of_notification": ["date_of_notification", "date_notified"],
    "date_of_test": ["date_of_test", "date_test"],
    "date_of_admission": ["date_of_admission", "admission_date"],
    "date_of_outcome": ["date_of_outcome", "outcome_date"],
    "date_of_first_contact": ["date_of_first_contact", "first_contact"],
    "date_of_last_contact": ["date_of_last_contact", "last_contact"],
    "date_sampled": ["date_sampled"],
    "date_traced": ["date_traced"],
    "age": ["age", "age_years"],
    "hospital_name": ["hospital_name", "hospital"],
}


def canonicalise(df: pd.DataFrame) -> pd.DataFrame:
    """Rename whichever alias is present to the canonical column name."""
    rename = {}
    for canon, aliases in COLUMN_ALIASES.items():
        if canon in df.columns:
            continue
        for a in aliases:
            if a in df.columns:
                rename[a] = canon
                break
    return df.rename(columns=rename)


def summarise_delay(name: str, days: pd.Series, rows: list[dict]) -> None:
    """Append summary stats + gamma/lognormal method-of-moments params."""
    d = days.dropna()
    d = d[(d >= 0) & (d <= 365)]  # drop impossible negatives / far outliers
    n = len(d)
    if n < 5:
        rows.append({"parameter": name, "n": n, "note": "too few observations"})
        return
    mean, sd = float(d.mean()), float(d.std())
    q25, q50, q75 = (float(d.quantile(q)) for q in (0.25, 0.5, 0.75))
    out = {
        "parameter": name,
        "n": n,
        "mean": round(mean, 2),
        "sd": round(sd, 2),
        "median": q50,
        "q25": q25,
        "q75": q75,
    }
    if mean > 0 and sd > 0:
        # gamma by method of moments
        out["gamma_shape"] = round((mean / sd) ** 2, 3)
        out["gamma_rate"] = round(mean / sd**2, 3)
        # lognormal by method of moments (shift 0.5 so zero delays are usable)
        logd = np.log(d + 0.5)
        out["lognormal_meanlog"] = round(float(logd.mean()), 3)
        out["lognormal_sdlog"] = round(float(logd.std()), 3)
    rows.append(out)


def main() -> None:
    ap = argparse.ArgumentParser()
    ap.add_argument("--workbook", required=True)
    ap.add_argument("--out", required=True)
    args = ap.parse_args()

    ll = canonicalise(pd.read_excel(args.workbook, sheet_name="Linelist"))
    contacts = canonicalise(pd.read_excel(args.workbook, sheet_name="Contacts"))
    sero = canonicalise(pd.read_excel(args.workbook, sheet_name="Serosurvey"))

    for c in [c for c in ll.columns if c.startswith("date_")]:
        ll[c] = pd.to_datetime(ll[c], errors="coerce")
    for c in [c for c in contacts.columns if c.startswith("date_")]:
        contacts[c] = pd.to_datetime(contacts[c], errors="coerce")
    sero["date_sampled"] = pd.to_datetime(sero["date_sampled"], errors="coerce")

    cls = ll["classification"].astype(str).str.lower()
    confirmed = ll[cls.str.contains("confirmed")].copy()
    cases = ll[cls.str.contains("confirmed") | cls.str.contains("suspect")].copy()

    rows: list[dict] = []
    rows.append({"parameter": "n_rows_linelist", "n": len(ll)})
    rows.append({"parameter": "n_confirmed", "n": len(confirmed)})
    rows.append({"parameter": "n_confirmed_or_suspected", "n": len(cases)})

    # ---- delays (confirmed + suspected cases; "not a case" rows excluded) ----
    summarise_delay(
        "onset_to_report",
        (cases["date_of_notification"] - cases["date_of_onset"]).dt.days,
        rows,
    )
    summarise_delay(
        "onset_to_test",
        (cases["date_of_test"] - cases["date_of_onset"]).dt.days,
        rows,
    )
    summarise_delay(
        "onset_to_admission",
        (cases["date_of_admission"] - cases["date_of_onset"]).dt.days,
        rows,
    )
    outc = cases["outcome"].astype(str).str.lower()
    died = cases[outc.str.contains("died|death|deceased", regex=True)]
    recovered = cases[outc.str.contains("recover|discharg|alive", regex=True)]
    summarise_delay(
        "onset_to_death", (died["date_of_outcome"] - died["date_of_onset"]).dt.days, rows
    )
    summarise_delay(
        "onset_to_recovery",
        (recovered["date_of_outcome"] - recovered["date_of_onset"]).dt.days,
        rows,
    )

    # ---- incubation proxy: exposure-window midpoint -> onset ----
    exp = cases.dropna(subset=["date_of_onset", "date_of_last_contact"]).copy()
    first = exp["date_of_first_contact"].fillna(exp["date_of_last_contact"])
    mid = first + (exp["date_of_last_contact"] - first) / 2
    summarise_delay(
        "incubation_period_midpoint_proxy",
        (exp["date_of_onset"] - mid).dt.days.astype(float),
        rows,
    )
    summarise_delay(
        "incubation_period_from_last_contact",
        (exp["date_of_onset"] - exp["date_of_last_contact"]).dt.days.astype(float),
        rows,
    )

    # ---- serial interval: contacts that became cases, linked by name ----
    onset_by_name = (
        ll.dropna(subset=["name", "date_of_onset"])
        .drop_duplicates(subset=["name"])
        .set_index("name")["date_of_onset"]
    )
    became = contacts[
        contacts["became_case"].astype(str).str.lower().isin(["yes", "true", "1", "y"])
    ].copy()
    became["onset_infector"] = became["case_name"].map(onset_by_name)
    became["onset_infectee"] = became["contact_name"].map(onset_by_name)
    si = (became["onset_infectee"] - became["onset_infector"]).dt.days
    si = si[(si > -30) & (si < 90)]
    summarise_delay("serial_interval", si[si > 0].astype(float), rows)
    rows.append(
        {
            "parameter": "serial_interval_share_negative_or_zero",
            "n": int(len(si)),
            "mean": round(float((si <= 0).mean()), 3) if len(si) else None,
        }
    )

    # ---- secondary cases per case: offspring mean and overdispersion ----
    # Denominator: every listed case that named at least one contact.
    offspring = became.groupby("case_name").size()
    all_naming = contacts.groupby("case_name").size()
    offspring_full = offspring.reindex(all_naming.index, fill_value=0)
    m, v = float(offspring_full.mean()), float(offspring_full.var())
    rows.append(
        {
            "parameter": "secondary_cases_per_naming_case",
            "n": int(len(offspring_full)),
            "mean": round(m, 3),
            "sd": round(math.sqrt(v), 3),
        }
    )
    if v > m > 0:
        rows.append(
            {
                "parameter": "offspring_overdispersion_k_mom",
                "n": int(len(offspring_full)),
                "mean": round(m**2 / (v - m), 3),
                "note": "method of moments on observed contacts only; ascertainment biases both ways",
            }
        )

    # ---- severity ----
    n_conf = len(confirmed)
    oc = confirmed["outcome"].astype(str).str.lower()
    n_died = int(oc.str.contains("died|death|deceased", regex=True).sum())
    n_rec = int(oc.str.contains("recover|discharg|alive", regex=True).sum())
    rows.append(
        {
            "parameter": "cfr_naive_confirmed",
            "n": n_conf,
            "mean": round(n_died / n_conf, 4) if n_conf else None,
            "note": f"{n_died} deaths / {n_conf} confirmed; biased down by pending outcomes",
        }
    )
    resolved = n_died + n_rec
    rows.append(
        {
            "parameter": "cfr_resolved_confirmed",
            "n": resolved,
            "mean": round(n_died / resolved, 4) if resolved else None,
            "note": f"{n_died} deaths / {resolved} resolved confirmed cases",
        }
    )
    n_adm = int(confirmed["date_of_admission"].notna().sum())
    rows.append(
        {
            "parameter": "hospitalisation_ratio_confirmed",
            "n": n_conf,
            "mean": round(n_adm / n_conf, 4) if n_conf else None,
            "note": f"{n_adm} admitted / {n_conf} confirmed",
        }
    )

    # ---- age and sex ----
    age = pd.to_numeric(cases["age"], errors="coerce").dropna()
    rows.append(
        {
            "parameter": "case_age",
            "n": len(age),
            "mean": round(float(age.mean()), 1),
            "sd": round(float(age.std()), 1),
            "median": float(age.median()),
            "q25": float(age.quantile(0.25)),
            "q75": float(age.quantile(0.75)),
        }
    )
    sx = cases["sex"].astype(str).str.lower()
    n_sex = int(sx.isin(["male", "female", "m", "f"]).sum())
    rows.append(
        {
            "parameter": "share_female_cases",
            "n": n_sex,
            "mean": round(float(sx.isin(["female", "f"]).sum() / n_sex), 3) if n_sex else None,
        }
    )

    # ---- serosurvey ----
    res = sero["result"].astype(str).str.lower()
    n_sero = int(res.isin(["positive", "negative"]).sum())
    p_raw = float((res == "positive").sum() / n_sero) if n_sero else float("nan")
    rows.append({"parameter": "seroprevalence_raw", "n": n_sero, "mean": round(p_raw, 4)})
    p_rg = (p_raw + SERO_SPEC - 1) / (SERO_SENS + SERO_SPEC - 1)
    rows.append(
        {
            "parameter": "seroprevalence_rogan_gladen",
            "n": n_sero,
            "mean": round(max(0.0, p_rg), 4),
            "note": f"sens={SERO_SENS}, spec={SERO_SPEC} from data dictionary",
        }
    )
    # timing check: sample must be >= 14 days after last contact with the case
    last_by_contact = (
        contacts.dropna(subset=["contact_name", "date_of_last_contact"])
        .groupby("contact_name")["date_of_last_contact"]
        .max()
    )
    sero2 = sero.copy()
    sero2["last_contact"] = sero2["contact_name"].map(last_by_contact)
    linked = sero2.dropna(subset=["last_contact"])
    gap = (linked["date_sampled"] - linked["last_contact"]).dt.days
    ok = linked[gap >= SEROCONVERSION_DAYS]
    res_ok = ok["result"].astype(str).str.lower()
    n_ok = int(res_ok.isin(["positive", "negative"]).sum())
    p_ok = float((res_ok == "positive").sum() / n_ok) if n_ok else float("nan")
    rows.append(
        {
            "parameter": "seroprevalence_timing_restricted_raw",
            "n": n_ok,
            "mean": round(p_ok, 4),
            "note": (
                f"{len(linked)} of {len(sero2)} participants linked to a last-contact date; "
                f"{n_ok} sampled >= {SEROCONVERSION_DAYS} d after last contact"
            ),
        }
    )
    if n_ok:
        p_ok_rg = (p_ok + SERO_SPEC - 1) / (SERO_SENS + SERO_SPEC - 1)
        rows.append(
            {
                "parameter": "seroprevalence_timing_restricted_rogan_gladen",
                "n": n_ok,
                "mean": round(max(0.0, p_ok_rg), 4),
            }
        )

    # ---- contact tracing performance ----
    traced = contacts.dropna(subset=["date_traced"]).copy()
    rows.append(
        {
            "parameter": "share_contacts_traced_overall",
            "n": len(contacts),
            "mean": round(len(traced) / len(contacts), 3),
        }
    )
    post = contacts[contacts["date_of_last_contact"] >= TRACING_START]
    rows.append(
        {
            "parameter": "share_contacts_traced_post_tracing_start",
            "n": len(post),
            "mean": round(float(post["date_traced"].notna().mean()), 3) if len(post) else None,
            "note": "contacts whose last exposure was on/after 2026-12-02",
        }
    )
    summarise_delay(
        "last_contact_to_traced_delay",
        (traced["date_traced"] - traced["date_of_last_contact"]).dt.days,
        rows,
    )

    # ---- secondary attack rate among listed contacts ----
    bc = contacts["became_case"].astype(str).str.lower().isin(["yes", "true", "1", "y"])
    rows.append(
        {
            "parameter": "secondary_attack_rate_listed_contacts",
            "n": len(contacts),
            "mean": round(float(bc.mean()), 4),
            "note": f"{int(bc.sum())} contacts became cases / {len(contacts)} listed contacts",
        }
    )
    # overlap between the serosurvey and contacts who became cases
    case_contacts = set(contacts.loc[bc, "contact_name"].dropna().astype(str))
    in_sero = sero["contact_name"].astype(str).isin(case_contacts)
    rows.append(
        {
            "parameter": "share_serosurvey_participants_who_became_cases",
            "n": len(sero),
            "mean": round(float(in_sero.mean()), 4),
            "note": (
                "if ~0 the serosurvey samples non-case contacts only; seroprevalence then "
                "measures subclinical/undetected infection"
            ),
        }
    )

    # ---- epidemic growth rate and implied R, pre/post tracing ----
    cc = confirmed.dropna(subset=["date_of_onset"])
    wk = cc.set_index("date_of_onset").resample("W").size()
    # drop the last two weeks: right-truncated by reporting delay
    wk_trunc = wk[wk.index <= EXTRACT_DATE - pd.Timedelta(days=14)]
    growth_window = wk_trunc[wk_trunc.index >= TRACING_START - pd.Timedelta(days=56)]
    if len(growth_window) >= 4 and growth_window.iloc[0] > 0:
        n_days = (growth_window.index[-1] - growth_window.index[0]).days
        r = math.log(growth_window.iloc[-1] / growth_window.iloc[0]) / n_days
        rows.append(
            {
                "parameter": "epidemic_growth_rate_r_per_day",
                "n": len(growth_window),
                "mean": round(r, 4),
                "note": (
                    f"log-ratio over {n_days} d of weekly confirmed onsets "
                    f"({growth_window.index[0].date()} to {growth_window.index[-1].date()}), "
                    "last 2 weeks dropped for right truncation"
                ),
            }
        )
        rows.append(
            {
                "parameter": "doubling_time_days",
                "n": len(growth_window),
                "mean": round(math.log(2) / r, 1) if r > 0 else None,
            }
        )
        # R from r via the gamma generation-interval MGF, using the data serial interval
        si_row = next((x for x in rows if x["parameter"] == "serial_interval"), None)
        if si_row and si_row.get("gamma_shape"):
            a, b = si_row["gamma_shape"], si_row["gamma_rate"]
            rows.append(
                {
                    "parameter": "R_implied_by_growth_rate",
                    "n": si_row["n"],
                    "mean": round((1 + r / b) ** a, 3),
                    "note": (
                        f"(1+r/rate)^shape with the data serial interval as the generation "
                        f"interval (shape={a}, rate={b}); crude check only, EpiNow2 supersedes it"
                    ),
                }
            )
    for label, lo, hi in [
        ("pre_tracing", TRACING_START - pd.Timedelta(days=42), TRACING_START),
        (
            "post_tracing",
            TRACING_START + pd.Timedelta(days=14),
            EXTRACT_DATE - pd.Timedelta(days=14),
        ),
    ]:
        sel = wk[(wk.index >= lo) & (wk.index < hi)]
        rows.append(
            {
                "parameter": f"weekly_confirmed_{label}_mean",
                "n": len(sel),
                "mean": round(float(sel.mean()), 1) if len(sel) else None,
                "note": (
                    f"weeks {lo.date()} to {hi.date()}; counts still rising, so this is "
                    "NOT an intervention effect"
                ),
            }
        )

    out = pd.DataFrame(rows)
    Path(args.out).parent.mkdir(parents=True, exist_ok=True)
    out.to_csv(args.out, index=False)
    print(out.to_string(index=False))


if __name__ == "__main__":
    main()
