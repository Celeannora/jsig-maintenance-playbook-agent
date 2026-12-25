"""Exercise exact Git blob gates before any repair tests or inference."""

from pathlib import Path
import sys
import tempfile
import unittest
from unittest.mock import Mock, patch

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))
import backlog
import implementation
import orchestrator as runner
from test_code_repairs import PY, baseline


class RepairBoundary(unittest.TestCase):
    def setUp(self):
        temp = tempfile.TemporaryDirectory()
        self.addCleanup(temp.cleanup)
        self.logs = Path(temp.name).resolve()
        self.root = self.logs / "candidate"
        self.root.mkdir()
        git = runner.git
        git(self.root, "init", "-b", "fixture")
        git(self.root, "config", "core.autocrlf", "false")
        git(self.root, "config", "commit.gpgsign", "false")
        target = self.root / PY
        target.parent.mkdir(parents=True)
        target.write_bytes(baseline(PY).replace(b"\r\n", b"\n"))
        (self.root / runner.RUNLOG).write_bytes(b"# Local logs\n\n---\n\nOld entry\n")
        git(self.root, "add", ".")
        git(self.root, "-c", "user.name=Fixture", "-c", "user.email=test@example.org",
            "commit", "-m", "local fixture")
        self.plan = backlog.select(backlog.scan(self.root, self.logs, runner.clean(self.root)))
        self.assertEqual(self.plan["path"], PY)

    def test_forged_output_rejected_before_write(self):
        head = runner.clean(self.root)
        forged = dict(self.plan, after=self.plan["after"] + b"# unexpected\n")
        with self.assertRaisesRegex(RuntimeError, "recipe evidence changed"):
            implementation.prepare_change(self.root, forged, Mock())
        self.assertEqual(runner.clean(self.root), head)

    def test_tampered_target_and_history_rejected_before_tests(self):
        stage = runner.stage
        for name in (PY, runner.RUNLOG):
            with self.subTest(name=name):
                def alter(work, allowed, log, verify):
                    with (work / name).open("ab") as out:
                        out.write(b"# unexpected\n")
                    return stage(work, allowed, log, verify)

                with patch.object(runner, "stage", side_effect=alter), \
                        self.assertRaisesRegex(RuntimeError, "bytes or mode differ"):
                    implementation.prepare_change(self.root, self.plan, Mock())
                runner.git(self.root, "restore", "--source=HEAD", "--staged", "--worktree",
                           "--", PY, runner.RUNLOG)
