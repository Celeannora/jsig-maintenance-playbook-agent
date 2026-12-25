# Scheduled maintenance: operator brief

**Legacy launcher: stop now.** If a launcher asks pi to read this brief and perform a cycle, exit without making changes. Do not edit, commit, push, launch a replacement process or update the run log. Let the next scheduled firing use the new wrapper. If the old prompt repeats, have the operator check the installed launcher.

## Current workflow

The wrapper runs [the Python orchestrator](automation/orchestrator.py). It selects at most one eligible network Stub from [the task list](automation/tasks.json), MRC-NET-003 through MRC-NET-016, and asks tool-less pi for a grounded Draft. The orchestrator owns validation and repository operations.

After each pair of completed Drafts, one firing evaluates a project instead. When no card is eligible, evaluations continue indefinitely on every firing. The [read-only rotation](automation/review.py) covers nested projects as well as cards, beginning with initial system validation. Each evaluation records only local, evidence-backed suggestions for human review outside Git. It cannot approve proposals, create tasks, edit project files or publish findings. Preview it using `py -3 automation/orchestrator.py --review-only --dry-run`.

- **Source limits:** use the network calendar, local references and approved precedents. Flag missing Cisco platform documentation or local policy. Never infer backup requirements from review frequency, invent commands or certify a Guide.
- **Scope:** public planning material only. No live system actions, tickets, evidence, secrets, role assignments or policy decisions.
- **Human review:** strict JSON, wording checks and citation checks do not prove technical accuracy or policy compliance. Verify every Draft against its sources before use. No device CLI commands or live activity are authorized.
- **Operator check:** run `py -3 automation/orchestrator.py --dry-run` from the repository root to check the current checkout and task selection without fetching, invoking pi, committing or pushing. See [the operator guide](automation/README.md) for setup, logs and recovery.
- **Live model selection:** each attempt checks Strata's loaded model against the scheduled account's Pi registry. Run `py -3 automation/orchestrator.py --check-model` separately for a [metadata-only diagnostic](automation/README.md#check-the-loaded-strata-model). No inference or model-selection variable is required for this check.

[Improvement plan §6](execution-plan/IMPROVEMENT-PLAN.md#6-ordered-work-queue) and [the legacy run log](AUTONOMY-RUNLOG.md) preserve the decision history. Neither is an executable queue.
