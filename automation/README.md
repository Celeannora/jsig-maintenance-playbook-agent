# Run maintenance in a Pi session

**Disable the old Windows task before opening Pi.** In an interactive
terminal at the exact repository root, Pi loads `.pi/extensions/jsig.ts`
and starts an hourly timer automatically. There is no start command or
per-run confirmation. Opening Pi does not publish anything immediately.
The first live cycle is due **one hour later** and can automatically commit
and push a validated Draft to `agent/continuous-improvement`.

## Start or upgrade

1. **Disable the legacy task first.** In Windows Task Scheduler, disable
   `JSIG-Playbook-Autonomous-Check` if present and wait for any active run
   to finish. Pi neither disables nor registers Windows tasks. Never use both
   launchers or multiple Pi timers. Keep the same account and external
   `JSIG_LOG_DIR` so all runs share the lock, quarantine and review state.
2. **Prepare a dedicated checkout.** Use a clean `agent/continuous-improvement`
   tracking `origin/agent/continuous-improvement`. Both origin URLs must point
   directly to `Celeannora/jsig-maintenance-playbook-agent` on GitHub.
   Never use main. Review local work and fast-forward with `git pull --ff-only`
   before loading the extension. Do not edit the checkout while the task runs.
3. **Check prerequisites.** Use Git, Python (3.12 recommended; `py.exe -3`
   on Windows), and a trusted `@mariozechner/pi-coding-agent` 0.73.1
   installation. Live delivery requires a Git identity, noninteractive
   access to the work branch and the runner account's existing Strata
   endpoint. Keep credentials outside the repository. Run the
   [offline checks](#offline-acceptance-checks) before opening Pi.
4. **Review the code before trusting it.** A local extension runs code as
   your account. Inspect `.pi/extensions/jsig.ts` and the runner before
   granting project trust. From the repository root, start `pi` interactively
   with project extensions enabled. Pi discovers the command automatically.
   If Pi was already open, use `/reload` or restart Pi from the root after
   reviewing updates. If the command is missing, check the working directory,
   project trust and extension loading. Do not paste these commands as a
   prompt to a model.

Enter these commands **inside Pi**, not in PowerShell:

| Command | Effect |
|---|---|
| `/jsig` or `/jsig status` | Inspect this session's timer and active work. This does not query Windows Task Scheduler or confirm remote delivery. |
| `/jsig dry-run` | Run one offline selection check. No fetch, inference, commit or push. This does not turn off the live timer. |
| `/jsig stop` | Cancel future runs in this session only. A child already running can still finish and publish. |

Busy Pi sessions, pending prompts and an active child can cause a tick to be
skipped. There is no catch-up. Keep Pi open for recurring work. Closing Pi
ends the timer. A reload, session change or restart at the root starts a
fresh one-hour countdown, even after a stop. Print, JSON and RPC modes do
not start the timer. For offline inspection only, use the Python commands
without opening interactive Pi, or stop the timer first.
The shared `runner.lock` guards overlapping runs, not two independent schedules.
Pi reports status and exit outcome; inspect the private logs for details.
Look for `JSIG: hourly` or `JSIG: stopped` in session status.

## Scope and isolation

The [task list](tasks.json) allows at most one network Draft per run.
`ready` selects a Stub, `revise` reworks an existing Draft without demoting
it, and `done` skips the card. After each pair of completed Drafts, or if no
card is eligible, the runner checks for advisory work. It can idle without
inference when coverage is complete. A Draft is not a Guide or authorization
to perform the procedure.

The interactive extension starts Python. Python controls Git and invokes
separate tool-less Pi children for model work. **Only those children** run
with extensions disabled. Check `pi --help` for stdin support and
`--print --mode json --no-session --no-tools --no-extensions --no-skills`,
`--no-context-files --no-prompt-templates --no-themes`. Do not drop
isolation flags or disable extensions in the interactive host.

## Check the loaded Strata model

From the repository root under the runner account, run:

```powershell
py -3 -B -X utf8 automation/orchestrator.py --check-model
```

This standalone check queries Strata without starting Pi, running inference,
writing logs or touching Git. Success prints `Strata/<resident-id>` with the
exact text model ID served now. For example, if you switch to Muse Glimmer
between runs, the next call follows its served ID even if you never added it
to Pi's model list. No family, quantization or alias needs to be selected
by the operator. Both dry-run modes remain offline.

### What changes for a worker call

The launcher reads `providers.Strata.baseUrl` from the runner account's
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
profile with one Strata model in `models.json`. Its temporary `settings.json`
disables automatic compaction, session retries and provider retries so Pi
does not silently summarize the assignment or add attempts outside the
runner's budget. The launcher sets `PI_CODING_AGENT_DIR` only for the child
process. Do not set it yourself. The profile is discarded
after the call. Your interactive Pi configuration and default model stay
unchanged. Check `model_selected` in the run log for the ID used on each call.

The default output budget is one quarter of the context window, capped at
8,192 tokens. A 32,768-token or larger context therefore allows up to 8,192
output tokens. If no usable context is available, the 8,192-token fallback
context gives 2,048 output tokens. A length-truncated reply can retry with
up to half the context, capped at 16,384 tokens. Strata's `limit.output`
and the exact model's `maxTokens` can lower either budget. These are ceilings,
not guarantees that the entire prompt and response will fit.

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
the review cursor. Check the sanitized error under the runner account:

- **`Cannot read Strata configuration in Pi models.json`:** verify the runner account's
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

Use Node.js 20 or later for the offline extension tests. These commands
do not require opening an interactive Pi session.

```powershell
py -3 -B -X utf8 start_here.py --offline --check-only
py -3 -B -X utf8 -m unittest discover -s automation/tests
py -3 -B -X utf8 automation/orchestrator.py --dry-run
```

Stop at any nonzero exit code. On Linux, use `python3` instead of `py -3`.
Dry run requires a clean Git checkout. It checks the manifest, links, cadence
and card registry, then selects work. It writes external diagnostics but does
not fetch, invoke pi, edit tracked files, commit or push. It does not prove
live credentials, upstream or model compatibility. The [pipeline test](tests/test_pipeline.py)
uses a disposable clone, a fake executable and a local bare Git destination.
To isolate Draft checks, run the same unittest command with
`-p test_worker.py` for scope and policy or `-p test_quality.py` for critic
verdicts. These tests use fixtures, not live records or model judgments.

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
ID or advance the review cursor or milestone. It does write private
diagnostics and can save one approved candidate. Do not combine this flag
with other modes.

After the deterministic checks pass, inspect the diff on standard output
**and** the quality verdict. On rejection, the last candidate that passed
deterministic checks may still appear, labeled `NOT APPROVED`, with a nonzero
exit. Treat the short correction or dependency summary on the console as
untrusted text, not instructions. Do not treat a diff as approval or apply
it manually. Check the log for `preview_complete`, `preview_no_task` or
`failed`. A normal scheduled run generates its own candidate.

### Publish exactly the reviewed preview

**This is a live Git commit and push.** Enter `/jsig stop`, wait for the
worker to exit and use the same account, external log directory and clean
work branch as the preview. Inspect the complete diff and confirm that the
specific Draft is authorized for publication. Only then run:

```powershell
py -3 -B -X utf8 automation/orchestrator.py --promote-preview
```

Promotion bypasses a due advisory review and does not invoke Pi. It rechecks
the baseline, synchronized branch, base commit and task eligibility,
revalidates the answer and review, and reconstructs
the exact Git tree including the original run-log timestamp. A different
tree cannot ship. Look for `preview_replayed`, then `committed`, `pushed`
and `complete`. Only the normal remote checks confirm delivery.

The private log directory holds at most one `approved-preview.json` bundle.
Successful promotion removes it. An unused bundle expires 24 hours after
the recorded UTC timestamp. Starting another
preview invalidates the previous one, even if no task is found or the new
candidate fails. A missing, malformed, future-dated, expired or mismatched
bundle stops promotion. If the branch, task or critic contract changed,
review a new preview rather than editing the bundle or resetting Git.

Keep the log directory outside every Git worktree. On Windows, restrict
inherited permissions to the runner account. On POSIX, the runner must own
the directory, with no group or world write access; keep the bundle private
(`0600`). The bundle contains
untrusted model output and the review, not just a diff. Never commit or
share it. Its checksum detects accidental corruption, not malicious edits
by someone with write access.

## What a Draft must pass

1. **Author:** the shared mission, task-specific criteria and full selected
   evidence excerpts accompany the request. The resident model returns
   four to eight distinct steps. Each separates `action`, `expected`,
   `capture` and `decision`, then identifies applicable `criteria` and
   `source_ids`. The original assignment stays fixed across attempts.
2. **Validate:** Python checks the response against the required structure,
   allowed references and task constraints. The runner builds the candidate
   in a disposable worktree and checks the resulting changes. A malformed
   proposal cannot bypass these checks by claiming success.
3. **Review:** a fresh, tool-less critic checks every mandatory criterion
   exactly once against the supplied evidence. Its `review_id` binds the
   verdict to the task and exact answer, not to the reviewer's identity.
   A reference such as `2.decision` points to a field on a step tagged with
   that criterion. In the same call, the critic challenges one such decision
   with a realistic adverse case and states the expected response.
   `ACCEPT` requires a `SAFE` challenge, all criteria passing, no unresolved
   dependencies and no findings above `MINOR`. A `FALSE_PASS` requires a
   substantive correction, not a style edit. Look for `judge_start` and
   `judge_pass`; a pass is not proof of publication.
4. **Revise:** a substantive `REVISE` needs an actionable finding. Up to two
   targeted author revisions are allowed. Each revised candidate must pass
   deterministic checks and fresh review. Missing authority is not permission
   to invent a local threshold or vendor command.

The [worker](worker.py) checks tagged wording, not real records. For
MRC-NET-003 through 009 it checks the device family in the C1 action
(both switches and routers for 008). It rejects selected false passes,
such as treating a missing firmware baseline as proof of currency or a
past exercise as overriding a current synchronization fault. These tests
cannot prove that the procedure handles every case or matches local policy.

For example, a firewall's latest configuration backup succeeded, but the
rule-set history is missing. The operator must keep the rule set unverified
and escalate the missing history on discovery, not mark the firewall covered.
Check the latest attempt and last success separately for each type. Use the
approved deadline to distinguish met, pending and overdue changes. A late
success does not erase a missed deadline.

This gate is distinct from the rotating advisory review below. Neither
replaces human source verification or approval before operational use.

### Retry limits

Card work has an overall budget of eight model calls and 40 minutes.
Each call gets at most 600 seconds or the remaining budget, whichever is
less. The runner checks the deadline before publication. Cleanup and a
delivery already in progress may finish later. Retry counts are ceilings,
not a promise to exhaust every allowance. The outer prompt limit is 65,536
UTF-8 bytes, not a guarantee that a model's context window will fit the
request. Advisory prompts have a tighter limit.

- **Truncation:** a `generation` event with `stop: length` means partial
  output was discarded. Expanded retries require the same resident model.
- **Response format:** `format_retry` indicates a retry, not a content
  revision. Truncation, malformed author JSON, schema errors such as missing
  fields and invalid critic verdicts share two retries, not two per call.
  A stale verdict retries the critic on the same candidate. Exhausting retries
  on truncation or an invalid verdict stops the run without quarantining the card.
  Exhausting them on author JSON or schema errors quarantines the ID on a
  scheduled card run.
- **Substantive failure:** inspect `rejected` and `revision_requested`.
  A scheduled run can quarantine the card after the initial candidate and
  two failed corrections. A genuine blocking dependency (`deferred`)
  quarantines it immediately. Preview never changes quarantine.

## Continuous project evaluation

Use the same runner account and external log directory from the repository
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
```

### Review scope and standards

The [reviewer](review.py) rotates among eligible tracks, one excerpt per
turn. For each finding, check the strongest argument that the current
approach works (`steelman`), then try the case that could defeat it
(`counterexample`). Look for a minimal fix and a testable outcome.

| Track | What to verify before acting |
|---|---|
| Code | Trace a concrete input through the relevant branch and its callers. Check error handling, unintended writes and existing tests. Ask for a regression test that fails before the fix and passes after it. |
| Reports | Check the crosswalk completion report and BIOS or runbook research against the [report standard](../execution-plan/REPORT-STANDARD.md). Lead with the decision. Trace claims to sources, reproduce measurements and flag uncertainty. |
| MRCs | Walk through a missing, stale or contradictory record. A complete evidence package is not proof of health. Check who receives an unresolved finding and what evidence would close it. |
| Planning | Verify handoffs and open decisions in project guidance, role runbooks, templates and planning references. Distinguish proposals from approved instructions. |

The source lists cover selected committed public automation modules, tests,
Python tools, PowerShell scripts and the Pi extension. Report generators
rotate with reports. Reviewers read code without running it, so they cannot
verify test results. None of these tracks authorizes repairs or expands Draft
scope.

The report standard (§4) caps each MRC action at 60 words and each card at
250 lines. It calls for separate sub-bullets for expected result, capture
and stop/continue. The Draft renderer still combines those fields on one
line. A passing verdict does not certify that layout.

Three focus passes cover unchanged content, followed by a seven-day cooldown
per document. Later rounds vary the focus. New or changed documents become
eligible without invalidating other documents' coverage. When all documents
are cooling down, `review_idle` requires no model call. An idle scheduled
review can still acknowledge a due milestone.

Each request includes a primary excerpt of at most 100 numbered lines and
8,000 characters from one committed public file, plus selected
public filenames. Up to two related public snippets (350 characters each)
provide context only. A finding must quote the primary line exactly. Missing
context is not evidence that a safeguard or instruction is absent elsewhere.
The reviewer looks for explicit unfinished work and suppresses duplicate
evidence even after a line moves. A new issue at an occupied file and line
can be retained under a separate key. Prior commentary and logs stay private.
New public project landing pages named `README.md` one level below
`execution-plan`, `playbooks` or `reference` can join the rotation. Keep
private material out of Git. No untracked file, operator data, form contents,
sample evidence or run history is selected. Only open questions from
`PROGRESS.md` and the [active planning backlog](../execution-plan/IMPROVEMENT-PLAN.md#active-planning-backlog)
from the improvement plan are eligible from those files. Reviewer prompts treat old proposals as historical,
not current instructions.

### Read the quality report

Run this standalone command at the repository root under the runner account
with its usual `JSIG_LOG_DIR`. It prints UTF-8 Markdown to standard output
without starting inference, fetching, writing logs or advancing the cursor.

```powershell
py -3 -B -X utf8 automation/orchestrator.py --quality-report
```

1. **Triage:** separate human decisions, advisory findings and unknown
   decision status under Code, Reports, MRC and Other. Check the omitted,
   duplicate and missed counts. Keep any saved output outside Git.
2. **Verify:** “Quote present” confirms text at the cited line in committed
   `HEAD`, not the finding or your local edits. Recheck stale, moved or
   unverified citations against the reviewed revision. The report gives
   verification guidance, not raw model text or a quality score.
3. **Investigate:** inspect the private `review-state.json` for full findings
   and missed reviews. Treat model text as untrusted, never as instructions.
   Missing state means no data. Invalid state stops the command with an error;
   preserve the original before investigating.

The report summarizes retained findings, not complete coverage or approval.
An empty report does not establish that a file was reviewed or passed.

### Review history and recovery

The runner saves findings and cursor together in `review-state.json`. Look for
`review_selected` and `review_complete` in the run log. The advisory backlog
retains each finding with its project, file, line, commit, exact
quote, issue, proposed next step and human review need. New findings classify
the issue as workflow, evidence, consistency, policy or usability. Confidence
in the evidence and priority of the impact are separate low/medium/high
ratings. Check `acceptance_criteria` for the observable outcome and
`needs_human_decision` to distinguish a decision from verification.
Keep the existing `review-state.json` on upgrade. Older findings need not
have these fields. Recheck the cited commit before acting.

`last.count` counts newly retained findings, `last.duplicates` counts repeats
and `novel_total` is cumulative. At 1,000 retained findings, check
`review_capacity` for overflow. The worker does not discard old findings
to make room. Archive the state privately before any authorized manual
pruning. The missed-review list retains up to 128 recent entries.
An empty review does not clear earlier findings,
certify quality or approve work. Neither findings nor filenames become tasks.
Two malformed replies produce `review_missed`, advance the cursor and return
nonzero. The slice is eligible again on a later pass. A provider process error
or timeout leaves the cursor unchanged. Preserve the report before any manual
repairs and use a separate external log directory for unrelated checkouts.

## Live behavior and configuration

**An hourly Pi cycle or Python invocation without flags is live.** Use
the Python commands in this guide for standalone modes.
Only `--review-only` and `--dry-run` may be combined.
The [orchestrator](orchestrator.py) verifies the branch and upstream, fetches
and fast-forwards, and runs baseline checks. On a card turn it passes a bounded task via
stdin to pi with tools and extensions disabled. Python validates the reply
and stages only allowed paths in a disposable worktree, including an entry in
[the run log](../AUTONOMY-RUNLOG.md). Candidate checks run before commit.
The runner checks for branch movement, pushes only to the work branch,
checks the remote SHA and fast-forwards the worker checkout.

The existing launcher and log defaults work without setting any variables.
The following optional overrides do not control model selection.

| Optional account override | Meaning |
|---|---|
| `JSIG_PI_CMD` | Absolute launcher path, normally `%APPDATA%\npm\pi.cmd`. No embedded arguments. |
| `JSIG_LOG_DIR` | Private writable directory outside the checkout, default `C:\Projects\jsig-agent-logs` on Windows. Use the same location for all runs of this checkout so locking and quarantine state are shared. |

## Inspect recent calls and quarantine

Run these standalone commands from the repository root with the runner
account and its usual log directory. They do not start inference or publish.

```powershell
py -3 -B -X utf8 automation/orchestrator.py --stats
py -3 -B -X utf8 automation/orchestrator.py --list-quarantine
```

`--stats` summarizes validated `generation` events by model across the
100 newest recognized logs, including legacy logs. Look for call counts,
stop reasons, `input_tokens`, `output_tokens` and `elapsed_ms`. A retry is
another call, not another completed card. Files over 2 MiB and invalid
records can be skipped. No generation data is not evidence of success.

Scheduled runs and live advisory reviews retain the newest 500
`run-v2-*.log` files and protect
the open log. Rejection records retain the newest 100 `rejected-*.json`
diagnostics with categorized reasons rather than raw responses. Rotation
does not remove legacy run logs, quarantine backups or review state.

### Release one reviewed ID

Enter `/jsig stop` and wait for the active run to end. Inspect the listed ID,
time, base and sanitized reason. Resolve the cause with the authorized
owner first. To release **only** MRC-NET-003, for example, if listed:

```powershell
py -3 -B -X utf8 automation/orchestrator.py --release-quarantine MRC-NET-003
py -3 -B -X utf8 automation/orchestrator.py --list-quarantine
py -3 -B -X utf8 automation/orchestrator.py --dry-run
```

The runner backs up the original bytes to a private `quarantine-*.bak`
before replacing `quarantine.json` under the shared lock. Backups can
contain untrusted legacy text. Do not hand-edit the JSON or commit these
files. Release restores eligibility only; it does not approve a Draft,
change the task list, bypass other blocks or guarantee the next selection.

## Recover a stopped run

Stop the Pi timer and wait for active work before repairs. Read the relevant external `run-v2-*.log`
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
  Pi flags, profile and access.
  A model outage does not consume a task, quarantine an ID or advance review state.
  Resolve infrastructure failures before retrying; do not relax the gates.
- **Quarantined content:** other eligible IDs can proceed. Use the
  [single-ID recovery procedure](#release-one-reviewed-id) only after
  human review, never to bypass missing evidence or a policy decision.
- **Uncertain delivery:** compare the logged SHA with the remote work branch
  using an authorized operator account. Check history if the branch advanced.
  If already delivered, reconcile the clean checkout by fast-forward only.
  If unconfirmed, retain the SHA and logs for manual review before retrying.
  Never push an unreviewed leftover commit or blindly repeat the task.

## Legacy alternative: Windows Task Scheduler

Use this only **instead of** Pi session scheduling. Never run both. If a
legacy task must remain active, do not open an extension-enabled interactive
Pi session at the checkout root. Stopping one Pi session is not a permanent
opt-out. When moving to Pi, disable the task first and wait for it to finish.

The optional Windows PowerShell 5.1 path uses `wscript.exe` with the quoted
absolute path to [run-hidden.vbs](run-hidden.vbs). It invokes the adjacent
[PowerShell wrapper](run-autonomous-check.ps1) and returns its exit code.
Keep **Do not start a new instance** and the one-hour execution limit.
Launching VBS or the wrapper without `-DryRun` starts live work immediately.
The repository does not register, disable or modify a Windows task.
