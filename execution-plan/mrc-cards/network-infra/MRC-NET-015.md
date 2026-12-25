# MRC-NET-015 — Core network hardware health check (fans, power supplies, temperature)

> **Draft status** (grounded — Approach A, [Q19+](../../IMPROVEMENT-PLAN.md)). Not a Guide. Human review required before use.

## 1. Identification

| Field | Value |
|---|---|
| MRC Number | MRC-NET-015 |
| Network Infrastructure Calendar Task # | [15](../../NETWORK-INFRASTRUCTURE-TASKING.md#calendar) |
| System | Network Infrastructure (General) |
| Periodicity / Frequency | **Weekly** |
| Primary Tool(s) | Network device CLI / hardware management console (environmental sensors) |

## 2. References

**JSIG relationship:** none — this is a pure network-infrastructure operational/functional-health task, not a JSIG control requirement. See [`NETWORK-INFRASTRUCTURE-TASKING.md`](../../NETWORK-INFRASTRUCTURE-TASKING.md#purpose-and-scope) for which tasks operationally support (without being required by) a nearby control family.

**Other references:** [NETWORK-INFRASTRUCTURE-TASKING.md](../../NETWORK-INFRASTRUCTURE-TASKING.md#calendar) (source row) · [ROLE-CROSSWALK.md](../../ROLE-CROSSWALK.md) (Responsible/Accountable mapping) · [ESCALATION-MATRIX.md](../../templates/ESCALATION-MATRIX.md) (CAT-tier SLA/routing, if a finding results in a security-relevant exception) · [GAP-ANALYSIS.md](https://github.com/Celeannora/jsig-maintenance-playbook-agent/blob/2d7676a64894f4827853dd2ed1a5e1576a4a2ecb/execution-plan/GAP-ANALYSIS.md) (why this calendar exists)

**Grounding:** Calendar row 15 governs scope, RACI and frequency.
- [_EXECUTION-PATTERNS.md](../../../execution-plan/runbooks/_EXECUTION-PATTERNS.md): Use shared evidence handling rules; not a device manual.

## 3. Personnel / RACI

| Responsible (executes) | Accountable | Consulted | Informed |
|---|---|---|---|
| Network Administrator | **ISSM** | ISSO | AO/DAO |

## 4. Safety / Handling Precautions

No physical hazard is inherent to this task. Changes to production switch, router, or firewall configuration (including failover/HA tests that may trigger an actual cutover) must follow the organization's standard change-control/maintenance-window process. Do not export device configuration, credentials, or diagnostic output to unauthorized media or systems.

## 5. Procedure

**Pattern A — Automated Monitoring / Scan Confirmation** (read-only evidence review for this Draft)

**Cisco gap flag:** For Core network hardware health check (fans, power supplies, temperature), obtain verified Cisco evidence-collection documentation for the deployed platform and release before device-side verification. No CLI is authorized here.

**ODP flag:** Use only locally approved criteria, thresholds and sampling rules. Stop and record a gap if required criteria are missing.

**Evidence key (Section 2):** S1: NETWORK-INFRASTRUCTURE-TASKING.md; S2: _EXECUTION-PATTERNS.md. C references identify the numbered [authoring checks](../../../automation/worker.py) for calendar row 15 (CHECKS), not control requirements.

1. Match each core network device in the approved inventory to its component list and sensor register by device identifier and component location. — Expected result: Each installed fan, power supply and expected temperature sensor has a unique mapping. Documented empty slots are distinct from missing components. — Capture: Inventory version, device identifier, component location, sensor identifier and unmatched entries. — Stop/continue: Stop the affected check and flag ambiguous mappings for clarification. Do not derive expected coverage from reporting sensors alone. — Basis: S1, S2 (C1)
2. Compare monitoring history for each mapped sensor with the approved collection schedule and local freshness criteria for the review period. — Expected result: Dated readings cover the expected observations. A recent report does not resolve earlier gaps. — Capture: History reference, expected observation period, last reading time and missing or stale intervals. — Stop/continue: Escalate missing or stale readings as coverage gaps, not hardware faults. If timing criteria are absent, leave freshness unverified and request clarification. — Basis: S1, S2 (C1, C4)
3. Review each fan and power supply individually against its approved operating state, matching recorded status changes to component alerts by location and time. — Expected result: Each component has its own disposition. A normal chassis summary does not clear a component fault. — Capture: Component identifier, expected and reported states, event times, alert reference and any recorded recovery. — Stop/continue: Escalate reported faults when found. Retain intermittent faults for review even after recovery. Flag unknown or conflicting states as unverified. — Basis: S1, S2 (C2, C4)
4. Compare temperature readings for each sensor location with the approved local criteria for that device and location, checking units before comparison. — Expected result: Each comparable reading is within its applicable range or identified as an excursion, including excursions before a normal latest reading. — Capture: Sensor location, criteria reference, reading, unit, observation time and exception interval. — Stop/continue: Escalate excursions under the local incident process. If units or criteria cannot be matched, stop that comparison and record an evidence gap. — Basis: S1, S2 (C3, C4)
5. Reconcile the component list with the review results and existing incident records, keeping monitoring gaps separate from confirmed hardware faults. — Expected result: Every expected component has a supported result or an explicit gap. A fault and missing subsequent readings can both remain open. — Capture: Device and component references, disposition, supporting evidence, reviewer, review date, owner and tracking reference for each open issue. — Stop/continue: Escalate unresolved discrepancies and retain the review record for sign-off. Do not report unverified components as healthy. — Basis: S1, S2 (C1, C4)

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
