# Artifact Curation Proposal — published-repo size & clutter

| | |
|---|---|
| **Status** | **APPROVED by user 2026-12-22 (~18:15)** — scope as recommended: A delete (7 large CSVs); B partial (3 uncited `_texts` dirs; cited jsonl kept); C delete (32 `error_*.txt`); D delete conmon duplicate + **promote** poam/sap into `reference/external-sources/`; E keep; F keep. **No history rewrite** (deferred; user-only operation). Execute per §5 checklist; queued as plan item Q21-exec. |
| **Authored** | 2026-12-22, autonomous cycle (Q21) |
| **Repo measured** | `Celeannora/jsig-maintenance-playbook-agent`, branch `agent/continuous-improvement` |
| **Method** | All sizes measured on disk this cycle (`du`/`ls -la`/`sha256sum`); every citation claim verified by repo grep before writing. Where plan §6's estimates differ from measurement, the measured value is used and flagged. |

---

## 1. Measured state (2026-12-22)

| Measure | Value |
|---|---|
| Working tree total (`du -sh .`) | **399 MiB** |
| `.git` pack | **50 MiB** |
| Tracked content (tree minus `.git`) | ≈ **349 MiB** |
| `reference/crosswalk/csv/` (19 CSVs) | **324 MiB** (339,360,231 bytes) = **≈ 93% of content** |
| — the 7 large derived CSVs (Q21 target) | **325,097,610 bytes = 310.0 MiB** = 95.8% of the csv dir, ≈ 89% of content |
| — the 12 smaller CSVs | 14,262,621 bytes = 13.6 MiB |
| `reference/research/_intermediate/` | 2.3 MiB (13 entries) |
| `reference/research/source_notes/` | 2.6 MiB (64 `*.txt` = 784 KiB; `downloads/` = 896 KiB; `error_*.txt` = 32 files / 56 KiB; cited `*.json` evidence files) |
| `reference/JSIG-source/raw/` | PDF 4.4 MiB + `*_fulltext.txt` 1.3 MiB + `*_layout.txt` 1.6 MiB + 2 extraction scripts |
| MRC handbook `.docx` (3 files) | 240 KiB total |

**Correction to plan §6:** the plan estimates the 7 CSVs at "314MB"; measured they are 325.1 MB decimal / 310.0 MiB. The 17:30 run-log figure "324MB" is the whole `csv/` directory, not the 7 parts. No other plan figures were re-checked here.

## 2. The git-history caveat (read first — it frames every recommendation)

The 7 large CSVs were committed at repo seeding and **already exist in git history** (no LFS — `git check-attr filter` reports `unspecified`, no `.gitattributes`). Consequences:

1. **Deleting from HEAD does not shrink the published repo's history or clone size.** The 50 MiB pack keeps the compressed blobs until history is rewritten.
2. **History rewrite (`git filter-repo`/BFG + force-push) is the only thing that actually shrinks clones — and it is on the worker Never-list** (`AUTONOMY-BRIEF.md`: never force-push; plan §8). It is a **user-only decision**, with its own risks (all clones/PRs must re-clone; commit shas change).
3. Deletion from HEAD is still worthwhile: it stops the files blocking future work (GitHub rejects >100 MB files — the reason the CSVs are split at all, per `reference/crosswalk/README.md` "Split files"), keeps fresh checkouts lean, and removes clutter from browsing. But set expectations: **the space win for existing cloners comes only from a rewrite.**
4. Note also: the crosswalk processing package that regenerates these artifacts **is not in this repo** (`reference/crosswalk/README.md`: "scripts not included here; see `PIPELINE-README.md`"). Deletion therefore assumes the data remains recoverable from that processing package (`PIPELINE-README.md` documents a full re-runnable pipeline, ~3 GB disk / ~1 GB download, plus an authoritative `out/crosswalk.sqlite`) and/or from git history. If neither is acceptable to you, choose KEEP for category A.

## 3. Category dispositions

### A. The 7 large derived CSVs — `reference/crosswalk/csv/` — **RECOMMEND: DELETE from HEAD** (pending approval)

