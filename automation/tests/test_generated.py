"""Generated-task guards, queue derivation and isolated delivery."""
import json
from pathlib import Path
import subprocess
import sys
import tempfile
import unittest
from unittest.mock import Mock, patch

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))
import generated
import orchestrator as runner
import quality
import review

LINE = 'def render():\n    return "old"\n'
VERDICT = dict(resolves_issue=True, preserves_behavior=True,
               stays_in_scope=True, invents_nothing=True)


class TestGuards(unittest.TestCase):
    def test_allowed_and_protected_paths(self):
        for path in ("automation/reporting.py", "automation/tests/test_quality.py",
                     "execution-plan/mrc-cards/scripts/MRC-OPS-002.ps1",
                     "execution-plan/mrc-cards/scripts/README.md",
                     "execution-plan/tools/build_mrc_cards.py", "automation/README.md"):
            with self.subTest(path=path):
                self.assertTrue(generated.allowed_path(path))
        for path in ("automation/orchestrator.py", "automation/generated.py",
                     "automation/tests/test_generated.py", "AGENTS.md", "AUTONOMY-BRIEF.md",
                     "reference/JSIG/README.md", "playbooks/roles/ISSM.md",
                     "execution-plan/mrc-cards/network-infra/MRC-NET-004.md",
                     "execution-plan/tools/check_links.py", "execution-plan/tools/card_registry.py",
                     "../README.md", "execution-plan/mrc-cards/scripts/verify_scripts.ps1"):
            with self.subTest(path=path):
                self.assertFalse(generated.allowed_path(path))

    def test_parse_author_and_apply_edits(self):
        self.assertEqual(generated.parse_author(json.dumps({"edits": [
            {"old": "old", "new": "new"}]})), [{"old": "old", "new": "new"}])
        for reply in (json.dumps({"edits": None}), json.dumps({"edits": []}),
                      json.dumps({"edits": [{"old": "a", "new": "a"}]}),
                      json.dumps({"edits": [{"old": "a", "new": "b", "extra": 1}]}),
                      json.dumps({"edits": [{"old": "a", "new": "b"}] * 5})):
            with self.subTest(reply=reply), self.assertRaises(ValueError):
                generated.parse_author(reply)
        after = generated.apply_edits(LINE, [{"old": 'return "old"', "new": 'return "new"'}],
                                      "automation/reporting.py")
        self.assertEqual(after.count("new"), 1)
        with self.assertRaises(ValueError):
            generated.apply_edits(LINE, [{"old": 'return "old"', "new": "return ("}],
                                  "automation/reporting.py")
        with self.assertRaises(ValueError):
            generated.apply_edits('def test_x():\n    assert True\n',
                                  [{"old": "assert True", "new": "pass"}],
                                  "automation/tests/test_quality.py")
        line = "- The ISSM must review failed jobs and see [the guide](guide.md)."
        fixed = "- The ISSM must review failed jobs. See [the guide](guide.md)."
        self.assertEqual(generated.apply_edits(line, [{"old": line, "new": fixed}],
                                               "README.md"), fixed)
        for bad in (fixed + " Retain for 90 days.",
                    fixed.replace("must", "may"),
                    fixed.replace("guide.md", "other.md")):
            with self.subTest(bad=bad), self.assertRaises(ValueError):
                generated.apply_edits(line, [{"old": line, "new": bad}], "README.md")

    def test_verdict_and_turn_helpers(self):
        self.assertIsNone(generated.check_verdict(json.dumps(dict(VERDICT, review_id="abc")), "abc"))
        with self.assertRaises(quality.Revise):
            generated.check_verdict(json.dumps(dict(VERDICT, review_id="abc",
                                                     stays_in_scope=False)), "abc")
        with self.assertRaises(ValueError):
            generated.check_verdict(json.dumps(dict(VERDICT, review_id="other")), "abc")
        with self.assertRaises(ValueError):
            generated.check_verdict(json.dumps(dict(VERDICT, review_id="abc",
                                                     stays_in_scope=1)), "abc")
        with tempfile.TemporaryDirectory() as temp:
            logs = Path(temp)
            self.assertTrue(generated.my_turn(logs))
            review.save(logs / generated.STATE,
                        {"done": {}, "held": {}, "last_turn": "generated"})
            self.assertFalse(generated.my_turn(logs))
            generated.yield_turn(logs)
            self.assertTrue(generated.my_turn(logs))


