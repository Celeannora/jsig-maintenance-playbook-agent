# Completion and Validation Report: RMF / NIST SP 800-53 / JSIG / CCI / STIG / GPO Crosswalk

Snapshot: 2026-12-15 (America/Los_Angeles). STIG content cutoff: 2026-09-30, taken from the October 2026 SRG-STIG Library revision history.

**Completeness verdict: NOT exhaustive.**

- The DISA STIG/SRG, CCI, NIST and GPO portions are complete for what DISA distributes in the acquired packages.
- The JSIG portion is now complete for Chapter 3 and Appendix C. It was extracted from the official 378-page PDF: all 18 security families, the 8 privacy families and all 963 Appendix C baseline rows. Every non-withdrawn Appendix C control or enhancement has an extracted Chapter 3 requirement.
- The dataset is still NOT exhaustive. These gaps remain:
  - Two historical or undistributed benchmark releases are absent: Windows Server 2022 V2R7 and the Windows Server 2012 R2 MS/DC XCCDF.
  - 137 catalog-hosted benchmark lifecycle discrepancies are unresolved.
  - Supplemental Intune, SCAP and automation artifacts were not processed.
  - 419 GPO rows are explicit-only (the checklist names the GPO but no setting was isolated).
  - 31 GPO value-equivalence rows still need human review.

## 1. Relationship types (how to read every table)

| Type | Where | Meaning |
|---|---|---|
| Published mapping | XCCDF `ident` rule→CCI. CCI List CCI→NIST Rev 4/Rev 5 reference. DISA GPO checklist rule→GPO name. | Stated by DISA or NIST in an acquired artifact. |
| Derived crosswalk | `core_matrix` rule→control | A join of two published mappings. `Relationship_Basis` labels every row. |
| Implementation mechanism | `gpo_mapping` | A DISA GPO that configures the setting a rule checks. This is a means of implementation, not evidence that it is applied. |
| System applicability | Not assessed | `System_Applicability` = "Not assessed" in every row. Lifecycle and checklist N/A fields describe content, not a system. |
| Assessed compliance | Not represented | `Compliance_Status` = "Not assessed" in every row. No mapping implies satisfaction of any RMF or JSIG requirement. |

## 2. What was acquired (see Source_Manifest, 124 rows, SHA-256 for every downloaded artifact)

**DISA, via the Cyber Exchange catalog API (410 STIG-library catalog entries):**
- SRG-STIG Library October 2026 (File-1941, 375,827,141 bytes)
- Library README V2R2
- Rev 4 SRG-STIG Sunset Compilation (File-1938)
- CCI_List.zip (File-1853, list version 2026-12-14)
- STIG GPO Package October 2026 (File-0738, internal name Oct26_DISA_STIG_GPO_Package_1005)
- 109 individual catalog packages that are not contained in the compilation

**NIST:**
- OSCAL SP 800-53 Rev 5 catalog (version 5.2.0, last-modified 2026-10-22). Authoritative.
- OSCAL Rev 4 catalog. Authoritative.
- Rev 5 XML/CSV and Rev 4 XML/CSV, retained for cross-check.

**JSIG:**
- 11 April 2016 Final (53 Rev 4), the latest public edition found. The official PDF (378 pages; PDF metadata shows it was created 2016-04-11 with Acrobat PDFMaker 11) has SHA-256 `289a8603070736424951e98a4347e25ba1a593c5036e9ed9fe6d9770f42bcec5`.
- Direct dcsa.mil downloads return HTTP 403 to scripted clients, and no bypass was attempted. The PDF was taken from the user's repository [Celeannora/jsig-maintenance-playbook](https://github.com/Celeannora/jsig-maintenance-playbook) (`reference/JSIG-source/raw/`, commit dbed5ab). That repository records its origin as [Wayback snapshot 20260405054539](http://web.archive.org/web/20260405054539/https://www.dcsa.mil/portals/91/documents/ctp/nao/JSIG_2016April11_Final_(53Rev4).pdf) of the [DCSA URL](https://www.dcsa.mil/Portals/91/Documents/CTP/NAO/JSIG_2016April11_Final_(53Rev4).pdf).
- Running `pdftotext -layout` locally reproduced the repository's layout text byte for byte.
- The earlier partial web-reader text is kept in the manifest and marked "Superseded". It is not used.

**Blocked or failed downloads:**
- JSIG PDF via direct dcsa.mil download (HTTP 403). Resolved by taking the copy from the user's repository (see above).
- The iOS/iPadOS 17 V2R2 catalog S3 link (HTTP 403). The same file was retrieved from the dl.dod.cyber.mil primary host.

