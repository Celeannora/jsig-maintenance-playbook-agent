# MRC Card Status — Stub / Guide Tracking Matrix

Tracks the build-out status of every Maintenance Requirement Card (MRC) across all three families in this repository -- **master** (132, JSIG Master Calendar), **ops** (84, Operational Tasking), and **network-infra** (16, Network Infrastructure Tasking), for a combined **232** cards.

Regenerate this file after upgrading any card's status: edit the `GUIDE_STATUS_OVERRIDES` or `DRAFT_STATUS_OVERRIDES` dict in `/home/user/workspace/build_mrc_status_readme.py` and re-run `python3 build_mrc_status_readme.py`.

## Status definitions

| Status | Meaning |
|---|---|
| **Stub** | Card follows one of the 8 generic execution patterns (Pattern A-H) from [`runbooks/_EXECUTION-PATTERNS.md`](../runbooks/_EXECUTION-PATTERNS.md) with light task-specific substitution. Procedure steps describe *what* to check and *what* done looks like in tool-agnostic language, but do not name specific screens, commands, or menu paths. **Not yet usable as literal step-by-step instructions for an employee.** |
| **Draft** | Card has been hand-authored as a first-pass, sourced rough draft -- real, control-specific action steps grounded in cited reference documentation (see [`reference/external-sources/INDEX.md`](../../reference/external-sources/INDEX.md)), including named tools/commands where applicable. Not yet certified to full Guide quality (no companion automation script or exhaustive failure-triage table, and not yet verified against a live environment). **Substantially more specific than Stub, but review before treating as a final, ready-to-sign-off procedure.** |
| **Guide** | Card has been hand-authored with exact, tool-specific steps an employee can follow literally -- naming the actual product, screen, command, or menu path in the assumed baseline environment (see [`AGENTS.md`](../../AGENTS.md) rule 8: Windows Server/Active Directory, Splunk, Tenable Nessus, Trellix/McAfee ePO). **Usable as-is by an employee performing the task.** |

