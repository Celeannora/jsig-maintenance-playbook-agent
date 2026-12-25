"""Approved preview persistence and deterministic replay, entirely offline."""

from datetime import datetime, timedelta, timezone
import hashlib
import json
import os
from pathlib import Path
import sys
import tempfile
import unittest
from unittest.mock import Mock, patch

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))
import preview_store as store
import quality


class PreviewStoreTests(unittest.TestCase):
    def setUp(self):
        tmp = tempfile.TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        self.root = Path(tmp.name) / "checkout"
        self.root.mkdir()
        self.logs = self.root.parent / "runner logs"
        self.logs.mkdir(mode=0o700)
        self.path = self.logs / store.FILENAME
        self.task = {"id": "MRC-NET-003", "status": "revise"}
        self.base, self.tree = "a" * 40, "b" * 40
        self.stamp = datetime.now(timezone.utc).isoformat()
        self.answer = '  {"steps":["first → second"]}\r\n'
        self.verdict = '{"decision":"ACCEPT"}'
        self.prepare = Mock(return_value=self.tree)
        self.validate = Mock(return_value=None)
        path = "execution-plan/tools/start_here.py"
        before, after = b"private input", b"private output"
        self.plan = dict(id="JOB-" + "a" * 16, fingerprint="a" * 64,
                         path=path, paths=[path], track="code", recipe="approved-fix",
                         priority=1, title="Repair", evidence="Observed", steelman="Keep",
                         acceptance="Expected result", preserve="Original behavior",
                         before=before, after=after, before_sha256=hashlib.sha256(before).hexdigest(),
                         after_sha256=hashlib.sha256(after).hexdigest())

    def save(self):
        store.save(self.root, self.logs, self.task, self.base, self.tree,
                   self.stamp, self.answer, self.verdict)

    def load(self):
        return store.load(self.root, self.logs, self.task, self.base)

    def replay(self, bundle):
        return store.replay(bundle, self.root, "worker", self.task, "log",
                            self.prepare, self.validate)

    def save_change(self):
        store.save_change(self.root, self.logs, self.plan, self.base, self.tree,
                          self.stamp, self.verdict)

    def load_change(self):
        return store.load_change(self.root, self.logs, self.plan, self.base)

    def replay_change(self, bundle):
        return store.replay_change(bundle, self.root, self.plan, "log",
                                   self.prepare, self.validate)

    def test_one_slot_rejects_cross_kind_replay_and_has_no_payload(self):
        self.save()
        with self.assertRaises(RuntimeError):
            self.load_change()
        self.save_change()
        with self.assertRaises(RuntimeError):
            self.load()
        self.assertEqual(list(self.logs.iterdir()), [self.path])
        bundle = self.load_change()
        self.assertEqual(set(bundle), {"kind", "id", "fingerprint", "plan_sha256", "ref",
                                       "base", "tree", "timestamp", "verdict", "sha256"})
        for value in (self.plan["path"].encode(), self.plan["before"], self.plan["after"]):
            self.assertNotIn(value, self.path.read_bytes())
        self.assertEqual(self.replay_change(bundle), self.tree)
        self.prepare.assert_called_once_with(self.root, self.plan, "log", timestamp=self.stamp)
        self.validate.assert_called_once_with(self.verdict, self.plan, self.base, self.tree)
        store.invalidate(self.root, self.logs)
        with self.assertRaises(RuntimeError):
            self.load_change()

    def test_change_requires_exact_eligible_plan_and_base(self):
        self.save_change()
        for updates in ({"id": "JOB-" + "f" * 16}, {"recipe": "other"}, {"priority": 3},
                        {"paths": ["other"]}, {"after": b"changed"}, {"evidence": "different"},
                        {"track": "report"}, {"acceptance": "changed"}, {"patch": "arbitrary"},
                        {"before": b"new", "before_sha256": hashlib.sha256(b"new").hexdigest()}):
            with self.subTest(updates=updates), self.assertRaises(RuntimeError):
                store.load_change(self.root, self.logs, self.plan | updates, self.base)
        with self.assertRaisesRegex(RuntimeError, "base changed"):
            store.load_change(self.root, self.logs, self.plan, "f" * 40)
        self.prepare.assert_not_called()

    def test_change_rejects_wrong_scope_or_expired_bundle_even_with_checksum(self):
        self.save_change()
        saved = self.load_change()
        expired = (datetime.now(timezone.utc) - store.TTL).isoformat()
        for field, value in (("kind", "card"), ("ref", "refs/heads/main"), ("timestamp", expired),
                             ("paths", ["other"]), ("fingerprint", "b" * 64), ("patch", "text")):
            bundle = saved | {field: value}
            bundle["sha256"] = store._checksum(bundle)
            self.path.write_bytes(store._encode(bundle))
            with self.subTest(field=field), self.assertRaises(RuntimeError):
                self.load_change()

    def test_change_replay_rechecks_tree_review_and_input(self):
        self.save_change()
        bundle = self.load_change()
        with self.assertRaisesRegex(RuntimeError, "checksum"):
            self.replay_change(bundle | {"tree": "f" * 40})
        self.prepare.assert_not_called()
        self.prepare.return_value = "c" * 40
        with self.assertRaisesRegex(RuntimeError, "tree changed"):
            self.replay_change(bundle)
        self.validate.assert_not_called()
        self.prepare.return_value = self.tree
        self.validate.side_effect = [quality.Revise("private"), quality.Defer("private"),
                                     ValueError("private"), False, None]
        for _ in range(4):
            with self.assertRaisesRegex(RuntimeError, "review no longer passes"):
                self.replay_change(bundle)
        self.prepare.side_effect = lambda *a, **kw: self.plan.update(priority=5) or self.tree
        with self.assertRaisesRegex(RuntimeError, "repair plan changed"):
            self.replay_change(bundle)

    def test_only_candidate_data_round_trips_and_replays_exactly(self):
        self.save()
        bundle = self.load()
        self.assertEqual(set(bundle), {"task", "base", "tree", "timestamp",
                                       "answer", "verdict", "sha256"})
        self.assertEqual(self.replay(bundle), self.tree)
        self.prepare.assert_called_once_with(self.root, "worker", self.task,
                                             self.answer, "log", timestamp=self.stamp)
        self.validate.assert_called_once_with(self.verdict, self.answer, self.task)
        self.assertEqual(list(self.root.iterdir()), [])
        if os.name == "posix":
            self.assertFalse(self.path.stat().st_mode & 0o077)

    def test_invalidation_and_failed_publish_leave_no_artifact(self):
        self.save()
        store.invalidate(self.root, self.logs)
        store.invalidate(self.root, self.logs)
        with self.assertRaises(RuntimeError):
            self.load()
        with patch.object(Path, "replace", side_effect=OSError("unavailable")):
            with self.assertRaises(OSError):
                self.save()
        self.assertEqual(list(self.logs.iterdir()), [])

    def test_rejects_corruption_unsafe_sizes_and_noncanonical_data(self):
        self.save()
        original = self.path.read_bytes()
        for replacement in (b"[]", original[:-5], original + b" ",
                            original.replace(b"first", b"third"),
                            b"x" * (store.MAX_BYTES + 1)):
            with self.subTest(size=len(replacement)):
                self.path.write_bytes(replacement)
                with self.assertRaises(RuntimeError):
                    self.load()

    def test_rejects_future_expired_or_injected_time_even_with_new_checksum(self):
        self.save()
        bundle = self.load()
        now = datetime.now(timezone.utc)
        for bad in ((now - timedelta(hours=24)).isoformat(),
                    (now + timedelta(hours=1)).isoformat(),
                    self.stamp.replace("T", "\n"), self.stamp + "\n## extra",
                    "not a timestamp", "2026-01-01T00:00:00"):
            with self.subTest(bad=bad):
                bundle["timestamp"] = bad
                bundle["sha256"] = store._checksum(bundle)
                self.path.write_bytes(store._encode(bundle))
                with self.assertRaises(RuntimeError):
                    self.load()

    def test_rejects_stale_task_base_or_change_after_load(self):
        self.save()
        for task, base in ((self.task, "f" * 40), (None, self.base),
                           (dict(self.task, status="ready"), self.base),
                           (dict(self.task, id="MRC-NET-004"), self.base)):
            with self.assertRaises(RuntimeError):
                store.load(self.root, self.logs, task, base)
        bundle = self.load()
        bundle["tree"] = "c" * 40
        with self.assertRaisesRegex(RuntimeError, "checksum"):
            self.replay(bundle)
        self.prepare.assert_not_called()

    def test_review_and_tree_must_still_pass(self):
        self.save()
        bundle = self.load()
        self.prepare.return_value = "c" * 40
        with self.assertRaisesRegex(RuntimeError, "tree changed"):
            self.replay(bundle)
        self.validate.assert_not_called()
        self.prepare.return_value = self.tree
        self.validate.side_effect = [ValueError("private"), quality.Defer("private"), False]
        for _ in range(3):
            with self.assertRaisesRegex(RuntimeError, "review no longer passes") as exc:
                self.replay(bundle)
            self.assertNotIn("private", str(exc.exception))

    def test_outside_git_only(self):
        with self.assertRaisesRegex(RuntimeError, "outside Git"):
            store.invalidate(self.root, self.root)
        (self.logs / ".git").mkdir()
        with self.assertRaisesRegex(RuntimeError, "outside Git"):
            self.save()

    @unittest.skipUnless(os.name == "posix", "POSIX file protection")
    def test_rejects_public_and_linked_files_without_following(self):
        self.save()
        self.path.chmod(0o644)
        with self.assertRaisesRegex(RuntimeError, "private"):
            self.load()
        self.path.chmod(0o600)
        target = self.root / "unrelated"
        self.path.rename(target)
        self.path.symlink_to(target)
        with self.assertRaisesRegex(RuntimeError, "unsafe"):
            self.load()
        store.invalidate(self.root, self.logs)
        self.assertEqual(json.loads(target.read_bytes())["answer"], self.answer)
