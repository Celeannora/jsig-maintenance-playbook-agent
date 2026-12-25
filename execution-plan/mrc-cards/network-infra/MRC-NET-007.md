# MRC-NET-007 — Firewall firmware/OS version currency review

> **Draft status** (grounded — Approach A, [Q19+](../../IMPROVEMENT-PLAN.md)). Not a Guide. Human review required before use.

## 1. Identification

| Field | Value |
|---|---|
| MRC Number | MRC-NET-007 |
| Network Infrastructure Calendar Task # | [7](../../NETWORK-INFRASTRUCTURE-TASKING.md#calendar) |
| System | Network Infrastructure (Firewalls) |
| Periodicity / Frequency | **Monthly** |
| Primary Tool(s) | Firewall management console (firmware/version inventory) |

## 2. References

**JSIG relationship:** none — this is a pure network-infrastructure operational/functional-health task, not a JSIG control requirement. See [`NETWORK-INFRASTRUCTURE-TASKING.md`](../../NETWORK-INFRASTRUCTURE-TASKING.md#purpose-and-scope) for which tasks operationally support (without being required by) a nearby control family.

**Other references:** [NETWORK-INFRASTRUCTURE-TASKING.md](../../NETWORK-INFRASTRUCTURE-TASKING.md#calendar) (source row) · [ROLE-CROSSWALK.md](../../ROLE-CROSSWALK.md) (Responsible/Accountable mapping) · [ESCALATION-MATRIX.md](../../templates/ESCALATION-MATRIX.md) (CAT-tier SLA/routing, if a finding results in a security-relevant exception) · [GAP-ANALYSIS.md](https://github.com/Celeannora/jsig-maintenance-playbook-agent/blob/2d7676a64894f4827853dd2ed1a5e1576a4a2ecb/execution-plan/GAP-ANALYSIS.md) (why this calendar exists)

**Grounding:** Calendar row 7 governs scope, RACI and frequency.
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

**Cisco gap flag:** For Firewall firmware/OS version currency review, obtain verified Cisco evidence-collection documentation for the deployed platform and release before device-side verification. No CLI is authorized here.

**ODP flag:** Use only locally approved criteria, thresholds and sampling rules. Stop and record a gap if required criteria are missing.

**Evidence key (Section 2):** S1: NETWORK-INFRASTRUCTURE-TASKING.md; S2: tenable-nessus-user-guide.md; S3: tenable-nessus-offline-updates.md; S4: _EXECUTION-PATTERNS.md. C references identify the numbered [authoring checks](../../../automation/worker.py) for calendar row 7 (CHECKS), not control requirements.

1. Match the independent firewall inventory to the management console export by device identifier. Check the model and installed firmware or OS version for each member, not just the pair name. — Expected result: Each firewall maps uniquely to a dated observation of its installed version, distinct from any staged image. — Capture: Inventory and export references, observation date, identifier, model and installed version. — Stop/continue: Flag unmatched, duplicate or conflicting records. Stop the affected comparison if identity or installed version is uncertain. — Basis: S1, S4 (C1)
2. Compare the recorded version with the approved platform baseline applicable to that firewall model and software branch. Check observation freshness against local criteria. — Expected result: The applicable baseline identifies allowed versions. A newer release is not necessarily an approved release. — Capture: Baseline revision, applicable version rule, observed version and match, deviation or unknown status. — Stop/continue: Record unknown for stale observations or a missing or ambiguous baseline. Carry deviations to exception review. — Basis: S1, S4 (C2)
3. If Nessus results are supplied, match the relevant compliance check to the firewall and observation date. Review plugin currency separately from the device firmware comparison. — Expected result: The scan result describes the check performed. Plugin updates do not establish the installed firmware version. — Capture: Scan reference, check result, scan date and separate plugin currency evidence or unknown status. — Stop/continue: Keep warnings, inconclusive results and absent checks unverified. Escalate conflicting evidence rather than using a scan pass to override a deviation. — Basis: S2, S3, S4 (C3)
4. Match each deviation to the exception register by firewall identifier and version. Check scope, approval and expiry against the review date. — Expected result: An applicable current approval explains a deviation without changing the baseline comparison. — Capture: Exception reference, approver, covered version, expiry and follow-up owner or missing fields. — Stop/continue: Keep expired, unapproved or out-of-scope exceptions open for escalation. Do not use an exception to resolve an unknown version. — Basis: S1, S4 (C4)
5. Reconcile the findings back to the inventory and link unresolved evidence gaps and version deviations to follow-up records for ISSM review. — Expected result: Each firewall has a supported disposition and each open issue has an owner and a verifiable next action. — Capture: Device disposition, supporting references, tracking identifier, owner and evidence needed for reassessment. — Stop/continue: Escalate missing ownership or unresolved discrepancies. Report currency only where the approved baseline comparison supports it. — Basis: S1, S4 (C1, C2, C4)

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
