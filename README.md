<h1 align="center">🛡️ JSIG Operational Maintenance &amp; Sustainment Playbook</h1>

<p align="center">
  <img src="https://img.shields.io/badge/JSIG-Rev_4-blue" alt="JSIG Rev 4">
  <img src="https://img.shields.io/badge/NIST-80053_Rev_4-lightgrey" alt="NIST SP 800-53 Rev. 4">
  <img src="https://img.shields.io/badge/maintenance_tasks-212-informational" alt="212 maintenance tasks">
  <img src="https://img.shields.io/badge/check_scripts-77-blue" alt="77 check scripts">
  <img src="https://img.shields.io/badge/offline--first-brightgreen" alt="Offline-first">
</p>

<!-- badge counts verified 2026-12-22 — refresh when card/script totals change -->

---

This repository is an offline, network-agnostic reference and maintenance-planning package for systems governed by the Department of Defense / Intelligence Community **Joint Special Access Program (SAP) Implementation Guide (JSIG)**, 11 April 2016, Revision 4 — the Risk Management Framework (RMF) overlay for [NIST SP 800-53 Revision 4](https://csrc.nist.gov/CSRC/media/Projects/risk-management/800-53%20Downloads/800-53r4/800-53-rev4-controls.xml). The authoritative source document is the [JSIG PDF published by DCSA](https://www.dcsa.mil/portals/91/documents/ctp/nao/JSIG_2016April11_Final_(53Rev4).pdf).

**Scope and disclaimer.** The repository contains unclassified, general-framework material only: the public JSIG structure, publicly available cadence guidance from NIST, FedRAMP, DoD, IRS, and GSA, and derived planning artifacts. It contains no classified, program-specific, or controlled system data. It is a planning and reference resource. It is not an authorization package, and it does not replace organization-specific JSIG tailoring, organization-defined parameter (ODP) determination, or AO/ISSM approval.

## Repository layout

```
reference/          Control-family index, verbatim JSIG-source extractions, offline copies of all cited external sources, cadence research
playbooks/roles/    Operational playbooks for the 17 roles defined in JSIG §1.5
MAINTENANCE-PLAN.md Daily operations, per-family cadence tables, 112-task master calendar, roles matrix
execution-plan/     RACI matrix, role runbooks, 212 maintenance requirement cards (MRC), supporting tooling
PROGRESS.md         Implementation tracking checklist
AGENTS.md           Guidance for AI coding and planning agents working in this repository
manifest.txt        Flat file inventory
```

Maintenance requirement cards (MRCs) under `execution-plan/mrc-cards/` are this repository's work instructions for the recurring tasks in the master calendar; the MRC identifier scheme (`MRC-###`, `MRC-OPS-###`, `MRC-NET-###`) is project-internal.

## Usage

1. Clone the repository. Every source cited in `MAINTENANCE-PLAN.md` and the research files has an offline copy under `reference/external-sources/`; no network access is required after cloning.
2. Begin with `MAINTENANCE-PLAN.md` §1 (Executive Summary) and §1A (Daily Operations & Sustainment Focus).
3. Identify the applicable role in `playbooks/roles/INDEX.md`, then the corresponding runbook in `execution-plan/runbooks/`.
4. Consult the control inventory at `reference/JSIG/control-families/INDEX.md`. The NIST boilerplate in that index is superseded by the verbatim family text in `reference/JSIG-source/chapter-3-*-family.md`, which contains the actual ODP values and SAP guidance (see `reference/JSIG/appendices/EXTRACTION-LIMITATIONS.md`). `execution-plan/CONTROL-LANGUAGE-CROSSWALK.md` maps each calendar Control ID to its authoritative title.
5. Record task completion and status in `PROGRESS.md`.
6. Optional: run `python3 start_here.py` for an environment check and a local-only role registry. The wizard is safe to re-run and commits nothing. See `execution-plan/tools/README.md`.

## Operational workflow

Each calendar task follows the same sequence: locate the task in `MAINTENANCE-PLAN.md` §4; consult the applicable runbook in `execution-plan/runbooks/`, which distinguishes execution tasks from accountability-only tasks; confirm responsibility in Part A of `execution-plan/RACI-MATRIX.md`; resolve the control's authoritative title through `execution-plan/CONTROL-LANGUAGE-CROSSWALK.md`; execute per the runbook's Execution Procedure; and record evidence and completion in `PROGRESS.md`.

For findings associated with a STIG, CVE, or Nessus Plugin ID, generate a Variance/Risk-Acceptance record with `execution-plan/tools/generate_variance.py --id <ID>`; output is written under `execution-plan/variance-records/`. Escalate according to the CAT tier defined in [execution-plan/templates/ESCALATION-MATRIX.md](execution-plan/templates/ESCALATION-MATRIX.md): CAT I to the AO/DAO, CAT II to the ISSM, and CAT III to the ISSO, with the ISSM consulted at every tier. Record approval. Command reference: [execution-plan/README.md](execution-plan/README.md).

## Known limitations

- The master calendar's cadences have not yet been reconciled against the JSIG ODP values recorded in `reference/JSIG-source/`. Cited Control IDs have been verified against `execution-plan/CONTROL-LANGUAGE-CROSSWALK.md` (127/127). See Open questions in `PROGRESS.md`.
- Where JSIG publishes no numeric schedule, cadences are drawn from documented Federal analogues (FedRAMP, IRS, DoD, GSA, NIST). Each is flagged in the plan as either sourced or an interim default, pending the operating organization's JSIG tailoring.
- The full verbatim JSIG family text and the 963-row Appendix C SAP baseline table are present in `reference/JSIG-source/`. See `reference/JSIG/appendices/EXTRACTION-LIMITATIONS.md` and `reference/JSIG-source/EXTRACTION-LOG.md` for extraction coverage and history.