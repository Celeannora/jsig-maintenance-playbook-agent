# MRC-NET-016 — VLAN/trunk configuration consistency audit

> **Draft status** (grounded — Approach A, [Q19+](../../IMPROVEMENT-PLAN.md)). Not a Guide. Human review required before use.

## 1. Identification

| Field | Value |
|---|---|
| MRC Number | MRC-NET-016 |
| Network Infrastructure Calendar Task # | [16](../../NETWORK-INFRASTRUCTURE-TASKING.md#calendar) |
| System | Network Infrastructure (Switches/Routers) |
| Periodicity / Frequency | **Quarterly** |
| Primary Tool(s) | Network device CLI (VLAN/trunk configuration review) |

## 2. References

**JSIG relationship:** none — this is a pure network-infrastructure operational/functional-health task, not a JSIG control requirement. See [`NETWORK-INFRASTRUCTURE-TASKING.md`](../../NETWORK-INFRASTRUCTURE-TASKING.md#purpose-and-scope) for which tasks operationally support (without being required by) a nearby control family.

**Other references:** [NETWORK-INFRASTRUCTURE-TASKING.md](../../NETWORK-INFRASTRUCTURE-TASKING.md#calendar) (source row) · [ROLE-CROSSWALK.md](../../ROLE-CROSSWALK.md) (Responsible/Accountable mapping) · [ESCALATION-MATRIX.md](../../templates/ESCALATION-MATRIX.md) (CAT-tier SLA/routing, if a finding results in a security-relevant exception) · [GAP-ANALYSIS.md](https://github.com/Celeannora/jsig-maintenance-playbook-agent/blob/2d7676a64894f4827853dd2ed1a5e1576a4a2ecb/execution-plan/GAP-ANALYSIS.md) (why this calendar exists)

**Grounding:** Calendar row 16 governs scope, RACI and frequency.
- [_EXECUTION-PATTERNS.md](../../../execution-plan/runbooks/_EXECUTION-PATTERNS.md): Use shared evidence handling rules; not a device manual.

## 3. Personnel / RACI

| Responsible (executes) | Accountable | Consulted | Informed |
|---|---|---|---|
| Network Administrator | **ISSM** | ISSO | AO/DAO |

## 4. Safety / Handling Precautions

No physical hazard is inherent to this task. Changes to production switch, router, or firewall configuration (including failover/HA tests that may trigger an actual cutover) must follow the organization's standard change-control/maintenance-window process. Do not export device configuration, credentials, or diagnostic output to unauthorized media or systems.

## 5. Procedure

**Pattern B — Manual Review of a List or Log** (read-only evidence review for this Draft)

**Cisco gap flag:** For VLAN/trunk configuration consistency audit, obtain verified Cisco evidence-collection documentation for the deployed platform and release before device-side verification. No CLI is authorized here.

**ODP flag:** Use only locally approved criteria, thresholds and sampling rules. Stop and record a gap if required criteria are missing.

**Evidence key (Section 2):** S1: NETWORK-INFRASTRUCTURE-TASKING.md; S2: _EXECUTION-PATTERNS.md. C references identify the numbered [authoring checks](../../../automation/worker.py) for calendar row 16 (CHECKS), not control requirements.

1. Reconcile the switch and router trunk endpoint inventory with the approved topology by device and interface identifier. Match each endpoint to its documented peer. — Expected result: Each intended trunk has a unique endpoint pair. Unexpected trunks and missing or duplicate endpoints are identified separately. — Capture: Inventory and topology versions, link reference, endpoint identifiers and unresolved matches. — Stop/continue: Stop comparisons for ambiguous pairs and refer discrepancies for review. Keep unmatched endpoints in scope rather than dropping them. — Basis: S1, S2 (C1)
2. Match approved configuration records for both ends of each trunk to the design revision in effect at capture. Check whether intervening changes make the records incomparable. — Expected result: Both records represent the same intended change state and identify the interfaces under review. — Capture: Record references, capture times, design revision and intervening change references, not raw configurations. — Stop/continue: If either record is missing, stale or from an incompatible change state, mark the comparison unverified and request comparable evidence. — Basis: S1, S2 (C1, C4)
3. Compare the allowed VLAN sets at both ends with each other and with the approved set for each endpoint. Compare membership rather than list order or range notation. — Expected result: Each allowed set matches its design. Peer agreement alone does not establish approval, and any intended difference is documented. — Capture: Link reference, missing and additional VLANs by endpoint, peer differences and supporting design references. — Stop/continue: Flag deviations for change review. If the records do not establish set membership, leave it unverified rather than interpreting an omitted list as empty. — Basis: S1, S2 (C2)
4. Check the native VLAN at each endpoint against the approved design and its peer separately from the allowed VLAN comparison. — Expected result: The recorded native VLAN treatment agrees with the design at both ends. Any nonapplicable case has an explicit design basis. — Capture: Expected and recorded native VLAN treatment by endpoint, peer comparison and any nonapplicability reference. — Stop/continue: Flag unexplained differences even when allowed sets agree. If an omitted value cannot be resolved from approved records, report it as unknown rather than assuming a default. — Basis: S1, S2 (C3)
5. Match each topology, allowed set or native VLAN discrepancy to approved changes and exceptions by endpoint, scope, effective date and applicable expiry. — Expected result: Only applicable approvals explain differences. Pending changes and expired exceptions do not establish current authorization. — Capture: Link reference, discrepancy, approval reference, disposition and rationale, reviewer, review date, follow-up owner and tracking reference. — Stop/continue: Stop and escalate suspected unauthorized access immediately on discovery. Escalate other unexplained changes and evidence gaps through the applicable route. Retain unresolved items without changing the baseline. — Basis: S1, S2 (C4)

## 6. Validation, Evidence, Findings, Escalation, Closure

Full canonical language for these five sections is defined once in [`runbooks/_EXECUTION-PATTERNS.md`](../../runbooks/_EXECUTION-PATTERNS.md#standard-sections-610-shared-across-every-task-in-every-role-runbook-unless-a-task-explicitly-overrides-one) and applies here too. Task-specific values for this card:

| Field | Value |
|---|---|
| Reviewed By (Validation) | ISSM |
| Repository Path (Evidence Package) | _fill in: local ticketing/GRC or file-share path used for this cycle_ |
| Escalation Routing | If a check surfaces a security-relevant finding (not just an operational outage), route it through [`ESCALATION-MATRIX.md`](../../templates/ESCALATION-MATRIX.md)'s CAT tiers; a purely operational/availability issue (e.g., a failed HA failover test, a full config-backup job) follows the organization's standard IT incident process instead |
| Next Due Date (Closure) | This task's frequency (**Quarterly**) advanced one cycle from the Actual Completion Date below |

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
