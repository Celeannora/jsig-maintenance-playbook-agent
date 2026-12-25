# MRC-NET-010 — Network device out-of-band (OOB) management access health check

> **Draft status** (grounded — Approach A, [Q19+](../../IMPROVEMENT-PLAN.md)). Not a Guide. Human review required before use.

## 1. Identification

| Field | Value |
|---|---|
| MRC Number | MRC-NET-010 |
| Network Infrastructure Calendar Task # | [10](../../NETWORK-INFRASTRUCTURE-TASKING.md#calendar) |
| System | Network Infrastructure (General) |
| Periodicity / Frequency | **Daily** |
| Primary Tool(s) | Out-of-band management appliance / console server |

## 2. References

**JSIG relationship:** none — this is a pure network-infrastructure operational/functional-health task, not a JSIG control requirement. See [`NETWORK-INFRASTRUCTURE-TASKING.md`](../../NETWORK-INFRASTRUCTURE-TASKING.md#purpose-and-scope) for which tasks operationally support (without being required by) a nearby control family.

**Other references:** [NETWORK-INFRASTRUCTURE-TASKING.md](../../NETWORK-INFRASTRUCTURE-TASKING.md#calendar) (source row) · [ROLE-CROSSWALK.md](../../ROLE-CROSSWALK.md) (Responsible/Accountable mapping) · [ESCALATION-MATRIX.md](../../templates/ESCALATION-MATRIX.md) (CAT-tier SLA/routing, if a finding results in a security-relevant exception) · [GAP-ANALYSIS.md](https://github.com/Celeannora/jsig-maintenance-playbook-agent/blob/2d7676a64894f4827853dd2ed1a5e1576a4a2ecb/execution-plan/GAP-ANALYSIS.md) (why this calendar exists)

**Grounding:** Calendar row 10 governs scope, RACI and frequency.
- [_EXECUTION-PATTERNS.md](../../../execution-plan/runbooks/_EXECUTION-PATTERNS.md): Use shared evidence handling rules; not a device manual.

## 3. Personnel / RACI

| Responsible (executes) | Accountable | Consulted | Informed |
|---|---|---|---|
| Network Administrator | **ISSM** | ISSO | AO/DAO |

## 4. Safety / Handling Precautions

No physical hazard is inherent to this task. Changes to production switch, router, or firewall configuration (including failover/HA tests that may trigger an actual cutover) must follow the organization's standard change-control/maintenance-window process. Do not export device configuration, credentials, or diagnostic output to unauthorized media or systems.

## 5. Procedure

**Pattern A — Automated Monitoring / Scan Confirmation** (read-only evidence review for this Draft)

**Cisco gap flag:** For Network device out-of-band (OOB) management access health check, obtain verified Cisco evidence-collection documentation for the deployed platform and release before device-side verification. No CLI is authorized here.

**ODP flag:** Use only locally approved criteria, thresholds and sampling rules. Stop and record a gap if required criteria are missing.

**Evidence key (Section 2):** S1: NETWORK-INFRASTRUCTURE-TASKING.md; S2: _EXECUTION-PATTERNS.md. C references identify the numbered [authoring checks](../../../automation/worker.py) for calendar row 10 (CHECKS), not control requirements.

1. Map each network device in the approved inventory to its expected out-of-band management endpoint using the authorized path diagram and console server or appliance assignments. — Expected result: The records identify the intended endpoint and document how the management path remains independent of the production path. — Capture: Device and endpoint identifiers, mapping reference and any discrepancy in path assignment or independence. — Stop/continue: Flag missing or ambiguous mappings for the inventory owner. Do not substitute an in-band connection for an unverified out-of-band path. — Basis: S1, S2 (C1)
2. Compare existing access records with the expected management path for each mapped device. Trace the recorded route through the appliance or console server to the intended endpoint. — Expected result: The recorded outcome belongs to the correct device and path. Access to the appliance alone does not establish access to the target. — Capture: Event reference, observation time, target identifier, path match and recorded outcome without session contents. — Stop/continue: Set aside events for a different path. If the target or outcome is unclear, mark access unverified and request supporting records. Do not attempt a connection. — Basis: S1, S2 (C2)
3. Compare the latest monitoring observation time with its collection time and the approved freshness criteria. Review collector health and reporting gaps alongside the access events. — Expected result: The observation itself is current and collection is accounted for. Recent receipt of an old observation does not make it current. — Capture: Observation and receipt times, collector health reference, last usable result and any reporting gap. — Stop/continue: Route stale or missing monitoring to its owner. Do not infer an access failure or a healthy path from silence. Retain any independently documented failure for review. — Basis: S1, S2 (C3)
4. Correlate reported access failures with current endpoint events, approved maintenance records and incident reports for the same path. Distinguish an access denial from evidence of path loss. — Expected result: The event sequence identifies a confirmed outage, a documented restriction or an unresolved access problem without assuming the cause. — Capture: Affected path, event sequence, failure category and related maintenance or incident reference. — Stop/continue: Escalate confirmed unavailability or unexplained failures. Keep conflicting results open for investigation rather than treating an earlier success as proof of recovery. — Basis: S1, S2 (C2, C3, C4)
5. Record the assessment for each expected path in the approved evidence repository. Link unavailable or unverified paths to the responsible follow-up owner and the evidence needed to confirm recovery. — Expected result: The record separates access faults from monitoring gaps and identifies who will verify the affected endpoint. — Capture: Path identifier, assessment, evidence location, escalation reference, owner and outstanding verification. — Stop/continue: Escalate gaps without an owner to the ISSM. Submit a healthy assessment only where current path-specific evidence meets local criteria. — Basis: S1, S2 (C4)

## 6. Validation, Evidence, Findings, Escalation, Closure

Full canonical language for these five sections is defined once in [`runbooks/_EXECUTION-PATTERNS.md`](../../runbooks/_EXECUTION-PATTERNS.md#standard-sections-610-shared-across-every-task-in-every-role-runbook-unless-a-task-explicitly-overrides-one) and applies here too. Task-specific values for this card:

| Field | Value |
|---|---|
| Reviewed By (Validation) | ISSM |
| Repository Path (Evidence Package) | _fill in: local ticketing/GRC or file-share path used for this cycle_ |
| Escalation Routing | If a check surfaces a security-relevant finding (not just an operational outage), route it through [`ESCALATION-MATRIX.md`](../../templates/ESCALATION-MATRIX.md)'s CAT tiers; a purely operational/availability issue (e.g., a failed HA failover test, a full config-backup job) follows the organization's standard IT incident process instead |
| Next Due Date (Closure) | This task's frequency (**Daily**) advanced one cycle from the Actual Completion Date below |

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
