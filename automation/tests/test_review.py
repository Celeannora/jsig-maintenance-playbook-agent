"""Offline tests for evidence, project fairness and persistent review state."""
import json
from pathlib import Path
import sys
import tempfile
import unittest
from unittest.mock import Mock, patch

ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT / "automation"))
import orchestrator as runner
import review

EMPTY = '{"findings":[]}'
ITEM = dict(line=1, quote="Open item", issue="Missing owner",
            next_step="Name a reviewer", review_need="Owner approval")
VALID = json.dumps({"findings": [ITEM]})


class ReviewTests(unittest.TestCase):
    def setUp(self):
        temp = tempfile.TemporaryDirectory()
        self.addCleanup(temp.cleanup)
        self.logs = Path(temp.name)
        self.path = self.logs / "review-state.json"
        self.model = Mock(return_value=VALID)
        self.log = Mock()
        self.base = runner.git(ROOT, "rev-parse", "HEAD")

    def run_review(self, dry=False, git=None):
        def fixture(root, cmd, *args):
            if cmd == "ls-tree":
                return "100644 blob abc\tREADME.md\0"
            return "Open item: assign a reviewer"
        review.run(ROOT, self.logs, self.base, dry, self.log, git or fixture, self.model,
                   lambda root: self.base, runner.now)
        return review.load(ROOT, self.logs)

    def test_inventory_and_rotation_on_real_committed_docs(self):
        self.model.return_value = EMPTY
        seen = []
        projects, _ = review.inventory(runner.git(ROOT, "ls-tree", "-rz", self.base))
        self.assertTrue(review.PROJECTS.keys() <= projects.keys())
        for _ in projects:
            state = self.run_review(git=runner.git)
            seen.append(state["last"]["project"])
            request = self.model.call_args.args[0]
            self.assertLess(len(request), 12000)
            if seen[-1] == "maintenance-and-ODPs":
                self.assertIn("Open questions / decisions needed", request)
                self.assertNotIn("## Change log", request)
                self.assertNotIn("## Phase template", request)
            if seen[-1] == "tools-and-templates":
                self.assertIn("templates/CCR-Software.docx", request)
            if seen[-1] == "planning-and-reporting":
                self.assertIn("Active planning backlog", request)
                self.assertNotIn("## 1. Purpose", request)
                self.assertNotIn("### Archived decisions", request)
        self.assertEqual(seen, list(projects))
        self.assertEqual(state["cycle"], 2)
        next_state = self.run_review(git=runner.git)
        self.assertEqual(next_state["last"]["project"], seen[0])
        self.assertNotEqual(state["last"]["focus"], next_state["last"]["focus"])

    def test_discovery_excludes_local_data_and_links(self):
        names = ["execution-plan/new-tool/README.md", "execution-plan/private/README.md",
                 "reference/intake/README.md", "AUTONOMY-RUNLOG.md",
                 "execution-plan/runbooks/private.md", "reference/new-tool/evidence.md"]
        tree = "".join(f"100644 blob a\t{name}\0" for name in names)
        projects, _ = review.inventory(tree + "120000 blob b\tREADME.md\0")
        self.assertEqual(list(projects), ["execution-plan/new-tool"])
        self.assertEqual(projects["execution-plan/new-tool"][1], names[:1])

    def test_confirmed_evidence_dedup_restart_and_rollover(self):
        self.run_review(dry=True)
        self.model.assert_not_called()
        self.assertFalse(self.path.exists())
        self.run_review()
        state = self.run_review()
        self.assertEqual(state["cycle"], 3)
        issues = state["findings"]["planning-and-reporting"]
        self.assertEqual(list(issues), ["README.md:1"])
        self.assertEqual(issues["README.md:1"]["base"], self.base)
        self.assertEqual(issues["README.md:1"]["quote"], ITEM["quote"])
        self.assertEqual(list(self.logs.iterdir()), [self.path])

    def test_invalid_output_then_missed_then_recovery(self):
        self.model.side_effect = ["not JSON", VALID.replace("Open item", "Wrong text"), VALID]
        with self.assertRaisesRegex(RuntimeError, "cursor advanced"):
            self.run_review()
        missed = review.load(ROOT, self.logs)
        self.assertEqual(missed["cycle"], 2)
        self.assertIn("README.md@0", missed["missed"])
        self.assertFalse(missed["findings"])
        self.assertFalse(self.run_review()["missed"])

    def test_outage_and_failed_save_preserve_cursor(self):
        self.run_review()
        before = self.path.read_bytes()
        for problem in (runner.CommandFailed("offline"), TimeoutError()):
            self.model.side_effect = problem
            with self.assertRaises(type(problem)):
                self.run_review()
            self.assertEqual(before, self.path.read_bytes())
        self.model.side_effect = None
        with patch.object(review.os, "replace", side_effect=OSError("disk full")), self.assertRaises(OSError):
            self.run_review()
        self.assertEqual(before, self.path.read_bytes())

    def test_malformed_or_unsubstantiated_findings(self):
        for answer in (VALID.replace('"line": 1', '"line": 2'),
                       VALID.replace('"line": 1', '"line": true'),
                       VALID.replace('"line": 1', '"line": 1, "path":"custom"'),
                       '{"findings":[],"findings":[]}', json.dumps({"findings": [ITEM, ITEM]})):
            with self.assertRaises(ValueError):
                review.validate(answer, {1: "Open item"})

    def test_long_lines_continue_with_real_line_numbers(self):
        text = "first\n" + "x" * 8200 + "\nthird"
        first, offset = review.excerpt(text, 0)
        second, end = review.excerpt(text, offset)
        self.assertEqual(first[2] + second[2], "x" * 8200)
        self.assertEqual(second[3], "third")
        self.assertEqual(end, 0)
