# MRC-NET-014 — Network device SSH host-key and management-certificate currency check

> **Draft status** (grounded — Approach A, [Q19+](../../IMPROVEMENT-PLAN.md)). Not a Guide. Human review required before use.

## 1. Identification

| Field | Value |
|---|---|
| MRC Number | MRC-NET-014 |
| Network Infrastructure Calendar Task # | [14](../../NETWORK-INFRASTRUCTURE-TASKING.md#calendar) |
| System | Network Infrastructure (General) |
| Periodicity / Frequency | **Quarterly** |
| Primary Tool(s) | Network device CLI (SSH host key / certificate management) |

## 2. References

**JSIG relationship:** none — this is a pure network-infrastructure operational/functional-health task, not a JSIG control requirement. See [`NETWORK-INFRASTRUCTURE-TASKING.md`](../../NETWORK-INFRASTRUCTURE-TASKING.md#purpose-and-scope) for which tasks operationally support (without being required by) a nearby control family.

**Other references:** [NETWORK-INFRASTRUCTURE-TASKING.md](../../NETWORK-INFRASTRUCTURE-TASKING.md#calendar) (source row) · [ROLE-CROSSWALK.md](../../ROLE-CROSSWALK.md) (Responsible/Accountable mapping) · [ESCALATION-MATRIX.md](../../templates/ESCALATION-MATRIX.md) (CAT-tier SLA/routing, if a finding results in a security-relevant exception) · [GAP-ANALYSIS.md](https://github.com/Celeannora/jsig-maintenance-playbook-agent/blob/2d7676a64894f4827853dd2ed1a5e1576a4a2ecb/execution-plan/GAP-ANALYSIS.md) (why this calendar exists)

**Grounding:** Calendar row 14 governs scope, RACI and frequency.
- [microsoft-learn-pki-certificate-management.md](../../../reference/external-sources/microsoft-learn-pki-certificate-management.md): Use certificate expiry evidence where available; review SSH host-key records separately.
- [_EXECUTION-PATTERNS.md](../../../execution-plan/runbooks/_EXECUTION-PATTERNS.md): Use shared evidence handling rules; not a device manual.

## 3. Personnel / RACI

| Responsible (executes) | Accountable | Consulted | Informed |
|---|---|---|---|
| Network Administrator | **ISSM** | ISSO | AO/DAO |

## 4. Safety / Handling Precautions

No physical hazard is inherent to this task. Changes to production switch, router, or firewall configuration (including failover/HA tests that may trigger an actual cutover) must follow the organization's standard change-control/maintenance-window process. Do not export device configuration, credentials, or diagnostic output to unauthorized media or systems.

## 5. Procedure

**Pattern B — Manual Review of a List or Log** (read-only evidence review for this Draft)

**Cisco gap flag:** For Network device SSH host-key and management-certificate currency check, obtain verified Cisco evidence-collection documentation for the deployed platform and release before device-side verification. No CLI is authorized here.

**ODP flag:** Use only locally approved criteria, thresholds and sampling rules. Stop and record a gap if required criteria are missing.

**Evidence key (Section 2):** S1: NETWORK-INFRASTRUCTURE-TASKING.md; S2: microsoft-learn-pki-certificate-management.md; S3: _EXECUTION-PATTERNS.md. C references identify the numbered [authoring checks](../../../automation/worker.py) for calendar row 14 (CHECKS), not control requirements.

1. Map each in-scope network device in the approved inventory to its management endpoints and the SSH host keys and management certificates expected on each. Match dated observation records by device and endpoint. — Expected result: Each expected credential has an unambiguous record. A service marked not applicable has a documented basis. — Capture: Inventory version, endpoint references, expected credential types, observation dates and gaps or duplicate matches. — Stop/continue: Stop the affected comparison and escalate missing or ambiguous identity evidence as unverified. Continue with independently matched records. — Basis: S1, S3 (C1, C4)
2. Compare each recorded SSH host-key fingerprint with the approved baseline for that endpoint and key type. For differences, check the authorized change for the replacement fingerprint and effective date. — Expected result: Comparable fingerprints match the identity approved at the observation date. A change record covers the specific device and replacement. — Capture: Host-key record references, key type, comparison outcome and relevant change reference. Retain no private key material. — Stop/continue: Escalate unapproved replacements or unverifiable fingerprints. Do not accept a changed key solely because maintenance was scheduled. — Basis: S1, S3 (C2, C4)
3. Compare the recorded management certificate identity and covered names with the approved endpoint identity. Trace any replacement to its authorized issuance or renewal record. — Expected result: The recorded certificate covers the intended endpoint and the assigned certificate matches the approved issuance record. — Capture: Endpoint reference, certificate identifier, name comparison and issuance or replacement reference. — Stop/continue: Escalate identity mismatches, unapproved replacements and unverifiable identities. A matching SSH fingerprint cannot establish certificate identity. — Basis: S1, S3 (C3, C4)
4. Compare the management certificate NotAfter expiry with the review timestamp on a common time basis. Check any approved local renewal criteria separately. — Expected result: Expiry and renewal status are recorded separately for the certificate assigned to the endpoint. — Capture: Certificate reference, expiry timestamp, time basis, review timestamp and applicable renewal decision. — Stop/continue: Escalate expired certificates and route approaching renewal under local policy. Mark missing or ambiguous dates unverified. Do not infer a renewal deadline from the review cadence. — Basis: S2, S3 (C3)
5. Review the existing trust validation report for the same certificate and management endpoint against the approved trust policy. Check that the report covers the current certificate rather than its predecessor. — Expected result: The report identifies the assigned certificate and records a successful trust decision under the applicable policy. — Capture: Validation report reference and date, policy reference and trust result alongside the separate identity and expiry findings. — Stop/continue: Escalate failed trust checks. Leave trust unverified if evidence is missing, stale or for a different certificate. Neither a future expiry nor an approved renewal proves trust. — Basis: S1, S3 (C3, C4)

## 6. Validation, Evidence, Findings, Escalation, Closure

Full canonical language for these five sections is defined once in [`runbooks/_EXECUTION-PATTERNS.md`](../../runbooks/_EXECUTION-PATTERNS.md#standard-sections-610-shared-across-every-task-in-every-role-runbook-unless-a-task-explicitly-overrides-one) and applies here too. Task-specific values for this card:

| Field | Value |
|---|---|
| Reviewed By (Validation) | ISSM |
| Repository Path (Evidence Package) | _fill in: local ticketing/GRC or file-share path used for this cycle_ |
| Escalation Routing | If a check surfaces a security-relevant finding (not just an operational outage), route it through [`ESCALATION-MATRIX.md`](../../templates/ESCALATION-MATRIX.md)'s CAT tiers; a purely operational/availability issue (e.g., a failed HA failover test, a full config-backup job) follows the organization's standard IT incident process instead |
| Next Due Date (Closure) | This task's frequency (**Quarterly**) advanced one cycle from the Actual Completion Date below |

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
