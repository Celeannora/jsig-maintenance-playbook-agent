# MRC Coverage Review — Additional & More Applicable Maintenance Checks

> Full review of all 160 MRC cards (`mrc-cards/master/` 110, `mrc-cards/ops/` 34, `mrc-cards/network-infra/` 16) against (a) the JSIG Appendix C SAP baselines, (b) the MAINTENANCE-PLAN.md §3 family narratives, and (c) the assumed baseline tool stack (AGENTS.md rule 8). Written 2026-12-20. Companion to, and does not supersede, the point-in-time structural critique in [`GAP-ANALYSIS.md`](GAP-ANALYSIS.md) — this review goes one level deeper: it finds controls the plan *already recognizes* in §3 but never promoted to a §4 calendar task (and therefore to an MRC card), plus operational/network checks that close the "plumbing vs. efficacy" weakness GAP-ANALYSIS flagged. Hand-authored; not a generated file.

> **Correction (2026-12-22 — plan Q4/WS-B1):** four statements in this review were re-verified against the current repo state and corrected in place: (1) **SI-17** (A2 #26) is **not selected in any Appendix C SAP baseline** — its baseline-mark columns are entirely blank in [`appendix-c-sap-security-control-baselines.md`](../reference/JSIG-source/appendix-c-sap-security-control-baselines.md) — so the build recommendation is withdrawn; (2) **IA-9** (and enhancements IA-9(1)/(2)) is likewise not selected in any baseline — the A3 fold-in row is corrected; (3)+(4) the "source-weak, build only if confirmed" **LAPS** and **PDCe** candidates were built in Wave-3 (2026-12-20) as **MRC-OPS-064** (LAPS deployment/state review — Monthly, Guide) and **MRC-OPS-065** (time-synchronization health check — Weekly, Guide), each with a rule-9 companion script — the Part B flag paragraph and the Part E Tier-3 line are updated accordingly.

---

## 1. Inventory reviewed

| Family | Cards | Status | Scripts | Generator |
|---|---:|---|---|---|
| `master/` (JSIG-driven, MRC-001…110) | 110 | All Draft (hand-authored) | 0 | `tools/build_mrc_cards.py` (skip-set `DRAFT_CARDS`) |
| `ops/` (operational, MRC-OPS-001…034) | 34 | All Guide | 31 (missing: OPS-022, OPS-028, OPS-030) | `tools/build_operational_tasking.py` (skip-set `GUIDE_CARDS`) |
| `network-infra/` (MRC-NET-001…016) | 16 | All Stub | 0 | `tools/build_network_infra_tasking.py` |

## 2. Method

1. **JSIG baseline diff.** Extracted the 197 controls marked `X` in ≥1 Confidentiality/Integrity/Availability baseline in [`reference/JSIG-source/appendix-c-sap-security-control-baselines.md`](../reference/JSIG-source/appendix-c-sap-security-control-baselines.md), and diffed against the 122 distinct Control IDs cited in the [MAINTENANCE-PLAN.md §4 master calendar](../MAINTENANCE-PLAN.md#4-master-consolidated-calendar) → **90 baseline-selected controls have no calendar task and no MRC card.**
2. **§3-narrative cross-check.** For each of the 90, checked whether the §3 family narrative already recognizes it as an ongoing/periodic obligation (many do, several with a suggested default cadence and cited source). This separates "recognized but un-promoted" from "genuinely new" findings.
3. **Operational-layer review.** Checked the 34 ops cards against the rule-8 baseline stack (Windows Server/AD, Splunk, Nessus, Trellix ePO, NetBackup/Veeam) and the efficacy checks GAP-ANALYSIS weakness #3 calls for.
4. **Network-layer review.** Checked the 16 NET stubs against the device-layer tasks the JSIG calendar only reaches indirectly (tasks #7, #21, #50, #54, #56, #65).

## 3. Headline finding: the §3 → §4 promotion gap

The master calendar was built from §4, but §3's "Ongoing/operational controls" paragraphs name many recurring obligations that never made it into §4 — so they have no MRC card, no RACI row, and no runbook task. Examples: §3-IA explicitly calls **IA-5 "the core recurring credential-refresh task"** with an IRS-cited 90-day/366-day cadence, yet no calendar row covers it (the calendar has IA-4 reuse and IA-11 re-authentication, but not authenticator refresh). §3-MA names MA-2/MA-5/MA-6 as ongoing; the calendar only carries MA-3 and MA-4. **SC-17 (PKI certificates) is selected in the baselines and mentioned in neither §3 nor §4** — the one true blind spot in both layers.

**Structural constraint on fixing this:** `build_mrc_cards.py` assigns `MRC-<###>` from the calendar **row number** (line 225/406 of the script). Inserting rows mid-calendar would renumber every downstream card, and `RACI-MATRIX.md`, `role_task_index.json`, and the 17 role runbooks cite task numbers. **Any new task must be appended at the end of §4 (MRC-111+) or issued as a supplementary series — never renumbered.** Same for new families: `MRC-OPS-035+`, `MRC-NET-017+`.

---

## Part A — JSIG-level candidate checks (master family)

Cadence discipline per AGENTS.md rule 1: every cadence below is either cited from an existing analogue in this repo or explicitly flagged **"no documented cadence — ODP judgment required."**

### A1 — Recommended to build now (recognized in §3, often with a suggested default + cited source)

| # | Control | Proposed check | Cadence (source) | Pattern | Owner | Scriptable |
|---|---|---|---|---|---|---|
| 1 | **IA-5** Authenticator Management | Verify user/service authenticator refresh against policy; report overdue password/token rotations | User: every 90 days; service: 366 days — [IRS Pub 1075](https://www.irs.gov/pub/irs-pdf/p1075.pdf) via §3-IA table; 90-day SAP default "pending JSIG ODP verification" per same table | C | System Administrator | Yes — GPO/FGPP review + AD query (crosswalk: `reference/crosswalk/controls/IA-5.xlsx`) |
| 2 | **AC-5** Separation of Duties | Review SoD matrix / conflicting privileged-role assignments | Suggested default: annual, aligned with account recertification — §3-AC table (flagged "no documented cadence; ODP required") | B | ISSM | Partially — entitlement export + conflict rule check |
| 3 | **IA-7** Cryptographic Module Authentication | Verify cryptographic modules in use are FIPS-validated | Suggested default: annual, aligned with SC-13/SC-28 crypto review — §3-IA table (flagged ODP) | B | System Administrator | Yes — FIPS registry/policy check (crosswalk: `IA-7.xlsx`) |
| 4 | **MA-5** Maintenance Personnel | Reconcile maintenance-personnel authorization list against current vendor contract staffing | Suggested default: annual, aligned with MA-3 tool review — §3-MA table (flagged ODP) | B | ISSM | No — roster comparison |
| 5 | **AT-4** Security Training Records | Reconcile training completion records against current roster; flag lapsed privileged users | Suggested default: monthly, aligned with ConMon rhythm — §3-AT table (flagged ODP) | B/G | Training Manager | Partially — LMS/roster export diff |
| 6 | **MP-6** Media Sanitization | Verify sanitization performed per approved procedures for every disposal/reuse event; periodic verification that the procedure matches the equipment's classification ([NIST SP 800-88 Rev. 1](../reference/external-sources/nist-sp-800-88-rev1-media-sanitization.md)) | Per-event, at end-of-life or reuse — §3-MP table ("no documented cadence; inherently event-driven"); procedure-verification pass quarterly (ODP flag) | B/G | System Administrator | Partially — sanitization-certificate log review |
| 7 | **PL-8** Information Security Architecture | Review security architecture vs. actual topology | Suggested default: annual, or upon major system change — §3-PL table (flagged ODP) | E | ISSM, Network Administrator | No |
| 8 | **IR-9** Information Spillage Response | Exercise spillage-response procedures | Suggested default: annual, aligned with IR-3 test — §3-IR table (flagged ODP) | D | IR Team Lead | No |
| 9 | **CA-9** Internal System Connections | Review internal system connections / interconnection agreements (pair with CA-3, §3-CA: "periodic review of agreements") | Suggested default: annual — §3-CA table (flagged ODP) | B | ISSO | No |
| 10 | **SC-15 + SC-18** Collaborative Computing Devices / Mobile Code | Review collaborative-device and mobile-code policies/configurations (one card, per §3-SC table) | Suggested default: annual — §3-SC table (flagged ODP) | B | System Administrator | Partially |
| 11 | **SC-17** PKI Certificates *(absent from §3 AND §4 — the blind spot)* | Verify certificate lifecycle: expiry horizon, revocation status, CRL/OCSP distribution-point availability for enterprise PKI | No documented cadence in repo — ODP judgment required; ops-level precedent: MRC-OPS-016/025 run monthly | B | System Administrator, ISSO | Yes — cert inventory + expiry report (source: [PKI certificate management](../reference/external-sources/microsoft-learn-pki-certificate-management.md)) |
| 12 | **AU-12** Audit Generation | Materialize §1A daily-ops item **D-AU1** ("verify audit logging is actively generating records on all critical systems — no silent logging outage") as a card with the daily heartbeat check it already describes | Daily (automated check) — already defined in §1A D-AU1; crosswalk: `AU-12.xlsx` (822 GPO rows) | A | System Administrator, ISSO | Yes — log-volume/heartbeat sweep |
| 13 | **SI-5** Security Alerts/Advisories/Directives | Materialize §1A daily-ops item **D-SI2** (IAVA/IAVB + CISA KEV logging against the 21/30-day and 2-week remediation clocks) as a card; §3-SI cites the [USMC IAVM bulletin](https://www.marines.mil/News/Messages/Messages-Display/Article/889863/mcbul-5239-usmc-information-assurance-vulnerability-management-iavm-program/) | Daily (per-event) — already defined in §1A D-SI2 | A/B | ISSO, System Administrator | Partially — feed-mirror + ticket reconciliation |
| 14 | **PE-16** Delivery and Removal | Materialize §1A daily-ops item **D-PE3** (no undocumented equipment movement) as a card, or fold into a quarterly equipment-movement log reconciliation | Per-event, same-day documentation — already defined in §1A D-PE3 | B | Facility Security Officer | No |

### A2 — Recommended to build (recognized in §3, cadence needs ODP flag)

| # | Control | Proposed check | Cadence | Pattern | Notes |
|---|---|---|---|---|---|
| 15 | **AC-7** Unsuccessful Logon Attempts | Verify lockout-threshold configuration fleet-wide | §3-AC: "periodic threshold review" — no number given; ODP flag (suggest aligning with quarterly CM-6 baseline check, task #58) | A | Crosswalk: `AC-7.xlsx` |
| 16 | **AU-3** Content of Audit Records | Sample audit records to confirm required content elements (actor, timestamp, success/failure, object) are present | §3-AU: "verify on change"; suggest periodic sampling aligned with AU-6 weekly review; ODP flag | A/B | Crosswalk: `AU-3.xlsx`; complements tasks #6/#22 |
| 17 | **SI-16** Memory Protection | Verify DEP/NX/heap-mitigation settings across the fleet | §3-SI: "continuous" enforcement; suggest quarterly verification sweep; ODP flag | A | Crosswalk: `SI-16.xlsx` |
| 18 | **SC-20/21/22** DNS/Name-Resolution Security | Verify DNS security configuration (authoritative-source protection, resolver hardening, DNSSEC where applicable) | §3-SC: "continuous"; no task row exists; suggest quarterly config verification; ODP flag | A | Complements MRC-OPS-003 (zone *availability*); AD DNS is foundational here |
| 19 | **MP-5** Media Transport | Spot-check chain-of-custody records for media transport events | §3-MP: per-event; suggest quarterly custody-log spot-check; ODP flag | B | |
| 20 | **MP-7** Media Use | Review removable/external media use restrictions vs. actual policy | §3-MP: "periodic review of restrictions"; ODP flag (suggest annual, aligned with MP-2 quarterly list review) | B | |
| 21 | **MA-2 + MA-6** Controlled/Timely Maintenance | Audit a sample of maintenance tickets for documented start/end timeframes, CM-3 cross-reference, and timeliness | §3-MA: per-event ([NIST SP 800-40 Rev. 4](https://nvlpubs.nist.gov/nistpubs/SpecialPublications/NIST.SP.800-40r4.pdf) cited in §3-MA table); suggest quarterly record audit; ODP flag | B | Closes a 3-of-5 MA-family hole (calendar has only MA-3, MA-4) |
| 22 | **PE-11** Emergency Power (+ PE-9, PE-10, PE-12, PE-17, PE-18) | UPS battery/runtime test, generator load test, emergency-shutoff/lighting verification, alternate-work-site and component-location verification | §3-PE: "periodic inspection/testing per equipment maintenance schedule"; GAP-ANALYSIS already ranks power infrastructure a top uncovered area; cadence ODP flag (suggest semi-annual UPS/generator, annual facility walk-through) | D | Manual (Pattern D); facility-coordination required |
| 23 | **IR-7** Incident Response Assistance | Verify IR assistance arrangements (hotlines, vendor support, CND contact paths) are current and tested | §3-IR: "continuous availability"; suggest annual verification aligned with IR-3; ODP flag | B | |
| 24 | **AC-20** Use of External Information Systems | Review external-system agreements (pairs with SA-9 task #89 and UL-2 task #96 — consider folding rather than a new card) | §3-AC: "periodic agreement review"; ODP flag | B | Avoid duplication with tasks #89/#96 |
| 25 | **IA-8** Non-Organizational User Identification/Authentication | Review external/guest/contractor account population and authentication methods | §3-IA: "periodic review"; ODP flag (suggest aligning with semi-annual non-privileged account review, task #67) | B | Crosswalk: `IA-8.xlsx` |
| 26 | **SI-17** Fail-Safe Procedures *(withdrawn 2026-12-22 — see correction note)* | ~~Verify fail-safe/fallback procedures exist and are current for safety-relevant functions~~ | n/a — recommendation withdrawn | — | **Corrected 2026-12-22:** SI-17 is not selected in any Appendix C SAP baseline (all baseline-mark columns blank in `appendix-c-sap-security-control-baselines.md`) — no JSIG SAP obligation to build a calendar task for. Retained here only as a record of the original finding. |
| 27 | **CA-3** System Interconnections | Review interconnection agreements (fold with #9 CA-9 card) | §3-CA: "periodic review of agreements"; ODP flag | B | |

### A3 — Reviewed and deliberately NOT recommended as calendar tasks

| Controls | Why excluded |
|---|---|
| SA-2…SA-21 (all) | Acquisition/development-lifecycle controls — one-time or per-acquisition, not recurring maintenance. (SA-19 Component Authenticity is a conditional supply-chain item if component sourcing changes.) |
| PM-1, PM-2, PM-3, PM-7…PM-16 | Organization-level program governance (program plan, SISO, resources, EA, insider-threat program, etc.) — ISSM-level, not system maintenance calendar material. PM-12 could be an annual program review if the org wants it tracked. |
| CA-6 Security Authorization | Governance/authorization decision → Pattern H, event-driven, not a calendar row. |
| CM-4 Security Impact Analysis | Per-change process control (executed inside every CM-3 change), not a periodic check. |
| AC-8, AC-14 | §3-AC explicitly classifies as "verify text at deployment, re-verify on change" — change-driven, not calendar-driven. |
| SC-2, SC-3, SC-4, SC-24, SC-38, SC-39 | Architectural/isolation controls — verify as part of the existing CM-6 baseline/STIG check (task #58) rather than standalone cards. Crosswalk workbooks exist (`SC-3.xlsx`, `SC-4.xlsx`, `SC-24.xlsx`, `SC-39.xlsx`) if the CM-6 check is extended. |
| AC-10, SC-10, IA-6, SI-11 | Small configuration settings — fold into the session-mechanism verification (MRC-005 extension) or the CM-6 baseline check. Crosswalks: `SC-10.xlsx`, `IA-6.xlsx`, `SI-11.xlsx`. **Corrected 2026-12-22:** IA-9 removed from this row — IA-9 and its enhancements are not selected in any Appendix C SAP baseline (all baseline-mark columns blank), so there is nothing to fold in. |
| AC-16, AC-21, AC-23, SC-19, IA-10, AU-13–AU-16, MP-8, SI-10 | Conditional on technology/tailoring not assumed in this baseline environment (MAC, data-mining protection, VoIP, adaptive auth, session audit, media downgrading, application input validation). Revisit only if the system scope adds these technologies. |
| PS-8, IR-10, AU-7, PE-20, SI-12, PL-7/PL-9 | Per-event governance (PS-8), standing team operations (IR-10), continuous tool operation folded into AU-6/AU-12 (AU-7), already covered by CM-8 inventory tasks #1/#35 (PE-20), covered by DM-2 task #108 (SI-12), not baseline-selected (PL-7/PL-9). |
| AP-1, AP-2 | Not selected in any Appendix C baseline — no JSIG SAP obligation. |

---

## Part B — Operational-layer candidates (MRC-OPS-035+)

> Superseded/expanded by [`OPERATIONAL-MAINTENANCE-REVIEW.md`](OPERATIONAL-MAINTENANCE-REVIEW.md) (2026-12-20), which adds 11 more candidates (OPS-046…056) and per-card extension suggestions for the existing 34. The B1–B11 list below remains valid as the original allocation of OPS-035…045.

> **Status (2026-12-20, Wave-2 build):** B1–B11 are now built as MRC-OPS-035…045 (Guide status), each with a companion read-only PowerShell script per rule 9 — the sole exception is OPS-037 (B3, Trellix ePO DAT/OTP currency), Script=N/A (ePO console path, precedent OPS-022). Tracking matrix: [`mrc-cards/README.md`](mrc-cards/README.md).

Closes GAP-ANALYSIS structural weakness #3 ("tool-health tasks check plumbing, not efficacy") and the rule-8 backup-solution requirement. All are Guide-status candidates with companion scripts per rule 9 (read/check/report only).

| # | Proposed card | Closes / supports | Cadence | Scripting approach (baseline stack) | Source in repo |
|---|---|---|---|---|---|
| B1 | **Enterprise backup job success + catalog/retention verification** (NetBackup primary example, Veeam alternate phrasing per rule 8) | The single largest operational blind spot: master cards MRC-024/030 cover CP-9 at JSIG level, and OPS-007/OPS-021 cover System State/Exchange only — nothing verifies the enterprise backup solution's job history, catalog integrity, retention enforcement, or storage capacity | Weekly job-review; monthly catalog/retention verification (align with MRC-030 monthly restore test; ODP flag on exact split) | NetBackup: `bpimagelist`, policy/job status via Admin Console/OpsCenter, `nbdeployutil`; Veeam: `Get-VBRJob`, job-history/session queries, SureBackup | [Veritas NetBackup Administrators Guide](../reference/external-sources/veritas-netbackup-administrators-guide.md), [Veeam Backup & Replication User Guide](../reference/external-sources/veeam-backup-replication-user-guide.md) |
| B2 | **WSUS / update-infrastructure health** (sync status, content-dir capacity, client reporting, stale clients) | Supports SI-2 tasks #29/#44 and OPS-029/033; a broken WSUS silently invalidates every patch-compliance claim | Weekly sync-status; monthly capacity/stale-client review (align with patch cycle; ODP flag) | `Get-WsusServer`/`Get-WsusUpdate` COM API, content-dir size, client-report queries | [WSUS offline sync](../reference/external-sources/microsoft-learn-wsus-offline-sync.md), [NIST SP 800-40 Rev. 4](../reference/external-sources/nist-sp-800-40-rev4.md) |
| B3 | **Trellix ePO fleet-wide DAT/OTP currency** (not just agent heartbeat) | GAP-ANALYSIS weakness #3 named this verbatim; supports SI-3 tasks #16/#23; OPS-022 only checks heartbeat/coverage | Weekly (align with MRC-016 daily signature check at fleet level; ODP flag) | ePO system tree / product-deployment report export; offline DAT check-in per Trellix guidance | [Trellix ePO Product Guide](../reference/external-sources/trellix-epo-product-guide.md), [offline DAT check-in](../reference/external-sources/trellix-epo-offline-dat-checkin.md) |
| B4 | **Splunk detection efficacy** (correlation/saved-search health, lookups fresh, no scheduler errors) | GAP-ANALYSIS weakness #3; supports SI-4 task #2 and AU-6 task #22; OPS-023 only checks forwarders/indices/licenses | Weekly search-health review; monthly correlation-search audit (ODP flag) | Splunk REST API (`/services/saved/searches`, search diagnostics), internal `_internal` indexes | [Splunk Enterprise Admin Manual](../reference/external-sources/splunk-enterprise-admin-manual.md), [NIST SP 800-137](../reference/external-sources/nist-sp-800-137.md) |
| B5 | **Nessus credentialed-scan success rate** (not just engine/plugin health) | GAP-ANALYSIS weakness #3; supports RA-5 task #27; OPS-024 only checks engine/plugin feed | Monthly, with the scan cycle (align task #27; ODP flag) | Nessus REST API: scan status, credentialed-plugin results, auth-failure reports | [Tenable Nessus User Guide](../reference/external-sources/tenable-nessus-user-guide.md), [offline updates](../reference/external-sources/tenable-nessus-offline-updates.md) |
| B6 | **BitLocker / encryption-at-rest fleet sweep** | Makes master MRC-008 (continuous) and MRC-051 (quarterly verification) actionable instead of Draft-theory; supports SC-28 (non-tailorable) | Monthly sweep; quarterly sign-off aligned with task #51 (ODP flag) | `Get-BitLockerVolume` / WMI sweep, or ePO/MECM reporting | [BitLocker management](../reference/external-sources/microsoft-learn-bitlocker-management.md) |
| B7 | **Host firewall profile enforcement sweep** (Domain/Private/Public profiles enabled + GPO-managed) | Supports SC-7 task #7 and CM-6 task #58 at the host layer | Quarterly (align with task #58; ODP flag) | `Get-NetFirewallProfile`, GPO preference reporting | [Windows Defender Firewall](../reference/external-sources/microsoft-learn-windows-defender-firewall.md) |
| B8 | **AppLocker policy health + exception review** | Supports CM-7(5) task #48 and SI-3; verifies enforcement mode + reviews exceptions (event 8002/8004) | Monthly exception review; quarterly policy-hash comparison (ODP flag) | `Get-AppLockerPolicy`, AppOps event-log queries | [AppLocker policy](../reference/external-sources/microsoft-learn-applocker-policy.md) |
| B9 | **NPS/RADIUS network access health** (event-log errors, certificate expiry, accounting) | Supports AC-17 task #54, IA-2 intent, and NET-011 AAA health at the server layer | Monthly (ODP flag) | NPS event logs, `Get-Nps*` cmdlets, cert expiry on the NPS template | [NPS/RADIUS](../reference/external-sources/microsoft-learn-nps-radius.md) |
| B10 | **Audit policy + audit-generation verification sweep** (`auditpol` baseline compare + log-overflow/retention policy + sample event pull) | Ops-level embodiment of A1-#12/A2-#16 (AU-12/AU-3); supports tasks #6/#21/#22 | Monthly (align with AU-6 weekly review rhythm; ODP flag) | `auditpol /get /storage:user`, `wevtutil`, security-log sample extraction | Crosswalk: `AU-3.xlsx`, `AU-12.xlsx`, `AU-4.xlsx` |
| B11 | **Enterprise certificate inventory + expiry discovery** (beyond Exchange/AD CS) | Extends OPS-016/OPS-025 to all certs (NPS, LOB apps, device certs per NET-014); supports SC-17 (A1-#11) | Monthly (align OPS-016/025; ODP flag) | Local cert-store sweep + AD CS export correlation | [PKI certificate management](../reference/external-sources/microsoft-learn-pki-certificate-management.md) |

**Correction (2026-12-20, after deeper ops review):** the three script-less Guide cards — **OPS-022, OPS-028, OPS-030** — are *deliberate* Script=N/A decisions, each documented in its card with rationale and flagged to the user at authoring time (ePO console is the supported path with no preferable read-only API; iDRAC/iLO is per-vendor/per-generation; licensing entitlements have no queryable source of truth). They are not gaps to close; revisit only if the organization opts into a scripted alternative (each card's Section 5.3 sketches what that would query). See [`OPERATIONAL-MAINTENANCE-REVIEW.md`](OPERATIONAL-MAINTENANCE-REVIEW.md) for the full ops-family deep dive, including 11 additional new-card candidates (OPS-046+) and per-card extension suggestions.

**Flagged, source-weak — RESOLVED (corrected 2026-12-22):** the local-admin/LAPS hygiene sweep and the PDC-emulator time-source (w32tm) health candidates flagged here **were built in Wave-3 (2026-12-20)** as [MRC-OPS-064](mrc-cards/ops/MRC-OPS-064.md) (LAPS deployment/state review — Monthly, Guide) and [MRC-OPS-065](mrc-cards/ops/MRC-OPS-065.md) (time-synchronization health check — Weekly, Guide), each with a rule-9 companion read-only script. Both cards carry the rule-1 source-honesty treatment the original flag called for: no repo-external source names either cadence directly (nearest analogues: the [AD health monitoring](../reference/external-sources/microsoft-learn-active-directory-health-monitoring.md) and [AD account-management cmdlets](../reference/external-sources/microsoft-learn-ad-account-management-cmdlets.md) docs), so both are explicitly ODP-flagged "organizational judgment" with confirmation required before first use. Nothing further to build or confirm.

---

## Part C — Network-layer candidates (MRC-NET-017+)

The 16 NET cards cover device health/config-backup/firmware/HA, but the JSIG calendar's network-adjacent tasks (#7 boundary protection, #21 time stamps, #50 EOL, #54 remote access, #56/#65 rule-set review) reach the device layer only indirectly. Vendor-agnostic language per the existing NET family convention.

| # | Proposed card | Closes / supports | Cadence | Pattern | Note |
|---|---|---|---|---|---|
| C1 | Routing-protocol adjacency health (OSPF/BGP neighbor state, flap review) | Availability intent of SC-5 task #11 (no direct JSIG driver — flag) | Daily/Weekly (align NET-001; ODP flag) | A | CLI-based, vendor-agnostic |
| C2 | VPN / remote-access concentrator health (tunnels, certs, auth failures) | AC-17 task #54 + NET-011 AAA at the concentrator layer | Monthly (ODP flag) | A | No repo source names VPN specifically — nearest analogue SC-8; flag per rule 1 |
| C3 | Network-device NTP/time-sync verification | AU-8 task #21 currently covers system clocks only; device logs are unusable for AU-6 review if device clocks drift | Weekly/Monthly (align NET-012; ODP flag) | A | Supports the audit-evidence chain |
| C4 | Configuration drift detection (running-config vs. last-verified-backup diff) | Extends NET-002/003/004, which verify a backup *exists* but not that it matches reality | Weekly (align NET-002/003/004; ODP flag) | B | Catches unauthorized change — feeds CM-3/CM-6 |
| C5 | Network-hardware EOL/EOS + support-contract tracking | SA-22 task #50 analog applied to network hardware; GAP-ANALYSIS "hardware support contracts" row | Quarterly (align task #50; ODP flag) | B | |
| C6 | Firewall log review / rule-hit analysis | SC-7 tasks #7/#65 and SI-4 task #2 review rules/logs at policy level; nobody reviews device logs themselves | Weekly (align NET-012; ODP flag) | B | |
| C7 | Default/generic credential + management-plane audit on network devices | IA-2/IA-5 intent at the device layer; pairs with NET-011/NET-014 | Quarterly (align NET-014; ODP flag) | B | Flag: no repo source; organizational judgment |

**Status upgrade recommendation:** all 16 NET cards are Stub. Per rules 8–9, the highest-value upgrade candidates are **NET-002/003/004 (config backup — the C4 prerequisite), NET-011 (AAA), NET-012 (SNMP/syslog — the C6 prerequisite)**: each can name specific console/CLI paths and gain a read-only companion script.

---

## Part D — Process recommendations for building any of the above

1. **Append, never renumber** (see §3 above): new master rows go at the end of §4 → MRC-111+; ops → MRC-OPS-035+; network → MRC-NET-017+.
2. **Generate, don't hand-author** (GAP-ANALYSIS's own standing recommendation): add rows to `MAINTENANCE-PLAN.md` §4 / `OPERATIONAL-TASKING.md` / `NETWORK-INFRASTRUCTURE-TASKING.md`, then extend the respective builder script (`build_mrc_cards.py`, `build_operational_tasking.py`, `build_network_infra_tasking.py`) — hand-upgraded cards belong in the skip-sets only after human certification.
3. **Ripple set for every new master row:** §4 row + §3 family-table row (if cadence new) + `RACI-MATRIX.md` + `role_task_index.json` + the role runbook's Task Index + `mrc-cards/README.md` tracking matrix (regenerated) + `manifest.txt`. PROGRESS.md's open questions already flag that ODP reconciliation may ripple into these artifacts — new rows compound that, so batch them.
4. **Cadence discipline:** every new cadence cites an existing analogue or carries the repo's standard "no specific cadence documented — ODP judgment required" flag (rule 1). All ODP-flagged cadences in this review are suggestions, not requirements.
5. **Scripts (rule 9):** every Guide-status card that can be checked programmatically gets a `scripts/<MRC-ID>.ps1` following the scripts-README standard — read/check/report only, parameterized, structured output, exit codes, safety disclaimer.
6. **Config-verification cards can cite the crosswalk:** `reference/crosswalk/controls/*.xlsx` holds verified GPO implementations for IA-5, AC-7, AC-8, AU-3, AU-12, SC-10, SI-16, SI-11, CM-6, CM-7 and 38 others — useful implementation anchors (reference-only; "Not assessed" for compliance per that directory's README).

## Part E — Prioritized build order

**Tier 1 — highest value, JSIG-grounded, scriptable:**
1. B1 enterprise backup job/catalog verification (rule-8 mandated stack; zero current coverage at the solution layer)
2. A1-#1 IA-5 authenticator refresh (§3 calls it "the core recurring credential-refresh task"; IRS-cited cadence)
3. A1-#12 + B10 audit-generation/audit-policy verification (materializes existing §1A D-AU1; AU is the evidence layer for everything else)
4. B3 Trellix DAT currency + B4 Splunk efficacy + B5 Nessus credentialed success (closes all three prongs of GAP-ANALYSIS weakness #3)
5. A1-#11 + B11 SC-17 PKI certificate lifecycle (the only control selected in baselines yet absent from both §3 and §4)

**Tier 2 — strong JSIG grounding, cadence needs ODP sign-off:** A1-#2…#10, #13, #14 (AC-5, IA-7, MA-5, AT-4, MP-6, PL-8, IR-9, CA-9/CA-3, SC-15/18, SI-5, PE-16), A2-#15…#21 (AC-7, AU-3, SI-16, SC-20/21/22, MP-5/MP-7, MA-2/MA-6), B2, B6…B9.

**Tier 3 — conditional/facility/judgment:** A2-#22 PE power/facility battery (coordinate with facility; GAP-ANALYSIS ranks power a top gap), A2-#23…#25 and #27 (A2-#26 SI-17 withdrawn 2026-12-22 — not selected in any Appendix C SAP baseline), C1…C7, NET stub→Guide upgrades (NET-002/003/004, NET-011, NET-012 first), and the three missing OPS scripts. *(The source-weak LAPS/PDCe candidates formerly listed here were built 2026-12-20 as MRC-OPS-064/OPS-065 — see the Part B correction.)*

---

*Prepared as planning-only analysis per AGENTS.md rule 6 — no live-system actions. Nothing in this review modifies `MAINTENANCE-PLAN.md`, `RACI-MATRIX.md`, or any generated card; building any Tier item requires the human-approved steps in Part D.*