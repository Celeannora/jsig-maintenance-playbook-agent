# MRC-NET-003 — Router configuration backup verification

> **Draft status** (grounded — Approach A, [Q19+](../../IMPROVEMENT-PLAN.md)). Not a Guide. Human review required before use.

## 1. Identification

| Field | Value |
|---|---|
| MRC Number | MRC-NET-003 |
| Network Infrastructure Calendar Task # | [3](../../NETWORK-INFRASTRUCTURE-TASKING.md#calendar) |
| System | Network Infrastructure (Switches/Routers) |
| Periodicity / Frequency | **Weekly** |
| Primary Tool(s) | Network device CLI / configuration management tool |

## 2. References

**JSIG relationship:** none — this is a pure network-infrastructure operational/functional-health task, not a JSIG control requirement. See [`NETWORK-INFRASTRUCTURE-TASKING.md`](../../NETWORK-INFRASTRUCTURE-TASKING.md#purpose-and-scope) for which tasks operationally support (without being required by) a nearby control family.

**Other references:** [NETWORK-INFRASTRUCTURE-TASKING.md](../../NETWORK-INFRASTRUCTURE-TASKING.md#calendar) (source row) · [ROLE-CROSSWALK.md](../../ROLE-CROSSWALK.md) (Responsible/Accountable mapping) · [ESCALATION-MATRIX.md](../../templates/ESCALATION-MATRIX.md) (CAT-tier SLA/routing, if a finding results in a security-relevant exception) · [GAP-ANALYSIS.md](https://github.com/Celeannora/jsig-maintenance-playbook-agent/blob/2d7676a64894f4827853dd2ed1a5e1576a4a2ecb/execution-plan/GAP-ANALYSIS.md) (why this calendar exists)

**Grounding:** Calendar row 3 governs scope, RACI and frequency.
- [_EXECUTION-PATTERNS.md](../../../execution-plan/runbooks/_EXECUTION-PATTERNS.md): Use the shared review structure with approved local records.
- [MRC-NET-002.md](../../../execution-plan/mrc-cards/network-infra/MRC-NET-002.md): Backup history and change reconciliation by analogy only. Missing history requires immediate escalation. Use the approved local backup schedule and change policy, never the review frequency, to judge recency.

## 3. Personnel / RACI

| Responsible (executes) | Accountable | Consulted | Informed |
|---|---|---|---|
| Network Administrator | **ISSM** | ISSO | AO/DAO |

## 4. Safety / Handling Precautions

No physical hazard is inherent to this task. Changes to production switch, router, or firewall configuration (including failover/HA tests that may trigger an actual cutover) must follow the organization's standard change-control/maintenance-window process. Do not export device configuration, credentials, or diagnostic output to unauthorized media or systems.

## 5. Procedure

**Pattern B — Manual Review of a List or Log** (read-only evidence review for this Draft)

**Cisco gap flag:** For Router configuration backup verification, obtain verified Cisco evidence-collection documentation for the deployed platform and release before device-side verification. No CLI is authorized here.

**ODP flag:** Use only locally approved criteria, thresholds and sampling rules. Stop and record a gap if required criteria are missing.

**Evidence key (Section 2):** S1: NETWORK-INFRASTRUCTURE-TASKING.md; S2: MRC-NET-002.md; S3: _EXECUTION-PATTERNS.md. C references identify the numbered [authoring checks](../../../automation/worker.py) for calendar row 3 (CHECKS), not control requirements.

1. Obtain the current production router inventory from an authoritative source independent of the backup tool. Match each stable router identifier to the managed device export in both directions. — Expected result: Each in-scope router has a unique match. A managed list alone cannot establish coverage. — Capture: Inventory and export references, timestamps, matched identifiers and unresolved entries. — Stop/continue: If the inventory is unavailable, stop and report coverage as unverified. Immediately escalate each missing, unmatched or ambiguous device at discovery. Leave its coverage unverified and continue only for confirmed matches. — Basis: S1, S2 (C1)
2. For each matched router and required configuration backup type, read the job history. Record the latest attempt outcome separately from the last successful backup timestamp. — Expected result: Failed, partial and skipped attempts never count as successes. An earlier success does not clear a later failure. — Capture: Router identifier, backup type, job references, attempt time and outcome, last success time and any gaps. — Stop/continue: Stop the affected check and immediately escalate missing history or unexplained backup loss on discovery. Keep incomplete evidence unverified, never a pass. Flag unsuccessful attempts for follow-up even when a prior success exists. — Basis: S2 (C2, C4)
3. Compare each last successful backup with the approved local backup schedule and recency policy at review time, not with the weekly review cadence. — Expected result: The success falls within the applicable policy window or is flagged as stale. — Capture: Policy reference, review time, applicable window and recency result per router and backup type. — Stop/continue: Escalate newly stale backups. If the criteria or success time are missing, leave recency unverified and request clarification. Continue other independent checks. — Basis: S1, S2 (C3)
4. For each approved change requiring a backup under local policy, compare its effective time and deadline with the first successful backup covering that change. Include pending changes from earlier reviews. — Expected result: A post-change success by the deadline satisfies the requirement. A late success addresses the backup gap but the missed deadline remains a finding. — Capture: Router and change identifiers, effective time, policy deadline, backup reference, success time, review time and disposition. — Stop/continue: If timing evidence or history is incomplete, leave the check unverified. With complete history but no qualifying success, track as pending before the deadline and overdue once the deadline passes. Escalate overdue items and record late successes against the missed deadline. — Basis: S2 (C5)
5. Match each discrepancy to any documented exception. Verify approval, router and backup scope, effective dates and expiry. Reconcile the disposition list to the independent inventory before filing. — Expected result: Every router has a result or an explicit gap. A valid temporary exception explains a variance without changing the observed backup result. — Capture: File the comparison, reviewer and date, exception references, expiry, owner, tracking reference and follow-up date in the approved evidence repository. — Stop/continue: Escalate expired, unapproved or out-of-scope exceptions and track open findings. Keep unverified checks open for follow-up. Route security findings separately from operational failures for ISSM review. — Basis: S1, S2, S3 (C1, C6)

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
