"""Offline integration tests: disposable Git repos, stand-in gates and worker."""

from contextlib import redirect_stdout
from io import StringIO
import json
import os
import sys
import tempfile
import unittest
from pathlib import Path
from unittest.mock import Mock, patch

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))
import orchestrator as runner
import quality


def apply(root, task, answer):
    if answer == "bad":
        raise ValueError("bad answer")
    (root / "card").write_text(answer)
    if answer == "extra":
        (root / "unapproved").touch()
    return {"card"}


class TestCycle(unittest.TestCase):
    def setUp(self):
        tmp = tempfile.TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        parent = Path(tmp.name).resolve()
        self.root = parent / "scheduled checkout"
        self.logs = parent / "logs"
        bare = parent / "origin.git"
        self.logs.mkdir()
        self.root.mkdir()
        runner.git(parent, "init", "--bare", str(bare))
        self.git("init", "-b", runner.BRANCH)
        self.git("config", "user.name", "Test")
        self.git("config", "user.email", "test@example.org")
        self.git("config", "commit.gpgsign", "false")
        self.git("config", "core.autocrlf", "true")
        self.git("remote", "add", "origin", bare.as_posix())
        tools = self.root / "execution-plan/tools"
        tools.mkdir(parents=True)
        for script, *flags in runner.GATES:
            (tools / script).write_text(
                f"import sys, pathlib\nassert sys.argv[1:] == {flags!r}\n"
                "assert pathlib.Path('card').read_text() != 'broken'\n"
            )
        (self.root / runner.RUNLOG).write_text("# History\n\n---\n\n## old\n")
        (self.root / "README.md").write_text("Public planning instructions.\n")
        (self.root / "card").write_text("base")
        self.git("add", ".")
        self.git("commit", "-m", "fixture")
        self.git("push", "-u", "origin", runner.BRANCH)
        self.base = runner.clean(self.root)
        self.worker = Mock()
        self.worker._queue.return_value = {"tasks": []}
        self.worker.select_task.return_value = {"id": "MRC-NET-003"}
        self.worker.apply_response.side_effect = apply
        self.worker.build_prompt.return_value = "test"
        self.model = Mock(return_value="ok")
        self.validate = Mock(return_value=None)
        self.judge = Mock(side_effect=lambda original, answer: f"judge {original} {answer}")
        self.repair = Mock(return_value="targeted repair")
        self.log = Mock()
        for change in (
            patch.dict(sys.modules, worker=self.worker),
            patch.object(runner, "ORIGINS", {bare.as_posix()}),
            patch.object(runner, "model", self.model),
            patch.object(quality, "review_prompt", self.judge),
            patch.object(quality, "repair_prompt", self.repair),
            patch.object(quality, "validate_review", self.validate),
        ):
            change.start()
            self.addCleanup(change.stop)

    def git(self, *args):
        return runner.git(self.root, *args)

    def cycle(self, dry=False, preview=False):
        runner.cycle(self.root, self.logs, dry, self.log, preview=preview)

    def unchanged(self):
        self.assertEqual(self.base, runner.clean(self.root))
        self.assertEqual(self.base, runner.remote_head(self.root))
        self.assertEqual(1, len(self.git("worktree", "list").splitlines()))

    def test_retry_then_ship(self):
        self.model.side_effect = ["bad", "ok", "pass"]
        self.cycle()
        self.assertEqual(3, self.model.call_count)
        self.repair.assert_called_once_with("test", "bad", "bad answer")
        self.validate.assert_called_once_with("pass", "ok", self.worker.select_task.return_value)
        self.assertEqual(self.base, self.git("rev-parse", "HEAD^"))
        self.assertEqual(runner.clean(self.root), runner.remote_head(self.root))
        self.assertEqual("ok", (self.root / "card").read_text())
        self.assertIn("MRC-NET-003", (self.root / runner.RUNLOG).read_text())
        self.assertIn(b"\r\n## old", (self.root / runner.RUNLOG).read_bytes())

    def test_judge_rewrite_and_rejudge_before_shipping(self):
        self.model.side_effect = ["first", "revise", "second", "pass"]
        self.validate.side_effect = [ValueError("missing evidence"), None]
        self.cycle()
        self.worker.build_prompt.assert_called_once()
        self.repair.assert_called_once_with("test", "first", "missing evidence")
        self.assertEqual([c.args[0] for c in self.model.call_args_list], [
            "test", "judge test first", "targeted repair", "judge test second"])
        self.assertEqual(self.validate.call_count, 2)
        self.assertEqual("second", (self.root / "card").read_text())
        self.assertEqual(self.base, self.git("rev-parse", "HEAD^"))

    def test_judge_never_bypassed(self):
        self.validate.side_effect = ValueError("not approved")
        with self.assertRaisesRegex(RuntimeError, "quarantined"):
            self.cycle()
        self.assertEqual(self.model.call_count, 4)
        self.repair.assert_called_once()
        self.assertEqual(self.validate.call_count, 2)
        self.unchanged()

    def test_defer_stops_immediately(self):
        state = self.logs / "quarantine.json"
        for source, calls in ((self.validate, 2), (self.worker.apply_response, 1)):
            source.side_effect = quality.Defer("no source")
            self.model.reset_mock()
            with self.assertRaisesRegex(RuntimeError, "quarantined"):
                self.cycle()
            self.assertEqual(self.model.call_count, calls)
            self.repair.assert_not_called()
            self.assertIn("unresolved dependency", json.loads(state.read_text())["MRC-NET-003"]["reason"])
            self.assertEqual(json.loads(state.read_text())["MRC-NET-003"]["summary"], "no source")
            state.unlink()
            self.unchanged()

    def test_judge_outage_does_not_quarantine(self):
        for failure in (runner.CommandFailed("offline"), TimeoutError("timeout"), " "):
            self.model.side_effect = ["ok", failure]
            with self.assertRaises((RuntimeError, TimeoutError)):
                self.cycle()
            self.repair.assert_not_called()
            self.assertFalse((self.logs / "quarantine.json").exists())
            self.unchanged()

    def test_preview_rejected_shows_only_checked_diff_without_state_changes(self):
        self.worker._queue.return_value["tasks"] = [{"status": "done"}] * 2
        self.model.side_effect = ["first", "private verdict", "bad"]
        self.validate.side_effect = ValueError("C1 FAIL: " + "x" * 500 + " Fix: cite the scope.\x1b")
        output = StringIO()
        with redirect_stdout(output), self.assertRaisesRegex(RuntimeError, "preview not approved"):
            self.cycle(preview=True)
        self.assertIn("NOT APPROVED", output.getvalue())
        self.assertIn("+first", output.getvalue())
        self.assertNotIn("private verdict", output.getvalue())
        self.assertIn("C1 FAIL", output.getvalue())
        self.assertIn("Fix: cite the scope.", output.getvalue())
        self.assertNotIn("\x1b", output.getvalue())
        self.assertNotIn("x" * 201, output.getvalue())
        self.assertEqual(list(self.logs.iterdir()), [])
        self.unchanged()

    def test_preview_exhausted_skips_project_review(self):
        self.worker.select_task.return_value = None
        self.cycle(preview=True)
        self.model.assert_not_called()
        self.log.assert_called_with("preview_no_task", base=self.base)
        self.unchanged()

    def test_provider_outage_does_not_quarantine(self):
        self.model.side_effect = runner.CommandFailed("offline")
        with self.assertRaisesRegex(RuntimeError, "offline"):
            self.cycle()
        self.assertFalse((self.logs / "quarantine.json").exists())
        self.unchanged()

    def test_unexpected_worker_error_does_not_quarantine(self):
        self.worker.apply_response.side_effect = RuntimeError("generator failed")
        with self.assertRaisesRegex(RuntimeError, "generator failed"):
            self.cycle()
        self.assertEqual(self.model.call_count, 1)
        self.assertFalse((self.logs / "quarantine.json").exists())
        self.unchanged()

    def test_gate_and_scope_rejections_quarantine_then_skip(self):
        self.model.side_effect = ["broken", "extra"]
        with self.assertRaisesRegex(RuntimeError, "quarantined"):
            self.cycle()
        self.unchanged()
        state = json.loads((self.logs / "quarantine.json").read_text())
        self.assertIn("unexpected changes", state["MRC-NET-003"]["reason"])
        self.worker.select_task.return_value = None
        self.model.side_effect = ['{"findings":[]}']
        self.cycle()
        self.worker.select_task.assert_called_with(self.root, {"MRC-NET-003"})
        self.assertEqual(3, self.model.call_count)
        self.assertIn("Read-only planning review", self.model.call_args.args[0])
        self.unchanged()

    def test_offline_and_no_work(self):
        with patch.object(runner, "sync", side_effect=AssertionError):
            self.cycle(dry=True)
        self.worker.build_prompt.assert_called_once_with(self.root, {"id": "MRC-NET-003"})
        self.log.assert_called_with("dry_run_complete", task="MRC-NET-003", prompt_chars=4)
        self.worker.select_task.return_value = None
        self.cycle(dry=True)
        self.model.assert_not_called()
        self.assertFalse((self.logs / "review-state.json").exists())
        self.unchanged()

    def test_dry_run_detects_source_drift(self):
        self.worker.build_prompt.side_effect = ValueError("missing source")
        with self.assertRaisesRegex(ValueError, "missing source"):
            self.cycle(dry=True)
        self.model.assert_not_called()
        self.unchanged()

    def test_review_after_each_pair_even_when_cards_remain(self):
        self.model.return_value = '{"findings":[]}'
        tasks = self.worker._queue.return_value["tasks"]
        for pair in (1, 2):
            tasks.append({"status": "done"})
            self.cycle(dry=True)
            self.assertEqual(self.log.call_args.kwargs["task"], "MRC-NET-003")
            tasks.append({"status": "done"})
            self.cycle(dry=True)
            self.assertEqual(self.log.call_args.kwargs["review"], "README.md")
            self.cycle()
            self.assertEqual(self.model.call_count, pair)
            self.cycle(dry=True)
            self.assertEqual(self.log.call_args.kwargs["task"], "MRC-NET-003")
        self.unchanged()

    def test_reject_dirty_wrong_branch_and_different_push_url(self):
        extra = self.root / "dirty"
        extra.touch()
        with self.assertRaisesRegex(RuntimeError, "dirty"):
            self.cycle()
        extra.unlink()
        self.git("checkout", "-b", "other")
        with self.assertRaisesRegex(RuntimeError, "branch"):
            self.cycle()
        self.git("checkout", runner.BRANCH)
        self.git("remote", "set-url", "--push", "origin", "other.git")
        with self.assertRaisesRegex(RuntimeError, "URL"):
            self.cycle()
        self.model.assert_not_called()
        self.unchanged()

    def test_reject_local_ahead(self):
        self.git("commit", "--allow-empty", "-m", "not for publication")
        with self.assertRaises(RuntimeError):
            self.cycle()
        self.model.assert_not_called()
        self.assertEqual(self.base, runner.remote_head(self.root))

    def test_remote_race(self):
        with patch.object(runner, "remote_head", side_effect=[self.base, "other"]):
            with self.assertRaisesRegex(RuntimeError, "branch moved"):
                self.cycle()
        self.unchanged()

    def test_lock(self):
        path = self.logs / "runner.lock"
        with runner.lock(path), self.assertRaisesRegex(RuntimeError, "lock"):
            with runner.lock(path):
                self.fail("overlap")


