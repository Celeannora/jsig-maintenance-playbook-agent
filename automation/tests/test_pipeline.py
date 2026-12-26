"""Exercise scheduler -> pi stdin -> real worker/gates -> file-only Git delivery."""

import json
import os
from pathlib import Path
import subprocess
import sys
import tempfile
import unittest

from test_worker import VALID, reset_revision, reset_stub
from test_quality import approval
from test_strata import MUSE, Q4, fixture, row

ROOT = Path(__file__).resolve().parents[2]
BRANCH = "agent/continuous-improvement"
ITEM = "MRC-NET-003"
CARD = f"execution-plan/mrc-cards/network-infra/{ITEM}.md"
REPORT = "reference/crosswalk/COMPLETION_REPORT.md"
OPEN_ITEM = "Validation exceptions must be resolved before release. Owner: unassigned."

# Run the actual CLI, substituting a disposable local origin for the production
# allowlist only in this child interpreter. No test mode in the live runner.
LAUNCH = """
import sys
sys.path.insert(0, 'automation')
import orchestrator
orchestrator.ORIGINS = {sys.argv.pop()}
sys.exit(orchestrator.main())
"""

FAKE = """
import json
import os
from pathlib import Path
import sys
home = Path(__file__).parent
assert {'--print', '--no-session', '--no-tools', '--no-extensions'} <= set(sys.argv)
assert sys.argv[sys.argv.index('--mode')+1] == 'json'
assert sys.argv[sys.argv.index('--provider')+1] == 'Strata'
selected = sys.argv[sys.argv.index('--model')+1]
agent = Path(os.environ['PI_CODING_AGENT_DIR']).resolve()
assert agent.parent == Path.cwd().parent and agent != Path.cwd()
assert agent.parent.parent == home / 'logs'
assert not list(Path.cwd().iterdir())
assert set(agent.iterdir()) == {agent / 'models.json', agent / 'settings.json'}
settings = json.loads((agent / 'settings.json').read_text(encoding='utf-8'))
assert settings['compaction']['enabled'] is False
assert settings['retry']['enabled'] is False and settings['retry']['provider']['maxRetries'] == 0
raw = (agent / 'models.json').read_text(encoding='utf-8')
providers = json.loads(raw)['providers']
assert list(providers) == ['Strata']
provider = providers['Strata']
assert [m['id'] for m in provider['models']] == [selected]
assert provider['api'] == 'openai-completions'
assert provider['apiKey'] == 'JSIG_STRATA_API_KEY'
assert os.environ[provider['apiKey']] == 'fixture-only'
assert 'fixture-only' not in raw and 'fixture-only' not in sys.argv
with (home / 'profiles').open('a', encoding='utf-8') as stream:
    print(agent, file=stream)
if (home / 'fail-pi').exists():
    print(os.environ[provider['apiKey']], file=sys.stderr)
    print(raw)
    sys.exit(1)
with (home / 'models').open('a') as stream:
    print(selected, file=stream)
prompt = sys.stdin.read()
role = ('change' if prompt.startswith('Independent change critic:') else
        'judge' if prompt.startswith('Independent critic:') else
        'repair' if prompt.startswith('Targeted repair.') else
        'project' if prompt.startswith('Read-only planning review:') else 'author')
assert role in ('change', 'project') or 'MRC-NET-003' in prompt
history = home / 'calls'
prior = history.read_text().splitlines() if history.exists() else []
with history.open('a') as stream:
    print(role, file=stream)
reply = (home / 'reply').read_text(encoding='utf-8')
if role == 'change':
    import re
    token = re.search(r'"review_id":"([0-9a-f]{16})"', prompt)[1]
    verdict = json.loads(reply)
    if (home / 'wrong-binding').exists():
        token = ('0' if token[0] != '0' else '1') + token[1:]
    verdict['review_id'] = token
    reply = json.dumps(verdict)
elif role == 'judge':
    assert json.dumps(reply) in prompt
    reply = (home / 'verdict').read_text(encoding='utf-8')
    binding = json.loads(reply).get('review_id')
    if binding:
        assert binding in prompt
    if (home / 'stale-verdict').exists() and role not in prior:
        reply = (home / 'stale-verdict').read_text(encoding='utf-8')
    if (home / 'malformed-once').exists() and role not in prior:
        reply = 'not a critic verdict'
elif role == 'project':
    expected = ['code-quality', 'report-quality'][prior.count('project')]
    assert 'Track: ' + expected in prompt
    for finding in json.loads(reply)['findings']:
        assert finding['quote'] in prompt
        assert 'steelman' in prompt and 'counterexample' in prompt
# Even valid-looking JSON must not be accepted after a token limit.
limited = (home / 'truncate-once').exists() and not prior
message = {'role': 'assistant', 'provider': 'Strata', 'model': selected,
           'content': [{'type': 'text', 'text': reply}],
           'stopReason': 'length' if limited else 'stop',
           'usage': {'input': 100, 'output': 50, 'totalTokens': 150}}
print(json.dumps({'type': 'agent_start'}))
print(json.dumps({'type': 'message_end', 'message': message}))
print(json.dumps({'type': 'agent_end', 'messages': [message]}))
"""


