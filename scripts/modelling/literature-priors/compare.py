#!/usr/bin/env python3
"""literature-priors step 5: compare literature priors with the scenario B data.

Input: the anonymised cleaned workbook (internal level: exact dates kept).
Output: data_vs_literature.csv + a data-comparison section appended to
literature_summary.md, in outputs/modelling/literature-priors/.
Run from the project root:
  .venv-pipeline/bin/python scripts/modelling/literature-priors/compare.py
"""
import pandas as pd, numpy as np, io

WB = "data-scenario-B/processed/outbreak_data_2026-04-29_clean_anon.xlsx"
OUT = "outputs/modelling/literature-priors"
EXTRACT = pd.Timestamp("2026-04-28")  # data complete through this date
SENS, SPEC = 0.873, 0.989             # serosurvey assay (data dictionary)

ll = pd.read_excel(WB, sheet_name="linelist")
for c in [c for c in ll.columns if c.startswith("date_")]:
    ll[c] = pd.to_datetime(ll[c], errors="coerce")
conf = ll[ll.case_type == "Confirmed case"]

rows = []
def add(param, data_value, lit, verdict, reason):
    rows.append({"parameter": param, "data_value": data_value,
                 "literature_range": lit, "verdict": verdict, "likely_reason": reason})

def med_iqr(s):
    s = s.dt.days.astype(float)
    s = s[(s >= 0) & (s <= 60)]
    return f"median {s.median():.0f} d (IQR {s.quantile(.25):.0f}-{s.quantile(.75):.0f}, n={len(s)})", s

# Delays among confirmed cases
d, _ = med_iqr((conf.date_reporting - conf.date_onset).dropna())
add("onset_to_report", d, "not found in literature", "data only", "estimated from data as planned")
d, _ = med_iqr((conf.date_admission - conf.date_onset).dropna())
add("onset_to_admission", d, "4.2-4.9 d (avian A(H7N9)/A(H5N1), Cowling 2013)", "", "")
dead = conf[conf.outcome == "died"]
d, _ = med_iqr((dead.date_outcome - dead.date_onset).dropna())
add("onset_to_death", d, "7-10 d (A(H1N1)pdm09: Yang 2010, Cox 2011)", "", "")
rec = conf[conf.outcome == "recovered"]
d, _ = med_iqr((rec.date_outcome - rec.date_onset).dropna())
add("onset_to_recovery", d, "~4.8 d shedding as mild-case proxy (Carrat 2008)", "", "")

# Serial interval proxy: onset-to-onset not computable without infector pairs;
# contact interval from exposure window
si = (conf.date_onset - conf.date_last_contact).dropna().dt.days.astype(float)
si = si[(si >= 0) & (si <= 21)]
add("onset_after_last_contact (incubation proxy)",
    f"median {si.median():.0f} d (IQR {si.quantile(.25):.0f}-{si.quantile(.75):.0f}, n={len(si)})",
    "incubation 1.4 d (H1N1pdm09) to 3.1-3.3 d (avian)", "", "")

# Crude CFR among resolved confirmed (naive + resolved)
resolved = conf[conf.outcome.isin(["died", "recovered"])]
naive = conf.outcome.eq("died").sum() / len(conf) * 100
res = resolved.outcome.eq("died").sum() / len(resolved) * 100
add("CFR_confirmed", f"naive {naive:.2f}% ({conf.outcome.eq('died').sum()}/{len(conf)}); resolved {res:.2f}%",
    "sCFR 0.015-0.048% (H1N1pdm09); 47.9% crude (H5N1); 1.4% (US H5N1 2024-25)", "", "")

# Hospitalisation ratio among confirmed
hosp = conf.date_admission.notna().sum() / len(conf) * 100
add("hospitalisation_ratio_confirmed", f"{hosp:.1f}% ({conf.date_admission.notna().sum()}/{len(conf)})",
    "0.54-1.44% of symptomatic (H1N1pdm09)", "", "")

# Age pattern
med_age = conf.age.median()
share_u25 = (conf.age < 25).mean() * 100
add("age_pattern", f"confirmed: median age {med_age:.0f}, {share_u25:.0f}% under 25",
    "H1N1pdm09 skewed young (median ~20s, strongly <25)", "", "")
sexes = conf.sex.value_counts(normalize=True) * 100
add("sex_pattern", f"F {sexes.get('F',0):.0f}% / M {sexes.get('M',0):.0f}%", "no strong sex pattern expected", "", "")

# Serosurvey positivity, raw and adjusted (Rogan-Gladen), timing already 2-4 wk post contact
sero = pd.read_excel(WB, sheet_name="serosurvey")
p_raw = (sero.result.str.lower() == "positive").mean()
p_adj = max(0.0, min(1.0, (p_raw + SPEC - 1) / (SENS + SPEC - 1)))
add("serosurvey_positivity_contacts", f"raw {p_raw*100:.1f}%, test-adjusted {p_adj*100:.1f}% (n={len(sero)})",
    "household secondary infection risk ~13% (Vink/Lau meta-analyses, H1N1pdm09 range 3-38%)", "", "")

df = pd.DataFrame(rows)
out = f"{OUT}/data_vs_literature.csv"
df.to_csv(out, index=False)
print(df.to_string(index=False))
print("written", out)
