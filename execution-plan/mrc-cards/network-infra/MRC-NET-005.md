# MRC-NET-005 — Switch firmware/OS version currency review

> **Draft status** (grounded — Approach A, [Q19+](../../IMPROVEMENT-PLAN.md)). Not a Guide. Human review required before use.

## 1. Identification

| Field | Value |
|---|---|
| MRC Number | MRC-NET-005 |
| Network Infrastructure Calendar Task # | [5](../../NETWORK-INFRASTRUCTURE-TASKING.md#calendar) |
| System | Network Infrastructure (Switches/Routers) |
| Periodicity / Frequency | **Monthly** |
| Primary Tool(s) | Network device CLI (firmware/version inventory) |

## 2. References

**JSIG relationship:** none — this is a pure network-infrastructure operational/functional-health task, not a JSIG control requirement. See [`NETWORK-INFRASTRUCTURE-TASKING.md`](../../NETWORK-INFRASTRUCTURE-TASKING.md#purpose-and-scope) for which tasks operationally support (without being required by) a nearby control family.

**Other references:** [NETWORK-INFRASTRUCTURE-TASKING.md](../../NETWORK-INFRASTRUCTURE-TASKING.md#calendar) (source row) · [ROLE-CROSSWALK.md](../../ROLE-CROSSWALK.md) (Responsible/Accountable mapping) · [ESCALATION-MATRIX.md](../../templates/ESCALATION-MATRIX.md) (CAT-tier SLA/routing, if a finding results in a security-relevant exception) · [GAP-ANALYSIS.md](https://github.com/Celeannora/jsig-maintenance-playbook-agent/blob/2d7676a64894f4827853dd2ed1a5e1576a4a2ecb/execution-plan/GAP-ANALYSIS.md) (why this calendar exists)

**Grounding:** Calendar row 5 governs scope, RACI and frequency.
- [tenable-nessus-user-guide.md](../../../reference/external-sources/tenable-nessus-user-guide.md): Existing Nessus compliance results are supporting observations, not a firmware baseline.
- [tenable-nessus-offline-updates.md](../../../reference/external-sources/tenable-nessus-offline-updates.md): Record offline plugin currency separately from device version currency.
- [_EXECUTION-PATTERNS.md](../../../execution-plan/runbooks/_EXECUTION-PATTERNS.md): Use shared evidence handling rules; not a device manual.

## 3. Personnel / RACI

| Responsible (executes) | Accountable | Consulted | Informed |
|---|---|---|---|
| Network Administrator | **ISSM** | ISSO | AO/DAO |

## 4. Safety / Handling Precautions

No physical hazard is inherent to this task. Changes to production switch, router, or firewall configuration (including failover/HA tests that may trigger an actual cutover) must follow the organization's standard change-control/maintenance-window process. Do not export device configuration, credentials, or diagnostic output to unauthorized media or systems.

## 5. Procedure

**Pattern B — Manual Review of a List or Log** (read-only evidence review for this Draft)

**Cisco gap flag:** For Switch firmware/OS version currency review, obtain verified Cisco evidence-collection documentation for the deployed platform and release before device-side verification. No CLI is authorized here.

**ODP flag:** Use only locally approved criteria, thresholds and sampling rules. Stop and record a gap if required criteria are missing.

**Evidence key (Section 2):** S1: NETWORK-INFRASTRUCTURE-TASKING.md; S2: tenable-nessus-user-guide.md; S3: tenable-nessus-offline-updates.md; S4: _EXECUTION-PATTERNS.md. C references identify the numbered [authoring checks](../../../automation/worker.py) for calendar row 5 (CHECKS), not control requirements.

1. Obtain the read-only independent device inventory for switches and reconcile each entry with the recorded model and installed firmware version held in approved records. — Expected result: Each switch shows agreement between independent inventory, recorded model and installed firmware version, with mismatches and missing records flagged for resolution. — Capture: Retain the independent inventory listing, recorded model and firmware version records, and a reconciliation note showing each agreement, mismatch or missing record. — Stop/continue: Proceed when reconciliation coverage is complete, and stop and escalate any switch with a missing or contradictory record instead of inferring agreement. — Basis: S1, S4 (C1)
2. Compare the installed firmware version for each reconciled switch against the approved platform baselines applicable to its recorded model. — Expected result: Each installed version is shown as current, superseded or unknown against the approved platform baselines, with no unknown treated as current. — Capture: Retain the approved platform baseline references, installed version listing by switch model, and comparison result for each switch. — Stop/continue: Proceed to exception handling for superseded or unknown versions, and stop review of an affected switch where the applicable baseline is absent or unclear. — Basis: S1, S4 (C1, C2)
3. Flag unknowns where the installed firmware version, recorded model or approved platform baseline cannot be established from approved records. — Expected result: Unknown entries remain visibly flagged and are not recorded as a pass, current or compliant result. — Capture: Retain the flagged unknown entries with the record checked, the gap identified and the follow-up required for each entry. — Stop/continue: Route flagged unknowns to exception tracking, and escalate where the gap prevents a baseline comparison for a switch. — Basis: S1 (C2)
4. Separate existing Nessus compliance results and Nessus plugin currency from device firmware currency for switches, treating scan results only as supporting observations. — Expected result: Compliance outcomes including Pass, Fail and Warning and inconclusive scan evidence are recorded apart from installed firmware version currency and plugin currency. — Capture: Retain the Nessus compliance result listing, inconclusive scan evidence and plugin currency record separately from the switch firmware version comparison. — Stop/continue: Use scan evidence only to support or prompt a firmware currency check, and do not infer firmware currency from a Pass result or from plugin currency. — Basis: S2, S3 (C3)
5. Review inconclusive scan evidence and any Fail or Warning compliance result for switches as an unresolved observation requiring independent firmware version verification. — Expected result: Inconclusive, Fail and Warning entries remain unresolved until the installed firmware version is verified against the approved platform baseline. — Capture: Retain the inconclusive, Fail and Warning entries with the related scan observation and the independent firmware version verification result. — Stop/continue: Escalate inconclusive or adverse compliance evidence that cannot be verified from device inventory, and stop reliance on the scan result alone. — Basis: S2 (C3)
6. Track exceptions for superseded or unknown firmware versions with recorded approval, expiry and follow-up responsibility for each exception. — Expected result: Each exception shows approval status, expiry and agreed follow-up, with expired or unapproved exceptions remaining open. — Capture: Retain the exception list showing switch, installed version, baseline comparison, approval, expiry and follow-up entry for each exception. — Stop/continue: Escalate exceptions lacking approval or with expiry reached, and do not mark an exception resolved until approval and follow-up are recorded. — Basis: S1, S4 (C4)

## 6. Validation, Evidence, Findings, Escalation, Closure

Full canonical language for these five sections is defined once in [`runbooks/_EXECUTION-PATTERNS.md`](../../runbooks/_EXECUTION-PATTERNS.md#standard-sections-610-shared-across-every-task-in-every-role-runbook-unless-a-task-explicitly-overrides-one) and applies here too. Task-specific values for this card:

| Field | Value |
|---|---|
| Reviewed By (Validation) | ISSM |
| Repository Path (Evidence Package) | _fill in: local ticketing/GRC or file-share path used for this cycle_ |
| Escalation Routing | If a check surfaces a security-relevant finding (not just an operational outage), route it through [`ESCALATION-MATRIX.md`](../../templates/ESCALATION-MATRIX.md)'s CAT tiers; a purely operational/availability issue (e.g., a failed HA failover test, a full config-backup job) follows the organization's standard IT incident process instead |
| Next Due Date (Closure) | This task's frequency (**Monthly**) advanced one cycle from the Actual Completion Date below |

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
