# Report Quality Standard — JSIG Maintenance-Planning Repo

| | |
|---|---|
| **Status** | Active standard (plan item Q23/WS-U4, 2026-12-22). Template-level fixes and card-prose tightening follow in later cycles — see §6. |
| **Applies to** | Every prose-bearing artifact this repo generates or hand-authors: MRC cards (`execution-plan/mrc-cards/**`), handbooks (`render_mrc_handbook.py` output), the ISV report (`New-ISVReport.ps1` / SAMPLE HTML), variance records (`generate_variance.py`), plans/reviews/status docs (`execution-plan/*.md`, `MAINTENANCE-PLAN.md`, `PROGRESS.md`). |
| **Method** | Every "current state" figure in §6 was measured on 2026-12-22 with the scans described in-place. No figure here is an estimate. |

---

## 1. The eight rules

1. **BLUF first.** The first paragraph (or first table row) of any report, card section, or review states the conclusion/result/decision. Supporting detail follows. A reader who stops after the first 5 lines must know the outcome.
2. **Imperative in procedures.** Steps are commands: "Run…", "Record…", "Escalate…". No "the administrator should be advised to…", no passive procedure voice. Descriptive sections may use indicative voice, but state facts, not intentions.
3. **Tables over prose for enumerable facts.** Anything with ≥3 parallel items (cadences, thresholds, role mappings, check results, triage decisions) is a table or a definition list, not a paragraph. Prose is for reasoning and caveats only.
4. **Evidence-first.** Every factual claim carries its source: a repo-relative citation (AGENTS.md rule 2), a measured value with the measurement method, or an explicit flag that it is unverified. A claim with none of the three does not ship. Never fabricate cadences, control text, URLs, or Pass results (AGENTS.md rules 1–2).
5. **Length caps.** Per artifact type — §4. Exceeding a cap is a review finding, not a style preference.
6. **Banned fluff.** The blacklist in §3. Each banned pattern has a replacement rule, not just a prohibition.
7. **Dated notes over silent edits.** Corrections to a shipped document get an appended dated note (the pattern used throughout `execution-plan/EXECUTION-PLAN-DEEP-REVIEW.md`), preserving the audit trail.
8. **Structured output for generated reports.** Scripts emit machine-readable objects/CSV/JSON in addition to human-readable text (the `scripts/README.md` standard, rule 4). A report nobody can pipe into a tracker is half a report.

## 2. Voice and framing for this repo specifically

- Write for the accountable role the artifact addresses (ISSO/ISSM/DCN per JSIG §1.5), not for a general audience.
- No marketing register: this repo's artifacts are working documents. No "robust", "seamless", "best-in-class", no self-justifying framing (the root README's 2026-12-22 rewrite removed exactly this — see `AUTONOMY-RUNLOG.md` Q20).
- Network-agnostic language (AGENTS.md rule 7): describe the control objective and process, not vendor configuration steps — except Guide-status MRC cards, which name the baseline stack's actual screens/commands (rule 8).
- Uncertainty is stated, never smoothed over: "no specific cadence documented" / nearest-documented-analogue flags (AGENTS.md rule 1) are features, not weaknesses to edit out.

## 3. Banned-fluff blacklist (with replacements)

| Banned | Replace with |
|---|---|
| "It is important to note that…", "Please note that…", "It should be noted…" | State the thing directly. |
| "In order to X" | "To X" |
| "Utilize" | "Use" |
| "There are X items that…" / "It is possible to…" | "X items…" / direct statement |
| Hedges stacked on facts ("may potentially", "could possibly") | One hedge maximum, and only when the uncertainty is real and flagged (rule 4). |
| Filler transitions ("Furthermore", "Moreover", "Additionally", "In addition") at paragraph starts | Delete; let the bullets/tables carry the structure. |
| Self-referential narration ("This document provides an overview of…") | The BLUF result itself (rule 1). |
| "As mentioned above/elsewhere" without the actual pointer | The actual link/anchor. |
| Exclamation points in procedural text | None. |

Measured 2026-12-22: the classic hedge/filler set above is already rare in card prose (a repo-wide grep of `mrc-cards/**/*.md` for 15 common filler patterns returns single-digit hits, most of them inside code spans or legitimate "note the exact path" style instructions). The standard's real work here is preventing drift and fixing the structural issues §6 measures — not a mass deletion campaign.

## 4. Length caps per artifact

