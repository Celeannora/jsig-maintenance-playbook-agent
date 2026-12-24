# Master RACI Matrix

Auto-generated from [MAINTENANCE-PLAN.md Section 4](../MAINTENANCE-PLAN.md#4-master-consolidated-calendar) (the Master Consolidated Calendar) and [ROLE-CROSSWALK.md](ROLE-CROSSWALK.md) (operational title -> JSIG-formal role mapping). Regenerate any time with:

```
python3 execution-plan/tools/build_raci_matrix.py
```

**Do not hand-edit the tables below.** The Master Calendar states who *executes* each task (Responsible); this script derives Accountable from ROLE-CROSSWALK.md and assigns Consulted/Informed from a per-control-family default (documented in the script's `FAMILY_RACI_DEFAULTS`) since JSIG does not itself specify family-level RACI. Treat Consulted/Informed as this project's judgment call, not a verbatim JSIG requirement -- update the script's defaults, not this file, if your organization staffs differently.

For the real verbatim JSIG control title behind every Control ID implied by each task's Family column (this table itself only shows Family, not individual Control IDs -- see [role_task_index.json](tools/data/role_task_index.json) or the runbooks for per-task IDs), see [CONTROL-LANGUAGE-CROSSWALK.md](CONTROL-LANGUAGE-CROSSWALK.md), which reconciles every Control ID cited in the Master Calendar against the full verbatim JSIG family extractions -- all 127 distinct IDs cited resolve cleanly, with zero mismatches found.

---

## Part A — Task-Level RACI (Master Calendar tasks)

| # | Task | Family | Responsible (executes) | Accountable | Consulted | Informed |
|---|---|---|---|---|---|---|
| 1 | Maintain asset/software inventory (automated) | CM | System Administrator | **ISSM** | CCB | AO/DAO |
| 2 | Monitor system communications/security dashboards | SI | ISSO / SOC analyst | **ISSO** | ISSM | ISSM |
| 3 | Real-time malware scanning of externally sourced files | SI | System Administrator | **ISSM** | ISSO | AO/DAO |
| 4 | Maintain IAVM directive compliance | SI | System Administrator, ISSO | **ISSM** | ISSO | AO/DAO |
| 5 | Enforce access control/session/least-privilege mechanisms | AC | System Administrator | **ISSM** | ISSO | AO/DAO |
| 6 | Monitor audit storage capacity and processing-failure alerts | AU | System Administrator | **ISSM** | ISSO | AO/DAO |
| 7 | Enforce boundary protection (firewalls/guards) | SC | Network Administrator | **ISSM** | ISSO | AO/DAO |
| 8 | Enforce encryption at rest (non-tailorable) | SC | System Administrator | **ISSM** | ISSO | AO/DAO |
| 9 | Enforce transmission confidentiality/integrity | SC | Network Administrator | **ISSM** | ISSO | AO/DAO |
| 10 | Enforce reauthentication/session timeout | IA | System Administrator | **ISSM** | ISSO | AO/DAO |
| 11 | Monitor denial-of-service protections/session authenticity | SC | Network Administrator | **ISSM** | ISSO | AO/DAO |
| 12 | Monitor temperature/humidity environmental controls | PE | Facility Security Officer | **PSO** | ISSM | AO/DAO |
| 13 | Operate privacy incident response capability | SE | Privacy Officer, IR Team Lead | **Information Owner/Steward** | ISSM | ISSM |
| 14 | Handle and monitor for security incidents (24/7) | IR | IR Team Lead / CND Team | **ISSM** | ISSO | AO/DAO, CISO |
| 15 | Maintain accounting-of-disclosures log | AR | Privacy Officer | **Information Owner/Steward** | ISSM | ISSM |
| 16 | Check/update malware-tool signatures | SI | System Administrator | **ISSM** | ISSO | AO/DAO |
| 17 | Provide incident status updates during active incident | IR | IR Team Lead | **ISSM** | ISSO | AO/DAO, CISO |
| 18 | Notify account manager on termination/transfer/need-to-know change (8–24 hr window) | AC | System Administrator, Personnel Security | **ISSM** | ISSO | AO/DAO |
| 19 | Process termination access-revocation actions (≤24 hr) | PS | Personnel Security Officer | **PSO** | ISSM | AO/DAO |
| 20 | Process transfer access-reassessment actions (≤24 hr) | PS | Personnel Security Officer | **PSO** | ISSM | AO/DAO |
| 21 | Verify system clock/time-stamp synchronization | AU | System Administrator | **ISSM** | ISSO | AO/DAO |
| 22 | Review and analyze system audit records | AU | ISSO / SOC analyst | **ISSO** | ISSM | ISSM |
| 23 | Run periodic malicious-code (antivirus) scans | SI | System Administrator | **ISSM** | ISSO | AO/DAO |
| 24 | Perform incremental backups (daily-incremental/weekly-full pattern) | CP | System Administrator | **ISSM** | ISSO | AO/DAO |
| 25 | Update Plan of Action and Milestones (POA&M) | CA | ISSO | **ISSO** | ISSM | AO/DAO |
| 26 | Assemble ConMon deliverable package | CA | ISSO | **ISSO** | ISSM | AO/DAO |
| 27 | Perform vulnerability scanning | RA | System Administrator, ISSO | **ISSM** | SCA | AO/DAO |
| 28 | Update scanner vulnerability signatures | RA | System Administrator | **ISSM** | SCA | AO/DAO |
| 29 | Check/report flaw-remediation (patch) status | SI | System Administrator | **ISSM** | ISSO | AO/DAO |
| 30 | Test backup integrity/restoration | CP | System Administrator | **ISSM** | ISSO | AO/DAO |
| 31 | Review physical access logs | PE | Facility Security Officer | **PSO** | ISSM | AO/DAO |
| 32 | Review visitor access records | PE | Facility Security Officer | **PSO** | ISSM | AO/DAO |
| 33 | Review Authorized Access List for restricted/SAPF areas | PE | Facility Security Officer | **PSO** | ISSM | AO/DAO |
| 34 | Convene Configuration Control Board (when changes proposed) | CM | CCB Chair | **ISSM** | CCB | AO/DAO |
| 35 | Update system component inventory (manual/verification pass) | CM | System Administrator | **ISSM** | CCB | AO/DAO |
| 36 | Maintain organization-level POA&M rollup | PM | ISSM | **ISSM** | AO/DAO | Risk Executive Function |
| 37 | Maintain organization-wide information system inventory | PM | ISSM | **ISSM** | AO/DAO | Risk Executive Function |
| 38 | Monitor nonlocal maintenance session records | MA | System Administrator | **ISSM** | ISSO | AO/DAO |
| 39 | Verify media storage physical/environmental controls | MP | Facility Security Officer | **PSO** | ISSO | ISSM |
| 40 | Monitor/audit privacy control compliance | AR | Privacy Officer, ISSO | **Information Owner/Steward** | ISSM | ISSM |
| 41 | Update PII/system-holdings inventory | SE | Privacy Officer, System Administrator | **Information Owner/Steward** | ISSM | ISSM |
| 42 | Verify security function operation (self-tests) | SI | System Administrator | **ISSM** | ISSO | AO/DAO |
| 43 | Verify software/firmware/information integrity | SI | System Administrator | **ISSM** | ISSO | AO/DAO |
| 44 | Install security-relevant software/firmware updates | SI | System Administrator | **ISSM** | ISSO | AO/DAO |
| 45 | Report information security performance measures | PM | ISSM | **ISSM** | AO/DAO | Risk Executive Function |
| 46 | Review privileged account list and entitlements | AC | ISSO | **ISSO** | ISSM | ISSM |
| 47 | Reassess least-privilege/privileged-function assignments | AC | ISSO, CCB | **ISSO** | ISSM | ISSM |
| 48 | Review authorized software list | CM | CCB, System Administrator | **ISSM** | CCB | AO/DAO |
| 49 | Reassess/reevaluate privileged access tied to change | CM | CCB, ISSO | **ISSM** | CCB | AO/DAO |
| 50 | Review unsupported system components (EOL/EOS) | SA | System Administrator | **ISSM** | ISSO | AO/DAO |
| 51 | Verify encryption-at-rest compliance | SC | System Administrator | **ISSM** | ISSO | AO/DAO |
| 52 | Verify transmission encryption compliance | SC | Network Administrator | **ISSM** | ISSO | AO/DAO |
| 53 | Distribute quarterly security/privacy awareness reminders | AT | Training Manager | **ISSM** | ISSO | ISSO |
| 54 | Review remote access and wireless access authorization lists | AC | Network Administrator | **ISSM** | ISSO | AO/DAO |
| 55 | Review publicly accessible content | AC | ISSO | **ISSO** | ISSM | ISSM |
| 56 | Review access-enforcement/flow-enforcement rule sets | AC | Network Administrator, ISSO | **ISSM** | ISSO | AO/DAO |
| 57 | Verify device identification/authentication configuration | IA | Network Administrator | **ISSM** | ISSO | AO/DAO |
| 58 | Verify configuration settings against baseline/STIG | CM | System Administrator, Network Administrator | **ISSM** | CCB | AO/DAO |
| 59 | Review protection of audit tools/information | AU | ISSO | **ISSO** | ISSM | ISSM |
| 60 | Review media access authorization list | MP | ISSO | **ISSO** | ISSM | ISSM |
| 61 | Verify media marking compliance | MP | System Administrator | **ISSM** | ISSO | AO/DAO |
| 62 | Review transmission medium/output device access controls | PE | System Administrator | **ISSM** | ISSO | PSO |
| 63 | Review data quality of PII holdings | DI | Data Owner, Privacy Officer | **Information Owner/Steward** | ISSM | ISSM |
| 64 | Track and report privacy complaint trends | IP | Privacy Officer | **Information Owner/Steward** | ISSM | ISSM |
| 65 | Review boundary-protection rule set | SC | Network Administrator | **ISSM** | ISSO | AO/DAO |
| 66 | Review spam protection mechanism effectiveness | SI | System Administrator | **ISSM** | ISSO | AO/DAO |
| 67 | Review non-privileged/user account list | AC | ISSO | **ISSO** | ISSM | ISSM |
| 68 | Test/exercise incident response capability (SAP default) | IR | IR Team Lead | **ISSM** | ISSO | AO/DAO, CISO |
| 69 | Review inventory records for computers/removable media (IRS-analog practice) | CM | System Administrator | **ISSM** | CCB | AO/DAO |
| 70 | Review/update baseline configuration | CM | System Administrator, Network Administrator | **ISSM** | CCB | AO/DAO |
| 71 | Review/update all family policies and procedures (-1 controls) | All 26 | ISSM | **ISSM** | ISSO | AO/DAO |
| 72 | Review/update contingency plan | CP | ISSM | **ISSM** | ISSO | AO/DAO |
| 73 | Test/exercise contingency plan | CP | ISSM, System Administrator | **ISSM** | ISSO | AO/DAO |
| 74 | Perform independent security control assessment | CA | SCA/SCAR | **SCA** | ISSM | AO/DAO |
| 75 | Perform penetration testing | CA | SCA/SCAR, ISSM | **SCA** | ISSM | AO/DAO |
| 76 | Review approved maintenance tools | MA | System Administrator, ISSM | **ISSM** | ISSO | AO/DAO |
| 77 | Update/reassess organizational risk assessment | RA | ISSM | **ISSM** | SCA | AO/DAO |
| 78 | Review/re-sign personnel access agreements | PS | Personnel Security Officer | **PSO** | ISSM | AO/DAO |
| 79 | Deliver annual security awareness refresher training | AT | Training Manager | **ISSM** | ISSO | ISSO |
| 80 | Deliver role-based training refresher | AT | Training Manager | **ISSM** | ISSO | ISSO |
| 81 | Deliver incident response training refresher | IR | Training Manager | **ISSM** | ISSO | AO/DAO, CISO |
| 82 | Deliver contingency training refresher | CP | Training Manager | **ISSM** | ISSO | AO/DAO |
| 83 | Review/update incident response plan | IR | ISSM | **ISSM** | ISSO | AO/DAO, CISO |
| 84 | Review/update auditable events list | AU | ISSM, ISSO | **ISSM** | ISSO | AO/DAO |
| 85 | Review unnecessary functions/ports/protocols/services | CM | System Administrator, Network Administrator | **ISSM** | CCB | AO/DAO |
| 86 | Inventory physical access devices; change combinations/keys | PE | Facility Security Officer | **PSO** | ISSM | AO/DAO |
| 87 | Review/update System Security Plan (SSP) | PL | ISSM | **ISSM** | ISSO | AO/DAO |
| 88 | Review Rules of Behavior acknowledgment | PL | ISSO, Training Manager | **ISSO** | ISSM | AO/DAO |
| 89 | Review external system service provider compliance | SA | ISSM | **ISSM** | ISSO | AO/DAO |
| 90 | Rotate/manage cryptographic keys | SC | System Administrator | **ISSM** | ISSO | AO/DAO |
| 91 | Review security categorization | RA | ISSM | **ISSM** | SCA | AO/DAO |
| 92 | Review position risk designations | PS | Personnel Security Officer | **PSO** | ISSM | AO/DAO |
| 93 | Update Privacy Impact Assessment | AR | Privacy Officer | **Information Owner/Steward** | ISSM | ISSM |
| 94 | Review PII minimization opportunities in holdings | DM | Privacy Officer, Data Owner | **Information Owner/Steward** | ISSM | ISSM |
| 95 | Review/update privacy notices, SORNs, and Privacy Act statements | TR | Privacy Officer | **Information Owner/Steward** | ISSM | ISSM |
| 96 | Review internal-use and third-party info-sharing compliance | UL | Privacy Officer | **Information Owner/Steward** | ISSM | ISSM |
| 97 | Review Configuration Management Plan | CM | ISSM | **ISSM** | CCB | AO/DAO |
| 98 | Test information system recovery/reconstitution procedures | CP | System Administrator | **ISSM** | ISSO | AO/DAO |
| 99 | Verify alternate storage/processing site and telecom readiness | CP | ISSM, System Administrator, Network Administrator | **ISSM** | ISSO | AO/DAO |
| 100 | Verify TEMPEST/information-leakage countermeasures (SAP-specific) | PE | Facility Security Officer, ISSM | **PSO** | ISSM | AO/DAO |
| 101 | Test fire detection/suppression and inspect water-damage risk | PE | Facility Security Officer | **PSO** | ISSM | AO/DAO |
| 102 | Review third-party/contractor personnel security compliance | PS | Personnel Security Officer | **PSO** | ISSM | AO/DAO |
| 103 | Retain audit records offline per NARA schedule or 6–7 years (IRS analog) | AU | System Administrator, ISSM | **ISSM** | ISSO | AO/DAO |
| 104 | Prevent identifier reuse for ≥2 years | IA | System Administrator | **ISSM** | ISSO | AO/DAO |
| 105 | Ensure every control assessed at least once per 3-year cycle | CA | SCA/SCAR | **SCA** | ISSM | AO/DAO |
| 106 | Retain incident records 3 years after follow-up actions complete | IR | ISSM, System Administrator | **ISSM** | ISSO | AO/DAO, CISO |
| 107 | Retain visitor access records (1–5 years per source) | PE | Facility Security Officer | **PSO** | ISSM | AO/DAO |
| 108 | Execute PII retention/disposal per records schedule | DM | Data Owner, System Administrator | **Information Owner/Steward** | ISSM | ISSM |
| 109 | Track and initiate personnel reinvestigations | PS | Personnel Security Officer | **PSO** | ISSM | AO/DAO |
| 110 | Conduct Technical Surveillance Countermeasures Survey | RA | Facility Security Officer, ISSM | **PSO** | SCA | AO/DAO |
| 111 | Verify user/service authenticator refresh against policy; report overdue rotations | IA | System Administrator | **ISSM** | ISSO | AO/DAO |
| 112 | Review separation-of-duties matrix and conflicting privileged-role assignments | AC | ISSM | **ISSM** | ISSO | AO/DAO |
| 113 | Review cryptographic module authentication configuration; verify in-use cryptographic modules are FIPS-validated | IA | System Administrator | **ISSM** | ISSO | AO/DAO |
| 114 | Review maintenance-personnel authorization list against current vendor contract staffing rosters | MA | ISSM | **ISSM** | ISSO | AO/DAO |
| 115 | Reconcile security training completion records against the current personnel roster; flag lapsed required training | AT | Training Manager | **ISSM** | ISSO | ISSO |
| 116 | Verify media sanitization/destruction performed per approved procedures at each disposal/reuse event; confirm the approved procedure matches the media's classification level | MP | System Administrator | **ISSM** | ISSO | AO/DAO |
| 117 | Review the information security architecture against the actual network topology; reconcile the documented architecture with the current system configuration | PL | ISSM, Network Administrator | **ISSM** | ISSO | AO/DAO |
| 118 | Exercise information spillage response procedures | IR | IR Team Lead | **ISSM** | ISSO | AO/DAO, CISO |
| 119 | Review internal system connections and system interconnection agreements; reconcile the authorized connections and interconnection agreements (ISAs/MOUs) against the current system configuration | CA | ISSO, ISSM | **ISSO** | ISSM | AO/DAO |
| 120 | Review collaborative computing device and mobile code policies/configurations; reconcile the authorized device configurations and mobile-code usage restrictions against the current system configuration | SC | System Administrator | **ISSM** | ISSO | AO/DAO |
| 121 | Verify audit logging is actively generating records on all critical systems; confirm log volume/heartbeat is consistent with baseline on all monitored systems (no silent logging outages) | AU | System Administrator, ISSO | **ISSM** | ISSO | AO/DAO |
| 122 | Review/act on newly released security alerts, advisories, and directives (IAVA/IAVB notices, CERT bulletins, CISA KEV catalog additions); log each new item against its 21/30-day (DoD/FedRAMP) or 2-week (KEV/BOD 22-01) remediation clock with a remediation ticket opened; confirm security directives are implemented within established time frames or noncompliance is notified to the issuing organization | SI | System Administrator, ISSO | **ISSM** | ISSO | AO/DAO |
| 123 | Review the prior day's physical equipment delivery/removal records (components entering or exiting the facility) and confirm no delivery or removal event remains undocumented or without a matching authorization record; reconcile each movement against the authorization log and document or resolve any undocumented movement same-day | PE | Facility Security Officer | **PSO** | ISSM | AO/DAO |
| 124 | Review/verify the enterprise PKI certificate lifecycle: certificate expiry horizon, revocation status, and CRL/OCSP distribution-point availability; confirm trust stores contain only approved trust anchors and that no expired or revoked certificate remains in service | SC | System Administrator, ISSO | **ISSM** | ISSO | AO/DAO |
| 125 | Review approved media-use restrictions and the approved media device list; reconcile the documented restrict/prohibit selections (media types, target systems, safeguards) against the endpoint media controls actually enforced (AC-6(1) endpoint implementation); flag any restriction not enforced and any media use outside the approved device list | MP | ISSO | **ISSO** | ISSM | ISSM |
| 126 | Spot-check the custody records of information-system transport events since the last review period: for every transport event outside a controlled area, confirm the release authorization and hand-off documentation are complete, that custody remained unbroken via explicit transport records tracking the item through the transportation system, that transport activities were restricted to authorized personnel, and that the PSO-approved procedures were followed for any destination the organization deems to be of significant risk | MP | System Administrator, Personnel Security | **ISSM** | ISSO | AO/DAO |
| 127 | Audit a sample of controlled-maintenance tickets/work orders since the last review period: for each ticket confirm the maintenance start/end timeframes are documented, the MA-2(f) record content is complete (date and time of maintenance, individual performing it, escort if applicable, description of the maintenance type, and equipment removed or replaced with identification numbers), the maintenance activity was approved and tracked per MA-2(b) whether performed on site or remotely, and — where the maintenance touched system configuration — a corresponding CM-3 change ticket exists cross-referencing the maintenance event; flag any ticket closed outside its documented timeframe (MA-6 timeliness) and any configuration-affecting maintenance missing its CM-3 cross-reference | MA | System Administrator | **ISSM** | ISSO | AO/DAO |
| 128 | Review software usage and license compliance since the last review period: reconcile the enterprise installed-software picture against the organization's license agreements and copyright obligations — confirm that software and associated documentation are used in accordance with contract agreements and copyright laws (CM-10(a)), that software protected by quantity licenses is tracked to control copying and distribution (CM-10(b)), and that peer-to-peer file sharing technology is controlled and documented so that it is not used for the unauthorized distribution, display, performance, or reproduction of copyrighted work (CM-10(c)); flag any deployment outside licensed scope | CM | System Administrator | **ISSM** | CCB | AO/DAO |
| 129 | Review account lockout (unsuccessful logon attempt) threshold settings across the fleet: confirm that lockout thresholds, lockout observation windows, and lockout durations are configured consistently and meet the organization-defined values; flag any system where lockout settings are absent, weakened, or non-standard | AC | System Administrator | **ISSM** | ISSO | AO/DAO |
| 130 | Sample audit records and review whether the required content elements are present — the identity of the actor/event source, the timestamp, the success/failure indication, and the object/resource affected, plus any additional elements the auditable-event list requires — comparing sampled records against the AU-2 auditable-event list and content requirements; flag records missing required elements | AU | ISSO / SOC analyst | **ISSO** | ISSM | ISSM |
| 131 | Review memory-protection settings (DEP/NX, heap/code-integrity mitigations, address-space-layout randomization) across the fleet: confirm that mitigations are enabled and consistently enforced; flag any system with mitigations disabled or weakened | SI | System Administrator | **ISSM** | ISSO | AO/DAO |
| 132 | Review DNS/name-resolution security settings across authoritative-source and network-resolver infrastructure: for authoritative sources (SC-20), confirm internal/external DNS separation and protection of authoritative zones; for recursive/caching resolvers (SC-21), confirm resolver hardening and DNSSEC validation where applicable; for name-resolution architecture (SC-22), confirm prescribed provisioning and separation; flag resolver configurations permitting unauthorized zone transfers or exposing cache-poisoning risk | SC | System Administrator, Network Administrator | **ISSM** | ISSO | AO/DAO |

---

## Part B — Role Rollup (task counts per JSIG §1.5 role)

Reverse index of Part A: for each of the 17 JSIG-formal roles, how many of the 132 Master Calendar tasks name that role as Accountable, Responsible/Executing, Consulted, or Informed. Roles with all zeros are not tied to a specific recurring operational task in the Master Calendar but still hold their JSIG §1.5 duties (governance, oversight, authorization) described in [reference/JSIG-source/section-1.5-roles-and-responsibilities.md](../reference/JSIG-source/section-1.5-roles-and-responsibilities.md) and their role playbook.

| JSIG §1.5 Role | Accountable (# tasks) | Responsible/Executing (# tasks) | Consulted (# tasks) | Informed (# tasks) |
|---|---|---|---|---|
| Agency/Component Head | 0 | 0 | 0 | 0 |
| Risk Executive Function | 0 | 0 | 0 | 3 |
| CIO | 0 | 0 | 0 | 0 |
| CISO | 0 | 0 | 0 | 7 |
| AO | 0 | 0 | 3 | 102 |
| DAO | 0 | 0 | 3 | 102 |
| PSO | 19 | 19 | 0 | 1 |
| CCP | 0 | 0 | 0 | 0 |
| ISO | 0 | 0 | 0 | 0 |
| ISSM | 96 | 35 | 43 | 22 |
| ISSO | 23 | 28 | 70 | 4 |
| ISSE | 0 | 0 | 0 | 0 |
| SCA | 3 | 3 | 5 | 0 |
| Information Owner/Steward | 11 | 11 | 0 | 0 |
| Privileged Users | 0 | 63 | 0 | 0 |
| General Users | 0 | 0 | 0 | 0 |
| MBO | 0 | 0 | 0 | 0 |

---

*Generated by `execution-plan/tools/build_raci_matrix.py` from 132 Master Calendar rows and the ROLE-CROSSWALK.md mapping. See also the finding-level (not task-level) severity-tiered RACI in [ESCALATION-MATRIX.md](templates/ESCALATION-MATRIX.md) and [VARIANCE-RISK-ACCEPTANCE-TEMPLATE.md](templates/VARIANCE-RISK-ACCEPTANCE-TEMPLATE.md), which govern individual STIG/CVE findings rather than recurring operational tasks.*

