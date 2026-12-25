# MRC-NET-013 — Spanning-tree/loop-prevention health review

> **Draft status** (grounded — Approach A, [Q19+](../../IMPROVEMENT-PLAN.md)). Not a Guide. Human review required before use.

## 1. Identification

| Field | Value |
|---|---|
| MRC Number | MRC-NET-013 |
| Network Infrastructure Calendar Task # | [13](../../NETWORK-INFRASTRUCTURE-TASKING.md#calendar) |
| System | Network Infrastructure (Switches/Routers) |
| Periodicity / Frequency | **Monthly** |
| Primary Tool(s) | Network device CLI (spanning-tree diagnostics) |

## 2. References

**JSIG relationship:** none — this is a pure network-infrastructure operational/functional-health task, not a JSIG control requirement. See [`NETWORK-INFRASTRUCTURE-TASKING.md`](../../NETWORK-INFRASTRUCTURE-TASKING.md#purpose-and-scope) for which tasks operationally support (without being required by) a nearby control family.

**Other references:** [NETWORK-INFRASTRUCTURE-TASKING.md](../../NETWORK-INFRASTRUCTURE-TASKING.md#calendar) (source row) · [ROLE-CROSSWALK.md](../../ROLE-CROSSWALK.md) (Responsible/Accountable mapping) · [ESCALATION-MATRIX.md](../../templates/ESCALATION-MATRIX.md) (CAT-tier SLA/routing, if a finding results in a security-relevant exception) · [GAP-ANALYSIS.md](https://github.com/Celeannora/jsig-maintenance-playbook-agent/blob/2d7676a64894f4827853dd2ed1a5e1576a4a2ecb/execution-plan/GAP-ANALYSIS.md) (why this calendar exists)

**Grounding:** Calendar row 13 governs scope, RACI and frequency.
- [_EXECUTION-PATTERNS.md](../../../execution-plan/runbooks/_EXECUTION-PATTERNS.md): Use shared evidence handling rules; not a device manual.

## 3. Personnel / RACI

| Responsible (executes) | Accountable | Consulted | Informed |
|---|---|---|---|
| Network Administrator | **ISSM** | ISSO | AO/DAO |

## 4. Safety / Handling Precautions

No physical hazard is inherent to this task. Changes to production switch, router, or firewall configuration (including failover/HA tests that may trigger an actual cutover) must follow the organization's standard change-control/maintenance-window process. Do not export device configuration, credentials, or diagnostic output to unauthorized media or systems.

## 5. Procedure

**Pattern B — Manual Review of a List or Log** (read-only evidence review for this Draft)

**Cisco gap flag:** For Spanning-tree/loop-prevention health review, obtain verified Cisco evidence-collection documentation for the deployed platform and release before device-side verification. No CLI is authorized here.

**ODP flag:** Use only locally approved criteria, thresholds and sampling rules. Stop and record a gap if required criteria are missing.

**Evidence key (Section 2):** S1: NETWORK-INFRASTRUCTURE-TASKING.md; S2: _EXECUTION-PATTERNS.md. C references identify the numbered [authoring checks](../../../automation/worker.py) for calendar row 13 (CHECKS), not control requirements.

1. Match each switch in the approved inventory to its entry in the approved topology and to the spanning-tree records for the review period. Use stable device identifiers and the applicable spanning-tree instance. — Expected result: Each scoped switch maps unambiguously to its expected instances and dated records. Any exclusion has a documented basis. — Capture: Inventory and topology versions, switch and instance references, record coverage and unmatched entries. — Stop/continue: Stop assessment of missing or ambiguous mappings and report them as unverified. Continue with confirmed mappings. — Basis: S1, S2 (C1)
2. For each instance, compare the root identity recorded by participating switches at comparable observation times with the intended root in the topology effective then. — Expected result: Switches agree on the root and it matches the intended identity for that instance. — Capture: Instance, observation times, intended root, recorded roots and the switches reporting differences. — Stop/continue: Keep conflicting or unexpected roots open for change reconciliation. If the intended root or observation time is unclear, mark the comparison unverified. — Basis: S1, S2 (C2)
3. Check the coverage of switch event records before reviewing loop indications. Trace each indication to its affected instance and any subsequent recovery evidence. — Expected result: The records span the review period and distinguish an active loop indication from a cleared event. — Capture: Evidence references, coverage gaps, affected switches, event times and last recorded state. — Stop/continue: Escalate active loop indications immediately. Treat gaps or unclear recovery as unverified rather than inferring health from silence. — Basis: S1, S2 (C3)
4. Arrange recorded topology changes and root transitions in time order for each affected instance. Compare the states before and after each change with the loop event history. — Expected result: The sequence distinguishes a topology change from a reported loop and identifies the resulting root state. — Capture: Change times, affected instances, prior and resulting root identities and related event references. — Stop/continue: Do not infer a loop from a topology change alone. Flag missing state history and carry unexplained transitions forward. — Basis: S1, S2 (C2, C3)
5. Reconcile each deviation with authorized change records for the same switches, instances and effective period. Compare the resulting topology with the approved end state. — Expected result: The authorization covers the observed change and the recorded end state matches the approved result. — Capture: Change references, scope and timing comparison, end-state evidence and outstanding discrepancies in the approved evidence location. — Stop/continue: Escalate unexplained deviations, including changes outside the approved scope or period. A matching change window alone does not resolve a root mismatch or an open loop indication. — Basis: S1, S2 (C4)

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
