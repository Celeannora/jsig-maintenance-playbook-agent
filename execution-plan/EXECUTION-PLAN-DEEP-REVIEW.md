# Execution-Plan Deep Review — 2026-12-21

Comprehensive audit of `execution-plan/` (and its cross-references into `reference/`, `playbooks/`, and `manifest.txt`), run after the Wave-2 / Wave-3 card builds, the OPS-078 generator-fix, and the addition of `MRC-CONTROL-FAMILY-INDEX.md`. This is a full-tree health check — not a new candidate harvest — so it reuses the coverage conclusions already recorded in [`MRC-COVERAGE-REVIEW.md`](MRC-COVERAGE-REVIEW.md) and [`OPERATIONAL-MAINTENANCE-REVIEW.md`](OPERATIONAL-MAINTENANCE-REVIEW.md) rather than re-deriving them.

**Method.** (A) inventory / tracking cross-checks (counts, manifest, README matrices, index row counts, runbook↔role buckets); (B) a full relative-link scan over all 259 tracked markdown files; (C) a cadence-consistency diff of every card's §1 "Periodicity / Frequency" against its authoritative source; (D) a staleness scan of dated and analysis documents; (E) re-verification of baseline-selection claims against `reference/JSIG-source/appendix-c-sap-security-control-baselines.md`. Checks B and C were run with temporary one-shot scripts (not manifest-tracked); their results are folded into the findings below.

> **Correction (2026-12-22 — plan Q5/WS-B3, with the Q3/WS-A3 fold-in):** Finding 1 and its glance-table row were updated to the current repo state: the dangling-target count is **12, not 14** — the two crosswalk citations (MRC-OPS-081→AU-6, MRC-OPS-084→AC-19) had already been re-pointed to `reference/JSIG/control-families/` anchors (recorded in [`IMPROVEMENT-PLAN.md`](IMPROVEMENT-PLAN.md) §3), and the AU-6 / AC-19 workbooks are **intentionally excluded** by the crosswalk's per-control inclusion rule — they must not be generated. The remaining 12 dangling `microsoft-learn-*.md` citations are queued as plan Q6 (WS-A2). Finding 5 is marked resolved (repaired in place by plan Q3 on 2026-12-22; the dead home-directory paths this file quoted were folded into this same update). Findings 2 and 4 were fixed in prior cycles (plan Q2 / Q4) but are intentionally left as 2026-12-21 snapshot text — refreshing them is outside Q5's scope, so read their glance-table rows as historical.

## Findings at a glance

| # | Severity | Finding | State |
|---|---|---|---|
| 1 | **High** | **12** dangling citation targets (12 `microsoft-learn-*.md` offline copies) cited by 12 Wave-3 cards but **never created** — originally 14; the 2 crosswalk `.xlsx` citations were re-pointed to `reference/JSIG/control-families/` anchors, and those workbooks are intentionally excluded by the crosswalk's inclusion rule | 12 remaining → queued as plan Q6 (WS-A2) |
| 2 | Medium | 5 broken links from wrong relative depth (2 generated INDEX files → `AGENTS.md`; `MRC-014`; `MRC-OPS-072` ×2) — targets exist at the correct depth | fixable |
| 3 | Medium | `STATUS-2026-07-17.md` backlog is now factually wrong (lists RACI / README / runbooks as "not started"; all exist) | stale |
| 4 | Medium | `MRC-COVERAGE-REVIEW.md` carries 4 stale items (SI-17 / IA-9 are not baseline-selected; LAPS / PDCe now built as OPS-064 / OPS-065) | stale |
| 5 | Low | `reference/external-sources/INDEX.md` header cited dead absolute paths from the original author's machine | fixed 2026-12-22 (plan Q3) |
| 6 | — | Cadence consistency: **0 drift** across all 210 cards | pass |
| 7 | — | Tracking / counts: manifest, README matrices, index row counts, runbook↔role buckets, RACI all consistent | pass |

