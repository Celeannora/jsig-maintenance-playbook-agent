# Local maintenance: operator brief

**Legacy prompt: stop now.** If a launcher asks Pi to read this brief and perform a cycle, exit without making changes. Do not edit, commit, push, launch a replacement process or update the run log.

## Run manually

Follow the [local runner guide](automation/README.md) from the repository root. Start with `py -3 -B -X utf8 automation/orchestrator.py --dry-run` in PowerShell. Without flags, one live run can commit and push a Draft to `agent/continuous-improvement`.

Scheduling is an operator choice outside the repository. Check for existing local jobs and wait for active runs to finish before starting another.

## Current workflow

[The Python orchestrator](automation/orchestrator.py) selects at most one eligible network card from [the task list](automation/tasks.json), MRC-NET-003 through MRC-NET-016. It can draft a ready Stub or revise a designated Draft without demoting it.

Tool-less Pi asks Strata's resident text model to write a sourced procedure. Python checks the candidate, then a fresh model call tests that exact proposal against the evidence and a realistic case that could produce a false pass. Up to two targeted revisions get the same checks. Python alone controls Git. A passing review allows a Draft only.

After each pair of completed Drafts, or when no card is eligible, the runner checks the [read-only rotation](automation/review.py) for code, reports, cards and planning material. Completed coverage can leave the worker idle without calling a model. Suggestions stay outside Git for human review. They cannot approve proposals, create tasks, edit files or expand the queue.

- **Source limits:** use the network calendar, local references and approved precedents. Flag missing Cisco platform documentation or local policy. Never infer backup requirements from review frequency, invent commands or certify a Guide.
- **Scope:** public planning material only. No live system actions, tickets, evidence, secrets, role assignments or policy decisions.
- **Human review:** strict JSON, wording checks and citation checks do not prove technical accuracy or policy compliance. Verify every Draft against its sources before use. No device CLI commands or live activity are authorized.
- **Read saved findings:** run `py -3 -B -X utf8 automation/orchestrator.py --quality-report` for a [private Markdown summary](automation/README.md#read-the-quality-report). This does not start a review. An empty report is not an all-clear.
- **Draft preview:** `py -3 automation/orchestrator.py --preview` uses live inference without publishing or advancing the queue. Inspect the diff and verdict together. The separate `--promote-preview` command is a **live commit and push**, not another preview. Use it only for the exact reviewed candidate with publication authorized.
- **Operator controls:** see [the operator guide](automation/README.md) for Windows commands, `--stats`, `--list-quarantine` and the human-only `--release-quarantine ID` recovery action.
- **Live model selection:** each call discovers the exact text model currently served by Strata. Run `py -3 automation/orchestrator.py --check-model` separately for a [metadata-only diagnostic](automation/README.md#check-the-loaded-strata-model). No model registration, environment change or interactive Pi reconfiguration is needed. Keep the endpoint and model stable until the run finishes.

[Improvement plan §6](execution-plan/IMPROVEMENT-PLAN.md#6-ordered-work-queue) and [the legacy run log](AUTONOMY-RUNLOG.md) preserve the decision history. Neither is an executable queue.
