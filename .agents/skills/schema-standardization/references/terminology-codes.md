# Lightweight Clinical, Lab & Public-Health Terminology Reference

Apply these lightweight, high-value terminologies when standardizing outbreak datasets so downstream clinical, laboratory, and surveillance pipelines can interoperate without requiring a full EHR/FHIR stack.

> **Golden Rule for Codes**: Never guess or invent an official code (especially for a novel, emerging, or fictional pathogen). Only attach verified codes listed below or confirmed from authoritative code tables; otherwise mark `coding_status = "provisional"` and flag for human/WHO coder review.

---

## 1. Disease & Cause-of-Death Coding: **ICD-10 / ICD-11**

Use ICD-10 (or ICD-11 where nationally adopted) to tag the outbreak disease at the **dataset/metadata level** or in an optional `disease_icd10` column on confirmed/suspected cases.

| Scenario | ICD-10 Code | Label | Guidance |
|---|---|---|---|
| **Novel / newly identified viral disease** (no WHO emergency code assigned yet) | `B34.9` *(provisional)* | Viral infection, unspecified | Use as provisional placeholder; document pathogen name in free-text `disease_name` and flag for WHO emergency U-code assignment (`U00–U49` are reserved strictly for WHO emergency use—never invent one). |
| **Unspecified infectious disease** (agent unknown) | `B99` *(provisional)* | Other and unspecified infectious diseases | Use when pathogen class (viral/bacterial/parasitic) is not yet established. |
| **Ruled out / Not a case** | *(do not assign outbreak ICD code)* | — | Leave `disease_icd10` blank/null when `classification == "not_a_case"`. |

*For known pathogens (e.g., Cholera `A00`, Measles `B05`, Ebola `A98.4`, Dengue `A97`, COVID-19 `U07.1`), verify exact sub-codes against the official WHO ICD-10 / ICD-11 browser before populating.*

---

## 2. Laboratory & Serology Results: **LOINC**

LOINC is easiest and most useful in outbreak datasets for **standardized qualitative result values** (`LA` answer codes) and **assay method metadata**, without needing pathogen-specific LOINC test codes when a pathogen is novel.

### A. Qualitative Test Result Answer Codes (LOINC Answer List `LL5837-1` / `LL360-9`)
Attach as an optional `result_loinc` column (or map in `datapackage.json`) on lab and serosurvey tables:

| Canonical Value | LOINC Answer Code | LOINC Display | Cross-mapped SNOMED CT |
|---|---|---|---|
| `positive` | `LA6576-8` | Positive | `10828004` |
| `negative` | `LA6577-6` | Negative | `260385009` |
| `inconclusive` | `LA9663-1` | Inconclusive | `419984006` |

### B. Assay & Specimen Metadata (for novel pathogens)
When a pathogen-specific LOINC test code does not yet exist, record the 6 LOINC axes in `datapackage.json` so a laboratory informaticist can request/map a code cleanly later:
- **Component**: e.g., `<Pathogen> Ab` (serology) or `<Pathogen> RNA` (PCR)
- **Property**: `PrThr` (Presence/Threshold) for qualitative positive/negative assays
- **Time**: `Pt` (Point in time)
- **System (Specimen)**: `Ser/Plas` or `Bld` (blood serosurvey); `Resp` / `Nph` (swab)
- **Scale**: `Ord` (Ordinal qualitative)
- **Method**: `IA` (Immunoassay / serology) or `Probe.amp.tar` (PCR)

---

## 3. Clinical Findings & Vital Status: **SNOMED CT** *(optional lightweight codes)*

Easy-to-apply, stable SNOMED CT codes for outcome and qualitative lab findings:

| Field | Canonical Value | SNOMED CT Code | Fully Specified / Preferred Term |
|---|---|---|---|
| `outcome` | `deceased` | `419099009` | Dead (finding) |
| `outcome` | `alive` / `recovered` | `438949009` | Alive (finding) |
| `result` | `positive` | `10828004` | Positive (qualifier value) |
| `result` | `negative` | `260385009` | Negative (qualifier value) |
| `result` | `inconclusive` | `419984006` | Inconclusive (qualifier value) |

---

## 4. Demographics, Dates & Humanitarian Tags

### Sex — **HL7 Administrative Gender** (aligned with Go.Data `gender`)
| Canonical Value | HL7 Code | Notes |
|---|---|---|
| `female` | `female` (`F`) | Standardised from `F`, `f`, `Woman`, `Feminin`, etc. |
| `male` | `male` (`M`) | Standardised from `M`, `m`, `Man`, `Masculin`, etc. |
| `unknown` | `unknown` (`U`) | Explicit unknown (distinct from `null` if source differentiates). |

### Dates & Epidemiological Weeks — **ISO 8601**
- Calendar dates: `YYYY-MM-DD` (e.g., `2024-03-15`).
- Epidemiological weeks (if derived): `YYYY-Www` (Monday-start ISO week, e.g., `2024-W11`; state explicitly if a Sunday-start CDC/MMWR epi-week is requested instead).

### Humanitarian Exchange Language — **HXL Hashtags** *(optional second header row or `datapackage.json` tag)*
Useful when sharing cleaned tables with WHO/OCHA/HDX partners:
- `#adm2+name` / `#adm2+code` — Sub-county name / P-code
- `#date+onset`, `#date+reported`, `#date+outcome` — Key epidemiological dates
- `#population` — Census population denominator
- `#loc+name`, `#geo+lat`, `#geo+lon`, `#capacity+beds` — Health facility metadata
- `#affected+infected+confirmed`, `#affected+infected+suspected`, `#affected+dead` — Case/outcome counts