class TestProcess(unittest.TestCase):
    def test_model_uses_stdin_only(self):
        with tempfile.TemporaryDirectory() as tmp:
            pi = Path(tmp).resolve() / "pi.cmd"
            pi.touch()
            with patch.dict(os.environ, JSIG_PI_CMD=str(pi), PI_CODING_AGENT_DIR="original"), \
                    patch.object(runner.strata, "profile", return_value=(
                        "served-test", {"FIXTURE_TOKEN": "child-only"})) as profile, \
                    patch.object(runner, "command") as cmd:
                runner.model("text & echo %PATH%", Path(tmp), Mock())
                self.assertEqual(os.environ["PI_CODING_AGENT_DIR"], "original")
            agent, = profile.call_args.args
            self.assertEqual(cmd.call_args.kwargs["child_env"], {
                "PI_CODING_AGENT_DIR": str(agent), "FIXTURE_TOKEN": "child-only"})
            self.assertEqual(cmd.call_args.args[0].parent, agent.parent)
            self.assertNotEqual(cmd.call_args.args[0], agent)
            self.assertFalse(agent.parent.exists())
            self.assertNotIn("child-only", cmd.call_args.args)
            self.assertEqual("text & echo %PATH%", cmd.call_args.kwargs["prompt"])
            self.assertNotIn("text & echo %PATH%", cmd.call_args.args)
            for flag in ("--print", "--no-tools", "--no-extensions", "--no-session",
                         "--no-skills", "--no-context-files", "--provider", "Strata", "served-test"):
                self.assertIn(flag, cmd.call_args.args)

    def test_profile_cleanup_on_failure(self):
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp).resolve()
            pi = root / "pi.cmd"
            pi.touch()
            with patch.dict(os.environ, JSIG_PI_CMD=str(pi)), \
                    patch.object(runner.strata, "profile") as profile, \
                    patch.object(runner, "command", side_effect=TimeoutError) as cmd:
                profile.side_effect = runner.strata.SelectionError("metadata unavailable")
                with self.assertRaises(runner.strata.SelectionError):
                    runner.model("assignment", root, Mock())
                cmd.assert_not_called()
                self.assertEqual(list(root.iterdir()), [pi])
                profile.side_effect = None
                profile.return_value = ("served-test", {})
                with self.assertRaises(TimeoutError):
                    runner.model("assignment", root, Mock())
                self.assertEqual(list(root.iterdir()), [pi])

    def test_child_environment_is_not_global_or_logged(self):
        script = ("import os, sys; print(os.environ['TEST_PI_CHILD']); "
                  "print(os.environ['TEST_PI_CHILD'], file=sys.stderr)")
        with patch.dict(os.environ, TEST_PI_CHILD="original"):
            for status in (0, 1):
                def run():
                    return runner.command(Path.cwd(), sys.executable, "-c", script + f"; sys.exit({status})",
                                          child_env={"TEST_PI_CHILD": "child-only"})
                if status:
                    with self.assertRaises(runner.CommandFailed) as error:
                        run()
                    self.assertNotIn("child-only", str(error.exception))
                else:
                    self.assertEqual(run(), "child-only")
                self.assertEqual(os.environ["TEST_PI_CHILD"], "original")

    def test_timeout(self):
        with self.assertRaisesRegex(TimeoutError, "timed out"):
            runner.command(Path.cwd(), sys.executable, "-c", "import time; time.sleep(30)",
                           timeout=0.1)
