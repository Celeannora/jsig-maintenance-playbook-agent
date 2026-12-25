# MRC-NET-011 — Network device AAA (TACACS+/RADIUS) authentication health check

> **Draft status** (grounded — Approach A, [Q19+](../../IMPROVEMENT-PLAN.md)). Not a Guide. Human review required before use.

## 1. Identification

| Field | Value |
|---|---|
| MRC Number | MRC-NET-011 |
| Network Infrastructure Calendar Task # | [11](../../NETWORK-INFRASTRUCTURE-TASKING.md#calendar) |
| System | Network Infrastructure (General) |
| Periodicity / Frequency | **Monthly** |
| Primary Tool(s) | TACACS+/RADIUS AAA server |

## 2. References

**JSIG relationship:** none — this is a pure network-infrastructure operational/functional-health task, not a JSIG control requirement. See [`NETWORK-INFRASTRUCTURE-TASKING.md`](../../NETWORK-INFRASTRUCTURE-TASKING.md#purpose-and-scope) for which tasks operationally support (without being required by) a nearby control family.

**Other references:** [NETWORK-INFRASTRUCTURE-TASKING.md](../../NETWORK-INFRASTRUCTURE-TASKING.md#calendar) (source row) · [ROLE-CROSSWALK.md](../../ROLE-CROSSWALK.md) (Responsible/Accountable mapping) · [ESCALATION-MATRIX.md](../../templates/ESCALATION-MATRIX.md) (CAT-tier SLA/routing, if a finding results in a security-relevant exception) · [GAP-ANALYSIS.md](https://github.com/Celeannora/jsig-maintenance-playbook-agent/blob/2d7676a64894f4827853dd2ed1a5e1576a4a2ecb/execution-plan/GAP-ANALYSIS.md) (why this calendar exists)

**Grounding:** Calendar row 11 governs scope, RACI and frequency.
- [microsoft-learn-nps-radius.md](../../../reference/external-sources/microsoft-learn-nps-radius.md): Where NPS is deployed, compare server acceptance and rejection records; these do not establish TACACS+ or device health.
- [_EXECUTION-PATTERNS.md](../../../execution-plan/runbooks/_EXECUTION-PATTERNS.md): Use shared evidence handling rules; not a device manual.

## 3. Personnel / RACI

| Responsible (executes) | Accountable | Consulted | Informed |
|---|---|---|---|
| Network Administrator | **ISSM** | ISSO | AO/DAO |

## 4. Safety / Handling Precautions

No physical hazard is inherent to this task. Changes to production switch, router, or firewall configuration (including failover/HA tests that may trigger an actual cutover) must follow the organization's standard change-control/maintenance-window process. Do not export device configuration, credentials, or diagnostic output to unauthorized media or systems.

## 5. Procedure

**Pattern A — Automated Monitoring / Scan Confirmation** (read-only evidence review for this Draft)

**Cisco gap flag:** For Network device AAA (TACACS+/RADIUS) authentication health check, obtain verified Cisco evidence-collection documentation for the deployed platform and release before device-side verification. No CLI is authorized here.

**ODP flag:** Use only locally approved criteria, thresholds and sampling rules. Stop and record a gap if required criteria are missing.

**Evidence key (Section 2):** S1: NETWORK-INFRASTRUCTURE-TASKING.md; S2: microsoft-learn-nps-radius.md; S3: _EXECUTION-PATTERNS.md. C references identify the numbered [authoring checks](../../../automation/worker.py) for calendar row 11 (CHECKS), not control requirements.

1. Match each network device in the approved inventory to the local AAA service map by stable device identifier. Identify the intended authentication paths and servers for the review period. — Expected result: Each device maps unambiguously to its applicable RADIUS or TACACS+ services, including any alternate paths. — Capture: Inventory and service map revisions, review period and device to service matches. — Stop/continue: Keep missing or conflicting assignments unverified and refer them to the service owner. Continue with confirmed matches. — Basis: S1, S3 (C1)
2. For each RADIUS path, compare accepted and rejected attempts in existing server records with the intended policy. Where NPS is used, review the Windows Security log for the matched request policy, network policy and Reason Code text. — Expected result: The recorded policy and reason explain the outcome. A policy rejection alone does not establish an outage, and acceptance does not prove device health. — Capture: Device and server references, event times, policy names, outcomes and reason codes without personal details. — Stop/continue: Flag unexpected acceptance, unexplained rejection or missing audit evidence. Leave paths without attributable attempts unverified. — Basis: S1, S2 (C2, C4)
3. For each intended TACACS+ path, compare existing TACACS+ service audit records with the mapped device, server and applicable local authentication policy. — Expected result: The service records independently account for the observed attempts and outcomes. NPS records cannot establish TACACS+ health. — Capture: TACACS+ audit references, matched device, server, timestamps and any outcome discrepancies. — Stop/continue: Do not substitute RADIUS results for missing TACACS+ evidence. Mark ambiguous matches and unobserved paths unverified. — Basis: S1, S2 (C3)
4. Reconcile the path findings with available device audit records and approved service notices for the same period. Separate documented policy denials from unexplained authentication failures. — Expected result: Each path has a supported outcome or an explicit evidence gap. A working alternate path does not clear a primary path failure. — Capture: File the path findings, supporting record references and exception tracking references in the approved evidence location. — Stop/continue: Escalate unexplained failures, unexpected acceptance and missing audit evidence under local procedures. Stop short of a pass for any unresolved path. — Basis: S1, S3 (C4)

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