---

## Finding 1 (High) — 12 dangling citation targets in Wave-3 cards

Twelve hand-authored Wave-3 Guide cards (built 2026-12-20) cite local reference files that **do not exist and were never created** (0 `manifest.txt` entries for any of them). Each citation is a markdown link whose only target is the missing local file — there is no live-URL fallback in the card text. This finding originally counted **14** missing targets; the two crosswalk `.xlsx` targets were subsequently re-pointed to `reference/JSIG/control-families/` anchors (see the correction note at the top of this file and `IMPROVEMENT-PLAN.md` §3), leaving the **12** Microsoft-Learn offline copies below — queued as [`IMPROVEMENT-PLAN.md`](IMPROVEMENT-PLAN.md) Q6 (WS-A2).

| Card | Missing target(s) | Kind |
|---|---|---|
| MRC-OPS-064 | `reference/external-sources/microsoft-learn-windows-laps.md` | offline copy |
| MRC-OPS-067 | `reference/external-sources/microsoft-learn-mpio-iscsi.md` | offline copy |
| MRC-OPS-068 | `reference/external-sources/microsoft-learn-hyper-v-integration-services.md` | offline copy |
| MRC-OPS-069 | `reference/external-sources/microsoft-learn-perfmon-baseline.md` | offline copy |
| MRC-OPS-075 | `reference/external-sources/microsoft-learn-dfsr-diagnostics.md` | offline copy |
| MRC-OPS-076 | `reference/external-sources/microsoft-learn-dns-zone-transfer-security.md` | offline copy |
| MRC-OPS-077 | `reference/external-sources/microsoft-learn-dns-forwarders-root-hints.md` | offline copy |
| MRC-OPS-079 | `reference/external-sources/microsoft-learn-windows-adk-winpe.md` | offline copy |
| MRC-OPS-081 | ~~`reference/crosswalk/controls/AU-6.xlsx`~~ (re-pointed to `reference/JSIG/control-families/AU.md#au-6` — see correction note) + `microsoft-learn-windows-event-forwarding.md` | offline copy |
| MRC-OPS-082 | `reference/external-sources/microsoft-learn-sysmon-reference.md` | offline copy |
| MRC-OPS-083 | `reference/external-sources/microsoft-learn-bugcheck-dump-analysis.md` | offline copy |
| MRC-OPS-084 | ~~`reference/crosswalk/controls/AC-19.xlsx`~~ (re-pointed to `reference/JSIG/control-families/AC.md#ac-19` — see correction note) + `microsoft-learn-exchange-activesync.md` | offline copy |

**Root cause.** `reference/external-sources/INDEX.md` (built 2026-07-17) is explicitly scoped to "every external source cited in" the operational-maintenance-schedules research doc and `reference/JSIG/README.md` — the twelve Microsoft-Learn citations added by the Wave-3 cards in December were never in that registry's scope, so no offline copies were ever made. The crosswalk directory holds 47 control workbooks, but AU-6 and AC-19 are not among them — **by design, not oversight**: a per-control workbook is included only when one of its CCIs maps to a STIG rule that has a verified, applicable GPO in the October 2026 DISA STIG GPO Package (inclusion rule: [`reference/crosswalk/controls/README.md`](../reference/crosswalk/controls/README.md); `COMPLETION_REPORT.md` §8). Re-verified against the repo data on 2026-12-22: all 258 AU-6 rows in the control-matrix CSVs carry `GPO_Status = No GPO package for product (not evaluated)`, and AC-19 has zero matrix rows (its CCIs map to no STIG rule in the collected corpus — `reference/crosswalk/csv/control_inventory.csv`). (The large `control_cci_stig_matrix` CSV export was subsequently removed from the public repo on 2026-12-22 per `ARTIFACT-CURATION-PROPOSAL.md` category A; the 258/0 counts above were verified while the file was present. `control_inventory.csv` remains in the repo.) Those two workbooks are **intentionally excluded and must not be generated** (`AUTONOMY-BRIEF.md` Never-list; `IMPROVEMENT-PLAN.md` §3). The 12 remaining Learn citations are an isolated authoring oversight, **not** a systematic failure: the other 14 crosswalk citations in the same Wave-3 cards (AC-2, AC-6, AC-17, AU-3, AU-4, AU-8, AU-12, CM-6, CM-7, IA-2, SC-8, SC-28, SI-2, SI-3) all resolve correctly, and the registry's 10 existing `microsoft-learn-*.md` files are a different set from these 12.

