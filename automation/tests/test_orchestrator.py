"""Offline integration tests: disposable Git repos, stand-in gates and worker."""

from contextlib import redirect_stderr, redirect_stdout
from io import StringIO
import json
import os
import sys
import tempfile
import unittest
from pathlib import Path
from unittest.mock import Mock, call, patch

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))
import backlog
import change_critic
import generated
import implementation
import inference
import orchestrator as runner
import preview_store
import quality
import reporting
import review
from worker import AuthorFormat


def apply(root, task, answer):
    if answer == "malformed":
        raise AuthorFormat("invalid JSON")
    if answer == "schema":
        raise AuthorFormat("missing required fields")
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
        self.logs.mkdir(mode=0o700)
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
        self.worker.AuthorFormat = AuthorFormat
        self.worker._queue.return_value = {"tasks": []}
        self.worker.select_task.return_value = {"id": "MRC-NET-003"}
        self.worker.apply_response.side_effect = apply
        self.worker.build_prompt.return_value = "test"
        self.model = Mock(return_value="ok")
        self.validate = Mock(return_value=None)
        self.judge = Mock(side_effect=lambda original, answer, task: f"judge {original} {answer}")
        self.repair = Mock(return_value="targeted repair")
        self.log = Mock()
        self.snapshot = dict(ready=[], held=[], referred=[], resolved=[], counts={}, review_due=False)
        self.scan = Mock(return_value=self.snapshot)
        for change in (
            patch.dict(sys.modules, worker=self.worker),
            patch.object(backlog, "scan", self.scan),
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

    def ready_job(self, *, due=False):
        self.worker.select_task.return_value = None
        job = {"id": "JOB-0123456789abcdef", "path": "README.md", "track": "report",
               "fingerprint": "a" * 64, "title": "Fixture correction"}
        self.snapshot.update(ready=[job], review_due=due)
        return job

    def test_backlog_cli_lists_without_sync_selection_or_files(self):
        logs = self.logs / "absent"
        output = StringIO()
        with patch.object(runner, "ROOT", self.root), patch.object(runner, "cycle") as cycle, \
                patch.dict(os.environ, JSIG_LOG_DIR=str(logs)), \
                patch.object(sys, "argv", ["runner", "--backlog"]), \
                patch.object(runner, "sync", side_effect=AssertionError("unexpected sync")), \
                patch.object(runner, "lock", side_effect=AssertionError("unexpected lock")), \
                patch.object(backlog, "render", return_value="Backlog: résumé") as render, \
                redirect_stdout(output):
            self.assertEqual(runner.main(), 0)
            self.scan.assert_called_once_with(self.root, logs, self.base)
            render.assert_called_once_with(self.snapshot)
            cycle.assert_not_called()
        self.assertEqual(output.getvalue().strip(), "Backlog: résumé")
        self.assertFalse(logs.exists())
        self.worker.select_task.assert_not_called()
        self.model.assert_not_called()
        self.unchanged()

    def test_backlog_cli_invalid_state_fails_without_running_cycle(self):
        self.scan.side_effect = ValueError("invalid backlog state")
        errors = StringIO()
        with patch.object(runner, "ROOT", self.root), patch.object(runner, "cycle") as cycle, \
                patch.dict(os.environ, JSIG_LOG_DIR=str(self.logs)), \
                patch.object(sys, "argv", ["runner", "--backlog"]), \
                patch.object(backlog, "render") as render, redirect_stderr(errors):
            self.assertNotEqual(runner.main(), 0)
            render.assert_not_called()
            cycle.assert_not_called()
        self.assertTrue(errors.getvalue().strip())
        self.assertEqual(list(self.logs.iterdir()), [])
        self.model.assert_not_called()
        self.unchanged()

    def test_release_hold_requires_lock_and_never_runs_work(self):
        item = "JOB-0123456789abcdef"
        output, errors = StringIO(), StringIO()
        with patch.object(runner, "ROOT", self.root), patch.object(runner, "cycle") as cycle, \
                patch.dict(os.environ, JSIG_LOG_DIR=str(self.logs)), \
                patch.object(sys, "argv", ["runner", "--release-hold", item]), \
                patch.object(backlog, "release", return_value="Released " + item) as release, \
                redirect_stdout(output), redirect_stderr(errors):
            with runner.lock(self.logs / "runner.lock"):
                self.assertNotEqual(runner.main(), 0)
                release.assert_not_called()
            self.assertIn("lock", errors.getvalue())
            self.assertEqual(runner.main(), 0)
            release.assert_called_once_with(self.logs, item)
            self.assertEqual(output.getvalue().strip(), "Released " + item)
            cycle.assert_not_called()
        self.scan.assert_not_called()
        self.model.assert_not_called()
        self.unchanged()

    def test_review_only_never_selects_card_or_backlog(self):
        with patch.object(review, "run") as audit, patch.object(implementation, "run") as implement:
            runner.cycle(self.root, self.logs, False, self.log, review_only=True)
            audit.assert_called_once()
            implement.assert_not_called()
        self.worker.select_task.assert_not_called()
        self.scan.assert_not_called()
        self.model.assert_not_called()
        self.unchanged()

    def test_backlog_dry_run_selects_without_delivery_or_review(self):
        job = self.ready_job()
        with patch.object(implementation, "run") as implement, patch.object(review, "run") as audit, \
                patch.object(runner, "sync", side_effect=AssertionError("unexpected sync")):
            self.cycle(dry=True)
            implement.assert_not_called()
            audit.assert_not_called()
        self.scan.assert_called_once_with(self.root, self.logs, self.base)
        self.log.assert_any_call("implementation_selected", task=job["id"], base=self.base,
                                 path=job["path"], track=job["track"])
        self.assertEqual(list(self.logs.iterdir()), [])
        self.worker.apply_response.assert_not_called()
        self.model.assert_not_called()
        self.unchanged()

    def test_due_audit_clears_after_any_live_attempt_not_dry(self):
        self.ready_job(due=True)
        with patch.object(implementation, "run") as implement, patch.object(backlog, "reviewed") as done:
            self.cycle(dry=True)
            self.model.assert_not_called()
            done.assert_not_called()
            self.model.side_effect = RuntimeError("provider down")
            with self.assertRaises(RuntimeError):
                self.cycle()
            done.assert_called_once_with(self.logs)
            done.reset_mock()
            self.model.side_effect = TimeoutError("review timed out")
            with self.assertRaises(TimeoutError):
                self.cycle()
            done.assert_called_once_with(self.logs)
            done.reset_mock()
            self.model.side_effect = None
            self.model.return_value = '{"findings":[]}'
            self.cycle()
            done.assert_called_once_with(self.logs)
            implement.assert_not_called()
        self.worker.apply_response.assert_not_called()
        self.unchanged()

    def test_backlog_error_never_falls_through_to_advisory_review(self):
        self.ready_job()
        self.scan.side_effect = ValueError("invalid backlog state")
        with patch.object(review, "run") as audit, patch.object(implementation, "run") as implement:
            with self.assertRaisesRegex(ValueError, "invalid backlog state"):
                self.cycle()
            audit.assert_not_called()
            implement.assert_not_called()
        self.model.assert_not_called()
        self.unchanged()

    def test_generated_task_selected_without_review_or_plan(self):
        self.worker.select_task.return_value = None
        job = {"id": "GEN-0123456789abcdef", "path": "automation/reporting.py"}
        with patch.object(generated, "select", return_value=job), \
                patch.object(generated, "my_turn", return_value=True), \
                patch.object(generated, "run", return_value=None) as run, \
                patch.object(runner, "sync", return_value=self.base), \
                patch.object(runner, "gates"):
            self.cycle(dry=True)
            self.log.assert_any_call("generated_selected", task=job["id"],
                                     path=job["path"], base=self.base)
            self.log.assert_any_call("dry_run_complete", task=job["id"], prompt_chars=0)
            run.assert_not_called()
            self.cycle()
            run.assert_called_once()
        self.assertEqual(run.call_args.args[:4], (self.root, self.logs, self.base, job))
        self.worker.apply_response.assert_not_called()
        self.model.assert_not_called()
        self.unchanged()

    def test_no_promotion_fallback_for_empty_backlog(self):
        self.worker.select_task.return_value = None
        with patch.object(review, "run") as audit, patch.object(implementation, "run") as implement:
            with self.assertRaises(RuntimeError):
                runner.cycle(self.root, self.logs, False, self.log, promote=True)
            audit.assert_not_called()
            implement.assert_not_called()
        self.worker.apply_response.assert_not_called()
        self.model.assert_not_called()
        self.unchanged()

    def test_preview_and_promotion_cannot_skip_due_audit(self):
        self.ready_job(due=True)
        output = StringIO()
        with patch.object(implementation, "run") as implement, patch.object(review, "run") as audit, \
                patch.object(backlog, "reviewed") as reviewed, redirect_stdout(output):
            self.cycle(preview=True)
            self.log.assert_any_call("implementation_review_due")
            self.assertIn("review", output.getvalue().lower())
            with self.assertRaisesRegex(RuntimeError, "implementation review due"):
                runner.cycle(self.root, self.logs, False, self.log, promote=True)
            implement.assert_not_called()
            audit.assert_not_called()
            reviewed.assert_not_called()
        self.model.assert_not_called()
        self.unchanged()

    def test_explicit_review_clears_due_only_after_non_dry_success(self):
        with patch.object(backlog, "review_due", return_value=True), \
                patch.object(backlog, "reviewed") as reviewed:
            runner.cycle(self.root, self.logs, True, self.log, review_only=True)
            reviewed.assert_not_called()
            self.model.assert_not_called()
            self.model.return_value = '{"findings":[]}'
            runner.cycle(self.root, self.logs, False, self.log, review_only=True)
            reviewed.assert_called_once_with(self.logs)
        self.scan.assert_not_called()
        self.worker.select_task.assert_not_called()
        self.unchanged()

    def test_unusable_due_review_is_postponed_so_repairs_resume(self):
        for error in (review.ReviewMissed("missed"), inference.Truncated("length"), TimeoutError(),
                      inference.Unreadable("stream"), inference.BadReply("no text"),
                      RuntimeError("provider"), ValueError("section missing")):
            with self.subTest(type(error).__name__), patch.object(review, "run", side_effect=error), \
                    patch.object(backlog, "review_due", return_value=True), \
                    patch.object(backlog, "reviewed") as reviewed:
                with self.assertRaises(type(error)):
                    runner.cycle(self.root, self.logs, False, self.log, review_only=True)
                reviewed.assert_called_once_with(self.logs)
                self.log.assert_any_call("review_postponed")

    def test_outcome_names_what_the_run_achieved(self):
        for events, expected in (({"pushed", "failed"}, "committed"), ({"implementation_held", "failed"}, "held"),
                                 ({"generated_held", "failed"}, "held"),
                                 ({"review_postponed", "failed"}, "review_failed_postponed"),
                                 ({"failed"}, "failed"), ({"review_complete"}, "reviewed"),
                                 ({"review_idle"}, "nothing_to_do")):
            self.assertEqual(runner.outcome(events), expected)

    def test_stale_promotion_never_retries_another_ready_job(self):
        job = self.ready_job()
        self.snapshot["ready"].append(dict(job, id="JOB-ffffffffffffffff"))
        with patch.object(implementation, "run") as implement, patch.object(review, "run") as audit, \
                patch.object(backlog, "reviewed") as reviewed:
            self.cycle(preview=True)
            implement.side_effect = RuntimeError("preview base changed")
            with self.assertRaisesRegex(RuntimeError, "preview base changed"):
                runner.cycle(self.root, self.logs, False, self.log, promote=True)
            self.assertEqual([c.args[3] for c in implement.call_args_list], [job, job])
            self.assertEqual([c.args[6:] for c in implement.call_args_list],
                             [(True, False), (False, True)])
            audit.assert_not_called()
            reviewed.assert_not_called()
        self.worker.apply_response.assert_not_called()
        self.model.assert_not_called()
        self.unchanged()

    @staticmethod
    def stage_fixture(work, plan, log, timestamp=None):
        (work / plan["path"]).write_text("Fixed by deterministic fixture.\n")
        runner.git(work, "add", "--", plan["path"])
        return runner.git(work, "write-tree")

    def test_recipe_failure_or_critic_veto_holds_only_the_selected_repair(self):
        job = self.ready_job()
        for failure in (ValueError("recipe mismatch"), quality.Revise("defect"), quality.Defer("dependency")):
            preparing = type(failure) is ValueError
            with self.subTest(failure=type(failure)), \
                    patch.object(implementation, "prepare_change",
                                 side_effect=failure if preparing else self.stage_fixture), \
                    patch.object(implementation, "judge", side_effect=failure) as judge, \
                    patch.object(backlog, "hold") as hold, patch.object(backlog, "delivered") as done, \
                    patch.object(runner, "ship") as ship:
                with self.assertRaisesRegex(RuntimeError, "held"):
                    self.cycle()
                self.assertEqual(judge.call_count, 0 if preparing else 1)
                hold.assert_called_once_with(self.logs, job)
                done.assert_not_called()
                ship.assert_not_called()
                self.assertFalse((self.logs / "quarantine.json").exists())
                self.worker.apply_response.assert_not_called()
                self.unchanged()

    def test_malformed_change_verdict_holds_live_job_only_after_retry_exhaustion(self):
        job = self.ready_job()
        self.snapshot["ready"].append(dict(job, id="JOB-ffffffffffffffff"))
        self.model.return_value = '{"decision":"ACCEPT","edits":["replace queue"]}'
        with patch.object(implementation, "prepare_change", side_effect=self.stage_fixture) as prepare, \
                patch.object(change_critic, "review_prompt", return_value="review fixture"), \
                patch.object(change_critic, "review_id", return_value="fixture"), \
                patch.object(backlog, "hold") as hold, patch.object(backlog, "delivered") as done, \
                patch.object(runner, "ship") as ship:
            with redirect_stdout(StringIO()), self.assertRaises(RuntimeError):
                self.cycle(preview=True)
            self.assertEqual(self.model.call_count, 3)
            hold.assert_not_called()
            self.assertFalse((self.logs / preview_store.FILENAME).exists())
            self.unchanged()
            prepare.reset_mock()
            self.model.reset_mock()
            with self.assertRaisesRegex(RuntimeError, "invalid critic response; retry budget exhausted"):
                self.cycle()
            prepare.assert_called_once()
            self.assertEqual(prepare.call_args.args[1], job)
            self.assertEqual(self.model.call_count, 3)
            hold.assert_called_once_with(self.logs, job)
            self.log.assert_any_call("implementation_held", task=job["id"], stage="critic_format",
                                     reason="invalid critic response; retry budget exhausted")
            done.assert_not_called()
            ship.assert_not_called()
        self.worker.apply_response.assert_not_called()
        self.assertFalse((self.logs / preview_store.FILENAME).exists())
        self.unchanged()

    def test_decision_during_review_removes_delivery_authority(self):
        job = self.ready_job()
        veto = dict(self.snapshot, ready=[], held=[job])
        self.scan.side_effect = [self.snapshot, veto]
        with patch.object(implementation, "prepare_change", side_effect=self.stage_fixture), \
                patch.object(implementation, "judge", return_value="approved fixture") as judge, \
                patch.object(runner, "ship") as ship, patch.object(backlog, "delivered") as done:
            with self.assertRaisesRegex(RuntimeError, "no longer eligible"):
                self.cycle()
            judge.assert_called_once()
            self.assertEqual(self.scan.call_count, 2)
            ship.assert_not_called()
            done.assert_not_called()
        self.unchanged()

    def test_unusable_critic_reply_holds_the_job_but_outage_does_not(self):
        job = self.ready_job()
        for error, held in ((inference.BadReply("no text"), True), (inference.ToolCall("tool"), True),
                            (inference.Truncated("length"), True), (inference.Unreadable("stream"), False),
                            (runner.CommandFailed("provider"), False)):
            with self.subTest(type(error).__name__), \
                    patch.object(implementation, "prepare_change", side_effect=self.stage_fixture), \
                    patch.object(implementation, "judge", side_effect=error), \
                    patch.object(backlog, "hold") as hold, patch.object(runner, "ship") as ship:
                with self.assertRaises(type(error)):
                    self.cycle()
                self.assertEqual(hold.call_args_list, [((self.logs, job),)] if held else [])
                ship.assert_not_called()
        self.unchanged()

    def test_infrastructure_failure_never_counts_as_delivery_or_veto(self):
        self.ready_job()
        with patch.object(implementation, "prepare_change", side_effect=self.stage_fixture), \
                patch.object(implementation, "judge") as judge, patch.object(runner, "ship") as ship, \
                patch.object(backlog, "hold") as hold, patch.object(backlog, "delivered") as done:
            judge.side_effect = TimeoutError("timeout")
            with self.assertRaises(TimeoutError):
                self.cycle()
            ship.assert_not_called()
            judge.side_effect = None
            judge.return_value = "approved fixture"
            ship.side_effect = runner.CommandFailed("delivery failed")
            with self.assertRaisesRegex(runner.CommandFailed, "delivery failed"):
                self.cycle()
            ship.assert_called_once()
            hold.assert_not_called()
            done.assert_not_called()
        self.unchanged()

    def test_retry_then_ship(self):
        self.model.side_effect = ["bad", "ok", "pass"]
        self.cycle()
        self.scan.assert_not_called()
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
        self.validate.side_effect = [quality.Revise("missing evidence"), None]
        self.cycle()
        self.worker.build_prompt.assert_called_once()
        self.repair.assert_called_once_with("test", "first", "missing evidence")
        self.assertEqual([c.args[0] for c in self.model.call_args_list], [
            "test", "judge test first", "targeted repair", "judge test second"])
        task = self.worker.select_task.return_value
        self.assertEqual(self.judge.call_args_list, [
            call("test", "first", task), call("test", "second", task)])
        self.assertEqual(self.validate.call_args_list, [
            call("revise", "first", task), call("pass", "second", task)])
        self.assertEqual("second", (self.root / "card").read_text())
        self.assertEqual(self.base, self.git("rev-parse", "HEAD^"))

    def test_repeated_revisions_quarantine_after_two_rewrites(self):
        self.validate.side_effect = quality.Revise("not approved")
        with self.assertRaisesRegex(RuntimeError, "quarantined"):
            self.cycle()
        self.assertEqual(self.model.call_count, 6)
        self.assertEqual(self.repair.call_count, 2)
        self.assertEqual(self.validate.call_count, 3)
        self.assertIn("MRC-NET-003", json.loads((self.logs / "quarantine.json").read_text()))
        self.unchanged()

    def test_invalid_author_exhausts_two_format_repairs(self):
        self.model.return_value = "malformed"
        with self.assertRaisesRegex(RuntimeError, "quarantined"):
            self.cycle()
        self.assertEqual(self.model.call_count, 3)
        self.assertEqual(self.worker.apply_response.call_count, 3)
        self.assertEqual(self.repair.call_count, 2)
        self.validate.assert_not_called()
        self.assertIn("MRC-NET-003", json.loads((self.logs / "quarantine.json").read_text()))
        self.unchanged()

    def test_schema_recovery_does_not_consume_substantive_revisions(self):
        self.model.side_effect = ["schema", "bad", "malformed", "bad", "ok", "pass"]
        self.cycle()
        events = [c.args[0] for c in self.log.call_args_list]
        self.assertEqual(events.count("format_retry"), 2)
        self.assertEqual(events.count("revision_requested"), 2)
        self.assertEqual(self.model.call_count, 6)
        self.assertEqual(self.git("rev-parse", "HEAD^"), self.base)

    def test_invalid_local_json_is_not_an_author_failure(self):
        self.worker.apply_response.side_effect = json.JSONDecodeError("bad queue", "", 0)
        with self.assertRaises(json.JSONDecodeError):
            self.cycle()
        self.repair.assert_not_called()
        self.assertFalse((self.logs / "quarantine.json").exists())
        self.unchanged()

    def test_format_retries_shared_across_author_length_and_critic(self):
        self.model.side_effect = ["malformed", "first", inference.Truncated("cut", "served-test"),
                                  "invalid verdict"]
        self.validate.side_effect = ValueError("invalid verdict")
        with self.assertRaisesRegex(RuntimeError, "invalid critic response"):
            self.cycle()
        self.assertEqual(self.model.call_count, 4)
        self.repair.assert_called_once()
        self.validate.assert_called_once()
        self.assertFalse((self.logs / "quarantine.json").exists())
        self.unchanged()

    def test_malformed_critic_retries_same_candidate(self):
        self.model.side_effect = ["first", "invalid", "still invalid", "pass"]
        self.validate.side_effect = [ValueError("format"), ValueError("format"), None]
        self.cycle()
        self.assertEqual([c.args[:2] for c in self.validate.call_args_list], [
            ("invalid", "first"), ("still invalid", "first"), ("pass", "first")])
        self.worker.apply_response.assert_called_once()
        self.judge.assert_called_once_with("test", "first", self.worker.select_task.return_value)
        self.repair.assert_not_called()
        self.assertEqual("first", (self.root / "card").read_text())

    def test_malformed_critic_exhaustion_does_not_quarantine(self):
        self.validate.side_effect = ValueError("invalid verdict")
        with self.assertRaises(RuntimeError):
            self.cycle()
        self.assertEqual(self.model.call_count, 4)
        self.assertEqual(self.validate.call_count, 3)
        self.worker.apply_response.assert_called_once()
        self.repair.assert_not_called()
        self.assertFalse((self.logs / "quarantine.json").exists())
        self.unchanged()

    def test_truncation_retries_expanded_with_same_model_then_stops(self):
        for stage in ("author", "critic"):
            with self.subTest(stage=stage):
                self.model.reset_mock()
                failure = inference.Truncated("cut short", "served-test")
                prefix = ["first"] if stage == "critic" else []
                self.model.side_effect = prefix + [failure] * 3
                with self.assertRaises(RuntimeError):
                    self.cycle()
                calls = self.model.call_args_list[len(prefix):]
                self.assertEqual(len(calls), 3)
                self.assertFalse(calls[0].kwargs.get("expanded", False))
                for retry in calls[1:]:
                    self.assertTrue(retry.kwargs["expanded"])
                    self.assertEqual(retry.kwargs["expected_model"], "served-test")
                self.repair.assert_not_called()
                self.assertFalse((self.logs / "quarantine.json").exists())
                self.unchanged()

    def test_truncation_can_recover_without_author_rewrite(self):
        self.model.side_effect = ["first", inference.Truncated("cut", "served-test"), "pass"]
        self.cycle()
        self.worker.apply_response.assert_called_once()
        self.validate.assert_called_once_with("pass", "first", self.worker.select_task.return_value)
        self.repair.assert_not_called()
        self.assertEqual("first", (self.root / "card").read_text())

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
        self.model.side_effect = ["first", "private verdict", "bad", "bad"]
        self.validate.side_effect = quality.Revise("C1 FAIL: " + "x" * 500 + " Fix: cite the scope.\x1b")
        output = StringIO()
        with redirect_stdout(output), self.assertRaisesRegex(RuntimeError, "preview not approved"):
            self.cycle(preview=True)
        self.assertIn("NOT APPROVED", output.getvalue())
        self.assertIn("+first", output.getvalue())
        self.assertNotIn("private verdict", output.getvalue())
        self.assertNotIn("Fix: cite the scope.", output.getvalue())
        self.assertNotIn("\x1b", output.getvalue())
        self.assertNotIn("x" * 201, output.getvalue())
        self.assertFalse((self.logs / "quarantine.json").exists())
        self.assertFalse((self.logs / "review-state.json").exists())
        self.assertFalse((self.logs / preview_store.FILENAME).exists())
        self.unchanged()

    def test_promote_replays_approved_tree_without_new_inference(self):
        self.model.side_effect = ["first", "pass"]
        with redirect_stdout(StringIO()):
            self.cycle(preview=True)
        self.unchanged()
        path = self.logs / preview_store.FILENAME
        approved = json.loads(path.read_text())
        self.assertEqual(approved["base"], self.base)
        self.model.reset_mock()
        self.model.side_effect = AssertionError("promotion must not invoke inference")
        self.validate.reset_mock()
        runner.cycle(self.root, self.logs, False, self.log, promote=True)
        self.model.assert_not_called()
        self.validate.assert_called_once_with("pass", "first", self.worker.select_task.return_value)
        self.assertEqual(self.git("rev-parse", "HEAD^{tree}"), approved["tree"])
        self.assertEqual(self.git("rev-parse", "HEAD^"), self.base)
        self.assertEqual(runner.clean(self.root), runner.remote_head(self.root))
        self.assertFalse(path.exists())

    def test_promotion_blocks_invalidated_review_without_inference(self):
        self.model.side_effect = ["first", "pass"]
        with redirect_stdout(StringIO()):
            self.cycle(preview=True)
        self.model.reset_mock()
        self.model.side_effect = AssertionError("must not regenerate a rejected preview")
        self.validate.reset_mock()
        self.validate.side_effect = ValueError("candidate binding mismatch")
        with self.assertRaisesRegex(RuntimeError, "review no longer passes"):
            runner.cycle(self.root, self.logs, False, self.log, promote=True)
        self.validate.assert_called_once_with("pass", "first", self.worker.select_task.return_value)
        self.model.assert_not_called()
        self.assertFalse((self.logs / "quarantine.json").exists())
        self.unchanged()

    def test_quality_report_is_read_only_even_without_logs(self):
        logs = self.logs / "absent"
        output = StringIO()
        with patch.object(runner, "ROOT", self.root), patch.object(runner, "cycle") as cycle, \
                patch.dict(os.environ, JSIG_LOG_DIR=str(logs)), \
                patch.object(sys, "argv", ["runner", "--quality-report"]), \
                patch.object(runner, "lock", side_effect=AssertionError("report acquired lock")), \
                patch.object(reporting, "render", return_value="Résumé: draft") as render, \
                redirect_stdout(output):
            self.assertEqual(runner.main(), 0)
            render.assert_called_once_with(self.root, logs)
            self.assertEqual(output.getvalue().strip(), "Résumé: draft")
            cycle.assert_not_called()
        self.assertFalse(logs.exists())
        self.model.assert_not_called()
        self.unchanged()

    def test_invalid_quality_report_does_not_fall_through_to_work(self):
        output, errors = StringIO(), StringIO()
        with patch.object(runner, "ROOT", self.root), patch.object(runner, "cycle") as cycle, \
                patch.dict(os.environ, JSIG_LOG_DIR=str(self.logs)), \
                patch.object(sys, "argv", ["runner", "--quality-report"]), \
                patch.object(reporting, "render", side_effect=ValueError("invalid state")), \
                redirect_stdout(output), redirect_stderr(errors):
            self.assertNotEqual(runner.main(), 0)
            cycle.assert_not_called()
        self.assertEqual(output.getvalue(), "")
        self.assertTrue(errors.getvalue().strip())
        self.assertEqual(list(self.logs.iterdir()), [])
        self.model.assert_not_called()
        self.unchanged()

    def test_quality_report_rejects_logs_in_checkout_before_render(self):
        errors = StringIO()
        with patch.object(runner, "ROOT", self.root), patch.object(runner, "cycle") as cycle, \
                patch.dict(os.environ, JSIG_LOG_DIR=str(self.root / "logs")), \
                patch.object(sys, "argv", ["runner", "--quality-report"]), \
                patch.object(reporting, "render") as render, redirect_stderr(errors):
            self.assertNotEqual(runner.main(), 0)
            render.assert_not_called()
            cycle.assert_not_called()
        self.assertIn("outside checkout", errors.getvalue())
        self.assertFalse((self.root / "logs").exists())
        self.model.assert_not_called()
        self.unchanged()

    def test_admin_modes_standalone_no_work_or_model(self):
        task = "MRC-NET-003"
        state = self.logs / "quarantine.json"
        state.write_text(json.dumps({task: {"base": self.base, "time": runner.now(),
                                            "reason": "missing source"}}))
        with patch.object(runner, "ROOT", self.root), patch.object(runner, "cycle") as cycle, \
                patch.dict(os.environ, JSIG_LOG_DIR=str(self.logs)):
            for args in (["--list-quarantine"], ["--stats"], ["--release-quarantine", task]):
                output = StringIO()
                with patch.object(sys, "argv", ["runner", *args]), redirect_stdout(output):
                    self.assertEqual(runner.main(), 0)
                self.assertTrue(output.getvalue().strip())
                if args[0] == "--list-quarantine":
                    self.assertIn(task, output.getvalue())
            self.assertEqual(json.loads(state.read_text()), {})
            for args in (["--promote-preview", "--preview"], ["--stats", "--dry-run"],
                         ["--release-hold"], ["--release-hold", "JOB-0123456789abcdef", "--dry-run"],
                         ["--release-hold", "JOB-0123456789abcdef", "--backlog"],
                         ["--release-hold", "JOB-0123456789abcdef", "--promote-preview"],
                         ["--backlog", "--dry-run"], ["--backlog", "--review-only"],
                         ["--backlog", "--preview"], ["--backlog", "--promote-preview"],
                         ["--backlog", "--release-quarantine", task], ["--backlog", "--stats"],
                         ["--backlog", "--quality-report"], ["--backl"],
                         ["--quality-report", "--dry-run"], ["--quality-report", "--review-only"],
                         ["--quality-report", "--stats"], ["--quality-report", "--promote-preview"],
                         ["--quality-report", "--release-quarantine", task], ["--quality-rep"],
                         ["--promote"], ["--release", task],
                         ["--list-quarantine", "--release-quarantine", task]):
                with patch.object(sys, "argv", ["runner", *args]), redirect_stderr(StringIO()), \
                        self.assertRaises(SystemExit) as error:
                    runner.main()
                self.assertEqual(error.exception.code, 2)
            cycle.assert_not_called()
        self.model.assert_not_called()
        self.unchanged()

    def test_changed_card_selection_cannot_repurpose_preview(self):
        self.model.side_effect = ["first", "pass"]
        with redirect_stdout(StringIO()):
            self.cycle(preview=True)
        self.worker.select_task.return_value = {"id": "MRC-NET-004"}
        self.model.reset_mock()
        self.worker.apply_response.reset_mock()
        with self.assertRaises(RuntimeError):
            runner.cycle(self.root, self.logs, False, self.log, promote=True)
        self.worker.apply_response.assert_not_called()
        self.model.assert_not_called()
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
        self.model.side_effect = ["broken", "extra", "extra"]
        with self.assertRaisesRegex(RuntimeError, "quarantined"):
            self.cycle()
        self.unchanged()
        state = json.loads((self.logs / "quarantine.json").read_text())
        self.assertIn("unexpected changes", state["MRC-NET-003"]["reason"])
        self.worker.select_task.return_value = None
        self.model.side_effect = ['{"findings":[]}']
        self.cycle()
        self.worker.select_task.assert_called_with(self.root, {"MRC-NET-003"})
        self.assertEqual(4, self.model.call_count)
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
        # This fixture has gate scripts and a planning README, but no reports
        # or cards. Each completed pair must advance one eligible track.
        reviews = ("execution-plan/tools/card_registry.py", "README.md")
        for pair, expected in enumerate(reviews, 1):
            tasks.append({"status": "done"})
            self.cycle(dry=True)
            self.assertEqual(self.log.call_args.kwargs["task"], "MRC-NET-003")
            tasks.append({"status": "done"})
            self.cycle(dry=True)
            self.assertEqual(self.log.call_args.kwargs["review"], expected)
            self.cycle()
            self.assertEqual(self.model.call_count, pair)
            self.cycle(dry=True)
            self.assertEqual(self.log.call_args.kwargs["task"], "MRC-NET-003")
        self.scan.assert_not_called()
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
    def test_prompt_limit_uses_utf8_bytes_before_model_call(self):
        budget = runner.Budget()
        exact = "é" * (runner.MAX_PROMPT_BYTES // 2)
        self.assertEqual(len(exact.encode("utf-8")), 65536)
        with patch.object(runner, "model", return_value="ok") as invoke:
            with self.assertRaisesRegex(RuntimeError, "prompt exceeds byte budget"):
                budget.ask(exact + "a", Path("logs"), Mock())
            invoke.assert_not_called()
            self.assertEqual(budget.ask(exact, Path("logs"), Mock()), "ok")
            invoke.assert_called_once()

    def test_model_forwards_execution_hooks_and_limits(self):
        logs, log = Path("logs"), Mock()
        with patch.object(inference, "model", return_value="answer") as invoke:
            self.assertEqual(runner.model("text", logs, log), "answer")
            invoke.assert_called_once_with("text", logs, log, runner.command, runner.require,
                                           timeout=600, expanded=False, expected_model=None)
            runner.model("retry", logs, log, timeout=19, expanded=True, expected_model="served-test")
            invoke.assert_called_with("retry", logs, log, runner.command, runner.require,
                                      timeout=19, expanded=True, expected_model="served-test")

    def test_budget_stops_before_excess_call_or_elapsed_deadline(self):
        with patch.object(runner, "model", return_value="ok") as invoke, \
                patch.object(runner.time, "monotonic", return_value=0) as clock:
            budget = runner.Budget()
            for _ in range(runner.MAX_CALLS):
                budget.ask("prompt", Path("logs"), Mock())
            with self.assertRaisesRegex(RuntimeError, "call budget"):
                budget.ask("prompt", Path("logs"), Mock())
            budget = runner.Budget()
            clock.return_value = runner.MAX_SECONDS - 15
            budget.ask("prompt", Path("logs"), Mock())
            self.assertEqual(invoke.call_args.kwargs["timeout"], 15)
            clock.return_value = runner.MAX_SECONDS
            with self.assertRaises(TimeoutError):
                budget.ask("prompt", Path("logs"), Mock())
            self.assertEqual(invoke.call_count, runner.MAX_CALLS + 1)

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
