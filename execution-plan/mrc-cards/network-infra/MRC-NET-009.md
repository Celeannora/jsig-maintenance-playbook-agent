# MRC-NET-009 — Firewall HA pair/cluster failover readiness check

> **Draft status** (grounded — Approach A, [Q19+](../../IMPROVEMENT-PLAN.md)). Not a Guide. Human review required before use.

## 1. Identification

| Field | Value |
|---|---|
| MRC Number | MRC-NET-009 |
| Network Infrastructure Calendar Task # | [9](../../NETWORK-INFRASTRUCTURE-TASKING.md#calendar) |
| System | Network Infrastructure (Firewalls) |
| Periodicity / Frequency | **Monthly** |
| Primary Tool(s) | Firewall management console (HA/cluster failover test) |

## 2. References

**JSIG relationship:** none — this is a pure network-infrastructure operational/functional-health task, not a JSIG control requirement. See [`NETWORK-INFRASTRUCTURE-TASKING.md`](../../NETWORK-INFRASTRUCTURE-TASKING.md#purpose-and-scope) for which tasks operationally support (without being required by) a nearby control family.

**Other references:** [NETWORK-INFRASTRUCTURE-TASKING.md](../../NETWORK-INFRASTRUCTURE-TASKING.md#calendar) (source row) · [ROLE-CROSSWALK.md](../../ROLE-CROSSWALK.md) (Responsible/Accountable mapping) · [ESCALATION-MATRIX.md](../../templates/ESCALATION-MATRIX.md) (CAT-tier SLA/routing, if a finding results in a security-relevant exception) · [GAP-ANALYSIS.md](https://github.com/Celeannora/jsig-maintenance-playbook-agent/blob/2d7676a64894f4827853dd2ed1a5e1576a4a2ecb/execution-plan/GAP-ANALYSIS.md) (why this calendar exists)

**Grounding:** Calendar row 9 governs scope, RACI and frequency.
- [_EXECUTION-PATTERNS.md](../../../execution-plan/runbooks/_EXECUTION-PATTERNS.md): Use shared evidence handling rules; not a device manual.

## 3. Personnel / RACI

| Responsible (executes) | Accountable | Consulted | Informed |
|---|---|---|---|
| Network Administrator | **ISSM** | ISSO | AO/DAO |

## 4. Safety / Handling Precautions

No physical hazard is inherent to this task. Changes to production switch, router, or firewall configuration (including failover/HA tests that may trigger an actual cutover) must follow the organization's standard change-control/maintenance-window process. Do not export device configuration, credentials, or diagnostic output to unauthorized media or systems.

## 5. Procedure

**Pattern D — Test / Exercise** (read-only evidence review for this Draft)

**Cisco gap flag:** For Firewall HA pair/cluster failover readiness check, obtain verified Cisco evidence-collection documentation for the deployed platform and release before device-side verification. No CLI is authorized here.

**ODP flag:** Use only locally approved criteria, thresholds and sampling rules. Stop and record a gap if required criteria are missing.

**Evidence key (Section 2):** S1: NETWORK-INFRASTRUCTURE-TASKING.md; S2: _EXECUTION-PATTERNS.md. C references identify the numbered [authoring checks](../../../automation/worker.py) for calendar row 9 (CHECKS), not control requirements.

1. Match each firewall HA pair or cluster in the approved inventory to the latest membership and role records. Reconcile differences against authorized changes. — Expected result: The observed members and their roles match the documented design or an approved transition. — Capture: Group and member identifiers, intended and recorded roles, observation time and change reference. — Stop/continue: Flag missing or unexpected members and conflicting roles. Withhold readiness for the affected group until reconciled. — Basis: S1, S2 (C1)
2. Review existing synchronization reports for each required member and state category. Compare observation times with the approved freshness criteria before interpreting status. — Expected result: Current records agree on synchronization for each required category. A healthy membership record alone does not establish synchronization. — Capture: Member, category, report reference, observation time and status, including stale or absent readings. — Stop/continue: Escalate a current synchronization fault. Mark stale, missing or contradictory evidence unverified and request clarification from the evidence owner. — Basis: S1, S2 (C2)
3. Trace the last authorized failover exercise report to its approval and compare the tested members, roles and scenario with the current design and subsequent change history. — Expected result: The report covers the group under review and remains applicable under local criteria. — Capture: Exercise date, authorization and report references, tested scope and any changes affecting applicability. — Stop/continue: If coverage or authorization is unclear, record the gap and seek an applicable report. Do not perform failover. — Basis: S1, S2 (C3)
4. Compare the recorded exercise observations with each approved success criterion. Check the underlying results rather than relying on the report summary. — Expected result: Each criterion has a traceable result that supports the reported outcome. — Capture: Criterion, expected and observed outcomes, report location and any unresolved exception reference. — Stop/continue: Escalate unmet criteria. Record absent or ambiguous results as unverified. A successful exercise does not outweigh a current fault. — Basis: S1, S2 (C3, C4)
5. Summarize readiness by firewall group using the membership, synchronization and exercise findings. File the evidence references in the approved repository and identify the follow-up owner for each gap. — Expected result: The assessment distinguishes demonstrated failures from evidence gaps and identifies what would resolve each open finding. — Capture: Group assessment, evidence location, open finding, escalation reference, owner and evidence needed for reassessment. — Stop/continue: Submit supported results for review. Escalate unresolved gaps or unclear ownership to the ISSM and withhold a positive readiness finding for the affected group. — Basis: S1, S2 (C4)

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
