<h1 align="center">🛡️ JSIG Operational Maintenance &amp; Sustainment Playbook</h1>

<p align="center">
  <img src="https://img.shields.io/badge/JSIG-Rev_4-blue" alt="JSIG Rev 4">
  <img src="https://img.shields.io/badge/NIST-80053_Rev_4-lightgrey" alt="NIST SP 800-53 Rev. 4">
  <img src="https://img.shields.io/badge/maintenance_tasks-232-informational" alt="232 maintenance tasks">
  <img src="https://img.shields.io/badge/check_scripts-77-blue" alt="77 check scripts">
  <img src="https://img.shields.io/badge/offline--first-brightgreen" alt="Offline-first">
</p>

<!-- badge counts verified 2026-12-23 — refresh when card/script totals change -->

---

This repository is an offline, network-agnostic reference and maintenance-planning package for systems governed by the Department of Defense / Intelligence Community **Joint Special Access Program (SAP) Implementation Guide (JSIG)**, 11 April 2016, Revision 4 — the Risk Management Framework (RMF) overlay for [NIST SP 800-53 Revision 4](https://csrc.nist.gov/CSRC/media/Projects/risk-management/800-53%20Downloads/800-53r4/800-53-rev4-controls.xml). The authoritative source document is the [JSIG PDF published by DCSA](https://www.dcsa.mil/portals/91/documents/ctp/nao/JSIG_2016April11_Final_(53Rev4).pdf).

**Scope and disclaimer.** The repository contains unclassified, general-framework material only: the public JSIG structure, publicly available cadence guidance from NIST, FedRAMP, DoD, IRS, and GSA, and derived planning artifacts. It contains no classified, program-specific, or controlled system data. It is a planning and reference resource. It is not an authorization package, and it does not replace organization-specific JSIG tailoring, organization-defined parameter (ODP) determination, or AO/ISSM approval.

## Repository layout

```
reference/          Control-family index, JSIG extractions, offline references and cadence research
playbooks/roles/    Operational playbooks for the 17 roles defined in JSIG §1.5
MAINTENANCE-PLAN.md Daily operations, per-family cadence tables, 132-task master calendar, roles matrix
execution-plan/     RACI matrix, role runbooks, 232 maintenance requirement cards (MRC), supporting tooling
automation/         Network Drafts, scoped code and report repairs, advisory reviews
templates/          Blank change control request forms
PROGRESS.md         Public planning history and open questions
AGENTS.md           Guidance for AI coding and planning agents working in this repository
manifest.txt        Flat file inventory
```

The [card status matrix](execution-plan/mrc-cards/README.md) distinguishes the 132 master, 84 operational and 16 network tasks. Stub and Draft cards require review, not sign-off. The [active backlog](execution-plan/IMPROVEMENT-PLAN.md#active-planning-backlog) groups unfinished work and human decisions.

**Run maintenance manually** from the repository root. Start with `py -3 -B -X utf8 automation/orchestrator.py --dry-run` on Windows or substitute `python3` for `py -3` on Linux. Running without flags is live and can push a network Draft or a scoped code or report repair to `agent/continuous-improvement`. Read the [operator brief](AUTONOMY-BRIEF.md) and inspect the [repair backlog](automation/README.md#code-and-report-repairs) first.

## Planning resources

- **Change control:** blank [facilities](templates/CCR-Facilities.docx), [hardware](templates/CCR-Hardware.docx), [network](templates/CCR-Network.docx), [security](templates/CCR-Security.docx), [software](templates/CCR-Software.docx) and [general](templates/CCR-Other-General.docx) forms. Complete and store them only in an authorized system outside Git.
- **Control revisions:** the [NIST SP 800-53 Rev. 4 to Rev. 5 comparison workbook](reference/sp800-53r4-to-r5-comparison-workbook.xlsx) is a comparison aid, not a change to this repository's JSIG baseline.
- **Research provenance:** the [source ledger](reference/SOURCES-LEDGER.md) and [offline ledger builder](reference/research/_research_scripts/build_sources_ledger.py) use the retained research results. The [original collection scripts](https://github.com/Celeannora/jsig-maintenance-playbook-agent/tree/2d7676a64894f4827853dd2ed1a5e1576a4a2ecb/reference/research) are archived with their session-specific paths and are not prerequisites.

## Usage

1. Clone the repository for offline reading. Optional source refreshes and setup checks may use the network.
2. Begin with `MAINTENANCE-PLAN.md` §1 (Executive Summary) and §1A (Daily Operations & Sustainment Focus).
3. Identify the applicable role in `playbooks/roles/INDEX.md`, then the corresponding runbook in `execution-plan/runbooks/`.
4. Consult the control inventory at `reference/JSIG/control-families/INDEX.md`. The NIST boilerplate in that index is superseded by the verbatim family text in `reference/JSIG-source/chapter-3-*-family.md`, which contains the actual ODP values and SAP guidance (see `reference/JSIG/appendices/EXTRACTION-LIMITATIONS.md`). `execution-plan/CONTROL-LANGUAGE-CROSSWALK.md` maps each calendar Control ID to its authoritative title.
5. Use `PROGRESS.md` for public planning changes only. Keep real assignments, evidence, findings, sign-offs and completion records in an approved system outside this repository.
6. Optional: see [setup instructions](execution-plan/README.md) before running `python3 start_here.py --offline --skip-roles`. Use synthetic examples only.

## Operational workflow

For a master task, compare the calendar row in `MAINTENANCE-PLAN.md` §4 with the role runbook, [RACI matrix](execution-plan/RACI-MATRIX.md) and [control crosswalk](execution-plan/CONTROL-LANGUAGE-CROSSWALK.md). Check the current Markdown card and local approvals before relying on any procedure. The 232-card Word handbooks are [point-in-time snapshots](execution-plan/tools/HANDBOOK.md). Draft changes update Markdown, not the handbooks.

For variance examples and escalation guidance, see [the execution guide](execution-plan/README.md) and [escalation matrix](execution-plan/templates/ESCALATION-MATRIX.md). Do not generate real operational records in this checkout.

## Known limitations

- The [control crosswalk](execution-plan/CONTROL-LANGUAGE-CROSSWALK.md) resolves 154/154 distinct IDs across 132 master tasks. Title matching does not verify applicability or cadence. Reconciliation against JSIG ODP values remains open in `PROGRESS.md`.
- Where JSIG publishes no numeric schedule, cadences are drawn from documented Federal analogues (FedRAMP, IRS, DoD, GSA, NIST). Each is flagged in the plan as either sourced or an interim default, pending the operating organization's JSIG tailoring.
- The full verbatim JSIG family text and the 963-row Appendix C SAP baseline table are present in `reference/JSIG-source/`. See `reference/JSIG/appendices/EXTRACTION-LIMITATIONS.md` and `reference/JSIG-source/EXTRACTION-LOG.md` for extraction coverage and history.
