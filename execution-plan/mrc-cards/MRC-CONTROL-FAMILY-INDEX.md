# MRC Control-Family Index — all 232 cards

> Generated cross-reference of every MRC and its associated JSIG control family. Master rows (MRC-001…132) are sourced from [`tools/data/role_task_index.json`](../tools/data/role_task_index.json) (the authoritative calendar mapping: family + cited control ID(s) + frequency). Ops (MRC-OPS-001…084) and network (MRC-NET-001…016) rows are parsed from the cards themselves: per AGENTS.md these are **operational / functional-health tasks with no formal JSIG control requirement** — the "Operationally supports" column lists only the nearby control(s) each card's §2 names as operationally supported (informational only, **not** a control obligation). Hand-maintained companion to [`README.md`](README.md) and the per-family `INDEX.md` files. Regenerate with `execution-plan/tools/build_mrc_control_table.py`.

**Totals:** 132 master + 84 ops + 16 network = 232 cards. All 84 ops and 16 network cards are operational (no formal JSIG control); 48 ops cards name a nearby control they operationally support.

## Master MRCs by control family (summary)

| Family | Cards | MRC IDs |
|---|---:|---|
| AC | 10 | MRC-005, MRC-018, MRC-046, MRC-047, MRC-054, MRC-055, MRC-056, MRC-067, MRC-112, MRC-129 |
| AR | 3 | MRC-015, MRC-040, MRC-093 |
| AT | 4 | MRC-053, MRC-079, MRC-080, MRC-115 |
| AU | 8 | MRC-006, MRC-021, MRC-022, MRC-059, MRC-084, MRC-103, MRC-121, MRC-130 |
| CA | 6 | MRC-025, MRC-026, MRC-074, MRC-075, MRC-105, MRC-119 |
| CM | 11 | MRC-001, MRC-034, MRC-035, MRC-048, MRC-049, MRC-058, MRC-069, MRC-070, MRC-085, MRC-097, MRC-128 |
| CP | 7 | MRC-024, MRC-030, MRC-072, MRC-073, MRC-082, MRC-098, MRC-099 |
| DI | 1 | MRC-063 |
| DM | 2 | MRC-094, MRC-108 |
| IA | 5 | MRC-010, MRC-057, MRC-104, MRC-111, MRC-113 |
| IP | 1 | MRC-064 |
| IR | 7 | MRC-014, MRC-017, MRC-068, MRC-081, MRC-083, MRC-106, MRC-118 |
| MA | 4 | MRC-038, MRC-076, MRC-114, MRC-127 |
| MP | 6 | MRC-039, MRC-060, MRC-061, MRC-116, MRC-125, MRC-126 |
| PE | 10 | MRC-012, MRC-031, MRC-032, MRC-033, MRC-062, MRC-086, MRC-100, MRC-101, MRC-107, MRC-123 |
| PL | 3 | MRC-087, MRC-088, MRC-117 |
| PM | 3 | MRC-036, MRC-037, MRC-045 |
| PS | 6 | MRC-019, MRC-020, MRC-078, MRC-092, MRC-102, MRC-109 |
| RA | 5 | MRC-027, MRC-028, MRC-077, MRC-091, MRC-110 |
| SA | 2 | MRC-050, MRC-089 |
| SC | 11 | MRC-007, MRC-008, MRC-009, MRC-011, MRC-051, MRC-052, MRC-065, MRC-090, MRC-120, MRC-124, MRC-132 |
| SE | 2 | MRC-013, MRC-041 |
| SI | 12 | MRC-002, MRC-003, MRC-004, MRC-016, MRC-023, MRC-029, MRC-042, MRC-043, MRC-044, MRC-066, MRC-122, MRC-131 |
| TR | 1 | MRC-095 |
| UL | 1 | MRC-096 |
| All 26 | 1 | MRC-071 |

## Master MRC detail (MRC-001…132)

