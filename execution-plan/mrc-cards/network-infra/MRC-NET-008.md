# MRC-NET-008 — Core switch/router redundant pair (HA) failover readiness check

> **Draft status** (grounded — Approach A, [Q19+](../../IMPROVEMENT-PLAN.md)). Not a Guide. Human review required before use.

## 1. Identification

| Field | Value |
|---|---|
| MRC Number | MRC-NET-008 |
| Network Infrastructure Calendar Task # | [8](../../NETWORK-INFRASTRUCTURE-TASKING.md#calendar) |
| System | Network Infrastructure (Switches/Routers) |
| Periodicity / Frequency | **Monthly** |
| Primary Tool(s) | Network device CLI (HA/failover test procedure) |

## 2. References

**JSIG relationship:** none — this is a pure network-infrastructure operational/functional-health task, not a JSIG control requirement. See [`NETWORK-INFRASTRUCTURE-TASKING.md`](../../NETWORK-INFRASTRUCTURE-TASKING.md#purpose-and-scope) for which tasks operationally support (without being required by) a nearby control family.

**Other references:** [NETWORK-INFRASTRUCTURE-TASKING.md](../../NETWORK-INFRASTRUCTURE-TASKING.md#calendar) (source row) · [ROLE-CROSSWALK.md](../../ROLE-CROSSWALK.md) (Responsible/Accountable mapping) · [ESCALATION-MATRIX.md](../../templates/ESCALATION-MATRIX.md) (CAT-tier SLA/routing, if a finding results in a security-relevant exception) · [GAP-ANALYSIS.md](https://github.com/Celeannora/jsig-maintenance-playbook-agent/blob/2d7676a64894f4827853dd2ed1a5e1576a4a2ecb/execution-plan/GAP-ANALYSIS.md) (why this calendar exists)

**Grounding:** Calendar row 8 governs scope, RACI and frequency.
- [_EXECUTION-PATTERNS.md](../../../execution-plan/runbooks/_EXECUTION-PATTERNS.md): Use shared evidence handling rules; not a device manual.

## 3. Personnel / RACI

| Responsible (executes) | Accountable | Consulted | Informed |
|---|---|---|---|
| Network Administrator | **ISSM** | ISSO | AO/DAO |

## 4. Safety / Handling Precautions

No physical hazard is inherent to this task. Changes to production switch, router, or firewall configuration (including failover/HA tests that may trigger an actual cutover) must follow the organization's standard change-control/maintenance-window process. Do not export device configuration, credentials, or diagnostic output to unauthorized media or systems.

## 5. Procedure

**Pattern D — Test / Exercise** (read-only evidence review for this Draft)

**Cisco gap flag:** For Core switch/router redundant pair (HA) failover readiness check, obtain verified Cisco evidence-collection documentation for the deployed platform and release before device-side verification. No CLI is authorized here.

**ODP flag:** Use only locally approved criteria, thresholds and sampling rules. Stop and record a gap if required criteria are missing.

**Evidence key (Section 2):** S1: NETWORK-INFRASTRUCTURE-TASKING.md; S2: _EXECUTION-PATTERNS.md. C references identify the numbered [authoring checks](../../../automation/worker.py) for calendar row 8 (CHECKS), not control requirements.

1. Reconcile each core switch or router pair in the independent inventory with the approved redundancy design and existing role records. Match members by device identifier. — Expected result: Recorded membership and roles agree with the documented arrangement for that pair or cluster. — Capture: Inventory and design references, pair identifier, member identifiers and expected versus recorded roles. — Stop/continue: Stop the affected readiness determination for missing members, ambiguous identities or unexplained role differences. Retain the discrepancy for review. — Basis: S1, S2 (C1)
2. Compare existing synchronization records for the identified members with the approved state and freshness criteria. Check that timestamps and member identities support the same observation period. — Expected result: The records show the expected synchronization state for the documented roles within the approved observation window. — Capture: Member references, timestamps, reported states, criterion reference and any conflicting observations. — Stop/continue: Distinguish reported loss of synchronization from stale or absent evidence. Record unknown if the records or criteria cannot establish current status. — Basis: S1, S2 (C2)
3. Match the last authorized failover exercise report and its approved plan to the current pair. Compare the exercised membership and roles with the inventory and note intervening changes. — Expected result: The report identifies the authorized scenario and its applicability to the current arrangement can be established. — Capture: Authorization, plan and report references, exercise date, participating members and differences from the current design. — Stop/continue: If authorization, report or applicability is unclear, mark exercise coverage unverified. Do not perform a failover to fill the gap. — Basis: S1, S2 (C1, C3)
4. Compare the reported observations for each exercised scenario with the plan's approved success criteria. Trace the report summary to the recorded outcomes. — Expected result: Each applicable criterion has a supported result distinct from the current synchronization assessment. — Capture: Criterion, report location, observed result and met, failed or unverified disposition. — Stop/continue: Retain failed results as gaps. Escalate absent criteria, untested outcomes or conflicting summaries rather than accepting an overall pass. — Basis: S1, S2 (C3)
5. Summarize readiness by pair for ISSM review. Link membership, synchronization and exercise gaps to the responsible follow-up owner and the evidence needed to reassess each gap. — Expected result: The assessment distinguishes observed failures from missing evidence and identifies what remains unresolved. — Capture: Pair assessment, gap references, escalation route, tracking identifier, owner and next verification action. — Stop/continue: Escalate unresolved gaps or missing ownership. Withhold a positive readiness assessment unless all applicable checks are supported. — Basis: S1, S2 (C4)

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
