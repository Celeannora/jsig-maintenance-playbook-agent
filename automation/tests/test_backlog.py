"""Offline backlog lifecycle with disposable Git objects and private state."""

import json
from pathlib import Path
import subprocess
import sys
import tempfile
import unittest
from unittest.mock import Mock, patch

ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT / "automation"))
import backlog
import review


CODE = "automation/worker.py"
OTHER = "automation/review.py"
REPORT = "execution-plan/tools/generate_variance.py"
TEXT = "Existing evidence here"
ORIGINAL = (TEXT + "\nOther context here\n").encode()


def fixture(*paths):
    module = Mock()
    module.paths.return_value = paths
    module.info.return_value = dict(recipe="example-rule", priority=2, title="Test rule",
                                    evidence="Before", acceptance="After", preserve="Context",
                                    steelman="A deliberate limitation")
    module.repair.side_effect = lambda path, data: data.replace(TEXT.encode(), b"Fixed evidence")
    module.verify.side_effect = AssertionError("scan must not launch verifiers")
    return module


class BacklogTests(unittest.TestCase):
    def git(self, *args):
        return subprocess.check_output(["git", *args], cwd=self.root).decode().strip()

    def commit(self):
        self.git("add", "-A")
        self.git("-c", "user.name=Fixture", "-c", "user.email=fixture@example.invalid",
                 "-c", "commit.gpgSign=false", "commit", "-qm", "fixture")
        return self.git("rev-parse", "HEAD")

    def setUp(self):
        temp = tempfile.TemporaryDirectory()
        self.addCleanup(temp.cleanup)
        self.root = Path(temp.name) / "repo"
        self.logs = Path(temp.name) / "logs"
        self.root.mkdir()
        self.logs.mkdir()
        self.git("init", "-q")
        self.git("config", "core.autocrlf", "false")
        for name in (CODE, OTHER, REPORT, "README.md"):
            (self.root / name).parent.mkdir(parents=True, exist_ok=True)
            (self.root / name).write_bytes(ORIGINAL)
        self.base = self.commit()
        self.modules = {"code": fixture(CODE, OTHER, CODE, "missing.py"), "report": fixture(REPORT)}
        patcher = patch.dict(backlog.MODULES, self.modules, clear=True)
        patcher.start()
        self.addCleanup(patcher.stop)

    def scan(self):
        return backlog.scan(self.root, self.logs, self.base)

    def save(self, *groups):
        state = {"findings": {str(i): group for i, group in enumerate(groups)}}
        (self.logs / "review-state.json").write_text(json.dumps(state), encoding="utf8")

    def finding(self, **fields):
        return dict(dict(quote=TEXT, evidence_id=review.evidence_id(TEXT),
                         needs_human_decision=False, issue="Secret XYZ missing owner",
                         acceptance_criteria="Private acceptance XYZ", next_step="sh XYZ",
                         priority="high", category="workflow"), **fields)

    def test_deterministic_read_only_pinned_inventory(self):
        snapshot = self.scan()
        self.assertEqual(snapshot["counts"], dict(ready=3, held=0, referred=0, resolved=0))
        (self.root / CODE).write_bytes(b"Dirty")
        self.assertEqual(snapshot, self.scan())
        self.assertEqual((self.root / CODE).read_bytes(), b"Dirty")
        self.assertEqual(list(self.logs.iterdir()), [])
        self.assertEqual([j["track"] for j in snapshot["ready"]], ["code", "report", "code"])
        self.assertIs(backlog.recipe(snapshot["ready"][0]), self.modules["code"])
        with self.assertRaises(ValueError):
            backlog.scan(self.root, self.logs, "HEAD")
        with self.assertRaises(ValueError):
            backlog.scan(self.root, self.root, self.base)

    def test_symlink_inventory_entry_is_not_a_target(self):
        # Git index mode, independent of host symlink privileges.
        oid = self.git("rev-parse", "HEAD:" + CODE)
        self.git("update-index", "--cacheinfo", "120000", oid, CODE)
        self.git("-c", "user.name=Fixture", "-c", "user.email=fixture@example.invalid",
                 "-c", "commit.gpgSign=false", "commit", "-qm", "link mode")
        self.base = self.git("rev-parse", "HEAD")
        self.assertNotIn(CODE, [j["path"] for j in self.scan()["ready"]])

    def test_fair_delivery_review_and_regression(self):
        first = backlog.select(self.scan())
        backlog.delivered(self.logs, first)
        (self.root / first["path"]).write_bytes(first["after"])
        self.base = self.commit()
        snapshot = self.scan()
        self.assertEqual(snapshot["resolved"][0]["id"], first["id"])
        second = backlog.select(snapshot)
        self.assertEqual(second["track"], "report")
        backlog.delivered(self.logs, second)
        self.assertTrue(backlog.review_due(self.logs))
        self.assertIsNone(backlog.select(self.scan()))
        backlog.reviewed(self.logs)
        self.assertFalse(backlog.review_due(self.logs))
        (self.root / first["path"]).write_bytes(first["before"])
        self.base = self.commit()
        self.assertEqual(backlog.select(self.scan()), first)
        self.assertFalse(self.scan()["resolved"])

    def test_hold_survives_unrelated_commit_but_not_changed_evidence(self):
        job = backlog.select(self.scan())
        backlog.hold(self.logs, job)
        (self.root / "README.md").write_bytes(b"Unrelated")
        self.base = self.commit()
        self.assertEqual(self.scan()["held"][0]["reason"], "unchanged-evidence")
        self.assertNotEqual(backlog.select(self.scan())["id"], job["id"])
        (self.root / job["path"]).write_bytes(ORIGINAL + b"Changed\n")
        self.base = self.commit()
        new = backlog.select(self.scan())
        self.assertEqual(new["id"], job["id"])
        self.assertNotEqual(new["fingerprint"], job["fingerprint"])

    def test_bridge_only_verified_line_prioritizes_exact_rule_and_never_supplies_edit(self):
        original = self.scan()
        self.assertEqual(original["ready"][0]["path"], OTHER)
        item = self.finding()
        self.save({CODE + ":1": item}, {CODE + ":1": item, "README.md:1": item,
                  REPORT + ":2": self.finding(quote="Other context", evidence_id="0"*64),
                  "../../XYZ:1": item})
        snapshot = self.scan()
        self.assertEqual(snapshot["ready"][0], original["ready"][2])
        self.assertEqual(snapshot["omitted"], 1)
        refs = {r["path"]: r for r in snapshot["referred"]}
        self.assertEqual(len(snapshot["referred"]), 3)
        self.assertEqual(refs[CODE]["jobs"], [snapshot["ready"][0]["id"]])
        self.assertEqual(refs["README.md"]["status"], "proposed")
        self.assertEqual(refs[REPORT]["status"], "recheck")
        display = backlog.render(snapshot)
        self.assertIn("README.md:1", display)
        self.assertIn("Acceptance:", display)
        self.assertNotIn("XYZ", display)
        self.assertNotIn(TEXT, display)
        self.assertEqual(snapshot, self.scan())

    def test_duplicate_unknown_or_human_overrides_advisory_even_when_moved(self):
        for choice in (True, None, 0):
            self.save({CODE + ":12": self.finding(needs_human_decision=choice)},
                      {CODE + ":12": self.finding(), CODE + ":1": self.finding()})
            snapshot = self.scan()
            self.assertEqual([j["path"] for j in snapshot["held"]], [CODE])
            self.assertEqual(snapshot["held"][0]["reason"], "needs-decision")
            self.assertTrue(all(r["status"] == "needs-decision" for r in snapshot["referred"]))
            self.assertNotEqual(backlog.select(snapshot)["path"], CODE)

    def test_bad_state_rejected_and_history_bounded(self):
        path = self.logs / "backlog-state.json"
        with patch.object(backlog, "LIMIT", 1):
            first, second, _ = self.scan()["ready"]
            backlog.hold(self.logs, first)
            with self.assertRaises(ValueError):
                backlog.hold(self.logs, second)
            self.assertEqual(self.scan()["held"][0]["id"], first["id"])
            backlog.delivered(self.logs, first)
            backlog.delivered(self.logs, second)
            self.assertEqual(list(json.loads(path.read_bytes())["delivered"]), [second["id"]])
        path.write_bytes(b'{"version":1,"version":1}')
        with self.assertRaises(ValueError):
            self.scan()
        path.unlink()
        (self.logs / "review-state.json").write_bytes(b'{"findings":null}')
        with self.assertRaises(ValueError):
            self.scan()

    def test_legacy_and_current_criteria_preserved_without_raw_content(self):
        legacy = {"quote": TEXT, "acceptance_criteria": "Private legacy XYZ"}
        self.save({CODE + ":1": legacy}, {CODE + ":1": self.finding()})
        snapshot = self.scan()
        self.assertEqual(snapshot["counts"]["referred"], 1)
        item = snapshot["referred"][0]
        self.assertEqual(item["status"], "needs-decision")
        self.assertEqual(len(item["acceptance_ids"]), 2)
        self.assertNotIn("XYZ", backlog.render(snapshot))
        self.save({CODE + ":1": dict(legacy, needs_human_decision=False)})
        self.assertEqual(self.scan()["referred"][0]["status"], "recheck")

    def test_release_only_explicit_hold_not_veto_or_other_history(self):
        first, second, third = self.scan()["ready"]
        backlog.hold(self.logs, first)
        backlog.hold(self.logs, second)
        backlog.delivered(self.logs, third)
        expected = backlog._history(self.logs)
        del expected["held"][first["id"]]
        self.save({first["path"] + ":1": self.finding(needs_human_decision=True)})
        self.assertEqual(backlog.release(self.logs, first["id"]), first["id"])
        for invalid in (None, first["id"], "JOB-xyz", second["id"] + "\n"):
            with self.assertRaises(ValueError):
                backlog.release(self.logs, invalid)
        self.assertEqual(backlog._history(self.logs), expected)
        self.assertEqual({item["reason"] for item in self.scan()["held"]},
                         {"needs-decision", "unchanged-evidence"})

    def test_overflow_veto_is_conservative_and_not_an_input_path(self):
        def write(value):
            state = dict(findings={}, decision_overflow=value)
            (self.logs / "review-state.json").write_text(json.dumps(state), encoding="utf8")
        write([CODE, "../../private"])
        snapshot = self.scan()
        self.assertEqual([job["path"] for job in snapshot["held"]], [CODE])
        self.assertNotIn("../../private", backlog.render(snapshot))
        write(["*"])
        self.assertEqual(len(self.scan()["held"]), 3)
        for malformed in (False, "path", [123]):
            write(malformed)
            with self.assertRaises(ValueError):
                self.scan()

    def test_pinned_independent_ops_edits_preserve_holds_and_resolution_both_orders(self):
        code, report = backlog.code_repairs, backlog.report_repairs
        path = "execution-plan/mrc-cards/scripts/MRC-OPS-001.ps1"
        target = self.root / path
        target.parent.mkdir(parents=True)
        original = code.OLD_APPEND + b"\n" + report.OLD_WRAP + b"\n"
        pin = backlog.sha256(original).hexdigest()
        for track, old, new in (("code", code.OLD_APPEND, code.NEW_APPEND),
                                ("report", report.OLD_WRAP, report.NEW_WRAP)):
            module = self.modules[track]
            module.paths.return_value = (path,)
            module.repair.side_effect = lambda p, data, a=old, b=new: None if b in data else data.replace(a, b)
        with patch.dict(code.PS_HASHES, {path: pin}):
            for first in ("code", "report"):
                (self.logs / "backlog-state.json").unlink(missing_ok=True)
                target.write_bytes(original)
                self.base = self.commit()
                jobs = {item["track"]: item for item in self.scan()["ready"]}
                sibling = jobs["report" if first == "code" else "code"]
                backlog.hold(self.logs, sibling)
                backlog.delivered(self.logs, jobs[first])
                target.write_bytes(jobs[first]["after"])
                self.base = self.commit()
                current = self.scan()["held"][0]
                self.assertEqual(current["fingerprint"], sibling["fingerprint"])
                self.assertNotEqual(current["before_sha256"], sibling["before_sha256"])
                backlog.release(self.logs, current["id"])
                backlog.delivered(self.logs, current)
                target.write_bytes(current["after"])
                self.base = self.commit()
                self.assertEqual(len(self.scan()["resolved"]), 2)
                target.write_bytes(current["after"] + b"unexpected")
                self.base = self.commit()
                self.assertEqual(self.scan()["resolved"], [])
