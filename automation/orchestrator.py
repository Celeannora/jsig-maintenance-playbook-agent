"""Run one bounded card task or one advisory read-only planning review."""

import argparse
import json
import os
import re
import signal
import subprocess
import sys
import tempfile
from contextlib import contextmanager
from datetime import datetime, timezone
from pathlib import Path

if __name__ == "__main__":
    sys.dont_write_bytecode = True

import strata

ROOT = Path(__file__).resolve().parents[1]
BRANCH = "agent/continuous-improvement"
REF = "refs/heads/" + BRANCH
REPO = "Celeannora/jsig-maintenance-playbook-agent"
ORIGINS = {prefix + REPO + suffix for prefix in (
    "https://github.com/", "git@github.com:", "ssh://git@github.com/"
) for suffix in ("", ".git")}
GATES = [
    ("check_manifest.py", "--strict"), ("check_links.py",),
    ("check_cadence.py",), ("card_registry.py", "--check")
]
RUNLOG = "AUTONOMY-RUNLOG.md"


class CommandFailed(RuntimeError):
    """A subprocess exited nonzero, as opposed to a content validation error."""


def require(ok, message):
    if not ok:
        raise RuntimeError(message)


def now():
    return datetime.now(timezone.utc).isoformat()


@contextmanager
def lock(path):
    """Kernel releases lock on exit (including a crashed scheduler)."""
    with path.open("a+b") as handle:
        handle.seek(0)
        try:
            if os.name == "nt":
                import msvcrt
                msvcrt.locking(handle.fileno(), msvcrt.LK_NBLCK, 1)
            else:
                import fcntl
                fcntl.flock(handle, fcntl.LOCK_EX | fcntl.LOCK_NB)
        except OSError as exc:
            raise RuntimeError("runner lock unavailable") from exc
        yield


def command(cwd, *args, prompt=None, timeout=90, child_env=None):
    env = dict(os.environ, GIT_TERMINAL_PROMPT="0", GCM_INTERACTIVE="Never",
               PYTHONUTF8="1", PYTHONDONTWRITEBYTECODE="1")
    if child_env:
        env.update(child_env)
    with subprocess.Popen(
        args, cwd=cwd, env=env, stdin=subprocess.PIPE, stdout=subprocess.PIPE,
        stderr=subprocess.PIPE, start_new_session=os.name != "nt"
    ) as proc:
        try:
            out, err = proc.communicate(prompt.encode() if prompt else b"", timeout=timeout)
        except subprocess.TimeoutExpired:
            if os.name == "nt":
                try:
                    subprocess.run(["taskkill.exe", "/PID", str(proc.pid), "/T", "/F"],
                                   capture_output=True, timeout=15, check=True)
                finally:
                    proc.kill()
            else:
                os.killpg(proc.pid, signal.SIGKILL)
            raise TimeoutError(f"{Path(args[0]).name} timed out after {timeout}s") from None
    if proc.returncode:
        # Do not copy provider diagnostics or the model response to the log.
        detail = "" if prompt is not None or child_env else (out + err).decode(errors="replace")[-2000:]
        raise CommandFailed(f"{Path(args[0]).name} exit {proc.returncode}: {detail}")
    return out.decode().rstrip("\r\n")


def git(root, *args):
    return command(root, "git", *args)


def clean(root):
    require(Path(git(root, "rev-parse", "--show-toplevel")).resolve() == root,
            "not the checkout root")
    require(not git(root, "--no-optional-locks", "status", "--porcelain", "-uall", "--ignore-submodules=none"),
            "dirty checkout")
    return git(root, "rev-parse", "HEAD")


def preflight(root):
    head = clean(root)
    require(git(root, "symbolic-ref", "HEAD") == REF, "wrong branch")
    git_dir = Path(git(root, "rev-parse", "--absolute-git-dir"))
    require(not any((git_dir / name).exists() for name in (
        "MERGE_HEAD", "CHERRY_PICK_HEAD", "REVERT_HEAD", "rebase-apply",
        "rebase-merge", "sequencer", "BISECT_START")), "Git operation in progress")
    require(git(root, "config", "--get", f"branch.{BRANCH}.remote") == "origin" and
            git(root, "config", "--get", f"branch.{BRANCH}.merge") == REF and
            git(root, "rev-parse", "--symbolic-full-name", "@{u}") ==
            "refs/remotes/origin/" + BRANCH, "wrong upstream")
    for opts in ((), ("--push",)):
        require(git(root, "remote", "get-url", *opts, "--all", "origin") in ORIGINS,
                "unexpected origin URL")
    return head