**Not processed (optional supplemental artifacts):** the Intune policy package (File-0798), SCAP content beyond XCCDF manual benchmarks, and STIG Viewer/automation artifacts.

## 3. What was parsed

- **XCCDF benchmarks:** 695 files parsed with 0 failures (library 399, sunset 132, catalog individual 164). There are 41,325 rule instances, and 41,146 of them carry at least one CCI.
- **No-CCI rules:** 179 rules have no CCI. All are listed in Unmapped_Exceptions.
- **Unprocessed artifacts:** 6 non-XCCDF artifacts (checklist JSON and a z/OS SRR package) are logged as unprocessed formats.
- **CCI List:** 5,149 CCIs and 10,216 references. By revision: Rev 4 3,001; Rev 5 3,849; Rev 3 1,683; 53A 1,683. Rev 3 and 53A references are kept in `cci_references_all_revisions.csv` only.
- **NIST controls:** Rev 5 has 1,196 controls and enhancements (1,014 not withdrawn) in 20 families. Rev 4 has 922 (826 not withdrawn) in 18 families.
- **GPO package:**
  - 49 GPO backups, including Local Policy variants.
  - 6,864 settings parsed from registry.pol (PReg binary), GptTmpl.inf, audit.csv and gpreport.xml.
  - 19 DISA checklists with 3,465 entries.
- **JSIG Chapter 3:** 1,253 rows covering 942 control and enhancement IDs (266 base controls) across all 26 families (18 security, 8 privacy).
  - 812 parameter positions were aligned.
  - 298 carry a JSIG-specific value.
  - In 508, the JSIG keeps NIST's [Assignment]/[Selection] placeholder. Those rows are labeled as having no JSIG-specific value.
- **JSIG Appendix C:** 963 baseline rows, 100 of them marked withdrawn, with C/I/A × L/M/H marks, the Classified Overlay and the Potentially Common/Inheritable flags. All 863 non-withdrawn IDs have a Chapter 3 row. The 16 non-withdrawn Rev 4 catalog IDs with no JSIG row are all printed as withdrawn in Appendix C.

## 4. Coverage counts (distinct counts kept separate from row counts)

**Core matrix:** 108,125 rows, at the grain of benchmark instance × rule × CCI × Rev 4/Rev 5 reference.

> **Dated note (2026-12-22):** the flat CSV exports of the core matrix (`control_cci_stig_matrix.part01-05.csv`) and of all rule instances (`rules_all_instances.part01-02.csv`) that this report verified against were removed from the public repo on 2026-12-22 per the user-approved `execution-plan/ARTIFACT-CURATION-PROPOSAL.md` (category A). The authoritative SQLite database and the crosswalk processing package (see `PIPELINE-README.md`) remain the system of record; every count and acceptance result in this report was verified while the CSVs were present, and the removals do not change any figure below.

| Measure | Rev 4 | Rev 5 |
|---|---|---|
| Matrix rows | 54,288 | 53,756 |
| Distinct exact controls/enhancements (all lifecycles) | 305 (97 base + 208 enh.) | 303 (100 base + 203 enh.) |
| Distinct exact controls/enhancements, current content only | 275 (88 + 187) | 279 (92 + 187) |
| Families represented | 16 | 16 |
| Distinct CCIs (all / current) | 490 / 439 | 500 / 465 |
| Distinct rule instances (all / current) | 39,939 / 19,356 | 39,434 / 20,220 |
| Catalog entries with no STIG rule in corpus | see Control_Inventory `stig_mapping_state` | |

- **Rule→CCI only:** 81 rows link rules to 39 CCIs that have no Rev 4/Rev 5 reference. They are kept, with no control.
- **Unresolved control references:** 46 rows reference Rev 4 Appendix J privacy controls (AP/AR/DI/…), which are absent from the NIST OSCAL Rev 4 catalog. They are flagged `NOT IN ACQUIRED CATALOG`.
- **CCI usage:** 619 distinct CCIs are used by any rule. 4,530 CCIs have no collected STIG rule.

Detailed breakdowns by family, by benchmark release and by GPO checklist are in Coverage_Summary (820 rows).

## 5. Current versus sunset and out-of-cycle reconciliation

| Lifecycle (primary instances) | Benchmarks | Rules |
|---|---|---|
| Current – October 2026 compilation | 387 | 19,386 |
| Current – out-of-cycle release after cutoff | 21 | 1,235 |
| Superseded (older release also collected) | 18 | 1,236 |
| Sunset – Rev 4 Sunset Compilation | 132 | 10,567 |
| Catalog-hosted – removed from compilation per revision history | 85 | 6,121 |
| Catalog-hosted – not in compilation (legacy/unreconciled) | 52 | 2,780 |

