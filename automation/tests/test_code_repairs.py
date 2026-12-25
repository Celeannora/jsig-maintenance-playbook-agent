"""Offline tests. No project code is imported from, or run in, repair targets."""

import codecs
import os
from pathlib import Path
import shutil
import subprocess
import sys
import tempfile
import unittest

ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT / "automation"))
import code_repairs as repairs

PY, *SCRIPTS = repairs.paths()
OLD = b"Add-Content -LiteralPath $OutputPath -Value $Line"
NEW = OLD + b" -Encoding UTF8"
TABLE = b"Detail -AutoSize | Out-String"
WRAPPED = b"Detail -AutoSize -Wrap | Out-String -Width 240"


def baseline(path):
    # These tests must work after any number of successful maintenance jobs.
    data = (ROOT / path).read_bytes()
    if path == PY:
        for name in (b"path", b"db_path"):
            data = data.replace(b"json.loads(" + name + b'.read_text(encoding="utf-8"))',
                                b"json.loads(" + name + b".read_text())")
        return data
    return data.replace(NEW, OLD).replace(WRAPPED, TABLE)


class CodeRepairs(unittest.TestCase):
    def test_scope_and_metadata(self):
        self.assertEqual(PY, "execution-plan/tools/start_here.py")
        self.assertEqual(len(set(SCRIPTS)), 77)
        for path in repairs.paths():
            info = repairs.info(path)
            self.assertEqual(set(info), {"recipe", "priority", "title", "evidence",
                                         "steelman", "acceptance", "preserve"})
            self.assertRegex(info["recipe"], r"^[a-z]+(-[a-z0-9]+)+$")
            self.assertIn(info["priority"], range(1, 6))
            self.assertTrue(all(info.values()))
        for path in ("../" + PY, PY.upper(), SCRIPTS[0].replace("001", "022"), "other.py"):
            self.assertIsNone(repairs.repair(path, baseline(PY)))
            for func in (repairs.info, repairs.examples):
                with self.assertRaises(ValueError):
                    func(path)

    def check_delta(self, path, before):
        after = repairs.repair(path, before)
        self.assertIsInstance(after, bytes)
        old, new = repairs.examples(path)
        self.assertIn(old.encode(), before)
        self.assertIn(new.encode(), after)
        repairs.verify(path, before, after)
        self.assertIsNone(repairs.repair(path, after))
        for wrong in (before, after + b" ", after[1:]):
            with self.assertRaises(ValueError):
                repairs.verify(path, before, wrong)
        with self.assertRaises(ValueError):
            repairs.verify(path, after, after)
        return after

    def test_python_four_sites_preserve_other_reads(self):
        before = baseline(PY)
        after = self.check_delta(PY, before)
        self.assertEqual(before.count(b".read_text()") - after.count(b".read_text()"), 4)
        self.assertIn(b"NVD_API_KEY_FILE.read_text().strip()", after)
        self.assertEqual(after, before.replace(
            b"path.read_text())", b'path.read_text(encoding="utf-8"))'))
        partial = before.replace(b"path.read_text())", b'path.read_text(encoding="utf-8"))', 1)
        self.assertIsNone(repairs.repair(PY, partial))
        with self.assertRaises(ValueError):
            repairs.verify(PY, before, partial)

    def test_known_helpers_and_independent_wrap(self):
        for path in SCRIPTS:
            with self.subTest(path=path):
                before = baseline(path)
                after = self.check_delta(path, before)
                self.assertEqual(after, before.replace(OLD, NEW))
                if TABLE in before:
                    self.assertEqual(repairs.repair(path, before.replace(TABLE, WRAPPED)),
                                     after.replace(TABLE, WRAPPED))

    def test_checkout_variants(self):
        for path in (PY, SCRIPTS[0], SCRIPTS[-1]):
            data = repairs.normalized_ps(baseline(path))
            expected = repairs.repair(path, data)
            for bom in (b"", codecs.BOM_UTF8):
                for newline in (b"\n", b"\r\n"):
                    before = bom + data.replace(b"\n", newline)
                    after = self.check_delta(path, before)
                    self.assertEqual(after, bom + expected.replace(b"\n", newline))

    def test_drift_wrong_file_and_decoy_body(self):
        ps = SCRIPTS[0]
        data = baseline(ps)
        for before in (baseline(SCRIPTS[1]), data + OLD, b"<#\n" + data + b"\n#>",
                       data.replace(b"New-Item -ItemType File", b"# removed"),
                       data.replace(OLD, OLD + b" -Encoding ASCII"), data + b"\xff"):
            self.assertIsNone(repairs.repair(ps, before))
            with self.assertRaises(ValueError):
                repairs.verify(ps, before, before.replace(OLD, NEW))
        self.assertIsNone(repairs.repair(PY, baseline(PY) + b"\n# unreviewed\n"))

    def test_synthetic_python_unicode(self):
        # Fixed trusted fixture, never eval or execute text from start_here.py.
        with tempfile.TemporaryDirectory() as directory:
            path = Path(directory) / "sample.json"
            path.write_bytes('{"label":"東京"}'.encode())
            fixture = r'''
import json, sys
from pathlib import Path
path = Path(sys.argv[1])
assert json.loads(path.read_text(encoding="utf-8")) == {"label": "\u6771\u4eac"}
if sys.getfilesystemencoding() == "ascii":
    try:
        json.loads(path.read_text())
    except UnicodeDecodeError:
        pass
    else:
        raise AssertionError("Expected locale-default failure under ASCII")
for bad in (b"{", b"\xff"):
    path.write_bytes(bad)
    try:
        json.loads(path.read_text(encoding="utf-8"))
    except (json.JSONDecodeError, UnicodeDecodeError):
        pass
    else:
        raise AssertionError("Malformed JSON was accepted")
path.unlink()
try:
    json.loads(path.read_text(encoding="utf-8"))
except FileNotFoundError:
    pass
else:
    raise AssertionError("Missing file was accepted")
'''
            subprocess.run([sys.executable, "-I", "-B", "-X", "utf8=0", "-c", fixture, str(path)],
                           cwd=directory, env=dict(os.environ, LC_ALL="C", PYTHONCOERCECLOCALE="0"),
                           check=True, timeout=15)

    @unittest.skipUnless(shutil.which("pwsh"), "pwsh unavailable; static PowerShell checks only")
    def test_synthetic_powershell_unicode(self):
        # Only this fixed, synthetic helper runs. No script path or repo bytes
        # ever become a command, an argument or a PowerShell expression.
        fixture = r'''
$ErrorActionPreference = 'Stop'
$OutputPath = Join-Path (Get-Location) 'sample[1].txt'
function Write-ReportLine {
    param([string] $Line)
    Add-Content -LiteralPath $OutputPath -Value $Line -Encoding UTF8
}
New-Item -ItemType File -Path $OutputPath -Force | Out-Null
Write-ReportLine "ASCII"
Write-ReportLine ""
Write-ReportLine "東京 café"
'''
        self.assertIn(NEW, fixture.encode())
        with tempfile.TemporaryDirectory() as directory:
            subprocess.run([shutil.which("pwsh"), "-NoLogo", "-NonInteractive", "-NoProfile",
                            "-Command", fixture], cwd=directory, timeout=20, check=True,
                           env=dict(os.environ, POWERSHELL_TELEMETRY_OPTOUT="1"))
            result = (Path(directory) / "sample[1].txt").read_bytes()
            self.assertEqual(result.decode("utf-8-sig"), os.linesep.join(["ASCII", "", "東京 café", ""]))