class Checkout(unittest.TestCase):
    def invoke(self, *args, cwd=None):
        return subprocess.run(args, cwd=cwd or self.repo, env=self.env, timeout=180,
                              capture_output=True, text=True, encoding="utf-8")

    def git(self, *args, cwd=None):
        result = self.invoke("git", *args, cwd=cwd)
        self.assertEqual(result.returncode, 0, result.stderr)
        return result.stdout.strip()

    def setUp(self):
        temp = tempfile.TemporaryDirectory()
        self.addCleanup(temp.cleanup)
        self.base = Path(temp.name).resolve()
        self.repo = self.base / "test checkout"
        self.origin = self.base / "origin.git"
        self.logs = self.base / "logs"
        self.server = fixture(self, self.base)
        self.server.replies[1] = (200, {"data": [row(MUSE)]})
        self.original = self.base / ".pi" / "agent"
        (self.original / "settings.json").write_text('{"defaultModel":"interactive-only"}',
                                                     encoding="utf-8")
        self.global_files = self.profile_snapshot()
        self.assertNotIn(MUSE.encode(), (self.original / "models.json").read_bytes())
        pi = self.base / ("pi.cmd" if os.name == "nt" else "pi")
        self.env = {k: v for k, v in os.environ.items() if not k.startswith(("GIT_", "JSIG_"))}
        self.env.update(GIT_CONFIG_GLOBAL=os.devnull, GIT_CONFIG_NOSYSTEM="1",
                        GIT_ALLOW_PROTOCOL="file", PYTHONUTF8="1", PYTHONDONTWRITEBYTECODE="1",
                        HOME=str(self.base), USERPROFILE=str(self.base),
                        PI_CODING_AGENT_DIR=str(self.original),
                        JSIG_PI_CMD=str(pi), JSIG_LOG_DIR=str(self.logs))
        (self.base / "fake.py").write_text(FAKE, encoding="utf-8")
        if os.name == "nt":
            launcher = f'@"{sys.executable}" "%~dp0fake.py" %*\n'
        else:
            launcher = f'#!/bin/sh\nexec "{sys.executable}" "{self.base}/fake.py" "$@"\n'
        pi.write_text(launcher, encoding="utf-8")
        pi.chmod(0o755)

        self.git("clone", "--no-local", "--depth=1", "-c", "core.autocrlf=true",
                 ROOT.as_uri(), self.repo,
                 cwd=self.base)
        self.git("remote", "remove", "origin")
        self.git("checkout", "-B", BRANCH)
        self.git("config", "user.name", "Offline Test")
        self.git("config", "user.email", "test@example.invalid")
        self.logs.mkdir()
        self.seed()
        self.git("commit", "--allow-empty", "-am", "Seed disposable queue")
        self.before = self.git("rev-parse", "HEAD")
        self.git("clone", "--bare", "--no-hardlinks", self.repo, self.origin,
                 cwd=self.base)
        self.git("remote", "add", "-f", "origin", self.origin.as_uri())
        self.git("branch", "--set-upstream-to=origin/" + BRANCH)

    def isolate(self, path=None):
        """Keep other discoverable changes out of this local run, without bypassing gates."""
        import backlog
        head = self.git("rev-parse", "HEAD")
        for job in backlog.scan(self.repo, self.logs, head)["ready"]:
            if job["path"] != path:
                backlog.hold(self.logs, job)
        ready = backlog.scan(self.repo, self.logs, head)["ready"]
        self.assertEqual([j["path"] for j in ready], [path] if path else [])
        return ready[0] if path else None

    def profile_snapshot(self):
        return {p: (p.read_bytes(), p.stat().st_mtime_ns) for p in self.original.iterdir()}

    def tearDown(self):
        self.assertEqual(self.global_files, self.profile_snapshot())
        profiles = self.base / "profiles"
        if profiles.exists():
            paths = profiles.read_text(encoding="utf-8").splitlines()
            self.assertEqual(len(paths), len(set(paths)))
            self.assertEqual(len(paths), len(self.server.requests))
            for path in paths:
                self.assertFalse(Path(path).parent.exists())
        for log in self.logs.glob("run-*.log"):
            diagnostics = log.read_text(encoding="utf-8")
            for private in ("fixture-only", "JSIG_STRATA_API_KEY", "127.0.0.1"):
                self.assertNotIn(private, diagnostics)


