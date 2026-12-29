# MRC-NET-004 — Firewall configuration and rule-set backup verification

> **Draft status** (grounded — Approach A, [Q19+](../../IMPROVEMENT-PLAN.md)). Not a Guide. Human review required before use.

## 1. Identification

| Field | Value |
|---|---|
| MRC Number | MRC-NET-004 |
| Network Infrastructure Calendar Task # | [4](../../NETWORK-INFRASTRUCTURE-TASKING.md#calendar) |
| System | Network Infrastructure (Firewalls) |
| Periodicity / Frequency | **Weekly** |
| Primary Tool(s) | Firewall management console / configuration management tool |

## 2. References

**JSIG relationship:** none — this is a pure network-infrastructure operational/functional-health task, not a JSIG control requirement. See [`NETWORK-INFRASTRUCTURE-TASKING.md`](../../NETWORK-INFRASTRUCTURE-TASKING.md#purpose-and-scope) for which tasks operationally support (without being required by) a nearby control family.

**Other references:** [NETWORK-INFRASTRUCTURE-TASKING.md](../../NETWORK-INFRASTRUCTURE-TASKING.md#calendar) (source row) · [ROLE-CROSSWALK.md](../../ROLE-CROSSWALK.md) (Responsible/Accountable mapping) · [ESCALATION-MATRIX.md](../../templates/ESCALATION-MATRIX.md) (CAT-tier SLA/routing, if a finding results in a security-relevant exception) · [GAP-ANALYSIS.md](https://github.com/Celeannora/jsig-maintenance-playbook-agent/blob/2d7676a64894f4827853dd2ed1a5e1576a4a2ecb/execution-plan/GAP-ANALYSIS.md) (why this calendar exists)

**Grounding:** Calendar row 4 governs scope, RACI and frequency.
- [MRC-NET-002.md](../../../execution-plan/mrc-cards/network-infra/MRC-NET-002.md): Backup history and change reconciliation by analogy only. Missing history requires immediate escalation. Use the approved local backup schedule and change policy, never the review frequency, to judge recency.
- [_EXECUTION-PATTERNS.md](../../../execution-plan/runbooks/_EXECUTION-PATTERNS.md): Use shared evidence handling rules; not a device manual.

## 3. Personnel / RACI

| Responsible (executes) | Accountable | Consulted | Informed |
|---|---|---|---|
| Network Administrator | **ISSM** | ISSO | AO/DAO |

## 4. Safety / Handling Precautions

No physical hazard is inherent to this task. Changes to production switch, router, or firewall configuration (including failover/HA tests that may trigger an actual cutover) must follow the organization's standard change-control/maintenance-window process. Do not export device configuration, credentials, or diagnostic output to unauthorized media or systems.

## 5. Procedure

**Pattern B — Manual Review of a List or Log** (read-only evidence review for this Draft)

**Cisco gap flag:** For Firewall configuration and rule-set backup verification, obtain verified Cisco evidence-collection documentation for the deployed platform and release before device-side verification. No CLI is authorized here.

**ODP flag:** Use only locally approved criteria, thresholds and sampling rules. Stop and record a gap if required criteria are missing.

**Evidence key (Section 2):** S1: NETWORK-INFRASTRUCTURE-TASKING.md; S2: MRC-NET-002.md; S3: _EXECUTION-PATTERNS.md. C references identify the numbered [authoring checks](../../../automation/worker.py) for calendar row 4 (CHECKS), not control requirements.

1. Obtain a current authoritative inventory of in-scope production firewalls independent of the backup mechanism from an approved source, then reconcile it by stable identifier against a separate export of managed devices in the firewall management console or configuration management tool. — Expected result: Every inventory identifier matches a managed device entry, with missing, unmatched and ambiguous matches flagged for review. — Capture: Inventory source and timestamp, stable identifiers, managed-device export and reconciliation result showing missing, unmatched and ambiguous entries. — Stop/continue: Continue only for confirmed matches; if no independent inventory is available, stop and mark coverage unverified. — Basis: S1, S2 (C1)
2. For each covered firewall, review configuration backups and rule-set backups separately, recording the latest attempt outcome apart from the last successful backup timestamp for each backup type. — Expected result: Failed, partial and skipped attempts are recorded as attempts and never count as successes, are flagged as latest non-success attempts, and configuration and rule-set results remain distinct. — Capture: Per firewall and per backup type, latest attempt outcome, flag for a latest non-success attempt, last successful backup timestamp, disposition for a latest non-success attempt, and the source record reviewed. — Stop/continue: Carry forward only confirmed successful timestamps for recency and change checks; leave a type without a confirmed success or with a latest non-success attempt unverified for recency and change checks until its disposition is recorded. — Basis: S2 (C2, C7)
3. Judge recency for each firewall and backup type against the approved local backup schedule or policy, not the review cadence, and record the criteria applied with the success time reviewed. — Expected result: Recency is supported where the approved schedule or policy criteria are present and met, and remains unverified where those criteria are missing. — Capture: Approved schedule or policy reference used, success time compared, and recency decision for configuration and rule-set backups separately. — Stop/continue: Mark recency unverified and request clarification when criteria are missing; do not assign a pass or deadline from the review cadence. — Basis: S2 (C3, C7)
4. At discovery of missing history or unexplained backup loss for a firewall or backup type, stop reliance on incomplete evidence, escalate immediately through approved channels, and preserve the records reviewed. — Expected result: Missing history or unexplained backup loss is escalated at discovery, with incomplete evidence left unverified and never a pass. — Capture: Discovery record, affected firewall and backup type, evidence reviewed, escalation reference and decision to leave the check unverified. — Stop/continue: Escalate immediately and keep the affected check unverified until approved evidence resolves the gap; do not close it as successful. — Basis: S2 (C4)
5. Reconcile each approved change requiring a backup by policy with post-change backup evidence, comparing effective time, post-change success and deadline for configuration and rule-set backups separately. — Expected result: Change evidence shows satisfied status when post-change success falls on time, pending status when no success exists before the deadline, and overdue status when no success exists after the deadline. — Capture: Change approval and effective time, applicable deadline, post-change success time per backup type, and comparison outcome. — Stop/continue: Record a late success without erasing the missed deadline, and leave timing unverified when timing evidence is missing. — Basis: S2 (C5, C7)
6. Verify exception approval and expiry for each recorded exception affecting a firewall backup check, confirming approval authority and expiry through approved records and noting tracking references. — Expected result: Approved exceptions show valid approval and unexpired status, while expired exceptions are flagged for follow-up. — Capture: Exception identifier, approval evidence, expiry, status, follow-up flag and tracking reference. — Stop/continue: Flag expired exceptions for follow-up and retain their tracking references; do not treat an expired exception as covering a later backup gap. — Basis: S2 (C6)
7. Assemble the evidence package from the capture items for each firewall and backup type, recording outcome, success time and decision separately for configuration and rule-set backups, with a configuration result never proving a rule-set result and vice versa. — Expected result: The package supports a decision for each firewall and backup type, with unverified items remaining unverified rather than inferred as passes. — Capture: Artifact list, repository path, retention basis and chain-of-custody note for the evidence package, plus per-type outcome, success time and decision. — Stop/continue: Accept only decisions supported by reviewed records; keep any unverified configuration or rule-set check open for follow-up and escalation as recorded. — Basis: S2, S3 (C7, C4)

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