**Current progress: 84 / 232 cards upgraded to Guide status, 112 / 232 at Draft status, 36 / 232 at Stub status** (14 of the 16 network-infra cards are Stub by design until their Q19+ upgrades — MRC-NET-001 and MRC-NET-002 were upgraded 2026-12-24 to grounded Draft (Approach A: grounded, no-fabrication, per the user-approved 2026-12-23 Q19+ decision; the NET cards' target status is grounded Draft, not full Guide), plus MRC-111, MRC-112, MRC-113, MRC-114, MRC-115, MRC-116, MRC-117, MRC-118, MRC-119, MRC-120, MRC-121, MRC-122, MRC-123, MRC-124, MRC-125, MRC-126, MRC-127, and MRC-128 (added 2026-12-22/2026-12-23 as generator-built cards per improvement-plan Q9+), plus MRC-129, MRC-130, MRC-131, and MRC-132 (added 2026-12-23 as A2 Tier-2 coverage-gap cards per MRC-COVERAGE-REVIEW.md).

**Script** column: `Yes` = a runnable PowerShell automation script exists under [`scripts/`](scripts/README.md) for this card; `No` = scriptable in principle but not yet built; `N/A` = inherently manual/judgment task, cannot be scripted (see [`AGENTS.md`](../../AGENTS.md) rule 9).

## Master Calendar (132 cards)

One card per [`MAINTENANCE-PLAN.md`](../../MAINTENANCE-PLAN.md) Sec 4 Master Calendar task. Full index with assignment-source detail: [`master/INDEX.md`](master/INDEX.md).

| MRC | Task | Family | Frequency | Pattern | Status | Script |
|---|---|---|---|---|---|---|
| [MRC-001](master/MRC-001.md) | Maintain asset/software inventory (automated) | CM | Continuous | Draft (hand-authored) | Draft | No |
| [MRC-002](master/MRC-002.md) | Monitor system communications/security dashboards | SI | Continuous | Draft (hand-authored) | Draft | No |
| [MRC-003](master/MRC-003.md) | Real-time malware scanning of externally sourced files | SI | Continuous | Draft (hand-authored) | Draft | No |
| [MRC-004](master/MRC-004.md) | Maintain IAVM directive compliance | SI | Continuous | Draft (hand-authored) | Draft | No |
| [MRC-005](master/MRC-005.md) | Enforce access control/session/least-privilege mechanisms | AC | Continuous | Draft (hand-authored) | Draft | No |
| [MRC-006](master/MRC-006.md) | Monitor audit storage capacity and processing-failure alerts | AU | Continuous | Draft (hand-authored) | Draft | No |
| [MRC-007](master/MRC-007.md) | Enforce boundary protection (firewalls/guards) | SC | Continuous | Draft (hand-authored) | Draft | No |
| [MRC-008](master/MRC-008.md) | Enforce encryption at rest (non-tailorable) | SC | Continuous | Draft (hand-authored) | Draft | No |
| [MRC-009](master/MRC-009.md) | Enforce transmission confidentiality/integrity | SC | Continuous | Draft (hand-authored) | Draft | No |
| [MRC-010](master/MRC-010.md) | Enforce reauthentication/session timeout | IA | Continuous | Draft (hand-authored) | Draft | No |
| [MRC-011](master/MRC-011.md) | Monitor denial-of-service protections/session authenticity | SC | Continuous | Draft (hand-authored) | Draft | No |
| [MRC-012](master/MRC-012.md) | Monitor temperature/humidity environmental controls | PE | Continuous | Draft (hand-authored) | Draft | No |
| [MRC-013](master/MRC-013.md) | Operate privacy incident response capability | SE | Continuous | Draft (hand-authored) | Draft | No |
| [MRC-014](master/MRC-014.md) | Handle and monitor for security incidents (24/7) | IR | Continuous | Draft (hand-authored) | Draft | No |
| [MRC-015](master/MRC-015.md) | Maintain accounting-of-disclosures log | AR | Continuous | Draft (hand-authored) | Draft | No |
| [MRC-016](master/MRC-016.md) | Check/update malware-tool signatures | SI | Daily | Draft (hand-authored) | Draft | No |
| [MRC-017](master/MRC-017.md) | Provide incident status updates during active incident | IR | Daily (per-event) | Draft (hand-authored) | Draft | No |
| [MRC-018](master/MRC-018.md) | Notify account manager on termination/transfer/need-to-know change (8–24 hr window) | AC | Daily (per-event) | Draft (hand-authored) | Draft | No |
| [MRC-019](master/MRC-019.md) | Process termination access-revocation actions (≤24 hr) | PS | Daily (per-event) | Draft (hand-authored) | Draft | No |
| [MRC-020](master/MRC-020.md) | Process transfer access-reassessment actions (≤24 hr) | PS | Daily (per-event) | Draft (hand-authored) | Draft | No |
| [MRC-021](master/MRC-021.md) | Verify system clock/time-stamp synchronization | AU | Daily (automated check) | Draft (hand-authored) | Draft | No |
| [MRC-022](master/MRC-022.md) | Review and analyze system audit records | AU | Weekly | Draft (hand-authored) | Draft | No |
| [MRC-023](master/MRC-023.md) | Run periodic malicious-code (antivirus) scans | SI | Weekly | Draft (hand-authored) | Draft | No |
| [MRC-024](master/MRC-024.md) | Perform incremental backups (daily-incremental/weekly-full pattern) | CP | Weekly | Draft (hand-authored) | Draft | No |
| [MRC-025](master/MRC-025.md) | Update Plan of Action and Milestones (POA&M) | CA | Monthly | Draft (hand-authored) | Draft | No |
| [MRC-026](master/MRC-026.md) | Assemble ConMon deliverable package | CA | Monthly | Draft (hand-authored) | Draft | No |
| [MRC-027](master/MRC-027.md) | Perform vulnerability scanning | RA | Monthly | Draft (hand-authored) | Draft | No |
| [MRC-028](master/MRC-028.md) | Update scanner vulnerability signatures | RA | Monthly | Draft (hand-authored) | Draft | No |
| [MRC-029](master/MRC-029.md) | Check/report flaw-remediation (patch) status | SI | Monthly | Draft (hand-authored) | Draft | No |
| [MRC-030](master/MRC-030.md) | Test backup integrity/restoration | CP | Monthly | Draft (hand-authored) | Draft | No |
| [MRC-031](master/MRC-031.md) | Review physical access logs | PE | Monthly | Draft (hand-authored) | Draft | No |
| [MRC-032](master/MRC-032.md) | Review visitor access records | PE | Monthly | Draft (hand-authored) | Draft | No |
| [MRC-033](master/MRC-033.md) | Review Authorized Access List for restricted/SAPF areas | PE | Monthly | Draft (hand-authored) | Draft | No |
| [MRC-034](master/MRC-034.md) | Convene Configuration Control Board (when changes proposed) | CM | Monthly | Draft (hand-authored) | Draft | No |
| [MRC-035](master/MRC-035.md) | Update system component inventory (manual/verification pass) | CM | Monthly | Draft (hand-authored) | Draft | No |
| [MRC-036](master/MRC-036.md) | Maintain organization-level POA&M rollup | PM | Monthly | Draft (hand-authored) | Draft | No |
| [MRC-037](master/MRC-037.md) | Maintain organization-wide information system inventory | PM | Monthly | Draft (hand-authored) | Draft | No |
| [MRC-038](master/MRC-038.md) | Monitor nonlocal maintenance session records | MA | Monthly | Draft (hand-authored) | Draft | No |
| [MRC-039](master/MRC-039.md) | Verify media storage physical/environmental controls | MP | Monthly | Draft (hand-authored) | Draft | No |
| [MRC-040](master/MRC-040.md) | Monitor/audit privacy control compliance | AR | Monthly | Draft (hand-authored) | Draft | No |
| [MRC-041](master/MRC-041.md) | Update PII/system-holdings inventory | SE | Monthly | Draft (hand-authored) | Draft | No |
| [MRC-042](master/MRC-042.md) | Verify security function operation (self-tests) | SI | Monthly | Draft (hand-authored) | Draft | No |
| [MRC-043](master/MRC-043.md) | Verify software/firmware/information integrity | SI | Monthly | Draft (hand-authored) | Draft | No |
| [MRC-044](master/MRC-044.md) | Install security-relevant software/firmware updates | SI | Monthly/30 days | Draft (hand-authored) | Draft | No |
| [MRC-045](master/MRC-045.md) | Report information security performance measures | PM | Monthly/quarterly | Draft (hand-authored) | Draft | No |
| [MRC-046](master/MRC-046.md) | Review privileged account list and entitlements | AC | Quarterly | Draft (hand-authored) | Draft | No |
| [MRC-047](master/MRC-047.md) | Reassess least-privilege/privileged-function assignments | AC | Quarterly | Draft (hand-authored) | Draft | No |
| [MRC-048](master/MRC-048.md) | Review authorized software list | CM | Quarterly | Draft (hand-authored) | Draft | No |
| [MRC-049](master/MRC-049.md) | Reassess/reevaluate privileged access tied to change | CM | Quarterly | Draft (hand-authored) | Draft | No |
| [MRC-050](master/MRC-050.md) | Review unsupported system components (EOL/EOS) | SA | Quarterly | Draft (hand-authored) | Draft | No |
| [MRC-051](master/MRC-051.md) | Verify encryption-at-rest compliance | SC | Quarterly | Draft (hand-authored) | Draft | No |
| [MRC-052](master/MRC-052.md) | Verify transmission encryption compliance | SC | Quarterly | Draft (hand-authored) | Draft | No |
| [MRC-053](master/MRC-053.md) | Distribute quarterly security/privacy awareness reminders | AT | Quarterly | Draft (hand-authored) | Draft | No |
| [MRC-054](master/MRC-054.md) | Review remote access and wireless access authorization lists | AC | Quarterly | Draft (hand-authored) | Draft | No |
| [MRC-055](master/MRC-055.md) | Review publicly accessible content | AC | Quarterly | Draft (hand-authored) | Draft | No |
| [MRC-056](master/MRC-056.md) | Review access-enforcement/flow-enforcement rule sets | AC | Quarterly | Draft (hand-authored) | Draft | No |
| [MRC-057](master/MRC-057.md) | Verify device identification/authentication configuration | IA | Quarterly | Draft (hand-authored) | Draft | No |
| [MRC-058](master/MRC-058.md) | Verify configuration settings against baseline/STIG | CM | Quarterly | Draft (hand-authored) | Draft | No |
| [MRC-059](master/MRC-059.md) | Review protection of audit tools/information | AU | Quarterly | Draft (hand-authored) | Draft | No |
| [MRC-060](master/MRC-060.md) | Review media access authorization list | MP | Quarterly | Draft (hand-authored) | Draft | No |
| [MRC-061](master/MRC-061.md) | Verify media marking compliance | MP | Quarterly | Draft (hand-authored) | Draft | No |
| [MRC-062](master/MRC-062.md) | Review transmission medium/output device access controls | PE | Quarterly | Draft (hand-authored) | Draft | No |
| [MRC-063](master/MRC-063.md) | Review data quality of PII holdings | DI | Quarterly | Draft (hand-authored) | Draft | No |
| [MRC-064](master/MRC-064.md) | Track and report privacy complaint trends | IP | Quarterly | Draft (hand-authored) | Draft | No |
| [MRC-065](master/MRC-065.md) | Review boundary-protection rule set | SC | Quarterly | Draft (hand-authored) | Draft | No |
| [MRC-066](master/MRC-066.md) | Review spam protection mechanism effectiveness | SI | Quarterly | Draft (hand-authored) | Draft | No |
| [MRC-067](master/MRC-067.md) | Review non-privileged/user account list | AC | Semi-annual | Draft (hand-authored) | Draft | No |
| [MRC-068](master/MRC-068.md) | Test/exercise incident response capability (SAP default) | IR | Semi-annual | Draft (hand-authored) | Draft | No |
| [MRC-069](master/MRC-069.md) | Review inventory records for computers/removable media (IRS-analog practice) | CM | Semi-annual | Draft (hand-authored) | Draft | No |
| [MRC-070](master/MRC-070.md) | Review/update baseline configuration | CM | Annual | Draft (hand-authored) | Draft | No |
| [MRC-071](master/MRC-071.md) | Review/update all family policies and procedures (-1 controls) | All 26 | Annual | Draft (hand-authored) | Draft | No |
| [MRC-072](master/MRC-072.md) | Review/update contingency plan | CP | Annual | Draft (hand-authored) | Draft | No |
| [MRC-073](master/MRC-073.md) | Test/exercise contingency plan | CP | Annual | Draft (hand-authored) | Draft | No |
| [MRC-074](master/MRC-074.md) | Perform independent security control assessment | CA | Annual | Draft (hand-authored) | Draft | No |
| [MRC-075](master/MRC-075.md) | Perform penetration testing | CA | Annual | Draft (hand-authored) | Draft | No |
| [MRC-076](master/MRC-076.md) | Review approved maintenance tools | MA | Annual | Draft (hand-authored) | Draft | No |
| [MRC-077](master/MRC-077.md) | Update/reassess organizational risk assessment | RA | Annual | Draft (hand-authored) | Draft | No |
| [MRC-078](master/MRC-078.md) | Review/re-sign personnel access agreements | PS | Annual | Draft (hand-authored) | Draft | No |
| [MRC-079](master/MRC-079.md) | Deliver annual security awareness refresher training | AT | Annual | Draft (hand-authored) | Draft | No |
| [MRC-080](master/MRC-080.md) | Deliver role-based training refresher | AT | Annual | Draft (hand-authored) | Draft | No |
| [MRC-081](master/MRC-081.md) | Deliver incident response training refresher | IR | Annual | Draft (hand-authored) | Draft | No |
| [MRC-082](master/MRC-082.md) | Deliver contingency training refresher | CP | Annual | Draft (hand-authored) | Draft | No |
| [MRC-083](master/MRC-083.md) | Review/update incident response plan | IR | Annual | Draft (hand-authored) | Draft | No |
| [MRC-084](master/MRC-084.md) | Review/update auditable events list | AU | Annual | Draft (hand-authored) | Draft | No |
| [MRC-085](master/MRC-085.md) | Review unnecessary functions/ports/protocols/services | CM | Annual | Draft (hand-authored) | Draft | No |
| [MRC-086](master/MRC-086.md) | Inventory physical access devices; change combinations/keys | PE | Annual | Draft (hand-authored) | Draft | No |
| [MRC-087](master/MRC-087.md) | Review/update System Security Plan (SSP) | PL | Annual | Draft (hand-authored) | Draft | No |
| [MRC-088](master/MRC-088.md) | Review Rules of Behavior acknowledgment | PL | Annual | Draft (hand-authored) | Draft | No |
| [MRC-089](master/MRC-089.md) | Review external system service provider compliance | SA | Annual | Draft (hand-authored) | Draft | No |
| [MRC-090](master/MRC-090.md) | Rotate/manage cryptographic keys | SC | Annual | Draft (hand-authored) | Draft | No |
| [MRC-091](master/MRC-091.md) | Review security categorization | RA | Annual | Draft (hand-authored) | Draft | No |
| [MRC-092](master/MRC-092.md) | Review position risk designations | PS | Annual | Draft (hand-authored) | Draft | No |
| [MRC-093](master/MRC-093.md) | Update Privacy Impact Assessment | AR | Annual | Draft (hand-authored) | Draft | No |
| [MRC-094](master/MRC-094.md) | Review PII minimization opportunities in holdings | DM | Annual | Draft (hand-authored) | Draft | No |
| [MRC-095](master/MRC-095.md) | Review/update privacy notices, SORNs, and Privacy Act statements | TR | Annual | Draft (hand-authored) | Draft | No |
| [MRC-096](master/MRC-096.md) | Review internal-use and third-party info-sharing compliance | UL | Annual | Draft (hand-authored) | Draft | No |
| [MRC-097](master/MRC-097.md) | Review Configuration Management Plan | CM | Annual | Draft (hand-authored) | Draft | No |
| [MRC-098](master/MRC-098.md) | Test information system recovery/reconstitution procedures | CP | Annual | Draft (hand-authored) | Draft | No |
| [MRC-099](master/MRC-099.md) | Verify alternate storage/processing site and telecom readiness | CP | Annual | Draft (hand-authored) | Draft | No |
| [MRC-100](master/MRC-100.md) | Verify TEMPEST/information-leakage countermeasures (SAP-specific) | PE | Annual | Draft (hand-authored) | Draft | No |
| [MRC-101](master/MRC-101.md) | Test fire detection/suppression and inspect water-damage risk | PE | Annual | Draft (hand-authored) | Draft | No |
| [MRC-102](master/MRC-102.md) | Review third-party/contractor personnel security compliance | PS | Annual | Draft (hand-authored) | Draft | No |
| [MRC-103](master/MRC-103.md) | Retain audit records offline per NARA schedule or 6–7 years (IRS analog) | AU | Multi-year / retention | Draft (hand-authored) | Draft | No |
| [MRC-104](master/MRC-104.md) | Prevent identifier reuse for ≥2 years | IA | Multi-year / retention | Draft (hand-authored) | Draft | No |
| [MRC-105](master/MRC-105.md) | Ensure every control assessed at least once per 3-year cycle | CA | Multi-year / retention | Draft (hand-authored) | Draft | No |
| [MRC-106](master/MRC-106.md) | Retain incident records 3 years after follow-up actions complete | IR | Multi-year / retention | Draft (hand-authored) | Draft | No |
| [MRC-107](master/MRC-107.md) | Retain visitor access records (1–5 years per source) | PE | Multi-year / retention | Draft (hand-authored) | Draft | No |
| [MRC-108](master/MRC-108.md) | Execute PII retention/disposal per records schedule | DM | Multi-year / retention | Draft (hand-authored) | Draft | No |
| [MRC-109](master/MRC-109.md) | Track and initiate personnel reinvestigations | PS | Periodic (DoD/IC cycle) | Draft (hand-authored) | Draft | No |
| [MRC-110](master/MRC-110.md) | Conduct Technical Surveillance Countermeasures Survey | RA | Periodic (facility policy) | Draft (hand-authored) | Draft | No |
| [MRC-111](master/MRC-111.md) | Verify user/service authenticator refresh against policy; report overdue rotations | IA | Quarterly | Pattern C | Stub | No |
| [MRC-112](master/MRC-112.md) | Review separation-of-duties matrix and conflicting privileged-role assignments | AC | Annual | Pattern B | Stub | No |
| [MRC-113](master/MRC-113.md) | Review cryptographic module authentication configuration; verify in-use cryptographic modules are FIPS-validated | IA | Annual | Pattern B | Stub | No |
| [MRC-114](master/MRC-114.md) | Review maintenance-personnel authorization list against current vendor contract staffing rosters | MA | Annual | Pattern B | Stub | No |
| [MRC-115](master/MRC-115.md) | Reconcile security training completion records against the current personnel roster; flag lapsed required training | AT | Monthly | Pattern F | Stub | No |
| [MRC-116](master/MRC-116.md) | Verify media sanitization/destruction performed per approved procedures at each disposal/reuse event; confirm the approved procedure matches the media's classification level | MP | Per-event, at end-of-life or reuse | Pattern G | Stub | No |
| [MRC-117](master/MRC-117.md) | Review the information security architecture against the actual network topology; reconcile the documented architecture with the current system configuration | PL | Annual, or upon major system change | Pattern B | Stub | No |
| [MRC-118](master/MRC-118.md) | Exercise information spillage response procedures | IR | Annual | Pattern D | Stub | No |
| [MRC-119](master/MRC-119.md) | Review internal system connections and system interconnection agreements; reconcile the authorized connections and interconnection agreements (ISAs/MOUs) against the current system configuration | CA | Annual | Pattern B | Stub | No |
| [MRC-120](master/MRC-120.md) | Review collaborative computing device and mobile code policies/configurations; reconcile the authorized device configurations and mobile-code usage restrictions against the current system configuration | SC | Annual | Pattern B | Stub | No |
| [MRC-121](master/MRC-121.md) | Verify audit logging is actively generating records on all critical systems; confirm log volume/heartbeat is consistent with baseline on all monitored systems (no silent logging outages) | AU | Daily (automated check) | Pattern A | Stub | No |
| [MRC-122](master/MRC-122.md) | Review/act on newly released security alerts, advisories, and directives (IAVA/IAVB notices, CERT bulletins, CISA KEV catalog additions); log each new item against its 21/30-day (DoD/FedRAMP) or 2-week (KEV/BOD 22-01) remediation clock with a remediation ticket opened; confirm security directives are implemented within established time frames or noncompliance is notified to the issuing organization | SI | Daily (per-event) | Pattern B | Stub | No |
| [MRC-123](master/MRC-123.md) | Review the prior day's physical equipment delivery/removal records; confirm no undocumented equipment movement | PE | Daily (per-event) | Pattern B | Stub | No |
| [MRC-124](master/MRC-124.md) | Review/verify the enterprise PKI certificate lifecycle: certificate expiry horizon, revocation status, and CRL/OCSP distribution-point availability; confirm trust stores contain only approved trust anchors and that no expired or revoked certificate remains in service | SC | Monthly | Pattern B | Stub | No |
| [MRC-125](master/MRC-125.md) | Review approved media-use restrictions and the approved media device list; reconcile the documented restrict/prohibit selections (media types, target systems, safeguards) against the endpoint media controls actually enforced (AC-6(1) endpoint implementation); flag any restriction not enforced and any media use outside the approved device list | MP | Annual | Pattern B | Stub | No |
| [MRC-126](master/MRC-126.md) | Spot-check the custody records of information-system transport events since the last review period: for every transport event outside a controlled area, confirm the release authorization and hand-off documentation are complete, that custody remained unbroken via explicit transport records tracking the item through the transportation system, that transport activities were restricted to authorized personnel, and that the PSO-approved procedures were followed for any destination the organization deems to be of significant risk | MP | Per-event (continuous operational cadence) | Pattern B | Stub | No |
| [MRC-127](master/MRC-127.md) | Audit a sample of controlled-maintenance tickets/work orders since the last review period: for each ticket confirm the maintenance start/end timeframes are documented, the MA-2(f) record content is complete (date and time of maintenance, individual performing it, escort if applicable, description of the maintenance type, and equipment removed or replaced with identification numbers), the maintenance activity was approved and tracked per MA-2(b) whether performed on site or remotely, and — where the maintenance touched system configuration — a corresponding CM-3 change ticket exists cross-referencing the maintenance event; flag any ticket closed outside its documented timeframe (MA-6 timeliness) and any configuration-affecting maintenance missing its CM-3 cross-reference | MA | Per-event (continuous operational cadence) | Pattern B | Stub | No |
| [MRC-128](master/MRC-128.md) | Review software usage and license compliance since the last review period: reconcile the enterprise installed-software picture against the organization's license agreements and copyright obligations — confirm that software and associated documentation are used in accordance with contract agreements and copyright laws (CM-10(a)), that software protected by quantity licenses is tracked to control copying and distribution (CM-10(b)), and that peer-to-peer file sharing technology is controlled and documented so that it is not used for the unauthorized distribution, display, performance, or reproduction of copyrighted work (CM-10(c)); flag any deployment outside licensed scope | CM | Annual | Pattern B | Stub | No |
| [MRC-129](master/MRC-129.md) | Review account lockout (unsuccessful logon attempt) threshold settings across the fleet: confirm that lockout thresholds, lockout observation windows, and lockout durations are configured consistently and meet the organization-defined values; flag any system where lockout settings are absent, weakened, or non-standard | AC | Quarterly | Pattern B | Stub | No |
| [MRC-130](master/MRC-130.md) | Sample audit records and review whether the required content elements are present — the identity of the actor/event source, the timestamp, the success/failure indication, and the object/resource affected, plus any additional elements the auditable-event list requires — comparing sampled records against the AU-2 auditable-event list and content requirements; flag records missing required elements | AU | Weekly | Pattern B | Stub | No |
| [MRC-131](master/MRC-131.md) | Review memory-protection settings (DEP/NX, heap/code-integrity mitigations, address-space-layout randomization) across the fleet: confirm that mitigations are enabled and consistently enforced; flag any system with mitigations disabled or weakened | SI | Quarterly | Pattern B | Stub | No |
| [MRC-132](master/MRC-132.md) | Review DNS/name-resolution security settings across authoritative-source and network-resolver infrastructure: for authoritative sources (SC-20), confirm internal/external DNS separation and protection of authoritative zones; for recursive/caching resolvers (SC-21), confirm resolver hardening and DNSSEC validation where applicable; for name-resolution architecture (SC-22), confirm prescribed provisioning and separation; flag resolver configurations permitting unauthorized zone transfers or exposing cache-poisoning risk | SC | Quarterly | Pattern B | Stub | No |

## Operational Tasking (84 cards)

One card per Operational Tasking Calendar task. Full index: [`ops/INDEX.md`](ops/INDEX.md).

| MRC | Task | System | Frequency | Pattern | Status | Script |
|---|---|---|---|---|---|---|
| [MRC-OPS-001](ops/MRC-OPS-001.md) | AD replication health check (repadmin /replsummary, /showrepl) | Active Directory / Domain Controllers | Daily | Pattern A | Guide | Yes |
| [MRC-OPS-002](ops/MRC-OPS-002.md) | DCDIAG full domain controller health check | Active Directory / Domain Controllers | Weekly | Pattern B | Guide | Yes |
| [MRC-OPS-003](ops/MRC-OPS-003.md) | DNS zone health and scavenging review | Active Directory / Domain Controllers | Weekly | Pattern B | Guide | Yes |
| [MRC-OPS-004](ops/MRC-OPS-004.md) | SYSVOL/DFSR replication health check | Active Directory / Domain Controllers | Weekly | Pattern A | Guide | Yes |
| [MRC-OPS-005](ops/MRC-OPS-005.md) | FSMO role holder verification | Active Directory / Domain Controllers | Monthly | Pattern B | Guide | Yes |
| [MRC-OPS-006](ops/MRC-OPS-006.md) | Domain/forest trust health check | Active Directory / Domain Controllers | Monthly | Pattern B | Guide | Yes |
| [MRC-OPS-007](ops/MRC-OPS-007.md) | Domain controller System State backup verification | Active Directory / Domain Controllers | Weekly | Pattern A | Guide | Yes |
| [MRC-OPS-008](ops/MRC-OPS-008.md) | Stale computer/user Active Directory object cleanup | Active Directory / Domain Controllers | Monthly | Pattern G | Guide | Yes |
| [MRC-OPS-009](ops/MRC-OPS-009.md) | Domain controller disk space and event log health check | Active Directory / Domain Controllers | Daily | Pattern A | Guide | Yes |
| [MRC-OPS-010](ops/MRC-OPS-010.md) | Netlogon/KDC/DNS Server service health check | Active Directory / Domain Controllers | Daily | Pattern A | Guide | Yes |
| [MRC-OPS-011](ops/MRC-OPS-011.md) | Group Policy Object replication and health check | Active Directory / Domain Controllers | Monthly | Pattern B | Guide | Yes |
| [MRC-OPS-012](ops/MRC-OPS-012.md) | Active Directory database (ntds.dit) size/health review | Active Directory / Domain Controllers | Quarterly | Pattern B | Guide | Yes |
| [MRC-OPS-013](ops/MRC-OPS-013.md) | Mailbox database health and whitespace review | Exchange Messaging | Weekly | Pattern B | Guide | Yes |
| [MRC-OPS-014](ops/MRC-OPS-014.md) | Database Availability Group (DAG) health and failover readiness check | Exchange Messaging | Daily | Pattern A | Guide | Yes |
| [MRC-OPS-015](ops/MRC-OPS-015.md) | Mail queue / transport health check (stuck-queue check) | Exchange Messaging | Daily | Pattern A | Guide | Yes |
| [MRC-OPS-016](ops/MRC-OPS-016.md) | Exchange/OWA/SMTP certificate expiration monitoring | Exchange Messaging | Monthly | Pattern B | Guide | Yes |
| [MRC-OPS-017](ops/MRC-OPS-017.md) | Exchange transaction log truncation and disk space check | Exchange Messaging | Daily | Pattern A | Guide | Yes |
| [MRC-OPS-018](ops/MRC-OPS-018.md) | Client access (OWA/ActiveSync) availability check | Exchange Messaging | Daily | Pattern A | Guide | Yes |
| [MRC-OPS-019](ops/MRC-OPS-019.md) | Exchange connector and transport rule health review | Exchange Messaging | Monthly | Pattern B | Guide | Yes |
| [MRC-OPS-020](ops/MRC-OPS-020.md) | Message tracking log review (mail-flow troubleshooting) | Exchange Messaging | Weekly | Pattern B | Guide | Yes |
| [MRC-OPS-021](ops/MRC-OPS-021.md) | Exchange application-aware backup verification | Exchange Messaging | Weekly | Pattern A | Guide | Yes |
| [MRC-OPS-022](ops/MRC-OPS-022.md) | Trellix/McAfee ePO agent heartbeat and endpoint coverage check | Security Tooling (Operational Health) | Weekly | Pattern A | Guide | N/A |
| [MRC-OPS-023](ops/MRC-OPS-023.md) | Splunk forwarder health, index health, and license usage check | Security Tooling (Operational Health) | Weekly | Pattern A | Guide | Yes |
| [MRC-OPS-024](ops/MRC-OPS-024.md) | Nessus scanner engine and plugin feed health check | Security Tooling (Operational Health) | Weekly | Pattern C | Guide | Yes |
| [MRC-OPS-025](ops/MRC-OPS-025.md) | AD CS Certificate Authority health and enterprise certificate-expiration monitoring | Windows Server (General) | Monthly | Pattern B | Guide | Yes |
| [MRC-OPS-026](ops/MRC-OPS-026.md) | Scheduled task/job success monitoring | Windows Server (General) | Weekly | Pattern B | Guide | Yes |
| [MRC-OPS-027](ops/MRC-OPS-027.md) | Service account password expiration tracking | Windows Server (General) | Monthly | Pattern B | Guide | Yes |
| [MRC-OPS-028](ops/MRC-OPS-028.md) | Hardware/RAID/disk health and out-of-band management check | Windows Server (General) | Weekly | Pattern A | Guide | N/A |
| [MRC-OPS-029](ops/MRC-OPS-029.md) | Functional patching beyond security patches (feature/driver updates) | Windows Server (General) | Monthly | Pattern C | Guide | Yes |
| [MRC-OPS-030](ops/MRC-OPS-030.md) | Windows Server / Exchange licensing and CAL compliance review | Windows Server (General) | Quarterly | Pattern B | Guide | N/A |
| [MRC-OPS-031](ops/MRC-OPS-031.md) | File/print server share health and disk capacity check | Windows Server (General) | Weekly | Pattern A | Guide | Yes |
| [MRC-OPS-032](ops/MRC-OPS-032.md) | DHCP scope utilization and lease health check | Windows Server (General) | Weekly | Pattern B | Guide | Yes |
| [MRC-OPS-033](ops/MRC-OPS-033.md) | Server uptime and patch-reboot compliance tracking | Windows Server (General) | Weekly | Pattern A | Guide | Yes |
| [MRC-OPS-034](ops/MRC-OPS-034.md) | Core Windows service health check across servers | Windows Server (General) | Daily | Pattern A | Guide | Yes |
| [MRC-OPS-035](ops/MRC-OPS-035.md) | Enterprise backup job success and catalog/retention verification | Windows Server (General) | Weekly | Pattern B | Guide | Yes |
| [MRC-OPS-036](ops/MRC-OPS-036.md) | WSUS / update-infrastructure health check (sync, capacity, stale clients) | Windows Server (General) | Weekly | Pattern B | Guide | Yes |
| [MRC-OPS-037](ops/MRC-OPS-037.md) | Trellix ePO fleet-wide DAT/OTP currency review | Security Tooling (Operational Health) | Weekly | Pattern B | Guide | N/A |
| [MRC-OPS-038](ops/MRC-OPS-038.md) | Splunk detection efficacy review (search health, correlation audits) | Security Tooling (Operational Health) | Weekly | Pattern B | Guide | Yes |
| [MRC-OPS-039](ops/MRC-OPS-039.md) | Nessus credentialed-scan success-rate review | Security Tooling (Operational Health) | Monthly | Pattern B | Guide | Yes |
| [MRC-OPS-040](ops/MRC-OPS-040.md) | BitLocker / encryption-at-rest fleet sweep | Windows Server (General) | Monthly | Pattern A | Guide | Yes |
| [MRC-OPS-041](ops/MRC-OPS-041.md) | Host firewall profile enforcement sweep | Windows Server (General) | Quarterly | Pattern A | Guide | Yes |
| [MRC-OPS-042](ops/MRC-OPS-042.md) | AppLocker policy health and exception review | Windows Server (General) | Monthly | Pattern B | Guide | Yes |
| [MRC-OPS-043](ops/MRC-OPS-043.md) | NPS/RADIUS network-access health check | Windows Server (General) | Monthly | Pattern A | Guide | Yes |
| [MRC-OPS-044](ops/MRC-OPS-044.md) | Audit-policy and audit-generation verification sweep | Windows Server (General) | Monthly | Pattern A | Guide | Yes |
| [MRC-OPS-045](ops/MRC-OPS-045.md) | Enterprise certificate inventory and expiry discovery | Windows Server (General) | Monthly | Pattern B | Guide | Yes |
| [MRC-OPS-046](ops/MRC-OPS-046.md) | VSS writer and backup-prerequisite stability sweep | Windows Server (General) | Weekly | Pattern A | Guide | Yes |
| [MRC-OPS-047](ops/MRC-OPS-047.md) | Server DNS client configuration audit | Windows Server (General) | Monthly | Pattern A | Guide | Yes |
| [MRC-OPS-048](ops/MRC-OPS-048.md) | Local administrator group membership and hidden-account sweep | Windows Server (General) | Monthly | Pattern A | Guide | Yes |
| [MRC-OPS-049](ops/MRC-OPS-049.md) | Scheduled-task and autostart persistence audit | Windows Server (General) | Monthly | Pattern B | Guide | Yes |
| [MRC-OPS-050](ops/MRC-OPS-050.md) | SMB/RDP host-hardening configuration sweep | Windows Server (General) | Quarterly | Pattern A | Guide | Yes |
| [MRC-OPS-051](ops/MRC-OPS-051.md) | Windows role/feature inventory drift review | Windows Server (General) | Quarterly | Pattern A | Guide | Yes |
| [MRC-OPS-052](ops/MRC-OPS-052.md) | Antivirus exclusion audit | Security Tooling (Operational Health) | Monthly | Pattern B | Guide | Yes |
| [MRC-OPS-053](ops/MRC-OPS-053.md) | Silent log-source detection (Splunk side) | Security Tooling (Operational Health) | Weekly | Pattern A | Guide | Yes |
| [MRC-OPS-054](ops/MRC-OPS-054.md) | Exchange update (HU/CU) compliance and post-update health check | Exchange Messaging | Monthly | Pattern A | Guide | Yes |
| [MRC-OPS-055](ops/MRC-OPS-055.md) | AD Sites and Services / subnet definition review | Active Directory / Domain Controllers | Quarterly | Pattern B | Guide | Yes |
| [MRC-OPS-056](ops/MRC-OPS-056.md) | SYSVOL script-folder content audit | Active Directory / Domain Controllers | Monthly | Pattern B | Guide | Yes |
| [MRC-OPS-057](ops/MRC-OPS-057.md) | Dormant-account detection sweep | Active Directory / Domain Controllers | Monthly | Pattern B | Guide | Yes |
| [MRC-OPS-058](ops/MRC-OPS-058.md) | Domain privileged-group membership sweep | Active Directory / Domain Controllers | Quarterly | Pattern B | Guide | Yes |
| [MRC-OPS-059](ops/MRC-OPS-059.md) | Built-in/administrator account hygiene check | Active Directory / Domain Controllers | Monthly | Pattern B | Guide | Yes |
| [MRC-OPS-060](ops/MRC-OPS-060.md) | Joiner/mover/leaver SLA audit | Active Directory / Domain Controllers | Monthly | Pattern B | Guide | Yes |
| [MRC-OPS-061](ops/MRC-OPS-061.md) | Local security-policy baseline comparison | Windows Server (General) | Quarterly | Pattern B | Guide | Yes |
| [MRC-OPS-062](ops/MRC-OPS-062.md) | Credential-protection state sweep (Credential Guard/VBS/LSASS PPL) | Windows Server (General) | Quarterly | Pattern A | Guide | Yes |
| [MRC-OPS-063](ops/MRC-OPS-063.md) | PowerShell/WinRM logging and security configuration check | Windows Server (General) | Monthly | Pattern A | Guide | Yes |
| [MRC-OPS-064](ops/MRC-OPS-064.md) | LAPS deployment/state review | Active Directory / Domain Controllers | Monthly | Pattern B | Guide | Yes |
| [MRC-OPS-065](ops/MRC-OPS-065.md) | Time-synchronization health check (PDCe + members) | Active Directory / Domain Controllers | Weekly | Pattern A | Guide | Yes |
| [MRC-OPS-066](ops/MRC-OPS-066.md) | Fleet disk-capacity trend/projection review | Windows Server (General) | Monthly | Pattern A | Guide | Yes |
| [MRC-OPS-067](ops/MRC-OPS-067.md) | Storage path/multipath (MPIO) health check | Windows Server (General) | Monthly | Pattern A | Guide | Yes |
| [MRC-OPS-068](ops/MRC-OPS-068.md) | Virtualization guest hygiene check (Integration Services, orphaned snapshots) | Windows Server (General) | Monthly | Pattern B | Guide | Yes |
| [MRC-OPS-069](ops/MRC-OPS-069.md) | Performance baseline/trend review (PerfMon) | Windows Server (General) | Monthly | Pattern B | Guide | Yes |
| [MRC-OPS-070](ops/MRC-OPS-070.md) | Server inventory reconciliation sweep | Windows Server (General) | Monthly | Pattern B | Guide | Yes |
| [MRC-OPS-071](ops/MRC-OPS-071.md) | Decommission completeness audit | Windows Server (General) | Quarterly | Pattern B | Guide | Yes |
| [MRC-OPS-072](ops/MRC-OPS-072.md) | Host BIOS/driver/firmware currency review | Windows Server (General) | Quarterly | Pattern B | Guide | Yes |
| [MRC-OPS-073](ops/MRC-OPS-073.md) | Print-spooler hardening and hygiene check | Windows Server (General) | Quarterly | Pattern B | Guide | Yes |
| [MRC-OPS-074](ops/MRC-OPS-074.md) | Shadow-copy/Previous-Versions state check on file shares | Windows Server (General) | Monthly | Pattern A | Guide | Yes |
| [MRC-OPS-075](ops/MRC-OPS-075.md) | File-server DFSR replication health check | Windows Server (General) | Monthly | Pattern A | Guide | Yes |
| [MRC-OPS-076](ops/MRC-OPS-076.md) | DNS zone-transfer and notification security review | Active Directory / Domain Controllers | Quarterly | Pattern B | Guide | Yes |
| [MRC-OPS-077](ops/MRC-OPS-077.md) | DNS conditional-forwarder/trust-point/root-hints audit | Active Directory / Domain Controllers | Quarterly | Pattern B | Guide | Yes |
| [MRC-OPS-078](ops/MRC-OPS-078.md) | Immutable/offsite backup-copy verification | Windows Server (General) | Monthly | Pattern B | Guide | N/A |
| [MRC-OPS-079](ops/MRC-OPS-079.md) | Recovery-media currency check | Windows Server (General) | Quarterly | Pattern B | Guide | N/A |
| [MRC-OPS-080](ops/MRC-OPS-080.md) | DR/restore-drill evidence review | Windows Server (General) | Semi-annual | Pattern B | Guide | N/A |
| [MRC-OPS-081](ops/MRC-OPS-081.md) | Log-forwarding pipeline health check | Security Tooling (Operational Health) | Weekly | Pattern A | Guide | Yes |
| [MRC-OPS-082](ops/MRC-OPS-082.md) | Sysmon/EDR sensor state sweep | Security Tooling (Operational Health) | Monthly | Pattern A | Guide | Yes |
| [MRC-OPS-083](ops/MRC-OPS-083.md) | Unexpected-reboot/crash-dump trend review | Windows Server (General) | Monthly | Pattern B | Guide | Yes |
| [MRC-OPS-084](ops/MRC-OPS-084.md) | ActiveSync/mobile-device policy compliance review | Exchange Messaging | Monthly | Pattern B | Guide | Yes |

## Network Infrastructure Tasking (16 cards)

One card per Network Infrastructure Tasking Calendar task. Full index: [`network-infra/INDEX.md`](network-infra/INDEX.md).

| MRC | Task | System | Frequency | Pattern | Status | Script |
|---|---|---|---|---|---|---|
| [MRC-NET-001](network-infra/MRC-NET-001.md) | Core switch/router interface error-rate and utilization review | Network Infrastructure (Switches/Routers) | Daily | Pattern A | Draft (grounded — Approach A) | No |
| [MRC-NET-002](network-infra/MRC-NET-002.md) | Switch configuration backup verification | Network Infrastructure (Switches/Routers) | Weekly | Pattern B | Draft (grounded — Approach A) | No |
| [MRC-NET-003](network-infra/MRC-NET-003.md) | Router configuration backup verification | Network Infrastructure (Switches/Routers) | Weekly | Pattern B | Stub | No |
| [MRC-NET-004](network-infra/MRC-NET-004.md) | Firewall configuration and rule-set backup verification | Network Infrastructure (Firewalls) | Weekly | Pattern B | Stub | No |
| [MRC-NET-005](network-infra/MRC-NET-005.md) | Switch firmware/OS version currency review | Network Infrastructure (Switches/Routers) | Monthly | Pattern B | Stub | No |
| [MRC-NET-006](network-infra/MRC-NET-006.md) | Router firmware/OS version currency review | Network Infrastructure (Switches/Routers) | Monthly | Pattern B | Stub | No |
| [MRC-NET-007](network-infra/MRC-NET-007.md) | Firewall firmware/OS version currency review | Network Infrastructure (Firewalls) | Monthly | Pattern B | Stub | No |
| [MRC-NET-008](network-infra/MRC-NET-008.md) | Core switch/router redundant pair (HA) failover readiness check | Network Infrastructure (Switches/Routers) | Monthly | Pattern D | Stub | No |
| [MRC-NET-009](network-infra/MRC-NET-009.md) | Firewall HA pair/cluster failover readiness check | Network Infrastructure (Firewalls) | Monthly | Pattern D | Stub | No |
| [MRC-NET-010](network-infra/MRC-NET-010.md) | Network device out-of-band (OOB) management access health check | Network Infrastructure (General) | Daily | Pattern A | Stub | No |
| [MRC-NET-011](network-infra/MRC-NET-011.md) | Network device AAA (TACACS+/RADIUS) authentication health check | Network Infrastructure (General) | Monthly | Pattern A | Stub | No |
| [MRC-NET-012](network-infra/MRC-NET-012.md) | Network device SNMP/syslog health check | Network Infrastructure (General) | Weekly | Pattern A | Stub | No |
| [MRC-NET-013](network-infra/MRC-NET-013.md) | Spanning-tree/loop-prevention health review | Network Infrastructure (Switches/Routers) | Monthly | Pattern B | Stub | No |
| [MRC-NET-014](network-infra/MRC-NET-014.md) | Network device SSH host-key and management-certificate currency check | Network Infrastructure (General) | Quarterly | Pattern B | Stub | No |
| [MRC-NET-015](network-infra/MRC-NET-015.md) | Core network hardware health check (fans, power supplies, temperature) | Network Infrastructure (General) | Weekly | Pattern A | Stub | No |
| [MRC-NET-016](network-infra/MRC-NET-016.md) | VLAN/trunk configuration consistency audit | Network Infrastructure (Switches/Routers) | Quarterly | Pattern B | Stub | No |