| MRC | Title | Family | Control ID(s) | Frequency |
|---|---|---|---|---|
| MRC-001 | Maintain asset/software inventory (automated) | CM | CM-8, CM-11 | Continuous |
| MRC-002 | Monitor system communications/security dashboards | SI | SI-4 | Continuous |
| MRC-003 | Real-time malware scanning of externally sourced files | SI | SI-3 | Continuous |
| MRC-004 | Maintain IAVM directive compliance | SI | SI-2, RA-5, CA-5 | Continuous |
| MRC-005 | Enforce access control/session/least-privilege mechanisms | AC | AC-3, AC-6, AC-11, AC-12 | Continuous |
| MRC-006 | Monitor audit storage capacity and processing-failure alerts | AU | AU-4, AU-5 | Continuous |
| MRC-007 | Enforce boundary protection (firewalls/guards) | SC | SC-7 | Continuous |
| MRC-008 | Enforce encryption at rest (non-tailorable) | SC | SC-28 | Continuous |
| MRC-009 | Enforce transmission confidentiality/integrity | SC | SC-8 | Continuous |
| MRC-010 | Enforce reauthentication/session timeout | IA | IA-11 | Continuous |
| MRC-011 | Monitor denial-of-service protections/session authenticity | SC | SC-5, SC-23 | Continuous |
| MRC-012 | Monitor temperature/humidity environmental controls | PE | PE-14 | Continuous |
| MRC-013 | Operate privacy incident response capability | SE | SE-2 | Continuous |
| MRC-014 | Handle and monitor for security incidents (24/7) | IR | IR-4, IR-5 | Continuous |
| MRC-015 | Maintain accounting-of-disclosures log | AR | AR-8 | Continuous |
| MRC-016 | Check/update malware-tool signatures | SI | SI-3 | Daily |
| MRC-017 | Provide incident status updates during active incident | IR | IR-6 | Daily (per-event) |
| MRC-018 | Notify account manager on termination/transfer/need-to-know change (8–24 hr window) | AC | AC-2 | Daily (per-event) |
| MRC-019 | Process termination access-revocation actions (≤24 hr) | PS | PS-4 | Daily (per-event) |
| MRC-020 | Process transfer access-reassessment actions (≤24 hr) | PS | PS-5 | Daily (per-event) |
| MRC-021 | Verify system clock/time-stamp synchronization | AU | AU-8 | Daily (automated check) |
| MRC-022 | Review and analyze system audit records | AU | AU-6 | Weekly |
| MRC-023 | Run periodic malicious-code (antivirus) scans | SI | SI-3 | Weekly |
| MRC-024 | Perform incremental backups (daily-incremental/weekly-full pattern) | CP | CP-9 | Weekly |
| MRC-025 | Update Plan of Action and Milestones (POA&M) | CA | CA-5 | Monthly |
| MRC-026 | Assemble ConMon deliverable package | CA | CA-7, CA-5, CM-8, RA-5 | Monthly |
| MRC-027 | Perform vulnerability scanning | RA | RA-5 | Monthly |
| MRC-028 | Update scanner vulnerability signatures | RA | RA-5(2) | Monthly |
| MRC-029 | Check/report flaw-remediation (patch) status | SI | SI-2(2) | Monthly |
| MRC-030 | Test backup integrity/restoration | CP | CP-9(1) | Monthly |
| MRC-031 | Review physical access logs | PE | PE-6 | Monthly |
| MRC-032 | Review visitor access records | PE | PE-8 | Monthly |
| MRC-033 | Review Authorized Access List for restricted/SAPF areas | PE | PE-2, PE-3 | Monthly |
| MRC-034 | Convene Configuration Control Board (when changes proposed) | CM | CM-3 | Monthly |
| MRC-035 | Update system component inventory (manual/verification pass) | CM | CM-8 | Monthly |
| MRC-036 | Maintain organization-level POA&M rollup | PM | PM-4 | Monthly |
| MRC-037 | Maintain organization-wide information system inventory | PM | PM-5 | Monthly |
| MRC-038 | Monitor nonlocal maintenance session records | MA | MA-4, CA-7 | Monthly |
| MRC-039 | Verify media storage physical/environmental controls | MP | MP-4 | Monthly |
| MRC-040 | Monitor/audit privacy control compliance | AR | AR-4 | Monthly |
| MRC-041 | Update PII/system-holdings inventory | SE | SE-1 | Monthly |
| MRC-042 | Verify security function operation (self-tests) | SI | SI-6 | Monthly |
| MRC-043 | Verify software/firmware/information integrity | SI | SI-7 | Monthly |
| MRC-044 | Install security-relevant software/firmware updates | SI | SI-2 | Monthly/30 days |
| MRC-045 | Report information security performance measures | PM | PM-6 | Monthly/quarterly |
| MRC-046 | Review privileged account list and entitlements | AC | AC-2 | Quarterly |
| MRC-047 | Reassess least-privilege/privileged-function assignments | AC | AC-6, AC-6(1) | Quarterly |
| MRC-048 | Review authorized software list | CM | CM-7(5) | Quarterly |
| MRC-049 | Reassess/reevaluate privileged access tied to change | CM | CM-5(5) | Quarterly |
| MRC-050 | Review unsupported system components (EOL/EOS) | SA | SA-22 (non-tailorable) | Quarterly |
| MRC-051 | Verify encryption-at-rest compliance | SC | SC-28 (non-tailorable) | Quarterly |
| MRC-052 | Verify transmission encryption compliance | SC | SC-8 | Quarterly |
| MRC-053 | Distribute quarterly security/privacy awareness reminders | AT | AT-2 (supplemental) | Quarterly |
| MRC-054 | Review remote access and wireless access authorization lists | AC | AC-17, AC-18 | Quarterly |
| MRC-055 | Review publicly accessible content | AC | AC-22 | Quarterly |
| MRC-056 | Review access-enforcement/flow-enforcement rule sets | AC | AC-3, AC-4 | Quarterly |
| MRC-057 | Verify device identification/authentication configuration | IA | IA-3 | Quarterly |
| MRC-058 | Verify configuration settings against baseline/STIG | CM | CM-6 | Quarterly |
| MRC-059 | Review protection of audit tools/information | AU | AU-9 | Quarterly |
| MRC-060 | Review media access authorization list | MP | MP-2 | Quarterly |
| MRC-061 | Verify media marking compliance | MP | MP-3 | Quarterly |
| MRC-062 | Review transmission medium/output device access controls | PE | PE-4, PE-5 | Quarterly |
| MRC-063 | Review data quality of PII holdings | DI | DI-1 | Quarterly |
| MRC-064 | Track and report privacy complaint trends | IP | IP-4 | Quarterly |
| MRC-065 | Review boundary-protection rule set | SC | SC-7 | Quarterly |
| MRC-066 | Review spam protection mechanism effectiveness | SI | SI-8 | Quarterly |
| MRC-067 | Review non-privileged/user account list | AC | AC-2 | Semi-annual |
| MRC-068 | Test/exercise incident response capability (SAP default) | IR | IR-3 | Semi-annual |
| MRC-069 | Review inventory records for computers/removable media (IRS-analog practice) | CM | CM-8 (supplemental) | Semi-annual |
| MRC-070 | Review/update baseline configuration | CM | CM-2 | Annual |
| MRC-071 | Review/update all family policies and procedures (-1 controls) | All 26 | AC-1, AT-1, AU-1, CA-1, CM-1, CP-1, IA-1, IR-1, MA-1, MP-1, PE-1, PL-1, PS-1, RA-1, SA-1, SC-1, SI-1 | Annual |
| MRC-072 | Review/update contingency plan | CP | CP-2 | Annual |
| MRC-073 | Test/exercise contingency plan | CP | CP-4 | Annual |
| MRC-074 | Perform independent security control assessment | CA | CA-2 | Annual |
| MRC-075 | Perform penetration testing | CA | CA-8 | Annual |
| MRC-076 | Review approved maintenance tools | MA | MA-3 | Annual |
| MRC-077 | Update/reassess organizational risk assessment | RA | RA-3 | Annual |
| MRC-078 | Review/re-sign personnel access agreements | PS | PS-6 | Annual |
| MRC-079 | Deliver annual security awareness refresher training | AT | AT-2 | Annual |
| MRC-080 | Deliver role-based training refresher | AT | AT-3 | Annual |
| MRC-081 | Deliver incident response training refresher | IR | IR-2 | Annual |
| MRC-082 | Deliver contingency training refresher | CP | CP-3 | Annual |
| MRC-083 | Review/update incident response plan | IR | IR-8 | Annual |
| MRC-084 | Review/update auditable events list | AU | AU-2 | Annual |
| MRC-085 | Review unnecessary functions/ports/protocols/services | CM | CM-7(1) | Annual |
| MRC-086 | Inventory physical access devices; change combinations/keys | PE | PE-3 | Annual |
| MRC-087 | Review/update System Security Plan (SSP) | PL | PL-2 | Annual |
| MRC-088 | Review Rules of Behavior acknowledgment | PL | PL-4 | Annual |
| MRC-089 | Review external system service provider compliance | SA | SA-9 | Annual |
| MRC-090 | Rotate/manage cryptographic keys | SC | SC-12, SC-13 | Annual |
| MRC-091 | Review security categorization | RA | RA-2 | Annual |
| MRC-092 | Review position risk designations | PS | PS-2 | Annual |
| MRC-093 | Update Privacy Impact Assessment | AR | AR-2 | Annual |
| MRC-094 | Review PII minimization opportunities in holdings | DM | DM-1 | Annual |
| MRC-095 | Review/update privacy notices, SORNs, and Privacy Act statements | TR | TR-1, TR-2 | Annual |
| MRC-096 | Review internal-use and third-party info-sharing compliance | UL | UL-1, UL-2 | Annual |
| MRC-097 | Review Configuration Management Plan | CM | CM-9 | Annual |
| MRC-098 | Test information system recovery/reconstitution procedures | CP | CP-10 | Annual |
| MRC-099 | Verify alternate storage/processing site and telecom readiness | CP | CP-6, CP-7, CP-8 | Annual |
| MRC-100 | Verify TEMPEST/information-leakage countermeasures (SAP-specific) | PE | PE-19 | Annual |
| MRC-101 | Test fire detection/suppression and inspect water-damage risk | PE | PE-13, PE-15 | Annual |
| MRC-102 | Review third-party/contractor personnel security compliance | PS | PS-7 | Annual |
| MRC-103 | Retain audit records offline per NARA schedule or 6–7 years (IRS analog) | AU | AU-11 | Multi-year / retention |
| MRC-104 | Prevent identifier reuse for ≥2 years | IA | IA-4 | Multi-year / retention |
| MRC-105 | Ensure every control assessed at least once per 3-year cycle | CA | CA-2 | Multi-year / retention |
| MRC-106 | Retain incident records 3 years after follow-up actions complete | IR | IR/AU retention | Multi-year / retention |
| MRC-107 | Retain visitor access records (1–5 years per source) | PE | PE-8 | Multi-year / retention |
| MRC-108 | Execute PII retention/disposal per records schedule | DM | DM-2 | Multi-year / retention |
| MRC-109 | Track and initiate personnel reinvestigations | PS | PS-3 | Periodic (DoD/IC cycle) |
| MRC-110 | Conduct Technical Surveillance Countermeasures Survey | RA | RA-6 | Periodic (facility policy) |
| MRC-111 | Verify user/service authenticator refresh against policy; report overdue rotations | IA | IA-5 | Quarterly |
| MRC-112 | Review separation-of-duties matrix and conflicting privileged-role assignments | AC | AC-5 | Annual |
| MRC-113 | Review cryptographic module authentication configuration; verify in-use cryptographic modules are FIPS-validated | IA | IA-7 | Annual |
| MRC-114 | Review maintenance-personnel authorization list against current vendor contract staffing rosters | MA | MA-5 | Annual |
| MRC-115 | Reconcile security training completion records against the current personnel roster; flag lapsed required training | AT | AT-4 | Monthly |
| MRC-116 | Verify media sanitization/destruction performed per approved procedures at each disposal/reuse event; confirm the approved procedure matches the media's classification level | MP | MP-6 | Per-event, at end-of-life or reuse |
| MRC-117 | Review the information security architecture against the actual network topology; reconcile the documented architecture with the current system configuration | PL | PL-8 | Annual, or upon major system change |
| MRC-118 | Exercise information spillage response procedures | IR | IR-9 | Annual |
| MRC-119 | Review internal system connections and system interconnection agreements; reconcile the authorized connections and interconnection agreements (ISAs/MOUs) against the current system configuration | CA | CA-9, CA-3 | Annual |
| MRC-120 | Review collaborative computing device and mobile code policies/configurations; reconcile the authorized device configurations and mobile-code usage restrictions against the current system configuration | SC | SC-15, SC-18 | Annual |
| MRC-121 | Verify audit logging is actively generating records on all critical systems; confirm log volume/heartbeat is consistent with baseline on all monitored systems (no silent logging outages) | AU | AU-12 | Daily (automated check) |
| MRC-122 | Review/act on newly released security alerts, advisories, and directives (IAVA/IAVB notices, CERT bulletins, CISA KEV catalog additions); log each new item against its 21/30-day (DoD/FedRAMP) or 2-week (KEV/BOD 22-01) remediation clock with a remediation ticket opened; confirm security directives are implemented within established time frames or noncompliance is notified to the issuing organization | SI | SI-5 | Daily (per-event) |
| MRC-123 | Review the prior day's physical equipment delivery/removal records (components entering or exiting the facility) and confirm no delivery or removal event remains undocumented or without a matching authorization record; reconcile each movement against the authorization log and document or resolve any undocumented movement same-day | PE | PE-16 | Daily (per-event) |
| MRC-124 | Review/verify the enterprise PKI certificate lifecycle: certificate expiry horizon, revocation status, and CRL/OCSP distribution-point availability; confirm trust stores contain only approved trust anchors and that no expired or revoked certificate remains in service | SC | SC-17 | Monthly |
| MRC-125 | Review approved media-use restrictions and the approved media device list; reconcile the documented restrict/prohibit selections (media types, target systems, safeguards) against the endpoint media controls actually enforced (AC-6(1) endpoint implementation); flag any restriction not enforced and any media use outside the approved device list | MP | MP-7 | Annual |
| MRC-126 | Spot-check the custody records of information-system transport events since the last review period: for every transport event outside a controlled area, confirm the release authorization and hand-off documentation are complete, that custody remained unbroken via explicit transport records tracking the item through the transportation system, that transport activities were restricted to authorized personnel, and that the PSO-approved procedures were followed for any destination the organization deems to be of significant risk | MP | MP-5 | Per-event (continuous operational cadence) |
| MRC-127 | Audit a sample of controlled-maintenance tickets/work orders since the last review period: for each ticket confirm the maintenance start/end timeframes are documented, the MA-2(f) record content is complete (date and time of maintenance, individual performing it, escort if applicable, description of the maintenance type, and equipment removed or replaced with identification numbers), the maintenance activity was approved and tracked per MA-2(b) whether performed on site or remotely, and — where the maintenance touched system configuration — a corresponding CM-3 change ticket exists cross-referencing the maintenance event; flag any ticket closed outside its documented timeframe (MA-6 timeliness) and any configuration-affecting maintenance missing its CM-3 cross-reference | MA | MA-2, MA-6 | Per-event (continuous operational cadence) |
| MRC-128 | Review software usage and license compliance since the last review period: reconcile the enterprise installed-software picture against the organization's license agreements and copyright obligations — confirm that software and associated documentation are used in accordance with contract agreements and copyright laws (CM-10(a)), that software protected by quantity licenses is tracked to control copying and distribution (CM-10(b)), and that peer-to-peer file sharing technology is controlled and documented so that it is not used for the unauthorized distribution, display, performance, or reproduction of copyrighted work (CM-10(c)); flag any deployment outside licensed scope | CM | CM-10 | Annual |
| MRC-129 | Review account lockout (unsuccessful logon attempt) threshold settings across the fleet: confirm that lockout thresholds, lockout observation windows, and lockout durations are configured consistently and meet the organization-defined values; flag any system where lockout settings are absent, weakened, or non-standard | AC | AC-7 | Quarterly |
| MRC-130 | Sample audit records and review whether the required content elements are present — the identity of the actor/event source, the timestamp, the success/failure indication, and the object/resource affected, plus any additional elements the auditable-event list requires — comparing sampled records against the AU-2 auditable-event list and content requirements; flag records missing required elements | AU | AU-3 | Weekly |
| MRC-131 | Review memory-protection settings (DEP/NX, heap/code-integrity mitigations, address-space-layout randomization) across the fleet: confirm that mitigations are enabled and consistently enforced; flag any system with mitigations disabled or weakened | SI | SI-16 | Quarterly |
| MRC-132 | Review DNS/name-resolution security settings across authoritative-source and network-resolver infrastructure: for authoritative sources (SC-20), confirm internal/external DNS separation and protection of authoritative zones; for recursive/caching resolvers (SC-21), confirm resolver hardening and DNSSEC validation where applicable; for name-resolution architecture (SC-22), confirm prescribed provisioning and separation; flag resolver configurations permitting unauthorized zone transfers or exposing cache-poisoning risk | SC | SC-20, SC-21, SC-22 | Quarterly |

