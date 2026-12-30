# MRC-NET-006 — Router firmware/OS version currency review

> **Draft status** (grounded — Approach A, [Q19+](../../IMPROVEMENT-PLAN.md)). Not a Guide. Human review required before use.

## 1. Identification

| Field | Value |
|---|---|
| MRC Number | MRC-NET-006 |
| Network Infrastructure Calendar Task # | [6](../../NETWORK-INFRASTRUCTURE-TASKING.md#calendar) |
| System | Network Infrastructure (Switches/Routers) |
| Periodicity / Frequency | **Monthly** |
| Primary Tool(s) | Primary sources are record and baseline review, and Network device CLI (firmware/version inventory) use is conditional on Cisco documentation verification before device-side collection. |

## 2. References

**JSIG relationship:** none — this is a pure network-infrastructure operational/functional-health task, not a JSIG control requirement. See [`NETWORK-INFRASTRUCTURE-TASKING.md`](../../NETWORK-INFRASTRUCTURE-TASKING.md#purpose-and-scope) for which tasks operationally support (without being required by) a nearby control family.

**Other references:** [NETWORK-INFRASTRUCTURE-TASKING.md](../../NETWORK-INFRASTRUCTURE-TASKING.md#calendar) (source row) · [ROLE-CROSSWALK.md](../../ROLE-CROSSWALK.md) (Responsible/Accountable mapping) · [ESCALATION-MATRIX.md](../../templates/ESCALATION-MATRIX.md) (CAT-tier SLA/routing, if a finding results in a security-relevant exception) · [GAP-ANALYSIS.md](https://github.com/Celeannora/jsig-maintenance-playbook-agent/blob/2d7676a64894f4827853dd2ed1a5e1576a4a2ecb/execution-plan/GAP-ANALYSIS.md) (why this calendar exists)

**Grounding:** Calendar row 6 governs scope, RACI and frequency.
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

**Cisco gap flag:** For Router firmware/OS version currency review, obtain verified Cisco evidence-collection documentation for the deployed platform and release before device-side verification. No CLI is authorized here.

**ODP flag:** Use only locally approved criteria, thresholds and sampling rules. Stop and record a gap if required criteria are missing.

**Evidence key (Section 2):** S1: NETWORK-INFRASTRUCTURE-TASKING.md; S2: tenable-nessus-user-guide.md; S3: tenable-nessus-offline-updates.md; S4: _EXECUTION-PATTERNS.md. C references identify the numbered [authoring checks](../../../automation/worker.py) for calendar row 6 (CHECKS), not control requirements.

1. Match each router in the current independent device inventory by stable identifier to a dated, approved record of the hardware model and installed firmware or operating system version. Distinguish the running release from a staged image. — Expected result: Every in-scope router maps to an unambiguous model and installed version. Neither a staged image nor a scan target list establishes the running version. — Capture: Inventory source and date, router identifier, model, installed release, observation time and record reference. — Stop/continue: Stop if independent scope is unavailable. Flag missing, conflicting, stale or ambiguous records as unknown and request current evidence. Continue for verified routers. — Basis: S1, S4 (C1)
2. Select the approved platform baseline applicable to the router model and release family at review time. Compare the full installed version, including any build suffix, with the permitted releases. — Expected result: A permitted version matches the baseline. An unlisted release is a variance even if it appears newer. — Capture: Baseline reference, revision and effective date, applicable release criteria, installed version and result by router. — Stop/continue: If the baseline is missing, ambiguous or not applicable, record currency as unknown and request clarification. Route confirmed deviations for exception review without changing the router. — Basis: S1, S4 (C2)
3. Where existing Nessus compliance results are available, match the router, check scope and scan time to the version record. Review Pass, Fail and Warning results separately from the firmware comparison. — Expected result: A relevant check can corroborate or challenge the recorded version. An inconclusive scan is not proof of currency or a confirmed version mismatch. — Capture: Scan reference, router identifier, check name, result, observation time and any conflict with the installed version record. — Stop/continue: Investigate relevant warnings or failures against independent evidence. If records contradict each other, keep currency unknown until reconciled. Never substitute a scan pass for a baseline comparison. — Basis: S2, S4 (C3)
4. For offline Nessus evidence, compare the plugin update record applicable at scan time with approved local plugin currency criteria. — Expected result: Plugin currency describes the scanner, not the router firmware. A later update does not establish plugin status at scan time. — Capture: Plugin set reference, criteria reference, revision and effective date, update date, scan date and any limitation on the observation. — Stop/continue: If plugin currency cannot be established, flag the limitation and do not rely on the scan to resolve a version gap. Retain the independent baseline result separately. — Basis: S2, S3 (C3)
5. Reconcile each router variance with the exception register. Check approval, covered device and release, effective dates and expiry. Account for every inventory entry in the review record. — Expected result: Each router has a baseline match, a documented deviation or an unresolved evidence gap. An approved exception does not turn a deviation into a match. — Capture: File the comparison and evidence references, reviewer, review date, exception approval and expiry, tracking reference, responsible owner and follow-up date. — Stop/continue: Escalate unapproved, expired or out-of-scope deviations. Track valid exceptions through expiry and unknowns until verified. Submit the record for ISSM review without counting unknowns as current. — Basis: S1, S4 (C4)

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