| Artifact | Cap | Notes |
|---|---|---|
| MRC card, one Procedure step (one numbered item) | ≤ 60 words in the step text itself; the `— Expected result / — Capture / — Stop/continue` tails go in sub-bullets, not one run-on line | Current violations: §6.2 |
| MRC card, whole file | ≤ 250 lines | Cards that grow past this are candidates for splitting or for moving triage tables into `references/`-style appendices |
| Handbook chapter (generated) | No hard cap; every section opens with a ≤ 3-sentence purpose line | `render_mrc_handbook.py` renders card content — fixing cards fixes handbooks (rule: generator-owned content is edited in the generator/card source, never in the .docx) |
| ISV report, per-check section | Result badge + ≤ 3 evidence lines + command | The SAMPLE already models this; keep it |
| Variance record | Fixed template fields only | `generate_variance.py` output is schema-bound; prose lives in the template, not ad-hoc |
| Plans/reviews/status docs | No hard cap, but §1 rule 1 (BLUF) and rule 3 (tables) are mandatory | The `EXECUTION-PLAN-DEEP-REVIEW.md` glance-table pattern is the model |

## 5. Application per generator/template

| Template | Status vs this standard (2026-12-22 audit) | Follow-up |
|---|---|---|
| `execution-plan/tools/render_mrc_handbook.py` | Structurally sound (renders card markdown → docx; tables preserved). Fluff in handbooks = fluff in cards. | No template change planned; card-prose tightening (§6.2) propagates automatically on regeneration |
| `execution-plan/initial-system-validation/New-ISVReport.ps1` + SAMPLE HTML | **Already close to compliant**: evidence-first (command + captured evidence per item), result badges, summary cards, minimal prose. The one prose block worth tightening was the `<footer>` self-referential pipeline narration — **fixed 2026-12-22** (footer now states sources + points here; SAMPLE regenerated from `evidence-SAMPLE.json`, digest-verified; diff = footer text only). | Done. Q†1 boundary respected: collection/rendering logic untouched — prose only |
| `execution-plan/tools/generate_variance.py` | Schema-bound output; compliant by construction | None |

## 6. Current-state audit (measured 2026-12-22)

### 6.1 What is already good

- ISV report/SAMPLE: evidence-first, table/badge-driven — keep as the positive example for generated reports.
- Card structure: consistent `Expected result / Capture / Stop/continue` tri-tail across Guide cards is a genuinely good pattern (it *is* BLUF-per-step). The problem below is formatting, not content.
- Filler/hedge density in cards: near zero (§3).

### 6.2 Worst offenders — long run-on lines (batch tightening queue)

Scan: every non-code, non-table, non-heading line in `mrc-cards/{ops,master,network-infra}/*.md`, sentences ≥ 45 words. **268 hits**; top 12:

| Words | File : line | What it is |
|---|---|---|
| 128 | `ops/MRC-OPS-073.md:42` | Procedure step tail: one line carries Expected-result items (a)–(f) |
| 127 | `ops/MRC-OPS-083.md:42` | Same pattern |
| 100 | `master/MRC-085.md:21` | "Other references" link chain on one line |
| 99 | `ops/MRC-OPS-074.md:42` | Procedure step tail (a)–(n)-style enumeration |
| 98 | `ops/MRC-OPS-084.md:42` | Procedure step tail |
| 98 | `ops/MRC-OPS-075.md:42` | Procedure step tail |
| 97 | `master/MRC-084.md:21` | "Other references" link chain |
| 91 | `ops/MRC-OPS-035.md:19` | Long single-line prose |
| 90 | `ops/MRC-OPS-068.md:42` | Procedure step tail |
| 86 | `ops/MRC-OPS-022.md:59` | Procedure step tail |
| 85 | `ops/MRC-OPS-067.md:42` | Procedure step tail |
| 85 | `ops/MRC-OPS-018.md:19` | Long single-line prose |

**Fix pattern (later cycles, batched):** split each run-on into sub-bullets (one Expected/Capture/Stop-continue item per bullet; one reference link per line). **Constraint:** most cards are generator-owned (`build_mrc_cards.py` et al.) — fixes go into the generators/card sources and are regenerated + gate-checked (the Q2 lesson), never hand-edited into generated files.

### 6.3 Not done yet (deferred by design)

- ~~Footer-prose tightening in `New-ISVReport.ps1` + SAMPLE regeneration (§5).~~ **Done 2026-12-22.**
- Batch tightening of the §6.2 offenders.
- Optional future gate: a prose-lint script (sentence-length + blacklist scan) under `execution-plan/tools/`, modeled on `check_cadence.py`. Not built — the manual scan above is reproducible and sufficient until drift appears.