| File | Bytes |
|---|---|
| `control_cci_stig_matrix.part01.csv` | 47,186,018 |
| `control_cci_stig_matrix.part02.csv` | 47,186,393 |
| `control_cci_stig_matrix.part03.csv` | 47,186,133 |
| `control_cci_stig_matrix.part04.csv` | 47,185,960 |
| `control_cci_stig_matrix.part05.csv` | 46,674,809 |
| `rules_all_instances.part01.csv` | 47,188,240 |
| `rules_all_instances.part02.csv` | 42,490,057 |
| **Total** | **325,097,610 (310.0 MiB)** |

**Rationale.** ≈89% of all repo content; regenerable by the documented crosswalk pipeline (not in this repo); **zero runtime consumers in this repo** — verified this cycle: no checker, `build_*.py`, or `.ps1` reads any `crosswalk/csv/` file (the MRC-card generators read `controls/INDEX.csv` + workbooks, which stay). The row-count and SHA-256 documentation in `reference/crosswalk/README.md` preserves their identity for reassembly/verification even after deletion.

**The 12 smaller CSVs in the same directory stay** (13.6 MiB): they are the crosswalk's documented, cited deliverables (`csv/control_inventory.csv` is cited by `EXECUTION-PLAN-DEEP-REVIEW.md` Finding 1; `source_manifest.csv` is the provenance ledger; all are rows in the crosswalk README Files table).

**Citation re-anchor plan (on execution):**

