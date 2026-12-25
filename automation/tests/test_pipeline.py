"""Exercise scheduler -> pi stdin -> real worker/gates -> file-only Git delivery."""

import json
import os
from pathlib import Path
import subprocess
import sys
import tempfile
import unittest

from test_worker import VALID, reset_stub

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
assert 'MRC-NET-003' in sys.stdin.read()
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
        pi = self.base / ("pi.cmd" if os.name == "nt" else "pi")
        self.env = {k: v for k, v in os.environ.items() if not k.startswith(("GIT_", "JSIG_"))}
        self.env.update(GIT_CONFIG_GLOBAL=os.devnull, GIT_CONFIG_NOSYSTEM="1",
                        GIT_ALLOW_PROTOCOL="file", PYTHONUTF8="1", PYTHONDONTWRITEBYTECODE="1",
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

    def test_invalid_response(self):
        rows = self.cycle("not a JSON response", 1)
        self.assertEqual((self.base / "calls").read_text().splitlines(), ["called", "called"])
        self.assertEqual(sum(r["event"] == "rejected" for r in rows), 2)
        self.assertEqual(rows[-1]["event"], "failed")
        self.assertNotIn("committed", {r["event"] for r in rows})
        self.assertEqual(self.git("rev-parse", "HEAD"), self.before)
        state = json.loads((self.logs / "quarantine.json").read_text(encoding="utf-8"))
        self.assertEqual(state[ITEM]["base"], self.before)
