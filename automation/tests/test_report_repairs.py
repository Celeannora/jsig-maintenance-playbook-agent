"""Exercise only reviewed variance code and static, synthetic formatting probes."""

import codecs
import hashlib
from pathlib import Path
import subprocess
import sys
import unittest
from unittest.mock import patch

ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT / "automation"))
import code_repairs as code
import report_repairs as reports


def baseline(path):
    """Tests keep working after publication. Recover in memory, never edit checkout."""
    raw = (ROOT / path).read_bytes().replace(b"\r\n", b"\n")
    if hashlib.sha256(raw).hexdigest() != reports.BASES[path]:
        for old, new in reversed(reports._CHANGES[path]):
            raw = raw.replace(new, old, 1)
    if hashlib.sha256(raw).hexdigest() != reports.BASES[path]:
        raise ValueError("Fixture does not match the pinned report source")
    return raw


class ReportRepairTests(unittest.TestCase):
    def test_variance_all_types_formats_and_output_roots(self):
        path = reports.GENERATOR
        for eol in (b"\n", b"\r\n"):
            before = baseline(path).replace(b"\n", eol)
            after = reports.repair(path, before)
            self.assertEqual(after.count(eol), before.count(eol) + 10)
            self.assertNotIn(b"\r\r", after)
            self.assertIn(b"{ctx['record_location']}", after)
            self.assertIn(b"{esc(ctx['record_location'])}", after)
            self.assertEqual(before.split(b"def _write_record(")[1], after.split(b"def _write_record(")[1])
            # The isolated probe checks both files against their real locations
            # for STIG/CVE/Nessus x md/html/both x default/custom output.
            reports.verify(path, before, after)
            self.assertIsNone(reports.repair(path, after))

    def test_template_changes_only_one_row(self):
        path = reports.TEMPLATE
        before = baseline(path)
        after = reports.repair(path, before)
        reports.verify(path, before, after)
        old, new = reports.examples(path)
        self.assertEqual(after.replace(new.encode(), old.encode()), before)
        self.assertIn(b"HTML-only", after)
        self.assertIn(b"<Variance Record ID>.md`. Use the finding", after)
        self.assertIsNone(reports.repair(path, after))

    def test_drift_and_tampering_never_reach_interpreter(self):
        with patch.object(subprocess, "run") as launch:
            for path in reports.BASES:
                before = baseline(path)
                after = reports.repair(path, before)
                for bad in (before + b"\n", before[:-3], before.replace(b"\n", b"\r\n", 1)):
                    self.assertIsNone(reports.repair(path, bad))
                    with self.assertRaises(ValueError):
                        reports.verify(path, bad, after)
                for bad in (before, after + b"print(123)", b"", None):
                    with self.assertRaises(ValueError):
                        reports.verify(path, before, bad)
                self.assertIsNone(reports.repair("../" + path, before))
            launch.assert_not_called()

    def test_known_scripts_commute_with_utf8_repair(self):
        self.assertNotIn(reports.SUMMARY_ONLY, reports.paths())
        self.assertEqual(len(reports.paths()), 78)
        with patch.object(reports, "_shell", return_value="fixture"), patch.object(subprocess, "run") as run:
            for path in reports.paths():
                metadata = reports.info(path)
                self.assertEqual(set(metadata), set("recipe priority title evidence steelman acceptance preserve".split()))
                self.assertRegex(metadata["recipe"], r"^[a-z]+(-[a-z]+)+$")
                if path in reports.BASES:
                    continue
                raw = code.normalized_ps((ROOT / path).read_bytes())
                raw = raw.replace(reports.NEW_WRAP, reports.OLD_WRAP).replace(code.NEW_APPEND, code.OLD_APPEND)
                self.assertEqual(hashlib.sha256(raw).hexdigest(), code.PS_HASHES[path])
                before = codecs.BOM_UTF8 + raw.replace(b"\n", b"\r\n")
                wrapped = reports.repair(path, before)
                self.assertIsNotNone(wrapped, path)
                self.assertEqual(wrapped.replace(reports.NEW_WRAP, reports.OLD_WRAP), before)
                self.assertIsNone(reports.repair(path, wrapped))
                self.assertIsNone(reports.repair(path, before + b"\n"))
                combined = reports.repair(path, code.repair(path, before))
                self.assertIsNotNone(combined, path)
                self.assertEqual(combined, code.repair(path, wrapped))
            run.assert_not_called()

    def test_missing_shell_or_failed_proof_refuses_change(self):
        path = reports.paths()[2]
        raw = (ROOT / path).read_bytes().replace(reports.NEW_WRAP, reports.OLD_WRAP)
        with patch.object(reports, "_shell", return_value=None):
            self.assertIsNone(reports.repair(path, raw))
        with patch.object(reports, "_shell", return_value="fixture"):
            after = reports.repair(path, raw)
            with patch.object(subprocess, "run", return_value=subprocess.CompletedProcess([], 1)) as run:
                with self.assertRaises(ValueError):
                    reports.verify(path, raw, after + b"\n")
                run.assert_not_called()
                with self.assertRaises(ValueError):
                    reports.verify(path, raw, after)
                self.assertEqual(run.call_args.kwargs["input"], after)
                self.assertEqual(run.call_args.args[0][-1], reports._WRAP_CHECK)

    @unittest.skipUnless(reports._shell(), "PowerShell unavailable; report wrap recipe disabled")
    def test_real_parser_and_synthetic_formatting_only(self):
        path = reports.paths()[2]
        before = (ROOT / path).read_bytes().replace(reports.NEW_WRAP, reports.OLD_WRAP)
        reports.verify(path, before, reports.repair(path, before))
