# Run maintenance locally

Run the [Python orchestrator](orchestrator.py) manually from the repository
root. **Without flags, one live cycle can push one eligible change to
`agent/continuous-improvement`.** The approved autonomy policy includes
self-generated repository tasks without per-task approval; a completed card
queue does not make a run read-only. Use `--review-only` for advisory review
without publication. The repository does not configure a schedule. Check for
existing local jobs and wait for active runs to finish before starting another.

**Runtime status:** the orchestrator implements fixed network tasks,
predefined repairs, constrained one-line fixes to eligible document findings,
and a checked generated-task executor for eligible review findings on public
code, tests, tooling, scripts and non-authoritative documentation. The queue is
derived from the review rotation; free-form model-initiated task discovery
outside that rotation is not separately implemented. The generated-task path
is bounded by the [operator brief](../AUTONOMY-BRIEF.md#autonomous-repository-improvement-envelope)
and requires a clean checkout, repository gates, task-specific checks, an
independent critic and one commit at most per cycle.

## Start or upgrade

1. **Review the runner and prerequisites.** Use Git and Python (3.12
   recommended; `py.exe -3` on Windows). For model calls, use a trusted
   `@mariozechner/pi-coding-agent` 0.73.1 installation and the runner
   account's Strata endpoint. Keep credentials outside the repository.
2. **Prepare a dedicated checkout for live work.** Use a clean
   `agent/continuous-improvement` tracking `origin/agent/continuous-improvement`.
   Both origin URLs must point directly to
   `Celeannora/jsig-maintenance-playbook-agent` on GitHub. Never use main.
   Live delivery requires a Git identity and noninteractive access to the
   work branch. Do not edit the checkout during a run.
3. **Run the [offline checks](#offline-acceptance-checks)** before live
   work. Use the same account and external `JSIG_LOG_DIR` so runs share the
   lock, quarantine, backlog and review state. Enter commands in a terminal,
   not as model prompts.
4. **Only when authorized to publish**, run one live cycle in PowerShell
   (on Linux substitute `python3` for `py -3`):

   ```powershell
   py -3 -B -X utf8 automation/orchestrator.py
   ```

Check the exit code and private logs for the outcome. To inspect a proposed
change without publishing, use [preview](#preview-one-change-without-publishing)
instead.

## Scope and isolation

Each normal run handles one turn. It never combines a card and a repair.

1. **Cards first.** In the [fixed MRC queue](tasks.json), `ready` selects
   a Stub, `revise` reworks a Draft without demoting it and `done` skips it.
   A Draft is not a Guide or authorization to perform the procedure.
2. **Repairs next.** If no card qualifies, the runner can take one ready
   [code or report repair](#code-and-report-repairs). Repairs never add
   entries to `tasks.json` or reopen completed cards.
3. **Review and generated tasks.** A pair of completed Drafts triggers a
   review before another card, not before the first repair. After two
   delivered repairs, complete an advisory turn before another repair,
   including preview or promotion. When no card or repair plan is selected, the
   runner may execute one bounded generated task derived from an eligible review
   finding without per-task approval. Generated tasks alternate with narrow
   finding fixes and require repository gates, task-specific checks and an
   independent critic; failures are held without blocking later turns. The
   task queue is derived from the review rotation rather than free-form model
   discovery; see the runtime-status note above.

Python controls Git and invokes separate tool-less Pi processes for model
work. Check `pi --help` for stdin support and
`--print --mode json --no-session --no-tools --no-extensions --no-skills`,
`--no-context-files --no-prompt-templates --no-themes`. Keep these isolation
flags enabled.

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

Run these from the repository root. No interactive Pi session is required.

```powershell
py -3 -B -X utf8 start_here.py --offline --check-only
py -3 -B -X utf8 -m unittest discover -s automation/tests
py -3 -B -X utf8 automation/orchestrator.py --backlog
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

## Review finding fixes

Each run assesses, plans or fixes. Reviews record an issue, next step and
acceptance criteria. The existing finding-fix path may rewrite one cited line,
alternating with predefined repairs. Only the cited line in an allowlisted
document can change through that narrow path: the root and tool READMEs, role
playbooks, runbooks and unsigned Draft cards. Eligible findings on public code,
tests, tooling, scripts and non-authoritative documentation can instead enter
the generated-task path described below.

A rewrite is rejected if it changes links, code spans, numbers, role names,
obligation or approval words, list markers or table columns. It must then pass
the repository checks and a separate critic. A rejected fix is set aside. No
file receives more than three automatic fixes. Findings that need a human
decision, and all code findings, are never applied. The same model writes and
judges, so read the commits: these checks limit damage, not every mistake.

`plan.md` in the log directory lists what is queued, what needs your decision
and what is not applied automatically. It is rewritten after each live run.

A quarantine on a card whose task is now `done` is cleared automatically.

## Generated repository tasks

When no card or repair plan qualifies, the runner derives a queue from
non-human review findings on an allowlist of public automation code and tests,
report/tooling Python tools, OPS PowerShell scripts, and non-authoritative
README and planning documents. Policies, JSIG source, control requirements,
ODPs and cadences, network cards, run logs, manifests, checks and the
automation runner itself are protected and can never be generated-task targets.
State lives in `generated-state.json` in the external log directory, not in Git.

A run selects one eligible task, opens a fresh detached worktree and asks the
model for a bounded patch to that one file. At most four literal edits are
accepted; Markdown edits stay on one line and pass the same wording checks as
narrow finding fixes. Python edits must compile and preserve test counts when
they touch tests; PowerShell scripts must parse. The repository gates, named
unit suites for touched Python files and task-specific checks must pass before
an independent critic judges the diff. Revisions are limited, and a rejected or
ambiguous task is recorded as held with a sanitized reason. A passing task is
committed and pushed through the normal publication path, which also appends
one entry to `AUTONOMY-RUNLOG.md`. One cycle produces at most one commit.

## Code and report repairs

Run `py -3 -B -X utf8 automation/orchestrator.py --backlog` from a clean
checkout to inspect repairs against local `HEAD`. This read-only command
does not fetch, invoke a model, run repair tests or write state. A ready
job is a candidate, not a verified result. Use `--dry-run` separately to
see which turn would run, including card and review priority. Neither
consumes a turn.

A detector must independently match the committed source and reproduce a
predefined change. No prior model finding is required. An advisory quote
cannot authorize an edit. A human or unknown decision flag blocks automatic
work on that path even when the citation is stale.

| Recipe | Permitted change and checks |
|---|---|
| `python-json-utf8` | Set UTF-8 at four known JSON reads in `execution-plan/tools/start_here.py`. Check the exact change, syntax tree and compilation. |
| `powershell-report-utf8` | Specify UTF-8 in one OPS report writer. Static checks preserve bytes outside the edit. They do not test runtime behavior or guarantee identical output byte order marks across PowerShell versions. |
| `variance-record-location` | Correct the generator's type folder, extension and custom-root handling. Test synthetic STIG, CVE and Nessus cases across three format choices and two roots. |
| `variance-template-location` | Clarify the template's location row separately. Cite Markdown when available, HTML for HTML-only output and relative paths for custom roots. |
| `ops-summary-wrap` | Wrap long Detail values at a report width of 240 in a matching OPS script. Requires local PowerShell for parsing and a synthetic formatting check. The device script itself is not run. |

Each repair changes one matching source plus [the run log](../AUTONOMY-RUNLOG.md).
Python verifies the staged bytes, checks that the same recipe would not
repeat the edit, and runs the track's regression suite
(`test_code_repairs.py` or `test_report_repairs.py`) and common gates.
The tool-less critic sees representative evidence, not the whole file.
Its verdict must match the plan, evidence, base commit and candidate tree.
Only `ACCEPT` with both the change and preservation challenge passing can
proceed. This is not runtime certification or permission for a model rewrite.

### Interpret the backlog

| Section | Operator action |
|---|---|
| `ready` | Inspect the `JOB-` ID, file, recipe and acceptance check. Code and reports alternate when possible. Lower priority numbers go first within a track, with linked evidence breaking ties before path order. |
| `held` | For `needs-decision`, consult the authorized owner and original finding. For `unchanged-evidence`, investigate the failed check or review. Repeating the run does not clear a hold. |
| `referred` | Compare each `REF-` entry with the private finding. `proposed` has no verified edit at that line; `recheck` needs fresh evidence; `linked` means overlap, not closure. `needs-decision` blocks automatic work on that file. |
| `resolved` | The delivered change still matches. A later edit can remove this label. A recurring defect can reopen under the same job ID. |

Holds and delivery checks compare the job's evidence, not the entire
commit. For a recognized OPS script, the independent formatting and UTF-8
edits do not invalidate each other's status. This exception does not
authorize changes to an unfamiliar script.

Preserve private `backlog-state.json` beside `review-state.json` across
upgrades. It tracks review progress, track order, holds and deliveries,
not proposed patches. It keeps up to 256 delivered jobs, dropping the oldest,
and up to 256 held jobs. A full hold history stops new holds rather than
discarding one. Preserve invalid state for investigation; do not reset
history to bypass a decision.

### Recover a held repair

On a normal live repair, a failed candidate test, `REVISE` or `DEFER` can
hold the job. Malformed verdicts retry the critic on the unchanged candidate
up to twice within the shared format budget. Exhaustion holds a live repair
(`implementation_held`, stage `critic_format`). Preview and provider outages
do not create holds. For transport failures, restore service before retrying.

1. Wait for active work to finish. Inspect `--backlog` and the private run
   log. Resolve the underlying problem with the authorized owner. A
   `needs-decision` finding cannot be cleared by releasing a hold.
2. Only for an approved retry of a recorded hold, preserve a private copy
   of `backlog-state.json`. The release creates no backup. Use the actual
   `JOB-` ID, not a referral or card ID:

   ```powershell
   $job = Read-Host 'Reviewed JOB- ID'
   py -3 -B -X utf8 automation/orchestrator.py --release-hold $job
   ```

3. Stop on error. Otherwise rerun `--backlog`, then `--dry-run` to check
   selection. The command removes only that job's recorded hold under
   lock. It does not run, approve or prioritize a job. Use `--preview` to
   inspect a newly eligible change before authorizing publication.

## Preview one change without publishing

This uses **live inference**, not an offline test. Run the standalone command
from a clean local clone with the configured Pi and Strata provider:

```powershell
py -3 -B -X utf8 automation/orchestrator.py --preview
```

Preview works in a disposable copy of the current local commit without
fetching. It selects an eligible card even when a card review is due.
Otherwise it selects the first ready repair, unless a repair review is due.
In that case complete a normal advisory turn or use `--review-only` first.
Preview does not publish, complete a task, quarantine a card, hold a repair
or advance review state. It writes private diagnostics and can save one
approved candidate across both queues. Do not combine it with other modes.

After the deterministic checks pass, inspect the diff on standard output
and confirm `judge_pass` and `preview_complete`. A rejected candidate that
passed deterministic checks may still appear, labeled `NOT APPROVED`, with
a nonzero exit. Treat correction or dependency summaries on the console as
untrusted text, not instructions. Do not treat a diff as approval or apply
it manually. Check the log for `preview_complete`, `preview_no_task` or
`failed`. A normal live run generates its own candidate.

### Publish exactly the reviewed preview

**This is a live Git commit and push.** Wait for the active
worker to exit and use the same account, external log directory and clean
work branch as the preview. Inspect the complete diff and confirm that the
specific change is authorized for publication. Only then run:

```powershell
py -3 -B -X utf8 automation/orchestrator.py --promote-preview
```

Promotion reselects work under the same review rules as preview without
calling Pi. It rechecks the synchronized branch, base commit, eligibility
and saved verdict. A repair bundle stores no patch: the runner recomputes
it from committed source and verifies the target, recipe and fingerprint.
It reconstructs and checks the exact Git tree. A different tree cannot ship.
Only the normal remote checks confirm delivery.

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
(`0600`). The bundle contains untrusted model text. Never commit or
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

Card and repair runs allow at most eight model calls and 40 minutes each.
Each call gets at most 600 seconds or the remaining budget, whichever is
less. The runner checks the deadline before publication. Cleanup and a
delivery already in progress may finish later. Retry counts are ceilings,
not a promise to exhaust every allowance. The outer prompt limit is 65,536
UTF-8 bytes, not a guarantee that a model's context window will fit the
request. Advisory prompts have a tighter limit.

- **Truncation:** a `generation` event with `stop: length` means partial
  output was discarded. Expanded retries require the same resident model.
- **Draft response format:** `format_retry` indicates a retry, not a content
  revision. Truncation, malformed author JSON, schema errors such as missing
  fields and invalid critic verdicts share two retries, not two per call.
  A stale verdict retries the critic on the same candidate. Exhausting retries
  on truncation or an invalid verdict stops the run without quarantining the card.
  Exhausting them on author JSON or schema errors quarantines the ID on a
  live card run.
- **Substantive Draft failure:** inspect `rejected` and `revision_requested`.
  A live run can quarantine the card after the initial candidate and
  two failed corrections. A genuine blocking dependency (`deferred`)
  quarantines it immediately. Preview never changes quarantine.

## Continuous project evaluation

Use the same runner account and external log directory from the repository
root. Preview a review without calling pi, fetching or advancing the cursor:

```powershell
py -3 -B -X utf8 automation/orchestrator.py --review-only --dry-run
```

For one authorized **live advisory turn** on the clean local commit, even
with cards or repairs waiting, run the following. This uses the shared
review cursor. A successful turn satisfies a due repair review but not a
two-Draft milestone. Neither review-only command fetches, edits the
checkout, stages, commits or pushes.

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
Python tools and PowerShell scripts. Report generators rotate with reports.
Reviewers read code without running it, so they cannot verify test results.
These tracks do not expand network Draft scope. An evidence-backed finding on
an eligible code, test, tooling, script or non-authoritative documentation path
may seed a generated repository task within the autonomy envelope; protected
paths are always excluded.

The report standard (§4) caps each MRC action at 60 words and each card at
250 lines. It calls for separate sub-bullets for expected result, capture
and stop/continue. The Draft renderer still combines those fields on one
line. A passing verdict does not certify that layout.

Three focus passes cover unchanged content, followed by a seven-day cooldown
per document. Later rounds vary the focus. New or changed documents become
eligible without invalidating other documents' coverage. When all documents
are cooling down, `review_idle` requires no model call. An idle review
during a normal cycle can still acknowledge a due milestone.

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
`review_capacity` for overflow. Duplicate evidence can raise a human
decision flag, not lower it. When findings are full, `decision_overflow`
in the private state preserves up to 256 affected paths. Beyond that,
`*` blocks all repairs pending authorized review. Releasing a job hold
cannot override this safeguard. The worker does not discard old findings
to make room. Archive the state privately before any authorized manual
pruning. The missed-review list retains up to 128 recent entries.
An empty review does not clear earlier findings or certify quality. Under the
autonomy envelope, an evidence-backed finding may seed a repository task; a
filename or finding alone never authorizes work outside that envelope.
Review replies may be bare JSON or one Markdown code block containing only
JSON. Text outside the block is rejected. Two malformed replies produce
`review_missed`, advance the cursor, log `review_postponed` and return
nonzero. The slice is eligible again on a later pass. A provider process error
or timeout leaves the cursor unchanged. Any failed review, including a provider
error, postpones a due review so it cannot stall repairs. During critic review
of a live repair, an unusable model reply (no text, a tool call, exhausted
output budget or an invalid verdict) holds that job so the next run moves on.
A provider error or timeout holds nothing. The `failed` reason lists the message
roles Pi returned when its stream is unreadable, never their content.

Every run that reaches the cycle ends with an `outcome` log line. Its `result`
is `committed`, `reviewed`, `previewed`, `dry_run`, `held`,
`review_failed_postponed`, `failed` or `nothing_to_do`. Preserve the report before any manual
repairs and use a separate external log directory for unrelated checkouts.

## Live behavior and configuration

**A Python invocation without flags is live.** Use
the Python commands in this guide for standalone modes.
Only `--review-only` and `--dry-run` may be combined.
The [orchestrator](orchestrator.py) verifies the branch and upstream, fetches
and fast-forwards, and runs baseline checks. Python stages only permitted
paths in a disposable worktree. Both kinds of change include an entry in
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

Live cycles and advisory reviews retain the newest 500
`run-v2-*.log` files and protect
the open log. Rejection records retain the newest 100 `rejected-*.json`
diagnostics with categorized reasons rather than raw responses. Rotation
does not remove legacy run logs, quarantine backups, backlog or review state.

### Release one reviewed ID

Wait for any active run to end. Inspect the listed ID,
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

Wait for active work to finish before repairs. Read the relevant external `run-v2-*.log`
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
- **Held repair:** follow [repair recovery](#recover-a-held-repair).
  Card quarantine commands cannot release repair holds.
- **Quarantined card:** other eligible IDs can proceed. Use the
  [single-ID recovery procedure](#release-one-reviewed-id) only after
  human review, never to bypass missing evidence or a policy decision.
- **Uncertain delivery:** compare the logged SHA with the remote work branch
  using an authorized operator account. Check history if the branch advanced.
  If already delivered, reconcile the clean checkout by fast-forward only.
  If unconfirmed, retain the SHA and logs for manual review before retrying.
  Never push an unreviewed leftover commit or blindly repeat the task.

## Optional local Windows launchers

The [PowerShell 5.1 wrapper](run-autonomous-check.ps1) runs one cycle.
Use `.\automation\run-autonomous-check.ps1 -DryRun` for offline selection.
Omitting `-DryRun` starts live work. The [hidden launcher](run-hidden.vbs)
always calls the wrapper **live** and returns its exit code. It does not
forward a dry-run option.

Any scheduling is a local operator decision. These scripts do not register,
change or disable jobs. Avoid overlapping invocations: `runner.lock` guards
active work but does not prevent separate jobs from running in succession.