## Ops MRC detail (MRC-OPS-001…084) — operational, no formal JSIG control

| MRC | Title | Frequency | Operationally supports |
|---|---|---|---|
| MRC-OPS-001 | AD replication health check (repadmin /replsummary, /showrepl) | Daily | — (operational) |
| MRC-OPS-002 | DCDIAG full domain controller health check | Weekly | — (operational) |
| MRC-OPS-003 | DNS zone health and scavenging review | Weekly | — (operational) |
| MRC-OPS-004 | SYSVOL/DFSR replication health check | Weekly | — (operational) |
| MRC-OPS-005 | FSMO role holder verification | Monthly | — (operational) |
| MRC-OPS-006 | Domain/forest trust health check | Monthly | — (operational) |
| MRC-OPS-007 | Domain controller System State backup verification | Weekly | — (operational) |
| MRC-OPS-008 | Stale computer/user Active Directory object cleanup | Monthly | — (operational) |
| MRC-OPS-009 | Domain controller disk space and event log health check | Daily | — (operational) |
| MRC-OPS-010 | Netlogon/KDC/DNS Server service health check | Daily | — (operational) |
| MRC-OPS-011 | Group Policy Object replication and health check | Monthly | — (operational) |
| MRC-OPS-012 | Active Directory database (ntds.dit) size/health review | Quarterly | — (operational) |
| MRC-OPS-013 | Mailbox database health and whitespace review | Weekly | — (operational) |
| MRC-OPS-014 | Database Availability Group (DAG) health and failover readiness check | Daily | — (operational) |
| MRC-OPS-015 | Mail queue / transport health check (stuck-queue check) | Daily | — (operational) |
| MRC-OPS-016 | Exchange/OWA/SMTP certificate expiration monitoring | Monthly | — (operational) |
| MRC-OPS-017 | Exchange transaction log truncation and disk space check | Daily | — (operational) |
| MRC-OPS-018 | Client access (OWA/ActiveSync) availability check | Daily | — (operational) |
| MRC-OPS-019 | Exchange connector and transport rule health review | Monthly | — (operational) |
| MRC-OPS-020 | Message tracking log review (mail-flow troubleshooting) | Weekly | — (operational) |
| MRC-OPS-021 | Exchange application-aware backup verification | Weekly | — (operational) |
| MRC-OPS-022 | Trellix/McAfee ePO agent heartbeat and endpoint coverage check | Weekly | — (operational) |
| MRC-OPS-023 | Splunk forwarder health, index health, and license usage check | Weekly | — (operational) |
| MRC-OPS-024 | Nessus scanner engine and plugin feed health check | Weekly | — (operational) |
| MRC-OPS-025 | AD CS Certificate Authority health and enterprise certificate-expiration monitoring | Monthly | — (operational) |
| MRC-OPS-026 | Scheduled task/job success monitoring | Weekly | — (operational) |
| MRC-OPS-027 | Service account password expiration tracking | Monthly | — (operational) |
| MRC-OPS-028 | Hardware/RAID/disk health and out-of-band management check | Weekly | — (operational) |
| MRC-OPS-029 | Functional patching beyond security patches (feature/driver updates) | Monthly | — (operational) |
| MRC-OPS-030 | Windows Server / Exchange licensing and CAL compliance review | Quarterly | — (operational) |
| MRC-OPS-031 | File/print server share health and disk capacity check | Weekly | — (operational) |
| MRC-OPS-032 | DHCP scope utilization and lease health check | Weekly | — (operational) |
| MRC-OPS-033 | Server uptime and patch-reboot compliance tracking | Weekly | — (operational) |
| MRC-OPS-034 | Core Windows service health check across servers | Daily | — (operational) |
| MRC-OPS-035 | Enterprise backup job success and catalog/retention verification | Weekly | CP-9 |
| MRC-OPS-036 | WSUS / update-infrastructure health check (sync, capacity, stale clients) | Weekly | SI-2 |
| MRC-OPS-037 | Trellix ePO fleet-wide DAT/OTP currency review | Weekly | SI-3 |
| MRC-OPS-038 | Splunk detection efficacy review (search health, correlation audits) | Weekly | AU-6, SI-4 |
| MRC-OPS-039 | Nessus credentialed-scan success-rate review | Monthly | RA-5 |
| MRC-OPS-040 | BitLocker / encryption-at-rest fleet sweep | Monthly | SC-28 |
| MRC-OPS-041 | Host firewall profile enforcement sweep | Quarterly | CM-6, SC-7 |
| MRC-OPS-042 | AppLocker policy health and exception review | Monthly | AC-3, CM-6, CM-7 |
| MRC-OPS-043 | NPS/RADIUS network-access health check | Monthly | AC-17, IA-2 |
| MRC-OPS-044 | Audit-policy and audit-generation verification sweep | Monthly | AU-12, AU-3, AU-4 |
| MRC-OPS-045 | Enterprise certificate inventory and expiry discovery | Monthly | SC-12, SC-13, SC-17 |
| MRC-OPS-046 | VSS writer and backup-prerequisite stability sweep | Weekly | CP-9 |
| MRC-OPS-047 | Server DNS client configuration audit | Monthly | SC-7 |
| MRC-OPS-048 | Local administrator group membership and hidden-account sweep | Monthly | AC-2, IA-2 |
| MRC-OPS-049 | Scheduled-task and autostart persistence audit | Monthly | CM-6 |
| MRC-OPS-050 | SMB/RDP host-hardening configuration sweep | Quarterly | AC-17, CM-7, SC-8 |
| MRC-OPS-051 | Windows role/feature inventory drift review | Quarterly | CM-7, CM-8 |
| MRC-OPS-052 | Antivirus exclusion audit | Monthly | SI-3 |
| MRC-OPS-053 | Silent log-source detection (Splunk side) | Weekly | AU-12, SI-4 |
| MRC-OPS-054 | Exchange update (HU/CU) compliance and post-update health check | Monthly | SI-2 |
| MRC-OPS-055 | AD Sites and Services / subnet definition review | Quarterly | — (operational) |
| MRC-OPS-056 | SYSVOL script-folder content audit | Monthly | AC-2, CM-3 |
| MRC-OPS-057 | Dormant-account detection sweep | Monthly | AC-2 |
| MRC-OPS-058 | Domain privileged-group membership sweep | Quarterly | AC-6, IA-2 |
| MRC-OPS-059 | Built-in/administrator account hygiene check | Monthly | AC-6, IA-2 |
| MRC-OPS-060 | Joiner/mover/leaver SLA audit | Monthly | AC-2 |
| MRC-OPS-061 | Local security-policy baseline comparison | Quarterly | CM-6 |
| MRC-OPS-062 | Credential-protection state sweep (Credential Guard/VBS/LSASS PPL) | Quarterly | AC-6, SC-13, SC-28 |
| MRC-OPS-063 | PowerShell/WinRM logging and security configuration check | Monthly | AC-6, AU-12, AU-2, AU-3 |
| MRC-OPS-064 | LAPS deployment/state review | Monthly | AC-6, IA-2 |
| MRC-OPS-065 | Time-synchronization health check (PDCe + members) | Weekly | AU-8, IA-2 |
| MRC-OPS-066 | Fleet disk-capacity trend/projection review | Monthly | SC-5, SC-6 |
| MRC-OPS-067 | Storage path/multipath (MPIO) health check | Monthly | — (operational) |
| MRC-OPS-068 | Virtualization guest hygiene check (Integration Services, orphaned snapshots) | Monthly | CM-2, CM-6 |
| MRC-OPS-069 | Performance baseline/trend review (PerfMon) | Monthly | SC-5 |
| MRC-OPS-070 | Server inventory reconciliation sweep | Monthly | CM-8 |
| MRC-OPS-071 | Decommission completeness audit | Quarterly | AC-6, CM-8, IA-2 |
| MRC-OPS-072 | Host BIOS/driver/firmware currency review | Quarterly | SI-2, SI-3 |
| MRC-OPS-073 | Print-spooler hardening and hygiene check | Quarterly | CM-6, CM-7 |
| MRC-OPS-074 | Shadow-copy/Previous-Versions state check on file shares | Monthly | AU-9, CP-9 |
| MRC-OPS-075 | File-server DFSR replication health check | Monthly | AU-9, CP-9 |
| MRC-OPS-076 | DNS zone-transfer and notification security review | Quarterly | AC-6, SC-7 |
| MRC-OPS-077 | DNS conditional-forwarder/trust-point/root-hints audit | Quarterly | SC-7 |
| MRC-OPS-078 | Immutable/offsite backup-copy verification | Monthly | CP-9 |
| MRC-OPS-079 | Recovery-media currency check | Quarterly | CP-10, CP-9 |
| MRC-OPS-080 | DR/restore-drill evidence review | Semi-annual | CP-9 |
| MRC-OPS-081 | Log-forwarding pipeline health check | Weekly | AU-6, AU-9, SI-4 |
| MRC-OPS-082 | Sysmon/EDR sensor state sweep | Monthly | IR-4, SI-3, SI-4 |
| MRC-OPS-083 | Unexpected-reboot/crash-dump trend review | Monthly | SI-4, SI-5 |
| MRC-OPS-084 | ActiveSync/mobile-device policy compliance review | Monthly | AC-19, SC-7 |