**Out-of-cycle releases were NOT fully reconciled.**
- 85 catalog-hosted packages are still listed on Cyber Exchange although the library revision history explicitly lists them as deleted. Examples: Windows Server 2019 V3R9, Windows 10 V3R6, RHEL 8 V2R9 and the Office 2016 suite.
- 52 more are hosted with no DISA statement of status.
- Both groups are labeled as discrepancies, not current.
- No file-level duplicates exist: catalog packages contained in the library were not downloaded twice, and the library copy is primary.

## 6. GPO matching methods and verification totals

**Evidence order applied:**
1. The DISA checklist in the GPO package names the GPO that addresses each V-ID/Rule_ID.
2. Setting-level correspondence is established when that named GPO contains one of the following from the rule's check or fix text:
   - the exact registry hive/path/value-name;
   - the user right (secedit constant);
   - the account/Kerberos policy key;
   - the advanced-audit subcategory;
   - the quoted Administrative Template policy name.
3. Text similarity alone is never promoted.

| Status | Rows | Distinct rule instances |
|---|---|---|
| Verified setting-level correspondence | 2,173 | 1,688 |
| Verified explicit mapping (checklist names GPO; setting not isolated automatically) | 419 | 394 |
| No mapping found in collected package (DISA: site-specific / out of scope, or no GPO named) | 1,009 | 729 |
| Not applicable to technology (checklist N/A; mostly DC vs member-server role) | 213 | 213 |
| Not evaluated (rule absent from checklist) | 2 | 2 |
| Associated package; setting mapping unverified / Candidate match | 0 | 0 |

- **Verified total:** 2,076 distinct rule instances have a verified GPO link.
- **Windows Server 2012 R2:** 532 of those verified rule instances come from the 2012 R2 checklists. Their XCCDF is not distributed, so their identifiers and check text come from the checklist itself and they do not join the core matrix.
- **Value review:** 31 rows carry "value equivalence not confirmed, review" because the GPO-configured value is not textually identical to the STIG's literal value.
- **Release mismatch:** 1 checklist is out of step with its benchmark (Office 2019-M365 checklist V3R4 against the current V3R5 benchmark).
- **Name resolution:** DISA checklist comments sometimes name GPOs with different wording or a stale version (for example, "DoD WinSvr 2016 MS STIG Computer v2r5"). These were resolved by a normalized-name match, and every resolution is recorded in `flags`.
- Products with no GPO in the package carry `GPO_Status = No GPO package for product (not evaluated)`. "No mapping found" is never taken to mean a GPO cannot implement the rule.

## 7. JSIG

- **Edition and method:** JSIG 11 April 2016 (Rev 4 based), parsed from the official PDF's layout text. Each control statement was aligned to the NIST Rev 4 OSCAL statement with its parameter placeholders.
- **Alignment quality:** 755 rows aligned at low uncertainty and 51 at medium (token-diff). 6 alignments failed; their full statements are kept in `jsig_control_statement`. 405 rows have no parameters. 36 privacy-family rows are n/a because those controls are not in the NIST OSCAL Rev 4 catalog.
- **Retained per row:** the printed-page range, the SAP-specific narrative text, "shall/must" statements and the extraction uncertainty.
- **Rev 5:** only the Rev 5 identifier's existence is noted. No Rev 4→Rev 5 requirement translation was performed.
- **Example:** AC-2(2) in JSIG reads "disables" temporary and emergency accounts after "not to exceed 72 hours" (printed page 3-46 of the official PDF; the earlier web-reader text paginated it as 3-47). AU-11 assigns "a minimum of 5 years for SAP data, Sensitive Compartmented Information and Sources And Methods Intelligence information AND A minimum of 1 year for all other information" (page 3-96).

## 8. Per-control files (verified GPO implementations)

`controls/<BASE>.xlsx` holds one workbook per base control, 47 in total, and `controls/INDEX.csv` lists them. An earlier 350-sheet single workbook was dropped at the user's direction.

**Scope:** a control or enhancement is included only when one of its CCIs maps to a STIG rule that has a verified, applicable GPO (setting-level or explicit) in the October 2026 DISA STIG GPO Package. Coverage is 74 Rev 4 and 70 Rev 5 controls and enhancements.

**How rows are linked to controls:**
- Rule to CCI comes from the XCCDF benchmarks.
- For Windows Server 2012 R2, where DISA distributes no XCCDF, it comes from the CCI references in the DISA GPO-package checklists.
- CCI to control comes from the CCI List.

**Row grain:** one row per NIST revision × control × CCI × STIG product × V-ID × GPO × setting. Every STIG, GPO and V-ID is a separate row, and nothing is folded.

