"""Offline CLI regression tests. No services, real keys or checkout writes."""

import contextlib
import importlib.util
import io
import json
import os
from pathlib import Path
import sys
import tempfile
import unittest
from unittest.mock import patch


TOOLS = Path(__file__).resolve().parents[2] / "execution-plan" / "tools"


def load(name):
    spec = importlib.util.spec_from_file_location(name, TOOLS / (name + ".py"))
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    return module


wizard = load("start_here")
stig = load("stig_reference_builder")
cve = load("cve_reference_builder")
variance = load("generate_variance")


def cli(module, *args):
    with patch.object(sys, "argv", [module.__name__, *map(str, args)]):
        module.main()


class OfflineTests(unittest.TestCase):
    def setUp(self):
        self.stack = contextlib.ExitStack()
        self.addCleanup(self.stack.close)
        enter = self.stack.enter_context
        self.root = Path(enter(tempfile.TemporaryDirectory()))
        self.output = self.root / "cache.json"
        self.roles = self.root / "role_assignments.local.json"
        self.key = self.root / "key.txt"
        self.log = enter(contextlib.redirect_stdout(io.StringIO()))
        enter(contextlib.redirect_stderr(self.log))
        enter(patch.multiple(wizard, DATA_DIR=self.root, REPO_ROOT=self.root,
                             STIG_INTAKE_DIR=self.root / "intake", NVD_API_KEY_FILE=self.key))
        enter(patch.dict(os.environ, {"NVD_API_KEY": ""}))
        self.network = enter(patch("urllib.request.urlopen", side_effect=AssertionError("network")))
        self.child = enter(patch("subprocess.run"))
        self.child.return_value.returncode = 0

    def tearDown(self):
        self.network.assert_not_called()

    def test_offline(self):
        with patch("builtins.input", return_value=""):
            cli(wizard, "--offline", "--check-only")
            cli(wizard, "--offline")
        self.child.assert_not_called()
        self.assertFalse(list(self.root.iterdir()))

    def test_roles_merge_and_noop(self):
        first, second = wizard.ROLE_GROUPS[0][1][:2]
        self.roles.write_text(json.dumps({"assignments": {first: "old"}, "note": "retain"}))
        with patch("builtins.input", side_effect=["y", "", "new"] + [""] * (wizard.TOTAL_ROLE_COUNT - 2)):
            wizard.assign_roles()
        saved = self.roles.read_bytes()
        data = json.loads(saved)
        self.assertEqual(data["assignments"], {first: "old", second: "new"})
        self.assertEqual(data["note"], "retain")
        with patch("builtins.input", side_effect=["y"] + [""] * wizard.TOTAL_ROLE_COUNT):
            wizard.assign_roles()
        self.assertEqual(self.roles.read_bytes(), saved)

    def test_invalid_roles_preserved(self):
        for invalid in ("{", "[]", '{"assignments": null}'):
            self.roles.write_text(invalid)
            with patch("builtins.input", return_value="y"), self.assertRaises(SystemExit):
                wizard.assign_roles()
            self.assertEqual(self.roles.read_text(), invalid)

    def test_eof_aborts_roles_and_sample(self):
        with patch("builtins.input", side_effect=["y", "unfinished", EOFError]), self.assertRaises(SystemExit):
            cli(wizard, "--offline")
        self.assertFalse(self.roles.exists())
        with patch.object(wizard, "_pick_sample_id", return_value=("V-123456", "STIG")):
            with patch("builtins.input", side_effect=["y", EOFError]), self.assertRaises(SystemExit):
                wizard.generate_sample()
        self.child.assert_not_called()

    def test_key_is_opt_in_and_environment_only(self):
        with patch.object(sys.stdin, "isatty", return_value=True), \
                patch("getpass.getpass", return_value="dummy-secret"), \
                patch("builtins.input", side_effect=["", "yes"]):
            key = wizard.get_or_prompt_nvd_api_key()
            self.assertFalse(self.key.exists())
            wizard.get_or_prompt_nvd_api_key()
        if os.name == "posix":
            self.assertEqual(self.key.stat().st_mode & 0o077, 0)
        with patch("builtins.input", return_value="CVE-2000-0001"):
            wizard.setup_cve()
        args, kwargs = self.child.call_args
        self.assertEqual(kwargs["env"]["NVD_API_KEY"], key)
        self.assertNotIn(key, str(args))
        self.assertNotIn(key, self.log.getvalue())

    def assert_preserved(self, module, *args):
        before = b'{"findings":{"existing":{}},"last_full_mirror_at":"2025-01-01T00:00:00Z"}'
        self.output.write_bytes(before)
        with self.assertRaises(SystemExit) as raised:
            cli(module, *args, "--output", self.output)
        self.assertNotIn(raised.exception.code, (None, 0))
        self.assertEqual(self.output.read_bytes(), before)
        self.assertNotIn("resume with", self.log.getvalue().lower())

    def test_empty_stig(self):
        self.assert_preserved(stig, "build", "--intake-dir", self.root)
        for content in ("<Benchmark/>", "<broken"):
            (self.root / "test.xml").write_text(content)
            self.assert_preserved(stig, "build", "--intake-dir", self.root)

    def test_wrong_target(self):
        wrong = {"vulnerabilities": [{"cve": {"id": "CVE-2000-0002"}}]}
        with patch.object(cve, "_fetch_page", return_value=wrong):
            self.assert_preserved(cve, "fetch", "--id", "CVE-2000-0001")

    def test_partial_batch(self):
        ids = self.root / "ids.txt"
        ids.write_text("CVE-2000-0001\nCVE-2000-0002\n")
        with patch.object(cve, "fetch_cve", side_effect=[{"cve_id": "CVE-2000-0001"}, None]):
            self.assert_preserved(cve, "fetch-list", "--file", ids, "--delay", 0)

    def test_community_partial_and_complete(self):
        with patch.object(cve, "_community_feed_years", return_value=[2000, 2001]):
            first = ([{"id": "CVE-2000-0001"}], True)
            with patch.object(cve, "_fetch_community_year", side_effect=[first, ([], False)]):
                self.assert_preserved(cve, "mirror", "--source", "community-bulk", "--year-retry-passes", 0)
            with patch.object(cve, "_fetch_community_year", side_effect=[first, ([{"id": "CVE-2001-0001"}], True)]):
                cli(cve, "mirror", "--source", "community-bulk", "--output", self.output)
        saved = json.loads(self.output.read_text())
        self.assertEqual(saved["source"], cve.COMMUNITY_FEED_LABEL)
        self.assertEqual(saved["finding_count"], 2)
        with self.assertRaises(SystemExit):
            cli(cve, "mirror-update", "--output", self.output)
        self.assertEqual(json.loads(self.output.read_text()), saved)

    def test_failed_capped_and_offset_mirrors(self):
        page = {"totalResults": 2, "vulnerabilities": [{"cve": {"id": "CVE-2000-0001"}}]}
        with patch.object(cve, "RESULTS_PER_PAGE", 1):
            for command in ("mirror", "mirror-update"):
                with patch.object(cve, "_fetch_page", return_value=page):
                    self.assert_preserved(cve, command, "--max-pages", 1, "--delay", 0)
                with patch.object(cve, "_fetch_page", side_effect=[page, TimeoutError()]):
                    self.assert_preserved(cve, command, "--delay", 0)
        self.assert_preserved(cve, "mirror", "--start-index", 50)
        with patch.object(cve, "_fetch_page", return_value={"totalResults": 0, "vulnerabilities": []}):
            self.assert_preserved(cve, "mirror")

    def test_full_and_empty_increment(self):
        page = {"totalResults": 1, "vulnerabilities": [{"cve": {"id": "CVE-2000-0001"}}]}
        with patch.object(cve, "_fetch_page", side_effect=[page, {"totalResults": 0, "vulnerabilities": []}]):
            cli(cve, "mirror", "--output", self.output)
            cli(cve, "mirror-update", "--output", self.output)
        saved = json.loads(self.output.read_text())
        self.assertEqual(saved["finding_count"], 1)
        self.assertIn("last_incremental_update_at", saved)

    def test_authority_and_routing_both_formats(self):
        ident = "CVE-2000-0001"
        finding = cve.parse_nvd_record({"id": ident})
        for cat, role in (("CAT I", "AO / DAO"), ("CAT II", "ISSM"), ("CAT III", "ISSO")):
            finding["cat"] = cat
            self.output.write_text(json.dumps({"findings": {ident: finding}}))
            cli(variance, "--id", ident, "--reference-db", self.output, "--output-dir", self.root)
            records = list((self.root / "CVE").iterdir())
            self.assertEqual({r.suffix for r in records}, {".md", ".html"})
            for path in records:
                doc = path.read_text(encoding="utf-8")
                self.assertIn("Authority reference (required for formal risk acceptance)", doc)
                self.assertIn("does not grant formal risk acceptance authority", doc)
                self.assertIn(role, next(line for line in doc.splitlines() if "Accountable (operational routing)" in line))
                path.unlink()
