"""Exercises only disposable operator state, no model calls, Git or user logs."""

import json
from pathlib import Path
import sys
import tempfile
import unittest
from unittest.mock import patch

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))
import operations as ops


TASK = "MRC-NET-003"
OTHER = "MRC-NET-016"
BASE = "d" * 40
ENTRY = dict(time="2026-12-15T02:20:23.445555+00:00", base=BASE,
             reason="missing coverage C1 C5", summary="Fix: do not print private-text")
RUN = "run-v2-20261215-022023-445555-427.log"


class Operations(unittest.TestCase):
    def setUp(self):
        directory = tempfile.TemporaryDirectory()
        self.addCleanup(directory.cleanup)
        self.logs = Path(directory.name)
        self.state = self.logs / "quarantine.json"

    def test_list_then_release_only_reviewed_id(self):
        self.assertIn("tasks: 0", ops.inspect_quarantine(self.logs))
        self.assertFalse(self.state.exists())
        raw = json.dumps({TASK: ENTRY, OTHER: ENTRY}).encode() + b"\r\n"
        self.state.write_bytes(raw)
        summary = ops.inspect_quarantine(self.logs)
        for token in (TASK, OTHER, "C1", "C5", BASE[:12]):
            self.assertIn(token, summary)
        self.assertNotIn("private-text", summary)
        self.assertEqual(self.state.read_bytes(), raw)
        for invalid in ("*", TASK + " ", TASK + "," + OTHER, "MRC-NET-002", "MRC-NET-004"):
            with self.assertRaises(ValueError):
                ops.release(self.logs, invalid)
        self.assertFalse(list(self.logs.glob("*.bak")))
        self.assertIn(TASK, ops.release(self.logs, TASK))
        self.assertEqual(next(self.logs.glob("*.bak")).read_bytes(), raw)
        self.assertEqual(ops.load_quarantine(self.logs), {OTHER: ENTRY})
        ops.release(self.logs, OTHER)
        self.assertEqual(json.loads(self.state.read_bytes()), {})
        self.assertEqual(len(list(self.logs.glob("*.bak"))), 2)

    def test_bad_state_never_modified_or_disclosed(self):
        payloads = [b"[", b"null", b"\xff", b" " * (ops.STATE_LIMIT + 1),
                    b'{"MRC-NET-003":{}, "MRC-NET-003":{}}',
                    json.dumps({"MRC-NET-002": ENTRY}).encode()]
        for change in ({"time": "2026-02-30T00:00:00Z"}, {"time": "2000-01-01"},
                       {"base": "bad"}, {"reason": []}, {"unknown": True}, {"summary": "a\nb"}):
            payloads.append(json.dumps({TASK: ENTRY, OTHER: {**ENTRY, **change}}).encode())
        for raw in payloads:
            self.state.write_bytes(raw)
            with self.assertRaisesRegex(ValueError, "^Invalid quarantine; review the private state file$"):
                ops.release(self.logs, TASK)
            self.assertEqual(self.state.read_bytes(), raw)
        self.assertFalse(list(self.logs.glob("*.bak")))

    def test_failed_backup_or_replace_preserves_original(self):
        raw = json.dumps({TASK: ENTRY}).encode()
        self.state.write_bytes(raw)
        for target in (patch.object(ops, "_private_write", side_effect=OSError),
                       patch.object(Path, "replace", side_effect=OSError)):
            with target, self.assertRaises(OSError):
                ops.release(self.logs, TASK)
            self.assertEqual(self.state.read_bytes(), raw)
        self.assertEqual(len(list(self.logs.iterdir())), 2)

    def test_links_are_not_read_or_cleaned(self):
        target = self.logs / "other"
        target.write_text(json.dumps({TASK: ENTRY}))
        try:
            self.state.symlink_to(target)
            (self.logs / RUN).symlink_to(target)
        except OSError:
            self.skipTest("symlinks unavailable")
        with self.assertRaises(ValueError):
            ops.release(self.logs, TASK)
        with patch.object(ops, "MAX_RUNS", 0):
            ops.cleanup(self.logs, current="current")
        self.assertTrue((self.logs / RUN).is_symlink())
        self.assertIn("0 recent logs", ops.stats(self.logs))

    def test_record_is_bounded_and_does_not_copy_text(self):
        secret = "C3 FAIL: bearer fake-private-token\nPrompt: hello\033[31m " + "x" * 5000
        with patch.object(ops, "MAX_REJECTED", 2):
            for attempt in (1, 2, 8):
                result = ops.record_rejection(self.logs, TASK, BASE, attempt, "critic", secret)
                self.assertIn("C3", result)
        records = list(self.logs.glob("rejected-*.json"))
        self.assertEqual(len(records), 2)
        for path in records:
            data = path.read_text()
            self.assertLess(len(data), 512)
            self.assertNotRegex(data, "bearer|private|Prompt|hello|31m")
            self.assertEqual(json.loads(data)["reason"], result)
        for metadata in ((TASK, BASE, True, "critic"), (TASK, BASE, 9, "critic"),
                         ("invalid", BASE, 1, "gate"), (TASK, BASE, 1, secret)):
            with self.assertRaises(ValueError):
                ops.record_rejection(self.logs, *metadata, secret)
        self.assertEqual(len(list(self.logs.iterdir())), 2)

    def test_cleanup_only_owned_names_and_protects_current(self):
        protected = [RUN, RUN.replace("-v2", ""), "quarantine.json", "quarantine-abc.bak",
                     "rejected-not-owned.json", "runner.lock", RUN.replace("2026", "9999") + ".old",
                     RUN.replace("1215", "9999"), RUN.replace("427", "pid")]
        old = RUN.replace("2026", "2027")
        newest = RUN.replace("2026", "2028")
        for name in [*protected, old, newest]:
            (self.logs / name).touch()
        with patch.object(ops, "MAX_RUNS", 1):
            ops.cleanup(self.logs)
            self.assertTrue((self.logs / old).exists())
            ops.cleanup(self.logs, current=str(self.logs / RUN))
        self.assertEqual({p.name for p in self.logs.iterdir()}, {*protected, newest})

    def test_stats_model_totals_and_bad_data(self):
        row = dict(event="generation", model="Qwen/Qwen3", stop="stop",
                   input_tokens=12, output_tokens=3, elapsed_ms=99)
        lines = [row, dict(row, stop="length"), dict(row, model="local"),
                 dict(row, model="unsafe\ntext"), dict(row, elapsed_ms=False),
                 dict(row, event="start", prompt="private-text")]
        (self.logs / RUN).write_bytes(b"\xff\n" + b"\n".join(json.dumps(x).encode() for x in lines))
        (self.logs / RUN.replace("-v2", "")).write_bytes(b"x" * (2 * 1024 * 1024 + 1))
        (self.logs / "other.log").write_text(json.dumps(row))
        result = ops.stats(self.logs)
        self.assertIn("2 recent logs", result)
        self.assertIn("oversized files: 4", result)
        self.assertIn("Qwen/Qwen3: calls=2 input_tokens=24 output_tokens=6 elapsed_ms=198", result)
        self.assertIn("stop:length=1 stop:stop=1", result)
        self.assertIn("local: calls=1", result)
        self.assertNotRegex(result, "unsafe|private-text")
