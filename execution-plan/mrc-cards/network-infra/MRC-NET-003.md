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

1. Obtain the approved asset inventory and independent baseline for Router configuration backup verification. Do not derive scope from the tool output or successful records. — Expected result: Every in-scope asset is identified. — Capture: Inventory source, version and reviewer. — Stop/continue: Stop and report missing scope or approval.
2. Match each asset to its weekly cycle records, including failed and absent results. Use approved plans and previous reports only; never trigger a cutover. — Expected result: Evidence or an explicit gap for every asset. — Capture: Asset, source, timestamp and exceptions. — Stop/continue: Stop and escalate incomplete coverage; never mark missing evidence as a pass.
3. Compare the approved router scope list against the approved closure record set for the current review period — Expected result: Each router scope item has a matching closure entry with no unexplained additions or removals — Capture: Approved router scope list and approved closure record set only, held as read only evidence — Stop/continue: Continue to the backup comparison when router scope and closure agree line by line
4. Review approved backup scope entries against approved closure entries covering the same review period — Expected result: Every backup scope item carries an approved closure entry and no closure entry lacks scope — Capture: Approved backup scope entries paired with approved closure entries, no observed results added — Stop/continue: Stop on any backup closure entry that lacks approved scope coverage
5. Verify router and backup scope items against the approved local schedule and change policy records — Expected result: Approved schedule and change policy records support each router and backup closure entry — Capture: Approved local schedule and change policy records only — Stop/continue: Continue after scope and closure agree for all router and backup items
6. Reconcile any unexplained router or backup closure entry with approved change and coverage records — Expected result: Unexplained router or backup closure entries are identified as approved changes or as findings — Capture: Approved change records and approved coverage records tied to the flagged entry — Stop/continue: Stop and escalate every unexplained router or backup closure entry
7. Reconcile exceptions with approved changes and prior findings. Route security findings per section 6 and operational issues through the incident process. — Expected result: Every discrepancy has a disposition. — Capture: Rationale, owner and tracking ID. — Stop/continue: Stop and escalate suspected unauthorized changes immediately.
8. File the cycle record and retain the approved baseline for comparison. — Expected result: Evidence available for ISSM review. — Capture: Reviewer, date, findings and tracking references. — Stop/continue: Continue to sign-off only after all gaps are documented.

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
