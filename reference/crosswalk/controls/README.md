# Per-control files: verified GPO implementations (current and legacy)

There is one workbook per base control (47 files). Enhancements appear as rows inside their parent file. `INDEX.csv` lists every file with its row counts.

## Scope

A control or enhancement is included only when one of its CCIs maps to a STIG rule that has a verified, applicable GPO in the October 2026 DISA STIG GPO Package (`Oct26_DISA_STIG_GPO_Package_1005`). Both Rev 4 and Rev 5 are included.

The two verified statuses are:
- `Verified setting-level correspondence`: the named GPO contains the registry value, user right, security policy, audit subcategory or administrative template the rule checks.
- `Verified explicit mapping`: the DISA checklist names the GPO, but the exact setting was not isolated. The setting columns are blank on these rows.

GPO statuses "No mapping found", "Not applicable" and "Not evaluated" are excluded. For example, AC-2(2) is absent because DISA marks V-254267 and V-254268 "Site specific setting - out of scope for STIG GPO".

## Row grain

There is one row per NIST revision × control × CCI × STIG product × V-ID × GPO × setting. Every STIG, GPO and V-ID is its own row, and nothing is folded. The domain controller and member server GPOs are separate rows.

- **Currency:** `Current` means the October 2026 compilation or a later out-of-cycle release. `Legacy` covers Windows 10, Server 2019, 2016 and 2012 R2, Internet Explorer 11, and other content that is catalog-hosted or no longer in the compilation.
- **Newest_Equivalent (legacy rows only):**
  - the newest-generation V-ID / STIG ID / GPO configuring the same registry value or policy setting for the same control and role (Windows 11 for Windows 10; Server 2022 for 2019, 2016 and 2012 R2); or
  - "None", when no newer GPO in the package configures that setting; or
  - "Not determinable", for explicit-only mappings. These are never matched on title.
- **Value_Differs_From_Newest:** "Yes" means the legacy GPO value differs from the newest equivalent's value and needs review.
- **Windows Server 2012 R2:** DISA distributes no XCCDF for it, so rule→CCI comes from the CCI references in DISA's GPO-package checklist. Severity, title and check/fix text are blank on these rows.

## Totals

| Measure | Value |
|---|---|
| Files | 47 |
| Controls/enhancements | 74 (Rev 4) / 70 (Rev 5) |
| Rows | 6,437 (3,274 Rev 4 / 3,163 Rev 5) |
| Current / legacy rows | 2,287 / 4,150 |
| Legacy rows: newer equivalent named / none / not determinable | 3,091 / 782 / 277 |
| Rows whose legacy value differs from newest | 90 |
| GPOs / product-V-ID pairs | 50 / 2,076 |

## Sheets

Each file has four sheets: `Summary`, `Controls` (NIST Rev 4/Rev 5 text and the JSIG Appendix C baseline), `JSIG_Requirements` (JSIG 2016, Rev 4 based), and `Verified_GPO_Settings`.

These rows show a DISA-published means of implementing a checked setting. They are not evidence that any system is compliant.