**Why it matters.** It violates AGENTS.md rule 2 ("cite every factual claim with the actual source URL") and the source-of-truth hierarchy item 3 (`reference/external-sources/` is meant to hold "offline copies of every external cadence/guidance source cited elsewhere in the repo"). An offline reader following any of these links gets nothing, and the cited authority cannot be verified from the repo. The card *labels* name real Microsoft Learn pages, so the underlying sources exist — what is missing is the repo's offline copy and any in-card live URL.

**Fix options (maintainer decision — none applied by this review):**
- **(a) Create the missing artifacts** — fetch and save the 12 offline copies under `reference/external-sources/` (following the registry's header-block convention). Aligns with the repo's offline-first principle; requires fetching with every source URL verified (HTTP 200 or a named web archive) before saving, per plan Q6 (WS-A2). *(The original wording also included generating the 2 missing crosswalk workbooks (AU-6, AC-19) — withdrawn 2026-12-22: those workbooks are intentionally excluded by the crosswalk's inclusion rule and must not be generated; see the correction note.)*
- **(b) Re-point the 12 citations to live Microsoft Learn URLs** — fastest, but breaks the offline-copy principle and requires identifying each exact live URL.
- **(c) Downgrade to unlinked "see the live Microsoft Learn page" notes** — minimal change, but loses the offline reference entirely.

## Finding 2 (Medium) — 5 broken links from wrong relative depth

Unlike Finding 1, these targets **do exist** at the correct depth; only the relative path is wrong.

| File | Broken link | Correct link | Cause |
|---|---|---|---|
| `mrc-cards/master/INDEX.md` | `../../AGENTS.md` | `../../../AGENTS.md` | generator bug (`build_mrc_cards.py`) |
| `mrc-cards/ops/INDEX.md` | `../../AGENTS.md` | `../../../AGENTS.md` | generator bug (`build_operational_tasking.py`) |
| `mrc-cards/master/MRC-014.md` | `../../reference/JSIG-source/section-1.5-roles-and-responsibilities.md` | `../../../reference/…` | hand-authored depth |
| `mrc-cards/ops/MRC-OPS-072.md` | `../initial-system-validation/` (×2) | `../../initial-system-validation/` | hand-authored depth |

The two `INDEX.md` files are generator-rendered, so fixing them means editing the two builder scripts and regenerating (verify the diff is link-only). `MRC-014` and `MRC-OPS-072` are simple card edits.

*(One additional scanner hit — `runbooks/_AUTHORING-BRIEF.md` → `../../playbooks/roles/<file>.md` — is a documented `<file>` template placeholder, not a defect.)*

## Finding 3 (Medium) — `STATUS-2026-07-17.md` backlog is stale

The snapshot's "What is explicitly NOT done yet" section still lists as **not started**: (a) the Section-6 role runbooks for all 17 §1.5 roles — 17 now exist; (b) `execution-plan/RACI-MATRIX.md` — now exists with 110 task rows; (c) `execution-plan/README.md` — now exists. The file opens with "Read this before resuming work," so its stale backlog is actively misleading. As a dated snapshot some aging is expected, but the backlog list is now factually wrong and should be corrected or banner-marked as superseded.

## Finding 4 (Medium) — 4 stale items in `MRC-COVERAGE-REVIEW.md`

- **Line 68** lists **SI-17** as candidate #26 (A2), and **line 81** lists **IA-9** among fold-in candidates — but both are **not selected in any SAP baseline** (re-verified against `appendix-c-sap-security-control-baselines.md`: all nine baseline columns empty for each). They therefore cannot be "uncovered baseline-selected controls."
- **Line 112** and **line 154** flag "the source-weak LAPS / PDCe candidates" as *build only if the org confirms* — both were **already built** in Wave 3 as **MRC-OPS-064** (LAPS) and **MRC-OPS-065** (PDCe time-sync).

The Wave-2 build added built-status notes to Part B, but these Part-A / Part-E items were never annotated. **Note:** the review's headline "90 uncovered baseline controls" figure remains accurate (independently re-derived as 107 covered / 90 uncovered); only these four line-level items are stale.

## Finding 5 (Low) — dead absolute paths in `reference/external-sources/INDEX.md` — **RESOLVED 2026-12-22**

> **Resolution (plan Q3/WS-A3):** the two dead absolute scope bullets in the `reference/external-sources/INDEX.md` header — home-directory paths from the machine that originally built the scaffold, quoted verbatim in this finding when it was written — were replaced with repo-relative links to manifest-tracked targets, and a dated correction note was added to that file. Verified 2026-12-22: the INDEX contains zero dead home-directory paths and the link scan is clean for it. The dead strings are deliberately not reproduced in this updated text (plan Q4 run log flagged their last in-scope occurrence here for fold-in).

## Finding 6 (pass) — cadence consistency: 0 drift

Every one of the 210 cards' §1 "Periodicity / Frequency" values matches its authoritative source: ops cards vs. `OPERATIONAL-TASKING.md`, network cards vs. `NETWORK-INFRASTRUCTURE-TASKING.md`, master cards vs. `tools/data/role_task_index.json`. **0 mismatches.** The OPS-078 cadence fix held and no new drift was introduced by Wave 2 / Wave 3.

## Finding 7 (pass) — tracking / counts consistent

- **210 MRCs** = 110 master (Draft) + 84 ops (Guide) + 16 network (Stub).
- **77 companion scripts** + 7 deliberate Script=N/A (OPS-022 / 028 / 030 / 037 / 078 / 079 / 080).
- `mrc-cards/README.md` tallies (84 Guide / 110 Draft / 16 Stub; Script column 77 Yes / 126 No / 7 N/A = 210) all reconcile.
- Index row counts match their sources: `ops/INDEX.md` 84, `master/INDEX.md` 110, `OPERATIONAL-TASKING.md` 84, `NETWORK-INFRASTRUCTURE-TASKING.md` 16, `scripts/README.md` 77.
- **17 role runbooks ↔ 17 `role_task_index.json` buckets ↔ manifest** (19 files + `.gitkeep` = 20 manifest lines).
- `RACI-MATRIX.md` Part A carries exactly 110 task rows.
- `manifest.txt` = 734 entries (including this review document), `LC_ALL=C`-sorted, 0 duplicates, and **every entry resolves to a file on disk**; disk holds 736 files (excluding `.git/` and `__pycache__/`) — the sole delta is the two pre-existing untracked `initial-system-validation/WIN-JUM8KNP0476/*` ISV outputs (flagged earlier for a maintainer decision; untouched here).

## Carry-forward content gaps (from prior analyses — still open, not re-derived here)

- **90 baseline-selected controls** have no calendar task and no MRC card (`MRC-COVERAGE-REVIEW.md` Part A): ~15 build-now, ~15 ODP-pending, ~60 deliberate exclusions.
- **All 16 network cards are Stub / 0 scripts**; next free ID NET-017; 5 stub→Guide upgrade candidates (NET-002 / 003 / 004 / 011 / 012).
- **All 110 master cards remain Draft**, pending human certification before any operational use.

---

*This review is analysis-only; no cards, scripts, generators, or reference files were modified while producing it. Findings 1–5 are queued for maintainer/user direction (see the fix options above).*