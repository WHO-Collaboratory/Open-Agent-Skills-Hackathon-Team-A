"""Recompute the data-side values used in data_vs_literature.csv.

Reads the cleaned workbook produced by the cleaning pipeline and recomputes,
from the Linelist / Contacts / Serosurvey sheets, the quantities compared
against the literature priors:

  - case counts by classification
  - incubation period (midpoint of the exposure window -> onset)
  - delays: onset->notification, onset->test, onset->admission,
    onset->death, onset->recovery, admission->death, admission->discharge
  - naive CFR and hospitalisation risk among confirmed cases
  - secondary attack rate among named contacts, and share of contacts traced
  - seroprevalence among sampled contacts (raw and Rogan-Gladen corrected)

Run from the repository root:
    .venv-pipeline/bin/python outputs/literature-priors/compare.py
"""

from pathlib import Path

import pandas as pd

REPO = Path(__file__).resolve().parents[2]
DATA = REPO / "data-scenario-A" / "cleaned" / "outbreak_data_2027-01-09_clean.xlsx"

# Serological test characteristics (from the scenario briefing / dictionary).
SENSITIVITY = 0.927
SPECIFICITY = 0.985

DATE_COLS = [
    "date_of_onset",
    "date_of_notification",
    "date_of_test",
    "date_of_admission",
    "date_of_outcome",
    "date_of_first_contact",
    "date_of_last_contact",
]


def summarise(delays: pd.Series, name: str) -> dict:
    """Median, IQR, 95% central range and n of a delay series (days)."""
    d = delays.dropna()
    d = d[d >= 0]  # negative delays are data errors, not usable delays
    if d.empty:
        return {"parameter": name, "n": 0}
    return {
        "parameter": name,
        "n": int(d.shape[0]),
        "median": float(d.median()),
        "q25": float(d.quantile(0.25)),
        "q75": float(d.quantile(0.75)),
        "p2.5": float(d.quantile(0.025)),
        "p97.5": float(d.quantile(0.975)),
        "mean": round(float(d.mean()), 2),
        "sd": round(float(d.std()), 2),
    }


def days(later: pd.Series, earlier: pd.Series) -> pd.Series:
    return (later - earlier).dt.days


def main() -> None:
    linelist = pd.read_excel(DATA, sheet_name="Linelist", parse_dates=DATE_COLS[:6])
    contacts = pd.read_excel(DATA, sheet_name="Contacts")
    sero = pd.read_excel(DATA, sheet_name="Serosurvey")

    for c in DATE_COLS:
        if c in linelist.columns:
            linelist[c] = pd.to_datetime(linelist[c], errors="coerce")

    cls = linelist["classification"].astype("string").str.strip().str.lower()
    confirmed = linelist[cls == "confirmed"].copy()
    n_confirmed = int(confirmed.shape[0])
    n_suspected = int((cls == "suspected").sum())
    print(f"Cases: {n_confirmed} confirmed, {n_suspected} suspected "
          f"({(cls == 'not_a_case').sum()} not_a_case)")

    rows = []

    # Incubation: midpoint of the exposure window (first->last contact) to onset,
    # among confirmed cases (matches the scenario analysis, n=217).
    cases = linelist[cls.isin(["confirmed", "suspected"])].copy()
    exposure_mid = (
        confirmed["date_of_first_contact"]
        + (confirmed["date_of_last_contact"] - confirmed["date_of_first_contact"]) / 2
    )
    incubation = (confirmed["date_of_onset"] - exposure_mid).dt.days
    rows.append(summarise(incubation, "incubation (exposure midpoint -> onset, confirmed)"))

    # Delays recorded in the line list.
    ll = cases
    outcome = ll["outcome"].astype("string").str.strip().str.lower()
    died = ll[outcome == "died"]
    recovered = ll[outcome == "recovered"]

    rows.append(summarise(days(ll["date_of_notification"], ll["date_of_onset"]),
                          "onset -> notification"))
    rows.append(summarise(days(ll["date_of_test"], ll["date_of_onset"]),
                          "onset -> test"))
    rows.append(summarise(days(ll["date_of_admission"], ll["date_of_onset"]),
                          "onset -> admission"))
    rows.append(summarise(days(died["date_of_outcome"], died["date_of_onset"]),
                          "onset -> death"))
    rows.append(summarise(days(recovered["date_of_outcome"], recovered["date_of_onset"]),
                          "onset -> recovery (right-truncated)"))
    rows.append(summarise(days(died["date_of_outcome"], died["date_of_admission"]),
                          "admission -> death"))
    rows.append(summarise(days(recovered["date_of_outcome"], recovered["date_of_admission"]),
                          "admission -> discharge"))

    delays = pd.DataFrame(rows)
    print("\nDelay distributions (days):")
    print(delays.to_string(index=False))

    # Severity and hospitalisation among confirmed cases.
    conf_outcome = confirmed["outcome"].astype("string").str.strip().str.lower()
    n_died = int((conf_outcome == "died").sum())
    n_recovered = int((conf_outcome == "recovered").sum())
    naive_cfr = n_died / n_confirmed
    resolved_cfr = n_died / (n_died + n_recovered) if (n_died + n_recovered) else float("nan")
    n_hosp = int(confirmed["date_of_admission"].notna().sum())
    print(f"\nNaive CFR among confirmed: {n_died}/{n_confirmed} = {naive_cfr:.1%}")
    print(f"CFR among resolved confirmed (died / died+recovered): "
          f"{n_died}/{n_died + n_recovered} = {resolved_cfr:.1%} (right-truncation caveat)")
    print(f"Hospitalisation risk among confirmed: {n_hosp}/{n_confirmed} = "
          f"{n_hosp / n_confirmed:.1%}")

    # Secondary attack rate among named contacts.
    became = contacts["became_case"].astype("string").str.strip().str.lower()
    n_contacts = int(became.notna().sum())
    n_secondary = int(became.isin(["true", "yes", "1"]).sum())
    print(f"\nSecondary attack rate among named contacts: "
          f"{n_secondary}/{n_contacts} = {n_secondary / n_contacts:.1%}")
    if "date_traced" in contacts.columns:
        n_traced = int(pd.to_datetime(contacts["date_traced"], errors="coerce").notna().sum())
        print(f"Contacts traced (date_traced recorded): {n_traced}/{contacts.shape[0]} = "
              f"{n_traced / contacts.shape[0]:.1%}")

    # Seroprevalence among sampled contacts, with Rogan-Gladen correction.
    result = sero["result"].astype("string").str.strip().str.lower()
    n_sampled = int(result.isin(["positive", "negative"]).sum())
    n_pos = int((result == "positive").sum())
    raw = n_pos / n_sampled
    rg = (raw + SPECIFICITY - 1) / (SENSITIVITY + SPECIFICITY - 1)
    rg = max(rg, 0.0)
    print(f"\nSeroprevalence among sampled contacts: raw {n_pos}/{n_sampled} = {raw:.1%}; "
          f"Rogan-Gladen corrected (sens {SENSITIVITY}, spec {SPECIFICITY}) = {rg:.1%}")
    print("Sampling timing: per the scenario briefing, samples were taken 2-4 weeks "
          "after last contact, after antibodies appear (~2 weeks post infection), "
          "so no timing exclusion is needed.")

    out = Path(__file__).resolve().parent / "data_values_recomputed.csv"
    delays.to_csv(out, index=False)
    print(f"\nDelay table written to {out}")


if __name__ == "__main__":
    main()
