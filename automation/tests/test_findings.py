"""Finding fixes: a real temporary Git repository, scripted model, no network."""
import json
from pathlib import Path
import subprocess
import sys
import tempfile
import unittest
from unittest.mock import Mock, patch

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))
import backlog
import findings
import orchestrator as runner
import review

LINE = "- The ISSM must review failed jobs and record follow up see [the guide](guide.md)."
FIXED = "- The ISSM must review failed jobs and record follow up. See [the guide](guide.md)."
VERDICT = dict(resolves_issue=True, preserves_meaning=True, invents_nothing=True, well_punctuated=True)


class TestGuards(unittest.TestCase):
    def test_punctuation_fix_passes(self):
        findings.check_replacement(LINE, FIXED)

    def test_invented_or_weakened_content_is_rejected(self):
        for new in (None, "", LINE, FIXED.replace("must", "should"), FIXED.replace("ISSM", "ISSO"),
                    FIXED + " Retain for 90 days.", FIXED.replace("guide.md", "other.md"),
                    FIXED.replace("- ", ""), FIXED + " See https://example.com/x", "- # Heading",
                    FIXED + " <br>", FIXED + " Only when asked.", FIXED + "\n| a | b |",
                    FIXED + "\n\n- extra"):
            with self.subTest(new=new), self.assertRaises(ValueError):
                findings.check_replacement(LINE, new)

    def test_table_shape_and_markup_inside_old_line(self):
        with self.assertRaises(ValueError):
            findings.check_replacement("| a result | b result |", "| a result, b result |")
        with self.assertRaises(ValueError):
            findings.check_replacement("Use <ID> here", "# Use <ID> here")


class TestDelivery(unittest.TestCase):
    def setUp(self):
        tmp = tempfile.TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        base = Path(tmp.name).resolve()
        self.root, self.logs = base / "repo", base / "logs"
        self.root.mkdir()
        self.logs.mkdir()
        self.git("init", "-q", "-b", runner.BRANCH)
        self.git("config", "user.email", "t@example.com")
        self.git("config", "user.name", "t")
        self.git("config", "core.autocrlf", "false")
        (self.root / "README.md").write_text("# Title\n\n" + LINE + "\n", encoding="utf-8")
        (self.root / runner.RUNLOG).write_text("# Log\n\n---\n", encoding="utf-8")
        self.git("add", ".")
        self.git("commit", "-qm", "base")
        self.base = self.git("rev-parse", "HEAD")
        self.item = dict(path="README.md", evidence_id=review.evidence_id(LINE), quote="record follow up see",
                         issue="Run-together sentences.", next_step="Punctuate.", confidence="high",
                         priority="medium", needs_human_decision=False, acceptance_criteria="Two sentences.")
        self.save()
        self.log = Mock()
        self.budget = runner.Budget()

    def git(self, *args):
        return subprocess.run(["git", *args], cwd=self.root, check=True, capture_output=True,
                              text=True).stdout.strip()

    def save(self, *extra):
        rows = {f"README.md:{n}": item for n, item in enumerate((self.item, *extra), 3)}
        review.save(self.logs / "review-state.json",
                    {"cycle": 1, "next": "", "projects": {}, "findings": {"p": rows},
                     "missed": {}, "pairs": 0})

    def answer(self, replacement, **verdict):
        def ask(prompt, logs, log):
            if prompt.startswith("Independent critic"):
                token = prompt.split('"review_id":"')[1][:16]
                return json.dumps(dict(VERDICT, review_id=token, **verdict))
            return json.dumps({"replacement": replacement})
        self.budget.ask = ask

    def run_job(self):
        job = findings.select(self.root, self.logs, self.base)

        def ship(root, work, base, tree, task, log, subject=None):
            self.shipped = (work / "README.md").read_text(encoding="utf-8")
        with patch.object(runner, "gates"), patch.object(runner, "ship", side_effect=ship) as delivery:
            findings.run(self.root, self.logs, self.base, job, self.log, self.budget)
        return delivery

    def test_accepted_fix_ships_once(self):
        self.answer(FIXED)
        self.run_job().assert_called_once()
        self.assertIn(FIXED, self.shipped)
        self.assertIsNone(findings.select(self.root, self.logs, self.base))
        self.assertFalse(findings.my_turn(self.logs))
        self.assertEqual(backlog._history(self.logs)["deliveries"], 1)

    def test_rejected_or_vetoed_fix_is_set_aside(self):
        for replacement, verdict in ((FIXED.replace("must", "may"), {}), (None, {}),
                                     (FIXED, {"preserves_meaning": False}), (FIXED + " ", {})):
            with self.subTest(replacement=replacement, verdict=verdict):
                (self.logs / findings.STATE).unlink(missing_ok=True)
                self.budget = runner.Budget()
                self.answer(replacement, **verdict)
                with self.assertRaisesRegex(RuntimeError, "held for review"):
                    self.run_job()
                self.assertIsNone(findings.select(self.root, self.logs, self.base))
                self.assertEqual(self.git("status", "--porcelain"), "")
                self.assertEqual(len(self.git("worktree", "list").splitlines()), 1)

    def test_human_decisions_protected_paths_and_stale_lines_are_skipped(self):
        for change in (dict(needs_human_decision=True), dict(path="AGENTS.md"), dict(confidence="low"),
                       dict(path="automation/README.md"), dict(path="reference/JSIG/README.md"),
                       dict(quote="not on that line"), dict(evidence_id="0" * 64)):
            original = dict(self.item)
            with self.subTest(change=change):
                self.item.update(change)
                self.save()
                self.assertIsNone(findings.select(self.root, self.logs, self.base))
            self.item = original

    def test_plan_is_written_outside_the_checkout(self):
        self.save(dict(self.item, path="x.py", issue="Code issue."),
                  dict(self.item, path="PROGRESS.md", needs_human_decision=True))
        findings.write_plan(self.root, self.logs, self.base)
        text = (self.logs / findings.PLAN).read_text(encoding="utf-8")
        for title in ("Queued for automatic fix (1)", "Needs your decision (1)",
                      "Not applied automatically (1)"):
            self.assertIn(title, text)
        self.answer(FIXED)
        self.run_job()
        findings.write_plan(self.root, self.logs, self.base)
        text = (self.logs / findings.PLAN).read_text(encoding="utf-8")
        self.assertIn("Fixed: 1.", text)
        self.assertNotIn("`README.md`", text)


if __name__ == "__main__":
    unittest.main()