class BacklogTest(Checkout):
    CODE = "execution-plan/tools/start_here.py"
    TEMPLATE = "execution-plan/templates/VARIANCE-RISK-ACCEPTANCE-TEMPLATE.md"

    def seed(self):
        # Recreate the same reviewed inputs even after the real fixes ship.
        # Never change any other call site or seed the real checkout.
        self.path = self.TEMPLATE if self._testMethodName == "test_report_preview_promotion" else self.CODE
        target = self.repo / self.path
        if self.path == self.TEMPLATE:
            edits = [(b"` (subfolder matches the finding type)",
                      b"`. Use the finding type subfolder. Cite the Markdown record when present, or `.html` "
                      b"for HTML-only output. For a custom output directory, give the path relative to that directory.")]
        else:
            edits = [(b"json.loads(" + name + b".read_text())",
                      b"json.loads(" + name + b'.read_text(encoding="utf-8"))')
                     for name in (b"path", b"db_path")]
        original = target.read_bytes()
        for old, new in edits:
            original = original.replace(new, old)
        self.assertEqual(sum(original.count(old) for old, _ in edits), 1 if self.path == self.TEMPLATE else 4)
        target.write_bytes(original)
        self.expected = original
        for old, new in edits:
            self.expected = self.expected.replace(old, new)
        # Do not depend on the live MRC queue remaining exhausted.
        tasks = json.loads((self.repo / "automation/tasks.json").read_text(encoding="utf-8"))["tasks"]
        (self.logs / "quarantine.json").write_text(json.dumps({
            task["id"]: {"time": "2026-12-23T10:00:00+00:00", "base": "a" * 40, "reason": "fixture"}
            for task in tasks
        }), encoding="utf-8")

    def setUp(self):
        super().setUp()
        self.job = self.isolate(self.path)
        self.verdict()

    def verdict(self, decision="ACCEPT"):
        from test_change_critic import approval as change_approval
        reply = change_approval("0" * 16, decision, self.job["recipe"])
        (self.base / "reply").write_text(reply, encoding="utf-8")

    def fire(self, *flags, expected_exit=0):
        logs = set(self.logs.glob("run-*.log"))
        result = self.invoke(sys.executable, "-B", "-c", LAUNCH, *flags, self.origin.as_uri())
        self.assertEqual(result.returncode, expected_exit, result.stdout + result.stderr)
        log, = set(self.logs.glob("run-*.log")) - logs
        rows = [json.loads(line) for line in log.read_text(encoding="utf-8").splitlines()]
        self.assertEqual(self.git("status", "--porcelain", "-uall"), "")
        self.assertEqual(self.git("worktree", "list", "--porcelain").count("worktree "), 1)
        self.assertEqual(self.git("rev-parse", "HEAD"), self.git("rev-parse", BRANCH, cwd=self.origin))
        return rows

    def assert_delivery(self, tree):
        self.assertEqual(self.git("rev-parse", "HEAD^"), self.before)
        self.assertEqual(self.git("rev-parse", "HEAD^{tree}"), tree)
        self.assertEqual(set(self.git("diff", "--name-only", self.before, "HEAD").splitlines()),
                         {self.path, "AUTONOMY-RUNLOG.md"})
        self.assertEqual((self.repo / self.path).read_bytes(), self.expected)
        self.assertEqual((self.base / "calls").read_text().splitlines(), ["change"])
        self.assertEqual(len(self.server.requests), 1)

    def test_code_dry_run_then_delivery(self):
        dry = self.fire("--dry-run")
        self.assertEqual([r["task"] for r in dry if r["event"] == "implementation_selected"],
                         [self.job["id"]])
        self.assertFalse(self.server.requests)
        self.assertFalse((self.base / "calls").exists())
        self.assertEqual(self.git("rev-parse", "HEAD"), self.before)
        rows = self.fire()
        events = [r["event"] for r in rows]
        self.assertEqual([r["suite"] for r in rows if r["event"] == "implementation_tests_pass"],
                         ["test_code_repairs.py"])
        self.assertLess(events.index("verified"), events.index("judge_start"))
        self.assertLess(events.index("judge_pass"), events.index("committed"))
        self.assertIn("pushed", events)
        self.assert_delivery(next(r["tree"] for r in rows if r["event"] == "verified"))

    def preview(self):
        rows = self.fire("--preview")
        tree, = [r["tree"] for r in rows if r["event"] == "preview_complete"]
        self.assertEqual(self.git("rev-parse", "HEAD"), self.before)
        saved = json.loads((self.logs / "approved-preview.json").read_text(encoding="utf-8"))
        self.assertEqual((saved["kind"], saved["id"], saved["base"], saved["tree"]),
                         ("change", self.job["id"], self.before, tree))
        self.assertEqual(len(self.server.requests), 1)
        return tree

    def test_report_preview_promotion(self):
        tree = self.preview()
        rows = self.fire("--promote-preview")
        self.assertIn("preview_replayed", {r["event"] for r in rows})
        self.assertEqual([r["suite"] for r in rows if r["event"] == "implementation_tests_pass"],
                         ["test_report_repairs.py"])
        self.assert_delivery(tree)
        self.assertFalse((self.logs / "approved-preview.json").exists())

    def test_stale_change_preview_refused(self):
        self.preview()
        self.git("commit", "--allow-empty", "-m", "Advance base without changing the target")
        self.git("fetch", self.repo.as_uri(), f"HEAD:refs/heads/{BRANCH}", cwd=self.origin)
        self.git("fetch", "origin")
        advanced = self.git("rev-parse", "HEAD")
        rows = self.fire("--promote-preview", expected_exit=1)
        self.assertNotIn("committed", {r["event"] for r in rows})
        self.assertEqual(self.git("rev-parse", "HEAD"), advanced)
        self.assertEqual(len(self.server.requests), 1)

    def test_wrong_change_binding_never_publishes(self):
        self.server.replies.extend(self.server.replies[:1])
        (self.base / "wrong-binding").touch()
        rows = self.fire(expected_exit=1)
        self.assertEqual((self.base / "calls").read_text().splitlines(), ["change"] * 3)
        self.assertFalse({"judge_pass", "committed", "pushed"} & {r["event"] for r in rows})
        self.assertEqual(self.git("rev-parse", "HEAD"), self.before)

    def test_deferred_job_held_then_advisory_fallback(self):
        self.verdict("DEFER")
        rows = self.fire(expected_exit=1)
        self.assertIn("implementation_held", {r["event"] for r in rows})
        self.assertEqual(self.git("rev-parse", "HEAD"), self.before)
        (self.base / "reply").write_text('{"findings":[]}', encoding="utf-8")
        rows = self.fire()
        self.assertIn("review_complete", {r["event"] for r in rows})
        self.assertEqual((self.base / "calls").read_text().splitlines(), ["change", "project"])
        self.assertEqual(self.git("rev-parse", "HEAD"), self.before)