1. `reference/crosswalk/README.md` — Files table: keep the two rows but mark the file cells "removed from this repo 2026-XX-XX per `execution-plan/ARTIFACT-CURATION-PROPOSAL.md`; retained in the processing package / git history". **Keep the entire "Split files" section** (original SHA-256s, row counts, reassembly commands) as provenance — it is the record of what was deleted and how to verify a reconstruction.
2. `reference/crosswalk/COMPLETION_REPORT.md` — add a dated note near the "Core matrix" statements (e.g. §"Core matrix: 108,125 rows…"; acceptance-test row 12's "present in full in the CSV and SQLite") that the flat CSV export left the public repo on that date; the authoritative SQLite and the processing package remain the system of record.
3. `execution-plan/EXECUTION-PLAN-DEEP-REVIEW.md` Finding 1 (line ~42) — its "all 258 AU-6 rows in the control-matrix CSVs" re-verification is already point-in-time (2026-12-22); append "(CSV export subsequently removed from the public repo per ARTIFACT-CURATION-PROPOSAL; counts verified while present)".
4. `manifest.txt` — remove the 7 entries by targeted edit (rule 3: never regenerate wholesale); re-run `check_manifest.py`.
5. Historical planning records (`IMPROVEMENT-PLAN.md` Q5/Q21 rows, `AUTONOMY-RUNLOG.md` entries) — **left as-is**: they accurately describe verifications performed while the files existed.

**Alternative (KEEP):** if you want the public repo self-contained for offline AU-6/AC-19-style verification, keep the parts and skip the history rewrite; the size cost is 310 MiB per fresh clone.

### B. `reference/research/_intermediate/` (2.3 MiB) — **RECOMMEND: PARTIAL DELETE** (pending approval)

`reference/SOURCES-LEDGER.md` cites this directory as its evidence chain: **224 ledger rows** point at `reference/research/_intermediate/*_search_results.jsonl` / `*_extracts.jsonl` files. Those **stay** — deleting them orphans a quarter of the ledger's evidence column.

The **uncited** extract-text dirs are safe to delete: `02_fetched_cadence_extracts_texts/` (317,252 B), `extract_texts/` (177,743 B), `05_dod_cadence_extracts_texts/` (38,932 B) — **533,928 bytes ≈ 0.5 MiB total**; grep this cycle found **0 citations** of `_texts`/`extract_texts` paths anywhere in the repo.

**Caveat:** the retained `*_extracts.jsonl` files reference those dirs internally as pointer fields. Deleting the dirs breaks those internal pointers (the jsonl rows themselves remain valid provenance). Acceptable for research provenance, but flagged for honesty.

**Re-anchor plan:** none needed (no external citations). Manifest: remove the deleted file entries.
**Alternative (KEEP):** 0.5 MiB is trivial; keeping preserves the fetch pipeline's output intact.

### C. `reference/research/source_notes/error_*.txt` (32 files, 56 KiB) — **RECOMMEND: DELETE** (pending approval)

Failed-fetch logs (URL + exception text) from the research collection runs. **0 citations** repo-wide (the ledger's failure evidence lives in the `_intermediate/*_errors.jsonl` files, which stay under category B's keep-list). 56 KiB — this is decluttering, not space-saving.
**Re-anchor plan:** none. Manifest: remove 32 entries.

### D. `reference/research/source_notes/downloads/` (896 KiB, 3 files) — **RECOMMEND: DELETE 1, PROMOTE 2** (pending approval)

| File | Finding (verified this cycle) |
|---|---|
| `conmon_FedRAMP-Continuous-Monitoring-Deliverables-Template.xlsx` | **Byte-identical duplicate** of `reference/external-sources/fedramp-continuous-monitoring-deliverables-template.xlsx` (SHA-256 match: `16803f87…1ecc1d8d` for both). → **DELETE the duplicate**; zero information loss. |
| `poam_FedRAMP-POAM-Template.xlsx` | **Not** a duplicate of anything in `external-sources/` (the registry's POA&M file is the different `cms-poam-handbook.md`). The FedRAMP POA&M Template URL **is** cited in `operational-runbook-and-artifact-standards.md` (as a URL) and in `SOURCES-LEDGER.md`. → **PROMOTE** to `reference/external-sources/` with the registry header block (the registry's own scope — "every external source cited in the research" — says this file belongs there), or DELETE (the URL citation remains; FedRAMP templates are re-fetchable). |
| `sap_FedRAMP-Security-Assessment-Plan-(SAP)-Template.docx` | Same situation: unique local copy; its URL is cited in `SOURCES-LEDGER.md` row 227 (evidence: `source_notes/fedramp_template_inspection.json`, which stays). → **PROMOTE or DELETE**, your call. |

**Correction to plan/run-log:** the earlier note said `downloads/` "duplicates external-sources copies" — true only for the conmon file (hash-verified). The other two are unique; the proposal does not overstate the duplication.
**Re-anchor plan:** if PROMOTE, add the 2 files to `external-sources/` + manifest + (optionally) an INDEX.md row; if DELETE, remove the 3 entries from the manifest. Either way the `downloads/` dir goes away.
**Not in scope (kept):** the 64 `source_notes/*.txt` (784 KiB) and the cited `source_notes/*.json` — raw collection notes/evidence the ledger and research provenance lean on; Q21's target list names only `downloads/` here.

### E. JSIG raw fulltext/layout txt — `reference/JSIG-source/raw/*_fulltext.txt` + `*_layout.txt` (2.9 MiB) — **RECOMMEND: KEEP**

They are regenerable (`pdftotext -layout` from the raw PDF, per `EXTRACTION-LOG.md`), so they are technically curation candidates — but:

1. They are the **audit trail for every verbatim extraction** in `reference/JSIG-source/` (`EXTRACTION-LOG.md` cites specific line counts from `raw/…_layout.txt`, e.g. "19,972 lines"); deleting them makes the extraction provenance non-reproducible without re-running `pdftotext`.
2. `reference/crosswalk/README.md` cites `reference/JSIG-source/raw/` as the extraction source for all JSIG content, and `PIPELINE-README.md` states the crosswalk pipeline copies its JSIG input from `Celeannora/jsig-maintenance-playbook/reference/JSIG-source/raw/` — the raw dir is an upstream dependency of the processing package, not just clutter.
3. 2.9 MiB is 0.8% of content. The **raw PDF itself (4.4 MiB) must stay regardless**: it is the authoritative source document, and `PIPELINE-README.md` records that DCSA returns HTTP 403 to automated fetches, so this repo's copy is not trivially re-obtainable.

**If you still want them gone:** delete the 2 txt (keep PDF + the 2 extraction scripts), re-anchor `EXTRACTION-LOG.md` (3 citation spots) + `reference/crosswalk/README.md` ("extracted from the official PDF at `reference/JSIG-source/raw/`" stays true via the PDF) + manifest.

### F. Regenerable DOCX handbooks — `execution-plan/mrc-cards/*/MRC-HANDBOOK-*.docx` (240 KiB, 3 files) — **RECOMMEND: KEEP**

They are regenerable (`tools/render_mrc_handbook.py`), but `execution-plan/README.md` documents them as a **deliberate committed deliverable**: "The `.docx` is committed (the distributable deliverable)… Do not hand-edit a handbook" (and the gitignored `.pdf` companions show the repo already distinguishes regenerable-from-source artifacts). 240 KiB, human-facing value (bound handbooks for reviewers without the toolchain). Curation would fight a documented design decision for no meaningful gain.
**Re-anchor plan:** none. (If you disagree: delete the 3 docx + their manifest entries; `execution-plan/README.md` §handbook sections would need a wording update from "committed" to "regenerate on demand".)

### G. Considered and explicitly NOT candidates (no action proposed)

- `reference/crosswalk/controls/` (2.3 MiB — 47 workbooks + `INDEX.csv`): the crosswalk's primary cited deliverable (14 MRC-card crosswalk citations, deep-review Finding 1 inclusion rule, `controls/README.md`).
- The 12 smaller `crosswalk/csv/` files (13.6 MiB) — see category A.
- `reference/external-sources/nist-800-53-rev4-controls.xml` (1.3 MiB) — cited from the root README's first line; core reference.
- `templates/CCR-*.docx` (72 KiB) — hand-authored templates, not regenerable.
- Everything else in the tree (cards, scripts, reviews, playbooks) — all load-bearing.

## 4. Summary table

| Category | Size | Disposition | Re-anchors needed |
|---|---|---|---|
| A. 7 large CSVs | 310.0 MiB | **Delete** (or KEEP if self-containment preferred) | crosswalk README, COMPLETION_REPORT, deep-review Finding 1, manifest ×7 |
| B. `_intermediate/` uncited `_texts` dirs | 0.5 MiB | **Delete** (keep the 224-row-cited jsonl) | none |
| C. `error_*.txt` ×32 | 56 KiB | **Delete** | none |
| D. `source_notes/downloads/` | 896 KiB | **Delete conmon dup; promote-or-delete poam/sap** | manifest; optional external-sources promotion |
| E. raw fulltext/layout txt | 2.9 MiB | **Keep** (delete only if you accept losing extraction audit trail) | EXTRACTION-LOG, crosswalk README (if deleted) |
| F. Handbook docx ×3 | 240 KiB | **Keep** (documented intentional deliverable) | none |
| G. Everything else | — | **Keep** | — |

**Net effect if all recommendations are approved:** ≈ **311 MiB removed from HEAD** (≈89% of content), ~40 manifest entries removed, 3 documents re-anchored with dated notes, all gates re-run. **No effect on existing clone size without a history rewrite (your decision — §2).**

## 5. Execution checklist (only after explicit user approval — do not start unprompted)

1. `git rm` the approved specific paths (never `git add -A`/bulk adds).
2. `manifest.txt`: targeted removal of the corresponding entries (rule 3 — never regenerate wholesale); verify LC_ALL=C sort + no duplicates.
3. Re-anchor citations per §3 (dated notes, not silent edits).
4. Re-run all gates: `check_manifest.py`, `check_links.py`, `check_cadence.py` — all must PASS.
5. Optional, user-only: history rewrite to shrink the 50 MiB pack (force-push; breaks existing clones). **Never performed by the worker.**
6. Commit `autonomy: Q21-exec — <approved scope>`, push, run-log entry.

## 6. Open questions for the user

1. **A:** Approve deletion of the 7 large CSVs from HEAD? (Or keep for offline self-containment?)
2. **B/C/D:** Approve the partial deletes + conmon-duplicate delete? Promote the poam/sap templates into `external-sources/` (recommended for registry consistency), or just delete them?
3. **E/F:** Agree with KEEP for the raw txt and the handbook docx?
4. **§2.5:** Do you want a history rewrite at some point (separate, user-only operation)?
5. Anything in this proposal's measurements that contradicts what you know about the repo's consumers outside it? (This analysis covers only this repo.)