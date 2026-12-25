# Execution Plan — Master Onboarding Guide

Use this folder to plan responsibilities, review maintenance cards and generate sample records. It does not authorize implementation. Keep real owners, operational findings, evidence, approvals and completion records in an authorized system outside this public repository, including when a tool offers local or ignored output.

Start with the [card status matrix](mrc-cards/README.md). The 232 Markdown cards cover 132 master, 84 operational and 16 network tasks. Drafts and Stubs are not sign-off-ready. Word handbooks are release snapshots. The scheduled worker does not refresh them, so use Markdown when editions disagree.

## Folder map

```
execution-plan/
├── README.md                          # This file
├── STATUS-2026-07-17.md               # Point-in-time session snapshot (historical — see note below)
├── ROLE-CROSSWALK.md                  # Operational job titles → the 17 JSIG §1.5 formal roles
├── RACI-MATRIX.md                     # Task assignments and role rollups for 132 master tasks
├── CONTROL-LANGUAGE-CROSSWALK.md      # 154 distinct control IDs resolved to extracted JSIG titles
├── MRC-CONTROL-ACTION-RACI-MATRIX.xlsx # Master card actions and responsibility references
├── MRC-CONTROL-ACTION-RACI-MATRIX.csv  # Same 132 rows, plain-text CSV
├── templates/
│   ├── AUDIT-ARTIFACT-TEMPLATE.md     # Canonical 10-section scaffold every runbook/evidence record follows
│   ├── VARIANCE-RISK-ACCEPTANCE-TEMPLATE.md   # Severity-scoped specialization of the scaffold for
│   │                                   # STIG or CVE/Nessus findings specifically
│   └── ESCALATION-MATRIX.md           # CAT-tiered SLA/escalation routing (CAT I→AO/DAO, CAT II→ISSM,
│                                       # CAT III→ISSO; ISSM stands as reviewer at every tier)
├── tools/
│   ├── README.md                      # Full docs for the tooling below (read before running anything)
│   ├── start_here.py                  # Interactive setup wizard — environment check, optional role
│   │                                   # assignment, guided walkthrough of workflows 1-3 below
│   ├── generate_variance.py           # Finding ID (STIG, CVE, or Nessus Plugin ID) → filled-in Variance/Risk-Acceptance record
│   ├── stig_reference_builder.py      # Builds/updates the offline STIG reference DB from XCCDF/zip imports
│   ├── cve_reference_builder.py       # Builds/updates the offline CVE reference DB from NVD (targeted or full mirror)
│   ├── nessus_reference_builder.py    # Builds/updates the offline Nessus Plugin ID reference DB from Tenable (targeted only)
│   ├── build_raci_matrix.py           # Regenerates RACI-MATRIX.md from MAINTENANCE-PLAN.md + ROLE-CROSSWALK.md
│   ├── build_mrc_control_action_matrix.py  # Regenerates ../MRC-CONTROL-ACTION-RACI-MATRIX.xlsx + .csv from
│   │                                   # mrc-cards/master/ (card title, up to 4 controls, RACI reference) plus
│   │                                   # mrc_master_actions.json (actions to accomplish the check) -- Master
│   │                                   # cards only, 132 rows
│   ├── mrc_master_actions.json        # Curated master actions. Review alongside each changed card.
│   ├── build_role_task_index.py       # Regenerates data/role_task_index.json: per-role, deduplicated
│   │                                   # executing/accountable/consulted/informed task lists (the grounding
│   │                                   # source every runbooks/<Role>.md Task Index is built from), each task
│   │                                   # enriched with a control_titles field resolved via control_title_index.json
│   ├── build_control_title_index.py   # Regenerates data/control_title_index.json from the full verbatim JSIG
│   │                                   # family extractions (../reference/JSIG-source/chapter-3-*-family.md)
│   ├── build_control_language_crosswalk.py  # Regenerates ../CONTROL-LANGUAGE-CROSSWALK.md
│   ├── build_mrc_cards.py             # Master Stubs and combined index
│   ├── build_operational_tasking.py   # Operational calendar, index and unprotected cards
│   ├── build_network_infra_tasking.py # Network calendar, index and unprotected cards
│   ├── render_mrc_handbook.py         # Markdown to DOCX, one handbook per family
│   ├── data/stig_reference.json       # Committed: curated STIG reference DB (built from stig_intake/)
│   ├── data/cve_reference.json        # Optional curated CVE reference DB (built from cve_intake/)
│   ├── data/cve_mirror.json           # Gitignored: optional full NVD mirror, local-only, can be hundreds of MB
│   ├── data/nessus_reference.json     # Optional curated Nessus Plugin ID reference DB
│   ├── data/role_assignments.local.json  # Optional practice assignments; synthetic names only
│   ├── data/role_task_index.json      # Committed: generated per-role task index (see build_role_task_index.py)
│   ├── stig_intake/                   # Drop XCCDF files or STIG zips (including nested Library Compilation
│   │                                   # zips) here before running stig_reference_builder.py
│   ├── cve_intake/                    # Drop a CVE ID list (see cve_list.example.txt) here before running
│   │                                   # cve_reference_builder.py fetch-list
│   └── nessus_intake/                 # Drop a Nessus Plugin ID list (see plugin_list.example.txt) here before
│                                       # running nessus_reference_builder.py fetch-list
├── OPERATIONAL-TASKING.md              # Generated: a SECOND, separate calendar for pure IT-operations/functional-
│                                       # health sysadmin tasking (AD/DC, Exchange, tool-stack health, general
│                                       # Windows Server) that JSIG does not drive — no row cites a Control ID.
├── NETWORK-INFRASTRUCTURE-TASKING.md   # Generated: a THIRD, separate calendar for switch/router/firewall config
│                                       # backup, firmware currency, and HA/failover health
├── GAP-ANALYSIS.md                    # Historical coverage review
├── variance-records/                  # Synthetic practice outputs only
├── runbooks/                          # Role procedures and shared execution patterns
└── mrc-cards/
    ├── master/                         # MRC-### (132); INDEX.md also links both other families
    ├── ops/                            # MRC-OPS-### (84)
    └── network-infra/                  # MRC-NET-### (16)
```

