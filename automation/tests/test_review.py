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
            next_step="Name a reviewer", review_need="Owner approval",
            category="workflow", confidence="high", priority="medium",
            acceptance_criteria="The review row identifies a named reviewer.",
            needs_human_decision=True)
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

    def run_review(self, dry=False, git=None, now=runner.now, pairs=None):
        def fixture(root, cmd, *args):
            if cmd == "ls-tree":
                return "100644 blob abc\tREADME.md\0"
            return "Open item: assign a reviewer"
        review.run(ROOT, self.logs, self.base, dry, self.log, git or fixture, self.model,
                   lambda root: self.base, now, pairs)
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
            self.assertIn(review.MISSION, request)
            if seen[-1] == "initial-system-validation":
                self.assertIn("not visible in this excerpt", request)
                self.assertIn("example not read automatically", request)
                self.assertIn("execution-plan/REPORT-STANDARD.md:", request)
                self.assertIn("copy and edit it for your domain", request)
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
        self.assertEqual(issues["README.md:1"]["cycle"], 1)
        self.assertEqual(state["last"]["count"], 0)
        self.assertIn("already flagged (skip): 1: Open item", self.model.call_args.args[0])
        self.assertEqual(list(self.logs.iterdir()), [self.path])

    def test_legacy_record_not_overwritten_or_echoed(self):
        legacy = dict(line=1, quote="Open item", issue="local-only legacy note",
                      next_step="Name a reviewer", review_need="Owner approval")
        state = review.load(ROOT, self.logs)
        state["findings"] = {"planning-and-reporting": {"README.md:1": legacy}}
        review.save(self.path, state)
        updated = self.run_review()
        self.assertEqual(updated["findings"], state["findings"])
        self.assertNotIn(legacy["issue"], self.model.call_args.args[0])
        self.assertEqual(review.overlapping(state["findings"]["planning-and-reporting"],
                                            "README.md", {1: "New text"}), {})

    def test_only_committed_peers_and_primary_evidence(self):
        def fixture(root, cmd, *args):
            if cmd == "ls-tree":
                return ("100644 blob aaa\texecution-plan/initial-system-validation/README.md\0"
                        "100644 blob bbb\texecution-plan/REPORT-STANDARD.md\0"
                        "120000 blob ccc\texecution-plan/initial-system-validation/research_hp_bios.md\0"
                        "100644 blob ddd\texecution-plan/initial-system-validation/ad-group-map.example.json\0"
                        "100644 blob eee\texecution-plan/initial-system-validation/Invoke-ISVCollection.ps1\0"
                        "100644 blob fff\tPROGRESS.md\0")
            self.assertEqual((cmd, args[0]), ("cat-file", "blob"))
            return {"aaa": "Open item: reviewer signoff", "bbb": "Unrelated information here\n"
                    "Compare reviewer signoff with the report " + "x" * 500}[args[1]]

        self.model.side_effect = [VALID.replace("Open item", "Compare reviewer"), VALID]
        state = self.run_review(git=fixture)
        self.assertEqual(self.model.call_count, 2)
        request = self.model.call_args.args[0]
        self.assertIn("REPORT-STANDARD.md:2: Compare reviewer", request)
        self.assertNotIn("x" * 351, request)
        self.assertEqual(state["last"]["count"], 1)

    def test_bounded_prompt_cursor_no_skipped_text(self):
        body = "Open item" + "x" * 8500

        def fixture(root, cmd, *args):
            return "100644 blob abc\tREADME.md\0" if cmd == "ls-tree" else body

        self.model.return_value = EMPTY
        with patch.object(review, "MISSION", "M" * 3000):
            state = self.run_review(git=fixture)
            first = self.model.call_args.args[0]
            self.assertLess(len(first), 12000)
            self.assertLess(state["projects"]["planning-and-reporting"]["offset"], 8000)
            self.run_review(git=fixture)
            second = self.model.call_args.args[0]
        marker = "Numbered primary excerpt:\n1: "
        self.assertEqual(first.split(marker)[1] + second.split(marker)[1], body)

    def test_invalid_output_then_missed_then_recovery(self):
        self.model.side_effect = ["not JSON", VALID.replace("Open item", "Wrong text"), VALID]
        with self.assertRaisesRegex(RuntimeError, "cursor advanced"):
            self.run_review()
        missed = review.load(ROOT, self.logs)
        self.assertEqual(missed["cycle"], 2)
        self.assertIn("README.md@0", missed["missed"])
        self.assertFalse(missed["findings"])
        self.assertFalse(self.run_review()["missed"])

    def test_post_queue_rotation_idle_and_fresh_lenses(self):
        def clock():
            return "2026-01-01T00:00:00+00:00"

        first = self.run_review(now=clock)
        self.run_review(now=clock)
        state = self.run_review(now=clock)
        self.assertEqual(state["novel_total"], 1)
        self.assertEqual(state["last"]["duplicates"], 1)
        self.assertEqual(len({call.args[0].split("Focus: ")[1].split(". Advisory")[0]
                              for call in self.model.call_args_list}), 3)
        before = self.path.read_bytes()
        self.run_review(dry=True, now=clock, pairs=5)
        self.assertEqual(self.path.read_bytes(), before)
        idle = self.run_review(now=clock, pairs=5)
        self.assertEqual(idle["pairs"], 5)
        self.assertEqual(self.log.call_args.args[0], "review_idle")
        self.assertEqual(self.model.call_count, 3)
        resumed = self.run_review(now=lambda: "2026-01-08T00:00:00+00:00")
        self.assertEqual(self.model.call_count, 4)
        self.assertNotEqual(resumed["last"]["focus"], first["last"]["focus"])
        self.assertEqual(resumed["findings"], first["findings"])

    def test_changed_blob_reopens_and_moved_evidence_deduplicates(self):
        for _ in range(3):
            state = self.run_review()
        original = state["findings"]
        row = "Open item: assign a reviewer"

        def fixture(root, cmd, *args):
            return "100644 blob def\tREADME.md\0" if cmd == "ls-tree" else "New task: check signoff\n" + row

        new = dict(ITEM, quote="New task", issue="Missing signoff")
        self.model.return_value = json.dumps({"findings": [new, dict(ITEM, line=2)]})
        state = self.run_review(git=fixture)
        self.assertEqual(state["last"]["count"], 1)
        self.assertEqual(state["last"]["duplicates"], 1)
        self.assertEqual(state["novel_total"], 2)
        self.assertEqual(state["findings"]["planning-and-reporting"]["README.md:1"],
                         original["planning-and-reporting"]["README.md:1"])
        self.assertIn("already flagged (skip): 2: Open item", self.model.call_args.args[0])

    def test_interleaves_long_files_and_discovers_unfinished_work(self):
        def fixture(root, cmd, *args):
            if cmd == "ls-tree":
                return ("100644 blob abc\tREADME.md\0"
                        "100644 blob def\texecution-plan/README.md\0"
                        "100644 blob 123\treference/new-tool/README.md\0")
            return {"abc": "x" * 18000, "def": "Guide\n- [ ] Verify review handoff",
                    "123": "Pending owner selection"}[args[-1]]

        self.model.return_value = EMPTY
        states = [self.run_review(git=fixture) for _ in range(5)]
        self.assertEqual([s["last"]["path"] for s in states],
                         ["README.md", "reference/new-tool/README.md", "execution-plan/README.md",
                          "reference/new-tool/README.md", "README.md"])
        self.assertGreater(states[-1]["last"]["offset"], 0)
        self.assertIn("possible unfinished work on lines 2.", self.model.call_args_list[2].args[0])
        shrunk = self.run_review()
        self.assertEqual(list(shrunk["documents"]), ["README.md"])
        self.assertEqual(list(shrunk["projects"]), ["planning-and-reporting"])

    def test_capacity_never_overwrites_human_decisions(self):
        state = review.load(ROOT, self.logs)
        saved = {"README.md:2": {"quote": "Decision record", "needs_human_decision": True}}
        state["findings"]["planning-and-reporting"] = saved
        review.save(self.path, state)
        with patch.object(review, "MAX_FINDINGS", 1):
            result = self.run_review()
        self.assertEqual(result["findings"], state["findings"])
        self.assertEqual(result["last"]["overflow"], 1)
        self.assertEqual(result["last"]["count"], 0)
        self.log.assert_any_call("review_capacity", overflow=1, limit=1)

    def test_migration_and_bounded_misses(self):
        state = review.load(ROOT, self.logs)
        state["projects"]["planning-and-reporting"] = {"next": "README.md", "offset": 5}
        state["missed"] = {"older@0": {}, "recent@0": {}}
        review.save(self.path, state)
        self.model.return_value = "malformed"
        with patch.object(review, "MAX_MISSED", 2), self.assertRaisesRegex(RuntimeError, "cursor advanced"):
            self.run_review()
        result = review.load(ROOT, self.logs)
        self.assertEqual(result["last"]["offset"], 5)
        self.assertEqual(list(result["missed"]), ["recent@0", "README.md@5"])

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

    def test_classification_decision_and_criteria_are_required(self):
        self.assertEqual(review.validate(EMPTY, {}), [])
        for field, value in (("priority", "urgent"), ("confidence", 1),
                             ("needs_human_decision", 1), ("category", "approval"),
                             ("acceptance_criteria", "TBD"), ("quote", "--------")):
            with self.subTest(field=field), self.assertRaises(ValueError):
                review.validate(json.dumps({"findings": [{**ITEM, field: value}]}), {1: "Open item --------"})
        missing = ITEM.copy()
        missing.pop("acceptance_criteria")
        with self.assertRaises(ValueError):
            review.validate(json.dumps({"findings": [missing]}), {1: "Open item"})
