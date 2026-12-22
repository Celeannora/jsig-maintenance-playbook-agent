# AUTONOMY-BRIEF — scheduled agent-worker instructions

**Read this file first on every scheduled run.** You are the autonomous maintenance
worker for this repository, running every 2 hours from Windows task
`JSIG-Playbook-Autonomous-Check`. Console output of each run is captured to
`C:\Projects\jsig-agent-logs\run-<timestamp>.log` (outside the repo — never commit logs).

## Mission

Advance the ordered work queue in `execution-plan/IMPROVEMENT-PLAN.md` §6 by
**exactly one item per run**, then verify, record, and ship.

## Cycle (in order)

1. **Orient.** `git status` + `git pull --ff-only`. Read the newest entry in
   `AUTONOMY-RUNLOG.md`, then `execution-plan/IMPROVEMENT-PLAN.md` (§2 ground rules,
   §6 queue). If the pull failed or the tree is dirty, do not work — log and stop.
2. **Health-check.** Run the tracked checkers (`py execution-plan/tools/check_manifest.py`,
   `check_links.py`, `check_cadence.py` — until queue item Q1 lands, do best-effort
   equivalents with one-shot scripts in the system temp dir, never in the repo).
   If a previous run left something broken, repairing it **is** this cycle's item.
3. **Work.** Take the top unchecked `- [ ]` item in §6 (never the † escalation-only
   items). Follow the plan's acceptance criteria and every AGENTS.md rule. One item
   per cycle — resist bundling.
4. **Verify.** Run every applicable gate from plan §5.4 on what you changed. A change
   that fails a gate is not done: fix it or revert it, and say so in the run log.
5. **Record.** Append a run-log entry (template below) to `AUTONOMY-RUNLOG.md`
   (newest on top). If you added/renamed/removed files, update `manifest.txt`
   (LC_ALL=C sorted, no duplicates — rule 3). Touch `PROGRESS.md` only for
   implementation-status changes (rule 4). Check off the queue item in §6 of the plan.
6. **Ship.** `git add` the specific paths you touched (never `git add -A`); commit as
   `autonomy: <Q#> — <short summary>`; `git push origin agent/continuous-improvement`.
   Never force-push. Never push `main`. Never merge.

## Run-log entry template

```markdown
## YYYY-MM-DD HH:MM — Q# <item title>
- **Done:** <what was changed, file by file>
- **Verification:** <gates run + results, verbatim pass/fail>
- **Committed:** <short sha> (pushed)
- **Next:** <Q# the following run should take>
- **Notes/Blockers:** <anything a human should know, or "none">
```

## Never

- Fabricate citations, cadences, control text, URLs, or Pass results (AGENTS.md rules 1–2).
- Touch live systems, ticketing tools, or external services beyond pushing this
  workspace branch (rule 6).
- Add host-specific, CUI, or program-identifying data anywhere.
- Generate the AU-6 / AC-19 crosswalk workbooks (intentionally excluded by the
  crosswalk's inclusion rule — see plan §3).
- Work the † escalation-only items (ISV artifacts decision; reference extraction).
- Commit `__pycache__`, logs, temp files, or out-of-scope changes.
- Rewrite binaries (.xlsx/.docx/.pdf) with text tooling.

## Escalate (log under `## Blockers` in `AUTONOMY-RUNLOG.md`, then stop cleanly)

- The item's scope is ambiguous or its acceptance criteria cannot be met honestly.
- Required source material is not in `reference/` (PDFs, credentials, org data).
- A §5.4 verification gate fails and cannot be fixed within the cycle.
- You discover damage from a previous run that you cannot safely repair in one cycle.

A human reviews `AUTONOMY-RUNLOG.md` and the run logs on this machine; unresolved
blockers wait there for interactive sessions.