class TestSelection(unittest.TestCase):
    def setUp(self):
        tmp = tempfile.TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        parent = Path(tmp.name).resolve()
        self.root, self.logs = parent / "repo", parent / "logs"
        self.root.mkdir()
        self.logs.mkdir()
        self.git("init", "-q", "-b", runner.BRANCH)
        self.git("config", "user.email", "t@example.com")
        self.git("config", "user.name", "t")
        self.git("config", "core.autocrlf", "false")
        target = self.root / "automation/reporting.py"
        target.parent.mkdir(parents=True)
        target.write_text("# module\n" + LINE, encoding="utf-8")
        (self.root / "AGENTS.md").write_text("# Policy\nPolicy line.\n", encoding="utf-8")
        self.git("add", ".")
        self.git("commit", "-qm", "base")
        self.base = self.git("rev-parse", "HEAD")
        self.item = dict(path="automation/reporting.py",
                         evidence_id=review.evidence_id('    return "old"'),
                         quote='return "old"', issue="Return stale value.",
                         next_step="Return the current value.", acceptance_criteria="New value.",
                         confidence="high", priority="high", needs_human_decision=False)

    def git(self, *args):
        return subprocess.run(["git", *args], cwd=self.root, check=True,
                              capture_output=True, text=True).stdout.strip()

    def save(self, item):
        review.save(self.logs / "review-state.json",
                    {"cycle": 1, "next": "", "projects": {}, "findings": {"p": {"x:1": item}},
                     "missed": {}, "pairs": 0})

    def test_select_skips_protected_human_held_and_done(self):
        cases = (
            (dict(path="AGENTS.md", evidence_id=review.evidence_id("Policy line."),
                  quote="Policy line."), False),
            (dict(needs_human_decision=True), False),
            (dict(confidence="low"), False),
            ({}, True),
        )
        for change, found in cases:
            with self.subTest(change=change):
                (self.logs / generated.STATE).unlink(missing_ok=True)
                self.save(dict(self.item, **change))
                jobs = generated.candidates(self.root, self.logs, self.base)
                self.assertEqual(bool(jobs), found)
        self.save(self.item)
        job = generated.select(self.root, self.logs, self.base)
        self.assertTrue(job["id"].startswith("GEN-"))
        review.save(self.logs / generated.STATE,
                    {"done": {job["id"]: job["path"]}, "held": {}, "last_turn": ""})
        self.assertIsNone(generated.select(self.root, self.logs, self.base))
        review.save(self.logs / generated.STATE,
                    {"done": {}, "held": {job["id"]: job["path"]}, "last_turn": ""})
        self.assertIsNone(generated.select(self.root, self.logs, self.base))
        review.save(self.logs / generated.STATE,
                    {"done": {}, "held": {}, "last_turn": ""})
        review.save(self.logs / "review-state.json",
                    {"cycle": 1, "next": "", "projects": {}, "findings": {},
                     "missed": {}, "pairs": 0, "decision_overflow": ["*"]})
        self.assertIsNone(generated.select(self.root, self.logs, self.base))

    def test_task_checks_run_named_suites_and_powershell_parser(self):
        work, base, log = self.root, self.base, Mock()
        with patch.object(generated, "_has_blob", return_value=True), \
                patch.object(runner, "command", return_value="") as command:
            generated.run_checks(work, "automation/reporting.py", base, "GEN-1", log)
            self.assertIn("test_reporting.py", command.call_args.args)
            generated.run_checks(work, "execution-plan/tools/build_mrc_cards.py", base, "GEN-2", log)
            self.assertIn("test_tooling.py", [call.args[-1] for call in command.call_args_list])
        with patch.object(generated, "_parse_powershell") as parse:
            generated.run_checks(work, "execution-plan/mrc-cards/scripts/MRC-OPS-002.ps1",
                                 base, "GEN-3", log)
            parse.assert_called_once()
        with patch.object(generated, "_parse_powershell",
                          side_effect=runner.CommandFailed("bad")):
            with self.assertRaises(ValueError):
                generated.run_checks(work, "execution-plan/mrc-cards/scripts/MRC-OPS-002.ps1",
                                     base, "GEN-4", log)