**Totals:**
- 6,437 rows: 3,274 Rev 4 and 3,163 Rev 5; 2,287 current and 4,150 legacy.
- 50 GPOs and 2,076 product/V-ID pairs.
- 0 rows were dropped. Removing older releases of the same STIG product that repeat the same V-ID, GPO and setting found no such repeats, because GPO checklists bind to a single release.

**Legacy rows** are labeled `Currency = Legacy` and carry a `Newest_Equivalent` column:
- 3,091 name the newest-generation V-ID, STIG ID and GPO that configure the same registry value or policy setting for the same control and role.
- 782 state that no newer GPO in the package configures that setting.
- 277 are explicit-only mappings with no isolated setting, so no equivalent can be determined. They are not matched on title.

**Value review:** `Value_Differs_From_Newest` = Yes on 90 rows.

## 9. Acceptance tests (logs/validation_results.json)

| # | Test | Result | Evidence |
|---|---|---|---|
| 1 | All catalog families retained | PASS | Rev 4 18/18, Rev 5 20/20 |
| 2 | Unmapped controls visible | PASS | 2,118 inventory rows = 2,118 catalog entries; 1,513 with no STIG rule listed |
| 3 | CCIs validated against CCI List | PASS | 619 CCIs on rules, 0 missing, 0 malformed |
| 4 | Benchmark files accounted for | PASS | 695 parsed, 0 failed, 0 duplicate, 0 unaccounted; 6 non-XCCDF artifacts logged |
| 5 | Current vs superseded vs sunset distinguishable | PASS | 6 lifecycle classes, none blank |
| 6 | Provenance on every relationship | PASS | 0 core/GPO/JSIG rows lacking source; all benchmark files hashed |
| 7 | No double counting | PASS | 0 duplicate matrix keys after de-duplicating 13 repeated XCCDF idents (logged) |
| 8 | Base vs enhancement separate | PASS | 0 misclassified; e.g. Rev 5 has 100 base and 203 enhancements |
| 9 | Published vs derived distinguishable | PASS | `Relationship_Basis` and `mapping_method` populated on all rows |
| 10 | Package association not shown as setting-level | PASS | 0 setting-level rows without a setting; 0 verified rows without checklist evidence |
| 11 | Workbook/CSV row counts reconcile | PASS | DB = CSV = sheet for all 10 mirrored tables |
| 12 | No silent truncation | PASS | Longest rule text 23,904 characters preserved. The matrix sheet omits CCI_Definition/Check_Text/Fix_Text by documented design; they are present in full in the CSV and SQLite. (CSV export removed from the public repo 2026-12-22 per `ARTIFACT-CURATION-PROPOSAL.md`; verified while present — see §4 dated note.) |
| 13 | Files open and populated | PASS | 14 CSVs, 12 sheets, SQLite integrity ok |
| J | JSIG completeness vs Appendix C | PASS | 963 Appendix C rows; 0 non-withdrawn IDs without a Chapter 3 row; 0 rows without a printed page |
| 14 | Formula-injection handling | PASS | 0 unguarded cells; leading = + - @ TAB CR are prefixed with an apostrophe |

**Regression check: PASS (current-release analog).**
- The V2R7 release was not acquired; DISA no longer distributes it. The relationships were therefore re-verified from the acquired sources and not forced into V2R7.
- In both V2R11 (current, benchmark date 30 Sep 2026) and V1R5 (sunset), under both Rev 4 and Rev 5:
  - AC-2(2) → CCI-000016 → V-254267 → WN22-00-000300, "…remove or disable temporary user accounts after 72 hours".
  - AC-2(2) → CCI-001682 → V-254268 → WN22-00-000310, "…emergency accounts after the crisis is resolved or within 72 hours".
- The DISA GPO checklists mark both rules "Site specific setting – out of scope for STIG GPO". They are therefore recorded as "No mapping found in collected package", with DISA's comment as evidence.

## 10. Known limitations

- JSIG narrative boundaries are heuristic. Where layout is ambiguous, the `jsig_specific_text` field may include NIST text.
- GPO "Verified explicit mapping" rows (419) name the GPO but have no automatically isolated setting. Examples include Default Domain Policy items, file-permission checks and multi-value settings.
- Value equivalence between STIG and GPO values is not adjudicated beyond the 31 flagged rows.
- Lifecycle discrepancies for 137 catalog-hosted benchmarks remain unresolved pending a DISA statement.
- Rev 4 Appendix J privacy controls are not in the NIST OSCAL Rev 4 catalog, so their references are unresolved (39 references, logged).