## Quick-start workflows

Run commands from the repository root. Reading the planning files requires no network. Fetch and mirror commands use external services. Handbook rendering requires `python-docx`; optional PDF conversion uses LibreOffice.

### 0. First time here? Run the setup wizard

```bash
python3 start_here.py --offline --check-only
```

For interactive practice use `python3 start_here.py --offline --skip-roles` with synthetic examples. See [wizard options](tools/README.md#quickstart-wizard) before enabling downloads.

### 1. Build or refresh the STIG reference database

```bash
# Auto-download the current quarterly DISA Library Compilation, then build:
python3 execution-plan/tools/stig_reference_builder.py fetch-compilation
python3 execution-plan/tools/stig_reference_builder.py build

# Or manually drop one or more XCCDF files, or a DISA quarterly Library
# Compilation zip (public.cyber.mil/stigs/compilations), into
# execution-plan/tools/stig_intake/, then run `build` the same way.
```

### 2. Build or refresh the CVE reference database

```bash
# Targeted local cache:
python3 execution-plan/tools/cve_reference_builder.py fetch-list --file execution-plan/tools/cve_intake/cve_list.example.txt

# Full local mirror (large, gitignored, local-only cache — optional):
python3 execution-plan/tools/cve_reference_builder.py mirror
python3 execution-plan/tools/cve_reference_builder.py mirror --source community-bulk  # faster, third-party source, NVD stays default
python3 execution-plan/tools/cve_reference_builder.py mirror-update   # repeatable incremental refresh
```

See `execution-plan/tools/README.md` for the `--source community-bulk` provenance caveat and tradeoffs.

### 3. Generate a Variance/Risk-Acceptance record for a finding

Use synthetic scenarios with public IDs. The generator accepts STIG, CVE and numeric Nessus Plugin IDs. Prepare the matching reference database first; the examples depend on the listed IDs being present.

```bash
python3 execution-plan/tools/generate_variance.py --id V-253259
python3 execution-plan/tools/generate_variance.py --id CVE-2021-44228
python3 execution-plan/tools/generate_variance.py --id 156327
```

The tool fails closed (non-zero exit, no file written) if the ID format isn't recognized or the ID isn't in the reference database — it will never fabricate finding text to fill the gap. See `execution-plan/tools/README.md` for the full CLI reference, including `--reference-db` to point at a different database file.

### 3a. Regenerate the control-language crosswalk after editing a family extraction file

If `reference/JSIG-source/chapter-3-*-family.md` changes (e.g. a correction), re-run in order:

```bash
python3 execution-plan/tools/build_control_title_index.py       # rebuilds data/control_title_index.json
python3 execution-plan/tools/build_control_language_crosswalk.py  # rebuilds CONTROL-LANGUAGE-CROSSWALK.md
python3 execution-plan/tools/build_role_task_index.py            # re-resolves each task's control_titles field
```

### 4. Regenerate the RACI matrix after editing the Master Calendar or the crosswalk

`RACI-MATRIX.md` is generated, not hand-authored. If you edit [`MAINTENANCE-PLAN.md`](../MAINTENANCE-PLAN.md) §4 (the Master Consolidated Calendar) or [`ROLE-CROSSWALK.md`](ROLE-CROSSWALK.md), re-run:

```bash
python3 execution-plan/tools/build_raci_matrix.py
python3 execution-plan/tools/build_control_language_crosswalk.py
python3 execution-plan/tools/build_role_task_index.py
```

Review all 132 task assignments and the per-role rollup. Do not hand-edit generated output. Review downstream runbooks and cards after any calendar change.

### 5. Escalating an overdue or contested finding

[`templates/ESCALATION-MATRIX.md`](templates/ESCALATION-MATRIX.md) defines the CAT-tiered SLA and sign-off routing that both `generate_variance.py`'s output and `RACI-MATRIX.md`'s task-level defaults are built to match: CAT I escalates to AO/DAO, CAT II to ISSM, CAT III to ISSO, with the ISSM standing as a consulted reviewer at every tier. Use it as the reference when a generated variance record's SLA is about to lapse or a sign-off is contested.

### 6. Regenerate the Maintenance Requirement Cards after editing the calendar, RACI, or a runbook's execution pattern

Regenerate the master Stubs and combined index after calendar, role, control title, execution pattern or linked family changes. The builder skips hand-authored Drafts listed in `DRAFT_CARDS`. Review those separately against the same sources.

```bash
python3 execution-plan/tools/build_mrc_cards.py
```

For generated Stubs, check whether the pattern comes from the applicable role runbook or a keyword fallback. Correct the source, not the generated card. Review the diff for unintended changes to protected cards.

### 7. Regenerate the Operational Tasking calendar and MRC-OPS cards

The separate 84-task operational calendar is sourced from `OPS_TASKS`. After changing it, regenerate the calendar and family index:

```bash
python3 execution-plan/tools/build_operational_tasking.py
```

Keep Guide procedures in the protected `GUIDE_CARDS` files and verify they survive regeneration. The calendar describes operational health, not additional JSIG requirements.

### 8. Regenerate the Network Infrastructure Tasking calendar and MRC-NET cards

`NETWORK-INFRASTRUCTURE-TASKING.md` and `mrc-cards/network-infra/MRC-NET-<###>.md` (16 total) + `INDEX.md` close the #1 gap identified in `GAP-ANALYSIS.md`: switch/router/firewall configuration backup, firmware currency, and HA/failover readiness — a layer neither the JSIG calendar nor the operational calendar covers. If you edit `NET_TASKS` in the script, re-run:

```bash
python3 execution-plan/tools/build_network_infra_tasking.py
```

Keep hand-authored network Drafts protected in `DRAFT_CARDS`. Cisco is the planning baseline, not a substitute for platform-specific documentation. Flag gaps instead of inventing commands. See the [operator brief](../AUTONOMY-BRIEF.md) for scheduled drafting.

### 9. Render the MRC cards into human-readable DOCX/PDF handbooks

Follow the [manual release instructions](tools/HANDBOOK.md) to install the pinned renderer dependencies and review the output. Check the edition against all 232 source cards, including protected procedures, before distribution. The renderer produces DOCX only.

```bash
python3 execution-plan/tools/render_mrc_handbook.py
python3 execution-plan/tools/render_mrc_handbook.py --check
# then, to also refresh the PDF companions:
soffice --headless --convert-to pdf --outdir execution-plan/mrc-cards/master execution-plan/mrc-cards/master/MRC-HANDBOOK-MASTER.docx
soffice --headless --convert-to pdf --outdir execution-plan/mrc-cards/ops execution-plan/mrc-cards/ops/MRC-HANDBOOK-OPS.docx
soffice --headless --convert-to pdf --outdir execution-plan/mrc-cards/network-infra execution-plan/mrc-cards/network-infra/MRC-HANDBOOK-NETWORK-INFRA.docx
```

Outputs land inside each family's own folder (e.g. `mrc-cards/master/MRC-HANDBOOK-MASTER.docx`/`.pdf`). The `.docx` is committed (the distributable deliverable); the `.pdf` companion is gitignored — a regenerable binary artifact, not source of truth. Do not hand-edit a handbook; edit the source `.md` cards (or their upstream calendar/runbook) and regenerate both the cards and the handbook, then re-commit the refreshed `.docx`.

## Design principles

- **Generated outputs:** regenerate structured indexes, calendars and crosswalks from their sources. Check for drift and review warnings before accepting output.
- **Hand-authored content:** protect Draft and Guide procedures. Named tools are examples within the documented baseline, not proof of local applicability.
- **Decision boundaries:** verify ODP values and approvals locally. Do not infer authorization from a title match or successful generation.

## Related documents

The 17 role runbooks use [shared procedures](runbooks/_EXECUTION-PATTERNS.md). Compare their assignments with the current RACI matrix. [Historical status](STATUS-2026-07-17.md) and [improvement decisions](IMPROVEMENT-PLAN.md) are context, not active queues.

---
*For the underlying reference material this folder operationalizes, start at the [repository root README](../README.md). For the recurring-task cadence itself, see [`MAINTENANCE-PLAN.md`](../MAINTENANCE-PLAN.md).*