## Network MRC detail (MRC-NET-001…016) — operational, no formal JSIG control

| MRC | Title | Frequency | Operationally supports |
|---|---|---|---|
| MRC-NET-001 | Core switch/router interface error-rate and utilization review | Daily | — (operational) |
| MRC-NET-002 | Switch configuration backup verification | Weekly | — (operational) |
| MRC-NET-003 | Router configuration backup verification | Weekly | — (operational) |
| MRC-NET-004 | Firewall configuration and rule-set backup verification | Weekly | — (operational) |
| MRC-NET-005 | Switch firmware/OS version currency review | Monthly | — (operational) |
| MRC-NET-006 | Router firmware/OS version currency review | Monthly | — (operational) |
| MRC-NET-007 | Firewall firmware/OS version currency review | Monthly | — (operational) |
| MRC-NET-008 | Core switch/router redundant pair (HA) failover readiness check | Monthly | — (operational) |
| MRC-NET-009 | Firewall HA pair/cluster failover readiness check | Monthly | — (operational) |
| MRC-NET-010 | Network device out-of-band (OOB) management access health check | Daily | — (operational) |
| MRC-NET-011 | Network device AAA (TACACS+/RADIUS) authentication health check | Monthly | — (operational) |
| MRC-NET-012 | Network device SNMP/syslog health check | Weekly | — (operational) |
| MRC-NET-013 | Spanning-tree/loop-prevention health review | Monthly | — (operational) |
| MRC-NET-014 | Network device SSH host-key and management-certificate currency check | Quarterly | — (operational) |
| MRC-NET-015 | Core network hardware health check (fans, power supplies, temperature) | Weekly | — (operational) |
| MRC-NET-016 | VLAN/trunk configuration consistency audit | Quarterly | — (operational) |
