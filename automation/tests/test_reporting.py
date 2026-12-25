"""Offline report fixtures. No provider calls, real logs or checkout writes."""

import json
from pathlib import Path
import sys
import tempfile
import unittest
from unittest.mock import patch

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))
import reporting


HEAD = "a" * 40
CODE = "automation/worker.py"
REPORT = "reference/crosswalk/COMPLETION_REPORT.md"
CARD = "execution-plan/mrc-cards/network-infra/MRC-NET-011.md"
PROJECTS = {"code-quality": ("", [CODE]), "report-quality": ("", [REPORT]),
            "MRC-quality": ("", [CARD]), "planning": ("", ["README.md"])}
BLOBS = {path: str(i) * 40 for i, (_, (path,)) in enumerate(PROJECTS.values(), 1)}


def example():
    common = dict(base=HEAD, priority="medium", category="evidence",
                  needs_human_decision=False, quote="Approved records", line=1)
    return {"findings": {
        "code-quality": {CODE + ":1": dict(common, path=CODE, issue="Malformed input is accepted.",
                                           category="workflow", track="code-quality")},
        "crosswalk": {REPORT + ":1": dict(common, base="b" * 40, quote="Previous record",
                                           needs_human_decision=True, issue="Wrong denominator.")},
        "MRC-quality": {CARD + ":1": dict(common, path=CARD, issue="Stop condition is unclear.")},
        "legacy": {"README.md:2": {"issue": "Missing owner."}},
    }, "missed": {"unreviewed": {}}}


def fixture_git(root, command, *args):
    if command == "rev-parse":
        return HEAD
    if command == "ls-tree" and args == ("-rz", HEAD):
        return "".join(f"100644 blob {oid}\t{name}\0" for name, oid in BLOBS.items())
    if command == "cat-file" and args[0] == "blob" and args[1] in BLOBS.values():
        return "Approved records only.\nPending decisions."
    raise AssertionError("Unexpected Git operation")


class ReportTests(unittest.TestCase):
    def setUp(self):
        directory = tempfile.TemporaryDirectory()
        self.addCleanup(directory.cleanup)
        self.logs = Path(directory.name)
        self.path = self.logs / "review-state.json"
        self.root = self.logs / "checkout"
        self.root.mkdir()
        for change in (patch.object(reporting, "_git", fixture_git),
                       patch.object(reporting.review, "inventory", return_value=(PROJECTS, BLOBS)),
                       patch.object(reporting.review, "PROJECTS", PROJECTS)):
            change.start()
            self.addCleanup(change.stop)

    def report(self, state):
        original = json.dumps(state).encode()
        self.path.write_bytes(original)
        result = reporting.render(self.root, self.logs)
        self.assertEqual(self.path.read_bytes(), original)
        self.assertEqual(set(self.logs.iterdir()), {self.path, self.root})
        return result

    def test_report_decisions_legacy_locations_and_coverage(self):
        text = self.report(example())
        self.assertIn("4 retained findings shown; 1 flagged for human decision", text)
        self.assertIn("Missed excerpts on file: 1", text)
        self.assertIn(CODE + ":1 | HEAD | Quote present", text)
        self.assertIn("Input validation", text)
        self.assertIn("Only the valid case can change state.", text)
        reports = text.split("## Reports\n")[1].split("## MRC\n")[0]
        self.assertIn("### Human decisions", reports)
        self.assertIn(REPORT + ":1 | bbbbbbbbbbbb | Stale or moved", reports)
        self.assertIn("Counts and units", reports)
        self.assertIn(CARD + ":1", text)
        self.assertIn("### Advisory", text)
        self.assertIn("### Decision status unknown", text)
        self.assertIn("README.md:2 | unknown | Unverified", text)
        self.assertNotIn("Approved records", text)
        self.assertNotIn("Previous record", text)

    def test_deduplication_preserves_decision_across_order_and_line_moves(self):
        state = example()
        item = state["findings"]["code-quality"][CODE + ":1"]
        item["evidence_id"] = "e" * 64
        state["findings"]["earlier"] = {"old": dict(item, needs_human_decision=True, line=2)}
        first = self.report(state)
        state["findings"] = dict(reversed(list(state["findings"].items())))
        self.assertEqual(first, self.report(state))
        self.assertIn("Duplicates combined: 1", first)
        self.assertIn("2 flagged for human decision", first)
        self.assertNotIn(CODE + ":1", first)
        self.assertEqual(first.count(CODE + ":2"), 1)

    def test_control_markup_secrets_and_paths_are_not_reflected(self):
        bad = "hidden-token\n# injected | [click](https://example.invalid) \x1b[31m \u202e"
        value = dict.fromkeys(("issue", "steelman", "counterexample", "focus", "review_need",
                               "next_step", "acceptance_criteria", "quote", "priority", "category",
                               "base", "track", "evidence_id", "needs_human_decision"), bad)
        entries = {"README.md:1": value, "unsafe": dict(value, path="../hidden-token", line=1),
                   "unknown": dict(value, path="private.md", line=1),
                   "wrong": dict(value, path=REPORT, line=True), "bad": None}
        text = self.report({"findings": {bad: entries}})
        self.assertNotRegex(text, "hidden-token|injected|example.invalid|31m|\u202e|private.md")
        self.assertIn("records omitted: 4", text)
        self.assertIn("README.md:1 | unknown | Unverified", text)

    def test_capacity_warning_without_claiming_data_loss(self):
        with patch.object(reporting.review, "MAX_FINDINGS", 4):
            self.assertIn("at capacity", self.report(example()))

    def test_missing_state_and_empty_findings_are_not_passes(self):
        absent = self.logs / "absent"
        with patch.object(reporting, "_git", side_effect=AssertionError):
            self.assertIn("No review state found", reporting.render(self.root, absent))
        self.assertFalse(absent.exists())
        empty = self.report({"findings": {}})
        self.assertIn("No displayable findings", empty)
        self.assertIn("No findings shown", empty)
        self.assertIn("not verified defects", empty)

    def test_malformed_input_and_unsafe_locations_fail_closed(self):
        for bad in (b"not JSON hidden-token", b'{"findings":{},"findings":{}}',
                    b'{"findings":[]}', b'{"findings":{"project":[]}}', b"null", b"\xff"):
            self.path.write_bytes(bad)
            with self.assertRaisesRegex(ValueError, "^Invalid private review state; check its format and size.$"):
                reporting.render(self.root, self.logs)
        with self.assertRaises(ValueError):
            reporting.render(self.root, self.root / "logs")
        with patch.object(reporting, "LIMIT", 2), self.assertRaises(ValueError):
            self.report(example())
        with patch.object(reporting.review, "MAX_FINDINGS", 1), self.assertRaises(ValueError):
            self.report(example())

    def test_linked_state_never_opened(self):
        try:
            self.path.symlink_to(self.logs / "unknown")
        except OSError:
            self.skipTest("No symlink support")
        with self.assertRaises(ValueError):
            reporting.render(self.root, self.logs)
