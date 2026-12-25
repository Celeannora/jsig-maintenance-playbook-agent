# MRC-NET-012 — Network device SNMP/syslog health check

> **Draft status** (grounded — Approach A, [Q19+](../../IMPROVEMENT-PLAN.md)). Not a Guide. Human review required before use.

## 1. Identification

| Field | Value |
|---|---|
| MRC Number | MRC-NET-012 |
| Network Infrastructure Calendar Task # | [12](../../NETWORK-INFRASTRUCTURE-TASKING.md#calendar) |
| System | Network Infrastructure (General) |
| Periodicity / Frequency | **Weekly** |
| Primary Tool(s) | Network monitoring/SNMP platform, syslog server |

## 2. References

**JSIG relationship:** none — this is a pure network-infrastructure operational/functional-health task, not a JSIG control requirement. See [`NETWORK-INFRASTRUCTURE-TASKING.md`](../../NETWORK-INFRASTRUCTURE-TASKING.md#purpose-and-scope) for which tasks operationally support (without being required by) a nearby control family.

**Other references:** [NETWORK-INFRASTRUCTURE-TASKING.md](../../NETWORK-INFRASTRUCTURE-TASKING.md#calendar) (source row) · [ROLE-CROSSWALK.md](../../ROLE-CROSSWALK.md) (Responsible/Accountable mapping) · [ESCALATION-MATRIX.md](../../templates/ESCALATION-MATRIX.md) (CAT-tier SLA/routing, if a finding results in a security-relevant exception) · [GAP-ANALYSIS.md](https://github.com/Celeannora/jsig-maintenance-playbook-agent/blob/2d7676a64894f4827853dd2ed1a5e1576a4a2ecb/execution-plan/GAP-ANALYSIS.md) (why this calendar exists)

**Grounding:** Calendar row 12 governs scope, RACI and frequency.
- [splunk-enterprise-admin-manual.md](../../../reference/external-sources/splunk-enterprise-admin-manual.md): Where Splunk is deployed, reconcile received events with expected sources; check SNMP collection separately.
- [_EXECUTION-PATTERNS.md](../../../execution-plan/runbooks/_EXECUTION-PATTERNS.md): Use shared evidence handling rules; not a device manual.

## 3. Personnel / RACI

| Responsible (executes) | Accountable | Consulted | Informed |
|---|---|---|---|
| Network Administrator | **ISSM** | ISSO | AO/DAO |

## 4. Safety / Handling Precautions

No physical hazard is inherent to this task. Changes to production switch, router, or firewall configuration (including failover/HA tests that may trigger an actual cutover) must follow the organization's standard change-control/maintenance-window process. Do not export device configuration, credentials, or diagnostic output to unauthorized media or systems.

## 5. Procedure

**Pattern A — Automated Monitoring / Scan Confirmation** (read-only evidence review for this Draft)

**Cisco gap flag:** For Network device SNMP/syslog health check, obtain verified Cisco evidence-collection documentation for the deployed platform and release before device-side verification. No CLI is authorized here.

**ODP flag:** Use only locally approved criteria, thresholds and sampling rules. Stop and record a gap if required criteria are missing.

**Evidence key (Section 2):** S1: NETWORK-INFRASTRUCTURE-TASKING.md; S2: splunk-enterprise-admin-manual.md; S3: _EXECUTION-PATTERNS.md. C references identify the numbered [authoring checks](../../../automation/worker.py) for calendar row 12 (CHECKS), not control requirements.

1. Reconcile the approved network device inventory with the monitoring source list. Match device identifiers to expected SNMP pollers and syslog destinations for the review period, accounting for documented aliases and relays. — Expected result: Each required telemetry source maps to a distinct device and its intended collection paths. — Capture: Inventory and monitoring list revisions, review period, source mappings and unmatched identifiers. — Stop/continue: Refer missing or ambiguous mappings to the monitoring owner. Keep affected sources unverified and continue with confirmed matches. — Basis: S1, S3 (C1)
2. Compare existing SNMP polling history for each expected device with the approved local polling schedule. Check the latest attempt outcome and timestamp separately from the last successful poll. — Expected result: Recorded poll times and outcomes account for the expected collection intervals. An earlier success does not explain a later failure. — Capture: Device and poller references, schedule basis, attempt and success timestamps, failed or missing polls. — Stop/continue: Flag failed or overdue polls. If the schedule or history is missing, leave collection unverified rather than using the review frequency as a polling interval. — Basis: S1 (C2)
3. Review syslog receipt separately by source and time using existing receiver records. Where Splunk is used, compare raw event results with the expected device list and distinguish the originating device from any relay. — Expected result: Received events can be attributed to the intended source and review period. A relay total or successful SNMP poll does not establish syslog receipt. — Capture: Source and receiver identifiers, event and receipt times where available, time zone and representative record references. — Stop/continue: Flag absent sources, ambiguous origins and unexplained delays for reconciliation. Do not treat silence as proof of delivery or failure. — Basis: S1, S2 (C3)
4. Compare silent periods with available device event histories, collector status records and approved maintenance notices for the same interval. Check whether events expected at the receiver are present. — Expected result: A quiet source has corroborating evidence of no reportable activity. An expected event missing at the receiver indicates a collection gap to investigate. — Capture: File the affected intervals, supporting record references, separate SNMP and syslog findings and tracking references in the approved evidence location. — Stop/continue: Escalate unexplained collection gaps, failed polls and missing evidence under local procedures. Leave delivery unverified when quiet activity or incomplete records prevent confirmation. — Basis: S1, S3 (C4)

## 6. Validation, Evidence, Findings, Escalation, Closure

Full canonical language for these five sections is defined once in [`runbooks/_EXECUTION-PATTERNS.md`](../../runbooks/_EXECUTION-PATTERNS.md#standard-sections-610-shared-across-every-task-in-every-role-runbook-unless-a-task-explicitly-overrides-one) and applies here too. Task-specific values for this card:

| Field | Value |
|---|---|
| Reviewed By (Validation) | ISSM |
| Repository Path (Evidence Package) | _fill in: local ticketing/GRC or file-share path used for this cycle_ |
| Escalation Routing | If a check surfaces a security-relevant finding (not just an operational outage), route it through [`ESCALATION-MATRIX.md`](../../templates/ESCALATION-MATRIX.md)'s CAT tiers; a purely operational/availability issue (e.g., a failed HA failover test, a full config-backup job) follows the organization's standard IT incident process instead |
| Next Due Date (Closure) | This task's frequency (**Weekly**) advanced one cycle from the Actual Completion Date below |

## 7. Sign-Off

| Role | Name | Signature | Date |
|---|---|---|---|
| Preparer (Network Administrator) | | | |
| Reviewer/Approver (ISSM) | | | |

| Cycle Metadata | Value |
|---|---|
| Actual Completion Date | |
| Findings This Cycle (Y/N, count) | |
| Tracking/Ticket ID(s), if any | |