def remote_head(root):
    sha, ref = git(root, "ls-remote", "--exit-code", "--refs", "origin", REF).split()
    require(ref == REF, "unexpected remote ref")
    return sha


def sync(root, log):
    before = preflight(root)
    git(root, "fetch", "--no-tags", "origin", REF)
    tip = git(root, "rev-parse", "FETCH_HEAD")
    require(remote_head(root) == tip and preflight(root) == before, "sync race")
    require(git(root, "merge-base", before, tip) == before, "local branch ahead or diverged")
    git(root, "merge", "--ff-only", tip)
    require(preflight(root) == tip, "sync failed")
    log("synced", before=before, base=tip)
    # Do not mix an old runner with a newly fetched worker.
    require(not git(root, "diff", "--name-only", before, tip, "--", "automation/*.py"),
            "runner updated; restart with the new version")
    return tip


def gates(root, log, phase):
    for script, *flags in GATES:
        log("gate_start", phase=phase, script=script, flags=flags)
        out = command(root, sys.executable, "-B", "-X", "utf8",
                      "execution-plan/tools/" + script, *flags, timeout=180)
        log("gate_pass", phase=phase, script=script, output=out[-1000:])


def model(prompt, logs, log):
    roaming = os.getenv("APPDATA") or r"C:\Users\Administrator\AppData\Roaming"
    pi = Path(os.getenv("JSIG_PI_CMD") or Path(roaming) / "npm/pi.cmd")
    require(pi.is_absolute() and pi.is_file(), "pi launcher missing; set JSIG_PI_CMD")
    args = [str(pi), "--print", "--no-session", "--no-tools", "--no-extensions",
            "--no-skills", "--no-context-files", "--no-prompt-templates", "--no-themes"]
    # Use a fresh profile for every author, critic, repair and advisory call.
    # Never share state with the interactive agent or change the parent environment.
    with tempfile.TemporaryDirectory(dir=logs) as temp:
        directory = Path(temp).resolve()
        cwd, agent = directory / "work", directory / "agent"
        cwd.mkdir()
        agent.mkdir()
        chosen, child_env = strata.profile(agent)
        log("model_selected", provider="Strata", model=chosen)
        args.extend(["--provider", "Strata", "--model", chosen])
        return command(cwd, *args, prompt=prompt, timeout=600,
                       child_env={**child_env, "PI_CODING_AGENT_DIR": str(agent)})


@contextmanager
def detached(root, logs, base, preview=False):
    with tempfile.TemporaryDirectory(dir=logs) as temp:
        work = Path(temp) / "work"
        if preview:
            # Unlike a linked worktree, this does not write even temporary
            # worktree metadata, blobs or trees into the source repository.
            git(root, "clone", "--no-local", "--no-checkout", "--no-tags",
                "--depth=1", root.as_uri(), str(work))
            git(work, "checkout", "--detach", base)
            require(clean(work) == base, "preview base changed")
            yield work
            return
        git(root, "worktree", "add", "--detach", str(work), base)
        try:
            require(clean(work) == base, "unexpected worktree base")
            yield work
        finally:
            git(root, "worktree", "remove", "--force", str(work))


def prepare(work, worker, task, answer, log):
    allowed = worker.apply_response(work, task, answer)
    require(allowed and RUNLOG not in allowed, "invalid worker scope")
    worker.verify_result(work, task)
    path = work / RUNLOG
    raw = path.read_bytes()
    newline = "\r\n" if b"\r\n" in raw else "\n"
    content = raw.decode().replace("\r\n", "\n")
    header, sep, history = content.partition("\n---\n")
    require(sep, "runlog separator missing")
    entry = (f"\n## {now()} — {task['id']} grounded Draft\n\n"
             "- Card and queue updated. See external run evidence for verification and delivery.\n")
    path.write_text(header + sep + entry + history, encoding="utf-8", newline=newline)
    paths = sorted(allowed | {RUNLOG})
    git(work, "--literal-pathspecs", "add", "--", *paths)
    staged = git(work, "diff", "--cached", "--no-renames", "--name-only", "-z")
    if set(staged.rstrip("\0").split("\0")) != set(paths):
        raise ValueError("staged scope mismatch")
    tree = git(work, "write-tree")
    try:
        git(work, "diff", "--cached", "--check")
        gates(work, log, "candidate")
    except CommandFailed as exc:
        raise ValueError("candidate rejected by diff or repository checks") from exc
    check_candidate(work, tree)
    log("verified", paths=paths, tree=tree)
    return tree


