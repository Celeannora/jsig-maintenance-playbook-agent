# Local maintenance: operator brief

The Python orchestrator is the only component authorized to stage, commit or push repository changes. Model processes return bounded task data or patches for deterministic validation; they do not receive direct Git or external-service access.

## Run manually

Follow the [local runner guide](automation/README.md) from the repository root. Start with `py -3 -B -X utf8 automation/orchestrator.py --dry-run` in PowerShell. A normal live cycle may publish one eligible change to `agent/continuous-improvement`, including one bounded repository-improvement task from the generated-task queue when no card or repair plan is selected. Use `--review-only` for advisory review without publication.

Scheduling is an operator choice outside the repository. Check for existing local jobs and wait for active runs to finish before starting another.

## Autonomous repository-improvement envelope

The model may inspect the committed repository, identify worthwhile improvements, add them to a separate generated-task queue and execute them without per-task human approval. It may choose its own priorities within this envelope. Do not force output: if no evidence-backed, safe task is available, record a no-op and try again on a later cycle.

Eligible work includes general-purpose repository code, tests, tooling, quality checks and non-authoritative planning documentation. Each task must include its evidence paths and relevant lines, bounded objective, affected-path list, measurable acceptance criteria and registered checks. Factual changes require the actual source URL and must follow the repository's source-of-truth hierarchy.

The model must not use this queue to create, revise or promote network MRC cards; change JSIG source/extractions, control requirements, ODPs or cadences; make local policy decisions; add program-specific or controlled information; alter the autonomy boundary or its protected policy prompts; or act on live systems or external services. Tasks crossing those limits are blocked, not guessed. The ordinary Git publication to `agent/continuous-improvement` is the only external side effect authorized by this brief.

Each normal cycle may execute at most one generated task in an isolated worktree. The executor validates paths and patch scope, runs repository and task-specific checks, obtains independent review, then commits and pushes only on success. A failed or ambiguous task is held with a useful reason; it must not weaken checks, and it must not prevent later cycles from proceeding.

## Current workflow

1. **Network Drafts:** the [fixed task list](automation/tasks.json) covers MRC-NET-003 through MRC-NET-016. Only ready Stubs and designated revisions qualify. Each proposal gets deterministic checks and a separate critic. Up to two targeted revisions get the same checks. The generated-task queue cannot create or promote a network card.
2. **Code and report repairs:** the separate [repair backlog](automation/README.md#code-and-report-repairs) remains available for its predefined repairs.
3. **Self-generated repository tasks:** at a task-selection turn, the model may add and execute one bounded improvement from the generated queue under the envelope above, with no per-task approval. This path is separate from `tasks.json` and the repair backlog.
4. **Review:** the [read-only review rotation](automation/review.py) supplies evidence and candidate work. Findings may seed generated tasks only within the envelope; a finding alone never authorizes work outside it.

**Implementation status:** the orchestrator implements a checked generated-task path seeded by eligible findings from the review rotation, with allowlisted public paths, hard-blocked protected paths, deterministic checks, an independent critic, held failures and at most one commit per cycle. Free-form model-initiated task discovery outside the review rotation is not separately implemented; a finding is the current evidence source for queue entry.

## Operator checks

- **Source limits:** use the network calendar, local references and approved precedents. Flag missing Cisco platform documentation or local policy. Never infer backup requirements from review frequency, invent commands or certify a Guide.
- **Scope:** public planning material only. No live system actions, tickets, evidence, secrets, role assignments or policy decisions.
- **Human review:** strict JSON, wording checks and citation checks do not prove technical accuracy or policy compliance. Verify every Draft against its sources before use. No device CLI commands or live activity are authorized.
- **Read saved findings:** run `py -3 -B -X utf8 automation/orchestrator.py --quality-report` for a [private Markdown summary](automation/README.md#read-the-quality-report). This does not start a review. An empty report is not an all-clear.
- **Preview:** `py -3 automation/orchestrator.py --preview` can use live inference for a Draft or repair without publishing. Inspect the diff and verdict together. The separate `--promote-preview` command is a **live commit and push**, not another preview. Use it only for the exact reviewed candidate with publication authorized.
- **Operator controls:** inspect `--stats` and `--list-quarantine`. After human review, use [`--release-quarantine ID`](automation/README.md#release-one-reviewed-id) for a card or [`--release-hold JOB-ID`](automation/README.md#recover-a-held-repair) for a repair. Neither authorizes publication.
- **Live model selection:** each call discovers the exact text model currently served by Strata. Run `py -3 automation/orchestrator.py --check-model` separately for a [metadata-only diagnostic](automation/README.md#check-the-loaded-strata-model). No model registration, environment change or interactive Pi reconfiguration is needed. Keep the endpoint and model stable until the run finishes.

[Improvement plan §6](execution-plan/IMPROVEMENT-PLAN.md#6-ordered-work-queue) and [the legacy run log](AUTONOMY-RUNLOG.md) preserve the decision history. Neither is an executable queue.