class PipelineTest(Checkout):
    def seed(self):
        if self._testMethodName == "test_delivery":
            reset_stub(self.repo)
        else:
            reset_revision(self.repo)
            if self._testMethodName == "test_promote_refuses_wrong_task":
                # Unblocking NET-004 must select a different task, not an empty queue.
                reset_stub(self.repo, 4)
        if self._testMethodName == "test_review_only_bypasses_sync_and_queue":
            # An intentionally unresolved handoff in the disposable report only.
            report = self.repo / REPORT
            report.write_bytes((OPEN_ITEM + "\n").encode() + report.read_bytes())
        tasks = json.loads((self.repo / "automation/tasks.json").read_text(encoding="utf-8"))["tasks"]
        (self.base / "verdict").write_text(approval(VALID, tasks[0]), encoding="utf-8")
        # Leave just one eligible card, even if more Drafts have shipped since.
        (self.logs / "quarantine.json").write_text(json.dumps({
            task["id"]: {"time": "2026-12-23T10:00:00+00:00", "base": "a" * 40,
                         "reason": "fixture"} for task in tasks if task["id"] != ITEM
        }), encoding="utf-8")
        if any(task["status"] == "done" for task in tasks):
            import review
            state = review.load(self.repo, self.logs)
            state["pairs"] = sum(task["status"] == "done" for task in tasks) // 2
            review.save(self.logs / "review-state.json", state)

    def cycle(self, reply, expected_exit):
        (self.base / "reply").write_text(reply, encoding="utf-8")
        result = self.invoke(sys.executable, "-B", "-c", LAUNCH, self.origin.as_uri())
        for private in ("fixture-only", "JSIG_STRATA_API_KEY", "127.0.0.1"):
            self.assertNotIn(private, result.stdout + result.stderr)
        self.assertEqual(result.returncode, expected_exit, result.stdout + result.stderr)
        log, = self.logs.glob("run-*.log")
        rows = [json.loads(line) for line in log.read_text(encoding="utf-8").splitlines()]
        self.assertEqual([r["task"] for r in rows if r["event"] == "selected"], [ITEM])
        self.assertEqual(self.git("status", "--porcelain", "-uall"), "")
        self.assertEqual(self.git("worktree", "list", "--porcelain").count("worktree "), 1)
        self.assertEqual(self.git("rev-parse", "HEAD"),
                         self.git("rev-parse", BRANCH, cwd=self.origin))
        return rows

    def test_delivery(self):
        self.server.replies.extend(self.server.replies[:1])
        rows = self.cycle(VALID, 0)
        self.assertEqual((self.base / "calls").read_text().splitlines(), ["author", "judge"])
        events = [r["event"] for r in rows]
        self.assertLess(events.index("verified"), events.index("judge_start"))
        self.assertLess(events.index("judge_pass"), events.index("committed"))
        for phase in ("baseline", "candidate"):
            gates = {r["script"] for r in rows
                     if r["event"] == "gate_pass" and r["phase"] == phase}
            self.assertTrue({"check_manifest.py", "check_links.py", "check_cadence.py",
                             "card_registry.py"} <= gates)
        self.assertEqual(self.git("rev-parse", "HEAD^"), self.before)
        self.assertEqual(rows[-1]["result"], "committed")
        self.assertEqual(rows[-2]["event"], "complete")
        self.assertEqual(rows[-2]["sha"], self.git("rev-parse", "HEAD"))
        changed = set(self.git("diff", "--name-only", self.before, "HEAD").splitlines())
        self.assertEqual(changed, set(next(r["paths"] for r in rows if r["event"] == "verified")))
        self.assertEqual(changed, {
            CARD, "AUTONOMY-RUNLOG.md", "automation/tasks.json",
            "execution-plan/tools/card_registry.json",
            "execution-plan/NETWORK-INFRASTRUCTURE-TASKING.md",
            "execution-plan/mrc-cards/README.md",
            "execution-plan/mrc-cards/network-infra/INDEX.md",
        })
        queue = json.loads((self.repo / "automation/tasks.json").read_text(encoding="utf-8"))
        self.assertEqual(queue["tasks"][0], {"id": ITEM, "status": "done"})
        self.assertIn(json.loads(VALID)["steps"][0]["action"],
                      (self.repo / CARD).read_text(encoding="utf-8"))
        self.assertIn(ITEM, self.git("diff", self.before, "HEAD", "--", "AUTONOMY-RUNLOG.md"))

        # With no eligible card or repair, the next firing must keep working,
        # but cannot create a second commit, change the queue or write the repo.
        self.isolate()
        head = self.git("rev-parse", "HEAD")
        (self.base / "reply").write_text('{"findings":[]}', encoding="utf-8")
        result = self.invoke(sys.executable, "-B", "-c", LAUNCH, self.origin.as_uri())
        self.assertEqual(result.returncode, 0, result.stdout + result.stderr)
        self.assertIn('"event": "review_complete"', result.stdout)
        self.assertEqual((self.base / "models").read_text().splitlines(), [Q4, MUSE, Q4])
        self.assertEqual(self.git("rev-parse", "HEAD"), head)
        self.assertEqual(self.git("rev-parse", BRANCH, cwd=self.origin), head)
        self.assertEqual(self.git("status", "--porcelain", "-uall"), "")
        self.assertEqual((self.base / "calls").read_text().splitlines(), ["author", "judge", "project"])

    def test_preview_revision_without_origin(self):
        self.git("remote", "remove", "origin")
        (self.base / "reply").write_text(VALID, encoding="utf-8")

        def snapshot():
            return {p.relative_to(self.repo): (p.stat().st_size, p.stat().st_mtime_ns)
                    for p in self.repo.rglob("*") if p.is_file()}

        before = snapshot()
        blocked = (self.logs / "quarantine.json").read_bytes()
        state = self.logs / "review-state.json"
        prior = state.read_bytes() if state.exists() else None
        result = self.invoke(sys.executable, "automation/orchestrator.py", "--preview")
        self.assertEqual(result.returncode, 0, result.stdout + result.stderr)
        self.assertEqual(snapshot(), before)
        self.assertEqual((self.logs / "quarantine.json").read_bytes(), blocked)
        self.assertEqual(state.read_bytes() if state.exists() else None, prior)
        self.assertEqual((self.base / "calls").read_text().splitlines(), ["author", "judge"])
        self.assertEqual((self.base / "models").read_text().splitlines(), [Q4, MUSE])
        changed = {line.split()[2][2:] for line in result.stdout.splitlines()
                   if line.startswith("diff --git ")}
        self.assertEqual(changed, {CARD, "AUTONOMY-RUNLOG.md", "automation/tasks.json"})
        log, = self.logs.glob("run-*.log")
        diagnostics = log.read_text(encoding="utf-8")
        self.assertIn('"event": "preview_complete"', diagnostics)
        action = json.loads(VALID)["steps"][0]["action"]
        self.assertIn(action, result.stdout)
        self.assertNotIn(action, diagnostics)
        self.assertEqual(self.git("rev-parse", "HEAD"), self.before)

    def approved_preview(self):
        (self.base / "reply").write_text(VALID, encoding="utf-8")
        result = self.invoke(sys.executable, "-B", "automation/orchestrator.py", "--preview")
        self.assertEqual(result.returncode, 0, result.stdout + result.stderr)
        self.assertEqual(self.git("rev-parse", "HEAD"), self.before)
        log, = self.logs.glob("run-*.log")
        events = [json.loads(line) for line in log.read_text(encoding="utf-8").splitlines()]
        tree, = [event["tree"] for event in events if event["event"] == "preview_complete"]
        self.assertNotEqual(tree, self.git("rev-parse", "HEAD^{tree}"))
        self.assertEqual(len(self.server.requests), 2)
        return tree

    def promote(self, expected_exit):
        head = self.git("rev-parse", "HEAD")
        state = self.logs / "quarantine.json"
        before = state.read_bytes()
        result = self.invoke(sys.executable, "-B", "-c", LAUNCH, "--promote-preview",
                             self.origin.as_uri())
        self.assertEqual(result.returncode, expected_exit, result.stdout + result.stderr)
        self.assertEqual(len(self.server.requests), 2)
        self.assertEqual((self.base / "calls").read_text().splitlines(), ["author", "judge"])
        self.assertEqual(self.git("status", "--porcelain", "-uall"), "")
        self.assertEqual(self.git("rev-parse", "HEAD"),
                         self.git("rev-parse", BRANCH, cwd=self.origin))
        if expected_exit:
            self.assertEqual(self.git("rev-parse", "HEAD"), head)
            self.assertEqual(state.read_bytes(), before)
            self.assertNotIn('"event": "committed"', result.stdout)
        return result.stdout

    def test_promote_approved_exact_tree_without_inference(self):
        tree = self.approved_preview()
        output = self.promote(0)
        self.assertIn('"event": "preview_replayed"', output)
        self.assertEqual(self.git("rev-parse", "HEAD^"), self.before)
        self.assertEqual(self.git("rev-parse", "HEAD^{tree}"), tree)
        self.assertFalse((self.logs / "approved-preview.json").exists())

    def test_promote_refuses_wrong_task(self):
        self.approved_preview()
        state = self.logs / "quarantine.json"
        blocked = json.loads(state.read_text(encoding="utf-8"))
        blocked[ITEM] = blocked.pop("MRC-NET-004")
        state.write_text(json.dumps(blocked), encoding="utf-8")
        self.promote(1)

    def test_promote_refuses_stale_base_even_with_identical_tree(self):
        self.approved_preview()
        self.git("commit", "--allow-empty", "-m", "Advance disposable checkout")
        self.git("fetch", self.repo.as_uri(), f"HEAD:refs/heads/{BRANCH}", cwd=self.origin)
        self.git("fetch", "origin")
        self.promote(1)

    def test_truncated_author_retries_before_review(self):
        self.server.replies.insert(0, self.server.replies[0])
        (self.base / "truncate-once").touch()
        rows = self.cycle(VALID, 0)
        self.assertEqual((self.base / "calls").read_text().splitlines(),
                         ["author", "author", "judge"])
        self.assertEqual((self.base / "models").read_text().splitlines(), [Q4, Q4, MUSE])
        self.assertEqual(sum(r["event"] == "verified" for r in rows), 1)
        self.assertEqual(self.git("rev-parse", "HEAD^"), self.before)
        self.assertNotIn(ITEM, json.loads((self.logs / "quarantine.json").read_text()))

    def test_malformed_critic_retries_same_candidate(self):
        self.server.replies.extend(self.server.replies[:1])
        (self.base / "malformed-once").touch()
        rows = self.cycle(VALID, 0)
        self.assertEqual((self.base / "calls").read_text().splitlines(),
                         ["author", "judge", "judge"])
        self.assertEqual(sum(r["event"] == "verified" for r in rows), 1)
        self.assertEqual(self.git("rev-parse", "HEAD^"), self.before)
        self.assertNotIn(ITEM, json.loads((self.logs / "quarantine.json").read_text()))

    def test_stale_approval_retries_critic_before_publication(self):
        self.server.replies.extend(self.server.replies[:1])
        # Identical evidence and criteria, but signed off on different candidate bytes.
        stale = approval(VALID + " ", {"id": ITEM, "status": "revise"})
        other = json.loads(stale)
        current = json.loads((self.base / "verdict").read_text(encoding="utf-8"))
        self.assertNotEqual(other.pop("review_id"), current.pop("review_id"))
        self.assertEqual(other, current)
        (self.base / "stale-verdict").write_text(stale, encoding="utf-8")
        rows = self.cycle(VALID, 0)
        self.assertEqual((self.base / "calls").read_text().splitlines(),
                         ["author", "judge", "judge"])
        events = [r["event"] for r in rows]
        self.assertEqual(events.count("verified"), 1)
        self.assertEqual([r["stage"] for r in rows if r["event"] == "format_retry"], ["critic"])
        self.assertLess(events.index("format_retry"), events.index("judge_pass"))
        self.assertLess(events.index("judge_pass"), events.index("committed"))
        self.assertEqual(self.git("rev-parse", "HEAD^"), self.before)

    def test_bad_review_never_publishes(self):
        self.server.replies *= 2
        (self.base / "verdict").write_text('{"decision":"ACCEPT"}', encoding="utf-8")
        rows = self.cycle(VALID, 1)
        self.assertEqual((self.base / "calls").read_text().splitlines(),
                         ["author", "judge", "judge", "judge"])
        self.assertEqual((self.base / "models").read_text().splitlines(), [Q4, MUSE, Q4, MUSE])
        self.assertNotIn("committed", {r["event"] for r in rows})
        self.assertEqual(self.git("rev-parse", "HEAD"), self.before)
        self.assertNotIn(ITEM, json.loads((self.logs / "quarantine.json").read_text(encoding="utf-8")))

    def test_author_deferral_never_retries_or_publishes(self):
        dependency = {"description": "The controlling project policy is unavailable.",
                      "impact": "The requested comparison has no authoritative basis.",
                      "resolution": "Request the approved procedure from its owner."}
        rows = self.cycle(json.dumps({"steps": [], "unresolved_dependencies": [dependency]}), 1)
        self.assertEqual((self.base / "calls").read_text().splitlines(), ["author"])
        self.assertIn("deferred", {r["event"] for r in rows})
        self.assertNotIn(dependency["description"], json.dumps(rows))
        self.assertEqual(self.git("rev-parse", "HEAD"), self.before)
        self.assertIn(ITEM, json.loads((self.logs / "quarantine.json").read_text(encoding="utf-8")))

    def test_review_only_bypasses_sync_and_queue(self):
        self.git("remote", "remove", "origin")
        cmd = [sys.executable, "-B", "automation/orchestrator.py", "--review-only"]
        state = self.logs / "review-state.json"
        before = state.read_bytes() if state.exists() else None
        preview = self.invoke(*cmd, "--dry-run")
        self.assertEqual(preview.returncode, 0, preview.stdout + preview.stderr)
        self.assertIn('"event": "review_selected"', preview.stdout)
        self.assertFalse((self.base / "calls").exists())
        self.assertFalse(self.server.requests)
        self.assertEqual(before, state.read_bytes() if state.exists() else None)
        (self.base / "reply").write_text('{"findings":[]}', encoding="utf-8")
        result = self.invoke(*cmd)
        self.assertEqual(result.returncode, 0, result.stdout + result.stderr)
        first = json.loads(state.read_text(encoding="utf-8"))["last"]
        self.assertEqual(first["base"], self.before)
        self.assertEqual(first["track"], "code-quality")

        finding = dict(line=1, quote=OPEN_ITEM, category="workflow", priority="high",
                       confidence="high", needs_human_decision=True,
                       issue="The release handoff does not have an assigned owner.",
                       steelman="The release gate explicitly requires resolution first.",
                       counterexample="Two reviewers can each expect the other to clear the exception.",
                       next_step="Assign the release exception to an accountable reviewer.",
                       acceptance_criteria="The release record names one owner and a due date.",
                       review_need="The release lead must choose the accountable reviewer.")
        (self.base / "reply").write_text(json.dumps({"findings": [finding]}), encoding="utf-8")
        second = self.invoke(*cmd)
        self.assertEqual(second.returncode, 0, second.stdout + second.stderr)
        last = json.loads(state.read_text(encoding="utf-8"))["last"]
        self.assertEqual((last["track"], last["path"], last["count"]), ("report-quality", REPORT, 1))

        def log_snapshot():
            return {p: p.read_bytes() for p in self.logs.rglob("*") if p.is_file()}

        saved = log_snapshot()
        report = self.invoke(sys.executable, "-B", "automation/orchestrator.py", "--quality-report")
        self.assertEqual(report.returncode, 0, report.stdout + report.stderr)
        self.assertIn("## Code", report.stdout)
        self.assertIn("## Reports", report.stdout)
        self.assertIn("### Human decisions", report.stdout)
        self.assertIn(f"{REPORT}:1", report.stdout)
        self.assertNotIn(finding["counterexample"], report.stdout)
        self.assertEqual(log_snapshot(), saved)
        self.assertEqual((self.base / "calls").read_text().splitlines(), ["project", "project"])
        self.assertEqual(len(self.server.requests), 2)
        self.assertEqual(self.git("rev-parse", "HEAD"), self.before)
        self.assertEqual(self.git("status", "--porcelain", "-uall"), "")

    def test_failed_pi_discards_profile_and_diagnostics(self):
        (self.base / "fail-pi").touch()
        state = self.logs / "quarantine.json"
        before = state.read_bytes()
        rows = self.cycle(VALID, 1)
        self.assertEqual(rows[-2]["error"], "CommandFailed")
        self.assertEqual(rows[-1]["result"], "failed")
        self.assertTrue((self.base / "profiles").exists())
        # The fixture's blocked card is already done, so only that stale block is cleared.
        self.assertEqual(json.loads(state.read_text(encoding="utf-8")), {})
        self.assertIn("quarantine_cleared", {r["event"] for r in rows})
        self.assertEqual([p.read_bytes() for p in self.logs.glob("quarantine-*.bak")], [before])
        self.assertEqual(self.git("rev-parse", "HEAD"), self.before)

    def test_invalid_response(self):
        self.server.replies.extend(self.server.replies[:1])
        rows = self.cycle("not a JSON response", 1)
        self.assertEqual([r["model"] for r in rows if r["event"] == "model_selected"], [Q4, MUSE, Q4])
        self.assertEqual((self.base / "models").read_text().splitlines(), [Q4, MUSE, Q4])
        self.assertEqual((self.base / "calls").read_text().splitlines(), ["author", "repair", "repair"])
        self.assertEqual(sum(r["event"] == "rejected" for r in rows), 3)
        self.assertEqual(rows[-2]["event"], "failed")
        self.assertEqual(rows[-1]["result"], "failed")
        self.assertNotIn("committed", {r["event"] for r in rows})
        self.assertEqual(self.git("rev-parse", "HEAD"), self.before)
        state = json.loads((self.logs / "quarantine.json").read_text(encoding="utf-8"))
        self.assertEqual(state[ITEM]["base"], self.before)