def check_candidate(work, tree):
    if (git(work, "write-tree") != tree or git(work, "diff", "--name-only")
            or git(work, "ls-files", "--others", "--exclude-standard")):
        raise ValueError("unexpected changes after validation")


def ship(root, work, base, tree, task, log):
    require(preflight(root) == base == remote_head(root), "branch moved before commit")
    git(work, "commit", "-m", f"autonomy: {task['id']} grounded Draft")
    sha = clean(work)
    require(git(work, "rev-parse", "HEAD^{tree}") == tree and
            git(work, "show", "-s", "--format=%P") == base, "unexpected commit")
    log("committed", sha=sha)
    require(preflight(root) == base == remote_head(root), "branch moved before push")
    git(work, "push", "--no-follow-tags", "--recurse-submodules=no", "origin", f"{sha}:{REF}")
    require(remote_head(root) == sha, "remote delivery unconfirmed")
    log("pushed", sha=sha, ref=REF)
    require(preflight(root) == base, "original checkout moved after push")
    git(root, "merge", "--ff-only", sha)
    require(preflight(root) == sha, "local sync failed after push")
    log("complete", sha=sha)


def preview_diff(work, base, tree):
    check_candidate(work, tree)
    diff = git(work, "diff", "--cached", "--no-ext-diff", "--no-textconv",
               "--no-color", base, "--")
    return "".join(c if c.isprintable() or c in "\n\t" else "?" for c in diff)


def triage(feedback):
    """One plain-text reason and, if available, one actionable follow-up."""
    text = " ".join("".join(c if c.isprintable() else " " for c in feedback).split())
    for marker in ("Missing: ", "Resolution: ", "Fix: "):
        prefix, found, detail = text.partition(marker)
        if found:
            return (prefix[:200].strip() + " " + marker + detail.split("; ")[0][:220]).strip()
    return text[:320]


