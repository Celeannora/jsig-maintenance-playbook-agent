# Scheduled network-card worker

The scheduler can advance **one** ready network Stub to a Draft per firing.
The ordered [task list](tasks.json) is the scope boundary. The [brief](../AUTONOMY-BRIEF.md)
does not grant pi permission to operate Git, run commands or work other queues.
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
   provider. No model environment variable or Pi default change is needed. Keep these
   settings and credentials outside the repository. Do not put secrets in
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

This standalone diagnostic reads the standard [Pi registry](https://github.com/badlogic/pi-mono/blob/v0.73.1/packages/coding-agent/docs/models.md)
at `~/.pi/agent/models.json` and queries the configured Strata server. It prints
only the selected `Strata/<registered-id>` on success, for example
`Strata/qwen4-35b-a3b-ud-q4_k_xl` or `Strata/qwen4-35b-a3b-ud-q8_k_xl`.
It does not start Pi, load a model, run inference, write logs or touch Git.
It is not an offline check. Both dry-run modes remain offline.

Before **every** Draft or review attempt, including retries, the launcher
reads `providers.Strata.baseUrl` and `models[].id` again. It requests
`GET /v1/models` directly from that HTTP(S) base ending in `/v1`, with no
redirects or proxies. The [Strata response](https://github.com/Noir-Lime/Strata/blob/9595b03181cfe61b9a12e88bf81e8e7fa7538711/terminal/serve/server.py#L8271-L8290)
must identify one loaded text model. Image output and unloaded entries are
not selectable. An exact registered Qwen4 ID wins; otherwise a unique
explicitly linked registered Qwen4 alias must match the quantization when
reported. There is no partial ID matching, default selection or model swap.
Pi receives `--provider Strata --model <registered-id>`. Check the
`model_selected` log event for the choice on each live attempt.

If selection fails, check the account's registry, the loaded model and
Strata's endpoint. A family name alone cannot distinguish two quantizations.
The launcher neither guesses nor falls back to another provider. A metadata
failure stops the firing without quarantining the card or moving the review
cursor. If challenged with HTTP 401, it can retry the same endpoint with
the existing literal provider API key only over HTTPS or loopback. The
diagnostic does not execute key commands or resolve environment references.
Keep the loaded model stable during a run: [Strata serves its resident model](https://github.com/Noir-Lime/Strata/blob/9595b03181cfe61b9a12e88bf81e8e7fa7538711/docs/DETAILS.md#L705-L706),
so metadata selection cannot lock a concurrent server-side swap.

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

Each request includes at most 100 numbered lines and 8,000 source characters
from one committed public Markdown document plus selected public filenames.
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
quote, issue, proposed next step and human review need. Recheck the source at
that commit before acting. An empty review does not clear earlier findings,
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
  pi flags, profile and access. A model call has a 900-second timeout.
  Resolve infrastructure failures before retrying; do not relax the gates.
- **Rejected content:** two unsuccessful content attempts quarantine the ID
  in external `quarantine.json`. Other ready IDs remain eligible. Review the
  rejection, fix its cause, preserve a backup outside Git and remove only the
  reviewed ID from the JSON object while idle. Leave `{}` if empty. Save
  UTF-8 without a BOM. Re-run the dry run and confirm selection.
- **Uncertain delivery:** compare the logged SHA with the remote work branch
  using an authorized operator account. Check history if the branch advanced.
  If already delivered, reconcile the clean checkout by fast-forward only.
  If unconfirmed, retain the SHA and logs for manual review before retrying.
  Never push an unreviewed leftover commit or blindly repeat the task.
