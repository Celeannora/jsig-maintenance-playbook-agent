# Local maintenance: operator brief

**Legacy prompt: stop now.** If a launcher asks Pi to read this brief and perform a cycle, exit without making changes. Do not edit, commit, push, launch a replacement process or update the run log.

## Run manually

Follow the [local runner guide](automation/README.md) from the repository root. Start with `py -3 -B -X utf8 automation/orchestrator.py --dry-run` in PowerShell. Without flags, a run can push a Draft or repair to `agent/continuous-improvement`. **Even with all cards done, repairs can still ship.** Use `--review-only` for live advisory review without publication.

Scheduling is an operator choice outside the repository. Check for existing local jobs and wait for active runs to finish before starting another.

## Current workflow

[The Python orchestrator](automation/orchestrator.py) can publish at most one change per run. Python controls Git. Tool-less Pi has no repository write access.

1. **Network Drafts:** the [fixed task list](automation/tasks.json) covers MRC-NET-003 through MRC-NET-016. Only ready Stubs and designated revisions qualify. Each proposal gets deterministic checks and a separate critic. Up to two targeted revisions get the same checks.
2. **Code and report repairs:** when no card qualifies, a predefined detector must reproduce a defect and a fixed correction. Inspect the separate [repair backlog](automation/README.md#code-and-report-repairs) offline with `py -3 -B -X utf8 automation/orchestrator.py --backlog`. The critic can reject the result but cannot write a different patch.
3. **Advisory review:** the runner checks the [read-only rotation](automation/review.py) at review milestones and when neither queue has eligible work. It can idle without inference. Suggestions cannot authorize edits or expand either queue.

## Operator checks

- **Source limits:** use the network calendar, local references and approved precedents. Flag missing Cisco platform documentation or local policy. Never infer backup requirements from review frequency, invent commands or certify a Guide.
- **Scope:** public planning material only. No live system actions, tickets, evidence, secrets, role assignments or policy decisions.
- **Human review:** strict JSON, wording checks and citation checks do not prove technical accuracy or policy compliance. Verify every Draft against its sources before use. No device CLI commands or live activity are authorized.
- **Read saved findings:** run `py -3 -B -X utf8 automation/orchestrator.py --quality-report` for a [private Markdown summary](automation/README.md#read-the-quality-report). This does not start a review. An empty report is not an all-clear.
- **Preview:** `py -3 automation/orchestrator.py --preview` can use live inference for a Draft or repair without publishing. Inspect the diff and verdict together. The separate `--promote-preview` command is a **live commit and push**, not another preview. Use it only for the exact reviewed candidate with publication authorized.
- **Operator controls:** inspect `--stats` and `--list-quarantine`. After human review, use [`--release-quarantine ID`](automation/README.md#release-one-reviewed-id) for a card or [`--release-hold JOB-ID`](automation/README.md#recover-a-held-repair) for a repair. Neither authorizes publication.
- **Live model selection:** each call discovers the exact text model currently served by Strata. Run `py -3 automation/orchestrator.py --check-model` separately for a [metadata-only diagnostic](automation/README.md#check-the-loaded-strata-model). No model registration, environment change or interactive Pi reconfiguration is needed. Keep the endpoint and model stable until the run finishes.

[Improvement plan §6](execution-plan/IMPROVEMENT-PLAN.md#6-ordered-work-queue) and [the legacy run log](AUTONOMY-RUNLOG.md) preserve the decision history. Neither is an executable queue.