class TestDelivery(unittest.TestCase):
    def setUp(self):
        tmp = tempfile.TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        parent = Path(tmp.name).resolve()
        self.root, self.logs = parent / "repo", parent / "logs"
        self.root.mkdir()
        self.logs.mkdir()
        self.git("init", "-q", "-b", runner.BRANCH)
        self.git("config", "user.email", "t@example.com")
        self.git("config", "user.name", "t")
        self.git("config", "core.autocrlf", "true")
        target = self.root / "automation/reporting.py"
        target.parent.mkdir(parents=True)
        target.write_text("# module\n" + LINE, encoding="utf-8")
        (self.root / runner.RUNLOG).write_text("# Log\n\n---\n", encoding="utf-8")
        self.git("add", ".")
        self.git("commit", "-qm", "base")
        self.base = self.git("rev-parse", "HEAD")
        item = dict(path="automation/reporting.py",
                    evidence_id=review.evidence_id('    return "old"'),
                    quote='return "old"', issue="Return stale value.",
                    next_step="Return the current value.", acceptance_criteria="New value.",
                    confidence="high", priority="high", needs_human_decision=False)
        review.save(self.logs / "review-state.json",
                    {"cycle": 1, "next": "", "projects": {}, "findings": {"p": {"x:1": item}},
                     "missed": {}, "pairs": 0})
        self.job = generated.select(self.root, self.logs, self.base)
        self.log = Mock()
        self.budget = runner.Budget()
        self.shipped = None

    def git(self, *args):
        return subprocess.run(["git", *args], cwd=self.root, check=True,
                              capture_output=True, text=True).stdout.strip()

    def answer(self, edits, **verdict):
        def ask(prompt, logs, log):
            if prompt.startswith("Independent critic"):
                token = prompt.split('"review_id":"')[1][:16]
                return json.dumps(dict(VERDICT, review_id=token, **verdict))
            return json.dumps({"edits": edits})
        self.budget.ask = ask

    def ship(self, root, work, base, tree, task, log, subject=None):
        self.shipped = (root, work, base, tree, task, subject,
                        runner.command(work, "git", "cat-file", "blob",
                                       f"{tree}:automation/reporting.py", binary=True),
                        runner.command(work, "git", "cat-file", "blob",
                                       f"{tree}:{runner.RUNLOG}", binary=True))

    def run_job(self):
        with patch.object(runner, "gates") as gates, \
                patch.object(runner, "ship", side_effect=self.ship) as ship:
            generated.run(self.root, self.logs, self.base, self.job, self.log, self.budget)
        return gates, ship

    def test_accepted_patch_ships_once_and_records_done(self):
        self.answer([{"old": 'return "old"', "new": 'return "new"'}])
        gates, ship = self.run_job()
        ship.assert_called_once()
        self.assertIn(b'return "new"', self.shipped[6])
        self.assertIn(self.job["id"].encode(), self.shipped[7])
        self.assertIn("generated improvement", self.shipped[7].decode())
        self.assertIsNone(generated.select(self.root, self.logs, self.base))
        self.assertFalse(generated.my_turn(self.logs))
        self.assertEqual(self.git("status", "--porcelain"), "")
        self.assertEqual(len(self.git("worktree", "list").splitlines()), 1)
        self.log.assert_any_call("judge_pass", task=self.job["id"], tree=self.shipped[3])

    def test_critic_rejection_revises_then_holds_without_ship(self):
        calls = []
        def ask(prompt, logs, log):
            if prompt.startswith("Independent critic"):
                calls.append("critic")
                token = prompt.split('"review_id":"')[1][:16]
                return json.dumps(dict(VERDICT, review_id=token, stays_in_scope=False))
            calls.append("author")
            return json.dumps({"edits": [{"old": 'return "old"', "new": 'return "new"'}]})
        self.budget.ask = ask
        with patch.object(runner, "gates"), patch.object(runner, "ship") as ship:
            with self.assertRaisesRegex(RuntimeError, "held for review"):
                generated.run(self.root, self.logs, self.base, self.job, self.log, self.budget)
        ship.assert_not_called()
        self.assertEqual(calls.count("author"), 3)
        self.assertIsNone(generated.select(self.root, self.logs, self.base))
        state = generated._state(self.logs)
        self.assertIn(self.job["id"], state["held"])
        self.assertEqual(self.git("status", "--porcelain"), "")
        self.assertEqual(len(self.git("worktree", "list").splitlines()), 1)

    def test_invalid_author_reply_is_held_after_retries(self):
        self.answer(None)
        with patch.object(runner, "gates"), patch.object(runner, "ship") as ship:
            with self.assertRaisesRegex(RuntimeError, "held for review"):
                generated.run(self.root, self.logs, self.base, self.job, self.log, self.budget)
        ship.assert_not_called()
        self.assertIn(self.job["id"], generated._state(self.logs)["held"])
        self.assertIsNone(generated.select(self.root, self.logs, self.base))

    def test_checks_failure_is_held_after_revisions(self):
        self.answer([{"old": 'return "old"', "new": 'return "new"'}])
        with patch.object(runner, "gates"), \
                patch.object(generated, "stage_change", side_effect=ValueError("checks failed")), \
                patch.object(runner, "ship") as ship:
            with self.assertRaisesRegex(RuntimeError, "held for review"):
                generated.run(self.root, self.logs, self.base, self.job, self.log, self.budget)
        ship.assert_not_called()
        self.assertIn(self.job["id"], generated._state(self.logs)["held"])
        self.assertIsNone(generated.select(self.root, self.logs, self.base))
