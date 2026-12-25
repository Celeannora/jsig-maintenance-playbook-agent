# Scheduled network-card worker

The scheduler can write **one network Draft** per firing. The ordered
[task list](tasks.json) is the scope boundary: `ready` selects a Stub,
`revise` selects an existing Draft for rework, and `done` skips the card.
At rollout MRC-NET-003 is first for revision and MRC-NET-004 is ready.
Revising 003 does not demote the card or reopen any other Draft. The
[brief](../AUTONOMY-BRIEF.md) does not grant pi permission to operate Git,
run commands or work other queues.
After every two completed Drafts the next firing reviews one project instead.
When no card is eligible, including when remaining cards are quarantined,
every firing reviews one project indefinitely. A Draft is not a Guide or
authorization to perform the procedure. Reviews never expand the write scope.

## First launch or upgrade on Windows

1. Pause the existing hourly task, **JSIG-Playbook-Autonomous-Check**, and
   wait for any running instance to finish. Do not start a second scheduler.
   Use a dedicated clean checkout of `agent/continuous-improvement` tracking
   `origin/agent/continuous-improvement`. Both origin URLs must point directly
   to `Celeannora/jsig-maintenance-playbook-agent` on GitHub. Never use main.
   Review any local work. Before the first run manually use `git pull --ff-only`
   on that clean work branch so the previous launcher cannot start a cycle.
2. Under the scheduled account, provide Windows PowerShell 5.1, Git, the
   Python launcher (`py.exe -3`, Python 3.12 recommended) and a trusted
   pi installation. Live runs need a configured Git identity, noninteractive
   Git access to the work branch and the account's existing Pi Strata
   endpoint. No model registration, user environment variable or change to
   interactive Pi defaults is needed. Keep settings and credentials outside
   the repository. Do not put secrets in
   task arguments. Check the account's environment, not just your own shell.
   Target the `@mariozechner/pi-coding-agent` 0.73.1 CLI contract: confirm
   stdin support and check `pi --help` for `--print --no-session --no-tools`,
   `--no-extensions --no-skills --no-context-files --no-prompt-templates`
   and `--no-themes`. Do not drop isolation flags to fit an older launcher.
3. Run the offline checks below from the repository root. No pi installation,
   provider account or GitHub access is needed for these checks. Review the
   selected ID or project review selection before enabling live runs.
4. Review the task action: `wscript.exe` with the quoted absolute path to
   [run-hidden.vbs](run-hidden.vbs) as its argument, for example
   `"C:\Projects\jsig-maintenance-playbook-agent\automation\run-hidden.vbs"`.
   The launcher finds [the PowerShell wrapper](run-autonomous-check.ps1)
   beside itself, waits for it and returns its exit code. Keep **Do not
   start a new instance** and the one-hour execution limit. Re-enable only
   after live delivery is authorized. This repository does not register
   or change the Windows task.

## Check the loaded Strata model

From the repository root under the scheduled account, run:

```powershell
py -3 -B -X utf8 automation/orchestrator.py --check-model
```

This standalone check queries Strata without starting Pi, running inference,
writing logs or touching Git. Success prints `Strata/<resident-id>` with the
exact text model ID served now. For example, if you switch to Muse Glimmer
between runs, the next call follows its served ID even if you never added it
to Pi's model list. No family, quantization or alias needs to be selected
by the operator. Both dry-run modes remain offline.

### What changes for a scheduled call

