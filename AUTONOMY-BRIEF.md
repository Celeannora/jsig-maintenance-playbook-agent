# Scheduled maintenance: operator brief

**Legacy launcher: stop now.** If a launcher asks pi to read this brief and perform a cycle, exit without making changes. Do not edit, commit, push, launch a replacement process or update the run log. Let the next scheduled firing use the new wrapper. If the old prompt repeats, have the operator check the installed launcher.

## Current workflow

The wrapper runs [the Python orchestrator](automation/orchestrator.py). It selects at most one eligible network Stub from [the task list](automation/tasks.json), MRC-NET-003 through MRC-NET-016, and asks tool-less pi for a grounded Draft. The orchestrator owns validation and repository operations. No eligible task means no new work.

- **Source limits:** use the network calendar, local references and approved precedents. Flag missing Cisco platform documentation or local policy. Never infer backup requirements from review frequency, invent commands or certify a Guide.
- **Scope:** public planning material only. No live system actions, tickets, evidence, secrets, role assignments or policy decisions.
- **Human review:** strict JSON, wording checks and citation checks do not prove technical accuracy or policy compliance. Verify every Draft against its sources before use. No device CLI commands or live activity are authorized.
- **Operator check:** run `py -3 automation/orchestrator.py --dry-run` from the repository root to check the current checkout and task selection without fetching, invoking pi, committing or pushing. See [the operator guide](automation/README.md) for setup, logs and recovery.

[Improvement plan §6](execution-plan/IMPROVEMENT-PLAN.md#6-ordered-work-queue) and [the legacy run log](AUTONOMY-RUNLOG.md) preserve the decision history. Neither is an executable queue.
