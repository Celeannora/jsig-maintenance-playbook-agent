"""Deliver one trusted recipe. A reviewer may veto a change, never author it."""

from datetime import datetime, timezone
import hashlib
import re
import sys

import backlog
import change_critic
import inference
import orchestrator as runner
import preview_store
import quality


TESTS = {"code": "test_code_repairs.py", "report": "test_report_repairs.py"}


def _blob(work, tree, name):
    row = runner.git(work, "--literal-pathspecs", "ls-tree", tree, "--", name)
    match = re.fullmatch(r"(100644|100755) blob ([0-9a-f]{40,64})\t" + re.escape(name), row)
    runner.require(match, "expected a regular tracked recipe file")
    return match[1], runner.command(work, "git", "cat-file", "blob", match[2], binary=True)


def _replace(work, name, before, after):
    # Git for Windows can check out LF blobs as CRLF. Never normalize the
    # expected Git bytes; validate them again from the actual staged tree.
    path = work / name
    runner.require(path.resolve() == path and path.is_file() and path.stat().st_nlink == 1,
                   "unsafe implementation target")
    local = path.read_bytes()
    if local != before:
        runner.require(b"\r\n" not in before and local == before.replace(b"\n", b"\r\n"),
                       "checkout differs from committed evidence")
        after = after.replace(b"\n", b"\r\n")
    path.write_bytes(after)


def prepare_change(work, plan, log, timestamp=None):
    """Recompute the edit from the pinned blob. No saved patch is accepted."""
    recipe = backlog.recipe(plan)
    name = plan["path"]
    item = plan["id"]
    runner.require(re.fullmatch(r"JOB-[0-9a-f]{16}", item) and name in recipe.paths()
                   and plan["paths"] == [name] and name != runner.RUNLOG,
                   "unknown implementation scope")
    stamp = timestamp or runner.now()
    runner.require(datetime.fromisoformat(stamp).astimezone(timezone.utc).isoformat() == stamp,
                   "invalid implementation timestamp")
    base = runner.clean(work)
    mode, before = _blob(work, base, name)
    after = recipe.repair(name, before)
    runner.require(before == plan["before"] and after and after != before and after == plan["after"]
                   and hashlib.sha256(before).hexdigest() == plan["before_sha256"]
                   and hashlib.sha256(after).hexdigest() == plan["after_sha256"],
                   "recipe evidence changed")
    recipe.verify(name, before, after)
    runner.require(recipe.repair(name, after) is None, "recipe would repeat its own change")
    log_mode, history = _blob(work, base, runner.RUNLOG)
    entry = (f"\n## {stamp} — {item} verified repair\n\n"
             f"- Applied the allowlisted recipe to `{name}`. See external run evidence for delivery.\n")
    updated = runner.runlog_bytes(history, entry)
    _replace(work, name, before, after)
    _replace(work, runner.RUNLOG, history, updated)

    def verify(tree):
        runner.require(_blob(work, tree, name) == (mode, after)
                       and _blob(work, tree, runner.RUNLOG) == (log_mode, updated),
                       "staged implementation bytes or mode differ")
        test = TESTS[plan["track"]]
        _blob(work, base, "automation/tests/" + test)
        try:
            runner.command(work, sys.executable, "-B", "-X", "utf8", "-m", "unittest",
                           "discover", "-s", "automation/tests", "-p", test, timeout=180)
        except runner.CommandFailed:
            raise ValueError("recipe regression test failed") from None
        log("implementation_tests_pass", task=item, suite=test)

    return runner.stage(work, {name}, log, verify=verify)


def judge(plan, base, tree, logs, log, budget):
    prompt = change_critic.review_prompt(plan, base, tree)
    return runner.ask_critic(prompt, lambda verdict: change_critic.validate_review(
        verdict, plan, base, tree), logs, log, budget, quality)


def run(root, logs, base, plan, log, budget, preview, promote):
    item = plan["id"]
    bundle = preview_store.load_change(root, logs, plan, base) if promote else None
    with runner.detached(root, logs, base, preview=preview) as work:
        if promote:
            tree = preview_store.replay_change(bundle, work, plan, log, prepare_change,
                                               change_critic.validate_review)
            log("preview_replayed", task=item, base=base, tree=tree)
        else:
            stamp = runner.now()
            tree = None
            try:
                tree = prepare_change(work, plan, log, timestamp=stamp)
                log("judge_start", task=item, tree=tree)
                verdict = judge(plan, base, tree, logs, log, budget)
                log("judge_pass", task=item, tree=tree)
            except (runner.InvalidCritic, inference.BadReply, inference.Truncated) as exc:
                if not preview:
                    backlog.hold(logs, plan)
                    log("implementation_held", task=item, stage="critic_format", reason=str(exc))
                raise
            except (quality.Defer, ValueError):
                if preview:
                    if tree:
                        print("NOT APPROVED:", runner.preview_diff(work, base, tree), flush=True)
                    raise RuntimeError(f"{item} preview not approved") from None
                backlog.hold(logs, plan)
                log("implementation_held", task=item, stage="critic" if tree else "checks")
                raise RuntimeError(f"{item} held for review") from None

        # External human decisions may have changed while the critic ran.
        runner.require(runner.clean(root) == base, "checkout changed during implementation")
        current = backlog.scan(root, logs, base)
        runner.require(backlog.select(current) == plan, "implementation no longer eligible")
        runner.check_candidate(work, tree)
        budget.check()
        if preview:
            print(runner.preview_diff(work, base, tree), flush=True)
            preview_store.save_change(root, logs, plan, base, tree, stamp, verdict)
            log("preview_complete", task=item, base=base, tree=tree)
            return
        runner.ship(root, work, base, tree, plan, log, subject=f"autonomy: {item} verified repair")
        backlog.delivered(logs, plan)
        if promote:
            preview_store.invalidate(root, logs)
