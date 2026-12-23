<h1 align="center">🛡️ JSIG Operational Maintenance &amp; Sustainment Playbook</h1>

<p align="center">
  <b>Run a JSIG-governed maintenance program from a single offline clone.</b>
</p>

<p align="center">
  <img src="https://img.shields.io/badge/JSIG-Rev_4-blue" alt="JSIG Rev 4">
  <img src="https://img.shields.io/badge/NIST-80053_Rev_4-lightgrey" alt="NIST 800-53 Rev 4">
  <img src="https://img.shields.io/badge/MRC_cards-210-informational" alt="210 MRC cards">
  <img src="https://img.shields.io/badge/check_scripts-77-blue" alt="77 check scripts">
  <img src="https://img.shields.io/badge/offline--first-brightgreen" alt="Offline-first">
</p>

<!-- badge counts verified 2026-12-22 — refresh when card/script totals change -->

---

A network-agnostic, offline-usable reference and maintenance-planning repository for systems governed by the **DoD/IC Joint Special Access Program (SAP) Implementation Guide (JSIG)**, 2016-04-11, Rev. 4 — the RMF overlay on [NIST SP 800-53 Rev. 4](https://csrc.nist.gov/CSRC/media/Projects/risk-management/800-53%20Downloads/800-53r4/800-53-rev4-controls.xml). Primary source: [JSIG PDF, DCSA](https://www.dcsa.mil/portals/91/documents/ctp/nao/JSIG_2016April11_Final_(53Rev4).pdf).

> **Scope note:** This repository contains only unclassified, general-framework reference material — the public JSIG document structure, publicly available NIST/FedRAMP/DoD/IRS/GSA cadence guidance, and derived planning artifacts. It contains no program-specific, classified, or controlled system data. It is a **planning and reference resource**, not an authorization package or a substitute for organization-specific JSIG tailoring, ODP (organization-defined parameter) determination, or AO/ISSM sign-off.

## Why this repo exists

Sustaining a JSIG-governed system requires (a) knowing which of the 26 control families and ~282 controls apply, (b) knowing who owns what per JSIG §1.5, and (c) running a recurring maintenance cadence, not a one-time authorization event. This repo assembles all three into one clone-and-use offline package.

## Repository layout

```
reference/          Offline reference & research: control-family index, verbatim JSIG-source extractions, offline copies of all cited external sources, cadence research
playbooks/roles/    Operational playbook per JSIG §1.5 role (17): duties, recurring ops mapped to controls
MAINTENANCE-PLAN.md The actionable plan: daily ops, per-family cadence tables, 110-task master calendar, roles matrix, sequencing
execution-plan/     Tooling: RACI matrix, role runbooks, 210 MRC cards, variance-record generation, STIG/CVE/Nessus tooling — see execution-plan/README.md
PROGRESS.md         Implementation tracking checklist
AGENTS.md           How AI coding/planning agents should work in this repo
manifest.txt        Flat file inventory
```

## How to use this offline

0. First time? Run `python3 start_here.py` — optional wizard (safe to re-run): environment check, local-only role registry (never committed), STIG/CVE/Nessus import with a practice record. See `execution-plan/tools/README.md`.
1. Clone — no internet needed after; every source cited in `MAINTENANCE-PLAN.md` and the research file has a local copy under `reference/external-sources/`.
2. Start with `MAINTENANCE-PLAN.md` §1 (Executive Summary) and §1A (Daily Operations & Sustainment Focus).
3. Find your role in `playbooks/roles/INDEX.md`, then your runbook in `execution-plan/runbooks/`.
4. Control inventory: `reference/JSIG/control-families/INDEX.md`; its NIST-boilerplate placeholders are superseded by the verbatim family text in `reference/JSIG-source/chapter-3-*-family.md` (real ODP values, SAP guidance; see `reference/JSIG/appendices/EXTRACTION-LIMITATIONS.md`). `execution-plan/CONTROL-LANGUAGE-CROSSWALK.md` maps every calendar Control ID to its real title.
5. Track progress in `PROGRESS.md`.

## Operational workflow

Per task: calendar (`MAINTENANCE-PLAN.md` §4) → your runbook (separates executing from accountable-only tasks) → `execution-plan/RACI-MATRIX.md` Part A → real control title via `execution-plan/CONTROL-LANGUAGE-CROSSWALK.md` → execute per its Execution Procedure → record evidence, mark complete in `PROGRESS.md`, repeat at the task's cadence.

For a finding/deviation with a STIG, CVE, or Nessus Plugin ID: run `execution-plan/tools/generate_variance.py --id <ID>` to write a Variance/Risk-Acceptance record under `execution-plan/variance-records/<STIG|CVE|Nessus>/`, then escalate by CAT tier (CAT I → AO/DAO, CAT II → ISSM, CAT III → ISSO; ISSM consulted at every tier) per [execution-plan/templates/ESCALATION-MATRIX.md](execution-plan/templates/ESCALATION-MATRIX.md) and record sign-off. Commands: [execution-plan/README.md](execution-plan/README.md).

## Known gaps

See also `reference/JSIG/appendices/EXTRACTION-LIMITATIONS.md`, `reference/JSIG-source/EXTRACTION-LOG.md`.

- Full verbatim JSIG family text and the complete 963-row Appendix C SAP baseline table are now in `reference/JSIG-source/` — partial-extraction limitation resolved.
- The Master Calendar's *cadences* are not yet reconciled against those ODP values (cited Control IDs verified 127/127 via `execution-plan/CONTROL-LANGUAGE-CROSSWALK.md`); open, unscoped future phase — see `PROGRESS.md` Open questions.
- Cadences are drawn from **documented Federal analogues** (FedRAMP, IRS, DoD, GSA, NIST) where JSIG publishes no universal numeric schedule — each flagged inline as sourced or a reasoned interim default pending your organization's JSIG tailoring.
- Planning-only: no classified, program-specific, or ATO-package content belongs here.