def cycle(root, logs, dry, log, review_only=False, preview=False):
    require(not preview or not (dry or review_only), "--preview is standalone")
    base = clean(root) if dry or review_only or preview else sync(root, log)
    import worker
    import review

    gates(root, log, "baseline")
    require(clean(root) == base, "baseline changed checkout")
    task = None
    pairs = None
    if not review_only:
        state = logs / "quarantine.json"
        blocked = json.loads(state.read_text(encoding="utf-8")) if state.exists() else {}
        require(isinstance(blocked, dict), "invalid quarantine")
        log("excluded", ids=sorted(blocked))
        task = worker.select_task(root, set(blocked))
        # Count only completed queue items, not attempts, quarantines or dry runs.
        pairs = sum(item["status"] == "done" for item in worker._queue(root)["tasks"]) // 2
        if task and not preview and pairs and pairs > review.load(root, logs)["pairs"]:
            log("review_due", completed_pairs=pairs)
            task = None
    if task is None:
        if preview:
            log("preview_no_task", base=base)
            return
        return review.run(root, logs, base, dry, log, git,
                          lambda prompt, directory: model(prompt, directory, log), clean, now, pairs)
    item = task["id"]
    require(item not in blocked and re.fullmatch(r"MRC-NET-\d{3}", item), "invalid task")
    log("selected", task=item, base=base)
    if dry:
        prompt = worker.build_prompt(root, task)
        require(prompt.strip(), "empty prompt")
        require(clean(root) == base, "prompt construction changed checkout")
        log("dry_run_complete", task=item, prompt_chars=len(prompt))
        return
    import quality

    # Capture clean evidence once. Never let a candidate become its own source
    # or let a follow-up see a previous attempt's edited worktree.
    original = worker.build_prompt(root, task)
    require(original.strip() and clean(root) == base, "invalid assignment or changed checkout")
    prompt = original
    candidate = None
    for attempt in (1, 2):
        with detached(root, logs, base, preview=preview) as work:
            log("attempt", task=item, number=attempt)
            # Infrastructure failures must not drain the queue during an outage.
            answer = model(prompt, logs, log)
            require(answer.strip(), "empty model response")
            try:
                tree = prepare(work, worker, task, answer, log)
            except quality.Defer as exc:
                feedback = str(exc)
                reason = "author reported an unresolved dependency"
                log("deferred", task=item, reason=reason)
                break
            except ValueError as exc:
                feedback = str(exc)[:4000]
                reason = feedback[:160]
            else:
                log("judge_start", task=item, number=attempt, tree=tree)
                verdict = model(quality.review_prompt(original, answer), logs, log)
                require(verdict.strip(), "empty judge response")
                if preview:
                    candidate = (attempt, preview_diff(work, base, tree))
                try:
                    require(quality.validate_review(verdict, answer, task) is None,
                            "unexpected reviewer result")
                except quality.Defer as exc:
                    feedback = str(exc)
                    reason = "critic reported an unresolved dependency"
                    log("deferred", task=item, reason=reason)
                    break
                except ValueError as exc:
                    feedback = str(exc)[:4000]
                    reason = "critic requested changes or failed evidence checks"
                else:
                    check_candidate(work, tree)
                    log("judge_pass", task=item, number=attempt, tree=tree)
                    if preview:
                        require(clean(root) == base, "checkout changed during preview")
                        print(candidate[1], flush=True)
                        log("preview_complete", task=item, base=base, tree=tree)
                    else:
                        ship(root, work, base, tree, task, log)
                    return
            log("rejected", task=item, reason=reason)
            if attempt == 1:
                if preview:
                    print("Revision requested (untrusted):", triage(feedback), flush=True)
                prompt = quality.repair_prompt(original, answer, feedback)
    if preview:
        print("Not approved (untrusted feedback):", triage(feedback), flush=True)
        if candidate is not None:
            require(clean(root) == base, "checkout changed during preview")
            print(f"NOT APPROVED: last gate-checked candidate (attempt {candidate[0]}).")
            print(candidate[1], flush=True)
        raise RuntimeError(f"{item} preview not approved; state unchanged")
    blocked[item] = {"time": now(), "base": base, "reason": reason, "summary": triage(feedback)}
    tmp = state.with_suffix(".tmp")
    tmp.write_text(json.dumps(blocked, indent=2) + "\n", encoding="utf-8")
    tmp.replace(state)
    raise RuntimeError(f"{item} quarantined; human review required")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--dry-run", action="store_true", help="offline gates and selection only")
    parser.add_argument("--review-only", action="store_true",
                        help="evaluate a committed public excerpt without sync or card writes")
    parser.add_argument("--preview", action="store_true",
                        help="draft and judge the next card in isolation; show gate-checked diff")
    parser.add_argument("--check-model", action="store_true",
                        help="identify the loaded Strata model without inference")
    args = parser.parse_args()
    if args.preview and (args.dry_run or args.review_only or args.check_model):
        parser.error("--preview is standalone")
    if args.preview and hasattr(sys.stdout, "reconfigure"):
        sys.stdout.reconfigure(encoding="utf-8")
    if args.check_model:
        if args.dry_run or args.review_only:
            parser.error("--check-model is standalone")
        try:
            print("Strata/" + strata.resolve())
        except strata.SelectionError as exc:
            print(str(exc), file=sys.stderr)
            return 1
        return 0
    default = Path(r"C:\Projects\jsig-agent-logs") if os.name == "nt" else ROOT.parent / "jsig-agent-logs"
    logs = Path(os.getenv("JSIG_LOG_DIR") or default).resolve()
    require(not logs.is_relative_to(ROOT), "logs must be outside checkout")
    logs.mkdir(parents=True, exist_ok=True)
    stamp = datetime.now(timezone.utc).strftime("%Y%m%d-%H%M%S-%f")
    with (logs / f"run-{stamp}-{os.getpid()}.log").open("x", encoding="utf-8", newline="\n") as out:
        def log(event, **fields):
            line = json.dumps(dict(time=now(), event=event, **fields))
            print(line, file=out, flush=True)
            print(line, flush=True)

        log("start", dry_run=args.dry_run, review_only=args.review_only, preview=args.preview)
        try:
            with lock(logs / "runner.lock"):
                cycle(ROOT, logs, args.dry_run, log, review_only=args.review_only, preview=args.preview)
        except Exception as exc:
            log("failed", error=type(exc).__name__, reason=str(exc)[:2000])
            return 1
    return 0


if __name__ == "__main__":
    sys.exit(main())
