"""Exercise scheduler -> pi stdin -> real worker/gates -> file-only Git delivery."""

import json
import os
from pathlib import Path
import subprocess
import sys
import tempfile
import unittest

from test_worker import VALID, reset_stub
from test_strata import Q4, Q8, fixture

ROOT = Path(__file__).resolve().parents[2]
BRANCH = "agent/continuous-improvement"
ITEM = "MRC-NET-003"
CARD = f"execution-plan/mrc-cards/network-infra/{ITEM}.md"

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
from pathlib import Path
import sys
home = Path(__file__).parent
assert {'--print', '--no-session', '--no-tools', '--no-extensions'} <= set(sys.argv)
assert sys.argv[sys.argv.index('--provider')+1] == 'Strata'
selected = sys.argv[sys.argv.index('--model')+1]
with (home / 'models').open('a') as stream:
    print(selected, file=stream)
prompt = sys.stdin.read()
assert 'MRC-NET-003' in prompt or 'Read-only planning review:' in prompt
with (home / 'calls').open('a') as stream:
    print('called', file=stream)
print((home / 'reply').read_text(encoding='utf-8'))
"""


class PipelineTest(unittest.TestCase):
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
        pi = self.base / ("pi.cmd" if os.name == "nt" else "pi")
        self.env = {k: v for k, v in os.environ.items() if not k.startswith(("GIT_", "JSIG_"))}
        self.env.update(GIT_CONFIG_GLOBAL=os.devnull, GIT_CONFIG_NOSYSTEM="1",
                        GIT_ALLOW_PROTOCOL="file", PYTHONUTF8="1", PYTHONDONTWRITEBYTECODE="1",
                        HOME=str(self.base), USERPROFILE=str(self.base),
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
        reset_stub(self.repo)
        tasks = json.loads((self.repo / "automation/tasks.json").read_text(encoding="utf-8"))["tasks"]
        self.logs.mkdir()
        # Leave just one eligible card, even if more Drafts have shipped since.
        (self.logs / "quarantine.json").write_text(json.dumps({
            task["id"]: {} for task in tasks if task["id"] != ITEM
        }), encoding="utf-8")
        if any(task["status"] == "done" for task in tasks):
            import review
            state = review.load(self.repo, self.logs)
            state["pairs"] = sum(task["status"] == "done" for task in tasks) // 2
            review.save(self.logs / "review-state.json", state)
        self.git("commit", "--allow-empty", "-am", "Seed disposable queue")
        self.before = self.git("rev-parse", "HEAD")
        self.git("clone", "--bare", "--no-hardlinks", self.repo, self.origin,
                 cwd=self.base)
        self.git("remote", "add", "-f", "origin", self.origin.as_uri())
        self.git("branch", "--set-upstream-to=origin/" + BRANCH)

    def cycle(self, reply, expected_exit):
        (self.base / "reply").write_text(reply, encoding="utf-8")
        result = self.invoke(sys.executable, "-B", "-c", LAUNCH, self.origin.as_uri())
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
        rows = self.cycle(VALID, 0)
        self.assertEqual((self.base / "calls").read_text().splitlines(), ["called"])
        for phase in ("baseline", "candidate"):
            gates = {r["script"] for r in rows
                     if r["event"] == "gate_pass" and r["phase"] == phase}
            self.assertTrue({"check_manifest.py", "check_links.py", "check_cadence.py",
                             "card_registry.py"} <= gates)
        self.assertEqual(self.git("rev-parse", "HEAD^"), self.before)
        self.assertEqual(rows[-1]["event"], "complete")
        self.assertEqual(rows[-1]["sha"], self.git("rev-parse", "HEAD"))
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

        # The next scheduled firing has no eligible card. It must keep working,
        # but cannot create a second commit, change the queue or write the repo.
        head = self.git("rev-parse", "HEAD")
        (self.base / "reply").write_text('{"findings":[]}', encoding="utf-8")
        result = self.invoke(sys.executable, "-B", "-c", LAUNCH, self.origin.as_uri())
        self.assertEqual(result.returncode, 0, result.stdout + result.stderr)
        self.assertIn('"event": "review_complete"', result.stdout)
        self.assertEqual((self.base / "models").read_text().splitlines(), [Q4, Q8])
        self.assertEqual(self.git("rev-parse", "HEAD"), head)
        self.assertEqual(self.git("rev-parse", BRANCH, cwd=self.origin), head)
        self.assertEqual(self.git("status", "--porcelain", "-uall"), "")
        self.assertEqual((self.base / "calls").read_text().splitlines(), ["called", "called"])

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
        self.assertEqual(json.loads(state.read_text(encoding="utf-8"))["last"]["base"], self.before)
        self.assertEqual(self.git("rev-parse", "HEAD"), self.before)
        self.assertEqual(self.git("status", "--porcelain", "-uall"), "")

    def test_invalid_response(self):
        rows = self.cycle("not a JSON response", 1)
        self.assertEqual([r["model"] for r in rows if r["event"] == "model_selected"], [Q4, Q8])
        self.assertEqual((self.base / "models").read_text().splitlines(), [Q4, Q8])
        self.assertEqual((self.base / "calls").read_text().splitlines(), ["called", "called"])
        self.assertEqual(sum(r["event"] == "rejected" for r in rows), 2)
        self.assertEqual(rows[-1]["event"], "failed")
        self.assertNotIn("committed", {r["event"] for r in rows})
        self.assertEqual(self.git("rev-parse", "HEAD"), self.before)
        state = json.loads((self.logs / "quarantine.json").read_text(encoding="utf-8"))
        self.assertEqual(state[ITEM]["base"], self.before)