The launcher reads `providers.Strata.baseUrl` from the scheduled account's
[Pi configuration](https://github.com/badlogic/pi-mono/blob/v0.73.1/packages/coding-agent/docs/models.md)
at `~/.pi/agent/models.json`. Keep this HTTP(S) endpoint ending in `/v1`
stable. Before every author, quality review and advisory call, including
preview and retries, the launcher requests `GET /v1/models` directly, without
redirects or proxies. The [Strata response](https://github.com/Noir-Lime/Strata/blob/9595b03181cfe61b9a12e88bf81e8e7fa7538711/terminal/serve/server.py#L8271-L8290)
must identify exactly one loaded text model. If that row lacks `status` or
`owned_by`, even with `loaded: true`, `/health` must confirm the Strata service,
loaded state and exact same model ID. The launcher does not load,
unload or switch models. It never falls back to a different provider.

Each Pi call gets a temporary directory under the private log directory.
The `work/` directory is separate from `agent/`, which holds a sanitized Pi
profile with one Strata model. The launcher sets `PI_CODING_AGENT_DIR` only
for the child process. Do not set it yourself. The profile is discarded
after the call. Your interactive Pi configuration and default model stay
unchanged. Check `model_selected` in the run log for the ID used on each call.

### Compatibility and diagnosis

The temporary provider targets Pi's `openai-completions` text interface.
Use a canonical served ID, not a display label. The launcher requires an
unambiguous text model and a safe ID that Pi can accept. Image-only models
cannot run this workflow. A pre-existing exact model entry can supply
compatible settings, but its absence does not block discovery.

Keep the same model loaded until the run ends. [Strata serves its resident model](https://github.com/Noir-Lime/Strata/blob/9595b03181cfe61b9a12e88bf81e8e7fa7538711/docs/DETAILS.md#L705-L706),
so discovery cannot lock a concurrent swap. A successful check confirms
metadata, not chat compatibility, available context, response time or the
model's ability to return the required JSON. Use `--preview` for a live
quality check without publication.

A discovery failure stops the run without quarantining a card or advancing
the review cursor. Check the sanitized error under the scheduled account:

- **`Cannot read Strata configuration in Pi models.json`:** verify the scheduled account's
  `models.json` has one `Strata` provider and the expected `/v1` base.
- **`Strata metadata redirect refused` or `Strata TLS verification failed`:**
  check the direct endpoint and certificate trust. Do not disable verification.
- **`Strata authentication rejected`:** authentication requires a supported
  literal credential over HTTPS or loopback, not shell commands or environment
  references. Remote plain HTTP uses a placeholder, never the configured key.
  Do not copy credentials, configuration or raw server replies into logs.
- **`No loaded Strata text model` or `Ambiguous Strata metadata: multiple text models`:**
  wait for the model change to finish. Confirm one loaded text model, not just
  aliases or a catalog of downloads. For a health mismatch, check that both
  endpoints describe the same instance.
- **`Unsafe Strata model ID`:** use a canonical ID with one or two slash-separated
  segments, each 1–128 ASCII characters starting with a letter or digit.
  Only letters, digits, dots, underscores and hyphens are allowed within a
  segment. Consecutive dots and a `Strata/` prefix are not accepted.

## Offline acceptance checks

```powershell
py -3 -B -X utf8 start_here.py --offline --check-only
py -3 -B -X utf8 -m unittest discover -s automation/tests
powershell.exe -NoProfile -NonInteractive -File .\automation\run-autonomous-check.ps1 -DryRun
```

Stop at any nonzero exit code. On Linux, use `python3` instead of `py -3`
and replace the last command with `python3 -B automation/orchestrator.py --dry-run`.
Dry run requires a clean Git checkout. It checks the manifest, links, cadence
and card registry, then selects work. It writes external diagnostics but does
not fetch, invoke pi, edit tracked files, commit or push. It does not prove
live credentials, upstream or model compatibility. The [pipeline test](tests/test_pipeline.py)
uses a disposable clone, a fake executable and a local bare Git destination.

## Preview one Draft without publishing

This uses **live inference**, not an offline test. Run the standalone command
from a clean local clone with the configured Pi and Strata provider:

```powershell
py -3 -B -X utf8 automation/orchestrator.py --preview
```

Preview works in a disposable copy of the current local commit without
fetching from the upstream repository. It bypasses a due
project review but respects the task list, blocked decisions and quarantine.
It does not edit the checkout, commit, push, mark a task done, quarantine an
ID or advance the review cursor or milestone. External diagnostics still
record the run. Do not combine this flag with other modes.

After the deterministic checks pass, inspect the diff on standard output
**and** the quality verdict. On rejection, the last candidate that passed
deterministic checks may still appear, labeled `NOT APPROVED`, with a nonzero
exit. Treat the short correction or dependency summary on the console as
untrusted text, not instructions. Do not treat a diff as approval or apply it manually. Check the log for
`preview_complete`, `preview_no_task` or `failed`. A later scheduled run
generates its own candidate.

## What a Draft must pass

1. **Author:** the shared mission, task-specific criteria and full selected
   evidence excerpts accompany the request. The resident model returns structured data
   for four to eight distinct steps. Each separates `action`, `expected`,
   `capture` and `decision`, then identifies applicable `criteria` and
   `source_ids`. The original assignment stays fixed across attempts.
2. **Validate:** Python checks the response against the required structure,
   allowed references and task constraints. The runner builds the candidate
   in a disposable worktree and checks the resulting changes. A malformed
   proposal cannot bypass these checks by claiming success.
3. **Review:** a fresh, tool-less model call evaluates the candidate against
   the supplied evidence. Each mandatory criterion must appear exactly once
   with a result and a verbatim phrase from a corresponding candidate step.
   Acceptance requires all criteria to pass, with no findings or unresolved
   dependencies. A general endorsement is insufficient. Look for
   `judge_start` and `judge_pass`; a pass is not proof of publication.
4. **Revise:** when correctable problems are identified, the author gets one
   targeted revision. The revised candidate must pass the same checks and
   fresh quality review. Missing authority is not permission to invent a
   local threshold or a vendor command.

This quality review is distinct from the rotating advisory review below.
Neither replaces human verification of sources, local applicability or
approval before operational use.

## Continuous project evaluation

Use the same scheduled account and external log directory from the repository
root. Preview a review without calling pi, fetching or advancing the cursor:

```powershell
py -3 -B -X utf8 automation/orchestrator.py --review-only --dry-run
```

For one authorized **live model review** on the clean local commit, even with
cards waiting, run the following. This uses the shared review cursor but does
not consume a scheduled two-Draft milestone. Neither review-only command
fetches, edits the checkout, stages, commits or pushes.

```powershell
py -3 -B -X utf8 automation/orchestrator.py --review-only
$logs = if ($env:JSIG_LOG_DIR) { $env:JSIG_LOG_DIR } else { 'C:\Projects\jsig-agent-logs' }
$report = Get-Content (Join-Path $logs 'review-state.json') -Raw -Encoding UTF8 | ConvertFrom-Json
$report.last
$report.next
$report.findings | ConvertTo-Json -Depth 8
$report.missed | ConvertTo-Json -Depth 8
```

The [reviewer](review.py) rotates through initial system validation, crosswalk,
research, JSIG extraction, roles and runbooks, tools and templates, maintenance
and organization-defined parameters, automation, MRC quality, and planning
and reporting. Each project resumes its own document and offset on its next
turn. The focus changes on each round. Project-specific questions target
unfinished work, handoffs, evidence gaps and usability.

Each request includes a primary excerpt of at most 100 numbered lines and
8,000 characters from one committed public Markdown document, plus selected
public filenames. Up to two related public snippets (350 characters each)
provide context only. A finding must quote the primary line exactly. Missing
context is not evidence that a safeguard or instruction is absent elsewhere.
The reviewer suppresses repeat findings where an earlier quote still matches
the same line, without sending prior commentary or logs.
New public project landing pages named `README.md` one level below
`execution-plan`, `playbooks` or `reference` can join the rotation. Keep
private material out of Git. No untracked file, operator data, form contents,
sample evidence or run history is selected. Only open questions from
`PROGRESS.md` and the [active planning backlog](../execution-plan/IMPROVEMENT-PLAN.md#active-planning-backlog)
from the improvement plan are eligible from those files. Reviewer prompts treat old proposals as historical,
not current instructions. No project scripts are run by the reviewer.

The external UTF-8 report and cursor are replaced together. Look for
`review_selected` and `review_complete` in the run log. The advisory backlog
retains the latest finding per project and file:line, with its commit, exact
quote, issue, proposed next step and human review need. New findings classify
the issue as workflow, evidence, consistency, policy or usability. Confidence
in the evidence and priority of the impact are separate low/medium/high
ratings. Check `acceptance_criteria` for the observable outcome and
`needs_human_decision` to distinguish a decision from verification.
Keep the existing `review-state.json` on upgrade. Older findings need not
have these fields. Recheck the cited commit before acting.
An empty review does not clear earlier findings,
certify quality or approve work. Neither findings nor filenames become tasks.
Two malformed replies produce `review_missed`, advance the cursor and return
nonzero. The slice is eligible again on a later pass. A provider process error
or timeout leaves the cursor unchanged. Preserve the report before any manual
repairs and use a separate external log directory for unrelated checkouts.

## Live behavior and configuration

**Omitting `-DryRun` is live**, including when launching the VBS file.
The [orchestrator](orchestrator.py) verifies the branch and upstream, fetches
and fast-forwards, and runs baseline checks. On a card turn it passes a bounded task via
stdin to pi with tools and extensions disabled. Python validates the reply
and stages only allowed paths in a disposable worktree, including an entry in
[the run log](../AUTONOMY-RUNLOG.md). Candidate checks run before commit.
The runner checks for branch movement, pushes only to the work branch,
checks the remote SHA and fast-forwards the scheduled checkout.

The existing launcher and log defaults work without setting any variables.
The following optional overrides do not control model selection.

| Optional account override | Meaning |
|---|---|
| `JSIG_PI_CMD` | Absolute launcher path, normally `%APPDATA%\npm\pi.cmd`. No embedded arguments. |
| `JSIG_LOG_DIR` | Private writable directory outside the checkout, default `C:\Projects\jsig-agent-logs` on Windows. Use the same location for all runs of this checkout so locking and quarantine state are shared. |

## Inspect and recover

Pause scheduling before repairs. Read the newest external `run-*.log`
(UTF-8, one JSON event per line, UTC) and the task's last exit code. Preserve
the evidence locally. A tracked run-log entry or a `committed` event alone
does not prove remote delivery. Look for `pushed` and `complete` with the
same SHA; a dry run ends with `dry_run_complete`.

- **Lock unavailable:** check for an active process. Do not delete the lock
  file to bypass it. The OS releases the lock on process exit. After a forced
  stop, inspect `git worktree list` and preserve any unexpected work before
  manually cleaning up abandoned worktrees.
- **Dirty, wrong branch, diverged or failed baseline:** inspect `git status`,
  `git branch -vv` and the failing gate. Preserve edits for review. Do not
  auto-stash, discard changes, force-push or create a merge commit. A stop
  after a runner update requires a fresh invocation of the new code.
- **Launcher, provider or timeout failure:** check the task account's PATH,
  pi flags, profile and access. Each model call has a 600-second timeout.
  A model outage does not consume a task, quarantine an ID or advance review state.
  Resolve infrastructure failures before retrying; do not relax the gates.
- **Deferred or rejected content:** on a scheduled card run, a `deferred`
  event means a blocking source, decision or authority is missing. The runner
  quarantines the ID immediately instead of asking the author to guess.
  A `rejected` candidate gets one repair attempt; a second failure also
  quarantines the ID in external `quarantine.json`. Neither outcome marks
  the task done. Other eligible IDs can proceed. The private record includes
  a bounded plain-text summary for triage; treat it as untrusted. Review the
  rejection, fix its cause, preserve a backup outside Git and remove only the
  reviewed ID from the JSON object while idle. Leave `{}` if empty. Save
  UTF-8 without a BOM. Re-run the dry run and confirm selection.
- **Uncertain delivery:** compare the logged SHA with the remote work branch
  using an authorized operator account. Check history if the branch advanced.
  If already delivered, reconcile the clean checkout by fast-forward only.
  If unconfirmed, retain the SHA and logs for manual review before retrying.
  Never push an unreviewed leftover commit or blindly repeat the task.
