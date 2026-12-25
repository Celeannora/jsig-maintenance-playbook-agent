"""Exercise the repository gates exclusively in disposable fixtures."""
import json
import os
from pathlib import Path
import shutil
import subprocess
import sys
import tempfile
import unittest

REPO = Path(__file__).resolve().parents[2]


class RegistryTests(unittest.TestCase):
    def setUp(self):
        temp = tempfile.TemporaryDirectory()
        self.addCleanup(temp.cleanup)
        self.root = Path(temp.name)
        self.plan = self.root / "execution-plan"
        self.tools = self.plan / "tools"
        self.registry = self.tools / "card_registry.json"
        self.cards = self.plan / "mrc-cards"
        (self.tools / "data").mkdir(parents=True)
        src = REPO / "execution-plan"
        shutil.copy2(REPO / "MAINTENANCE-PLAN.md", self.root)
        for path in src.glob("*TASKING.md"):
            shutil.copy2(path, self.plan)
        for name in ("mrc-cards", "runbooks"):
            shutil.copytree(src / name, self.plan / name,
                            ignore=shutil.ignore_patterns("*.docx", "*.pdf", "__pycache__"))
        for path in (src / "tools").glob("*.py"):
            shutil.copy2(path, self.tools)
        for name in ("card_registry.json", "data/control_title_index.json", "data/role_task_index.json"):
            shutil.copy2(src / "tools" / name, self.tools / name)

    def command(self, tool, *args, success=True, **env):
        result = subprocess.run(
            [sys.executable, "-B", str(self.tools / (tool + ".py")), *args],
            cwd=self.root, capture_output=True, encoding="cp1252", errors="replace",
            env={**os.environ, "PYTHONIOENCODING": "cp1252", **env},
        )
        message = result.stdout + result.stderr
        self.assertEqual(result.returncode, 0 if success else 1, message)
        self.assertNotIn("Traceback", message)
        return message

    def test_generators_preserve_authored_bytes_and_converge(self):
        self.command("card_registry", "--check")
        sentinel = self.cards / "ops/MRC-OPS-001.md"
        sentinel.write_bytes(sentinel.read_bytes() + b"\r\nAuthored sentinel\r\n")
        before = {p: p.read_bytes() for p in self.cards.rglob("*.md")}
        for generator in ("build_mrc_cards", "build_operational_tasking", "build_network_infra_tasking"):
            self.command(generator)
        self.command("card_registry", "--sync")
        self.command("card_registry", "--check")
        self.assertEqual(before, {p: p.read_bytes() for p in self.cards.rglob("*.md")})

    def test_generators_use_registry_base_under_path_alias(self):
        # A second spelling, like Windows short temp paths, without requiring
        # symlink privileges. Each generator must produce the expected index key.
        alias = self.tools / ".." / "tools"
        script = """
import runpy, sys
from pathlib import Path
tools = Path(sys.argv[1])
sys.path.insert(0, str(tools))
import card_registry
records = card_registry.load_registry()
for family, (_, _, name) in card_registry.FAMILIES.items():
    module = runpy.run_path(str(tools / (name + ".py")))
    index = card_registry.CARDS / family / "INDEX.md"
    if index not in module["outputs"](records):
        sys.exit(name + " missing canonical index " + str(index))
"""
        result = subprocess.run([sys.executable, "-B", "-c", script, str(alias)],
                                cwd=self.root, capture_output=True, text=True)
        self.assertEqual(result.returncode, 0, result.stderr)

    def test_unregistered_card_and_ownership_mismatch_stop_before_writes(self):
        unknown = self.cards / "master/MRC-999.md"
        unknown.write_bytes(b"Do not delete")
        self.command("build_mrc_cards", success=False)
        self.assertEqual(unknown.read_bytes(), b"Do not delete")
        unknown.unlink()
        authored = self.cards / "master/MRC-001.md"
        before = authored.read_bytes()
        records = json.loads(self.registry.read_text(encoding="utf-8"))
        records["MRC-001"]["status"] = "Stub"
        self.registry.write_text(json.dumps(records), encoding="utf-8")
        self.command("card_registry", "--sync", success=False)
        self.assertEqual(authored.read_bytes(), before)
        authored.unlink()
        records["MRC-001"]["status"] = "Draft"
        self.registry.write_text(json.dumps(records), encoding="utf-8")
        self.command("build_mrc_cards", success=False)
        self.assertFalse(authored.exists())

    def test_status_script_and_pattern_drift(self):
        readme = self.cards / "README.md"
        readme.write_bytes(b"stale")
        self.command("card_registry", "--check", success=False)
        self.assertEqual(readme.read_bytes(), b"stale")
        self.command("card_registry", "--sync")
        self.command("card_registry", "--check")
        records = json.loads(self.registry.read_text(encoding="utf-8"))
        del records["MRC-111"]["heuristic_pattern"]
        self.registry.write_text(json.dumps(records), encoding="utf-8")
        self.assertIn("heuristic_pattern", self.command("card_registry", "--check", success=False))
        shutil.copy2(REPO / "execution-plan/tools/card_registry.json", self.registry)
        (self.cards / "scripts/MRC-OPS-001.ps1").unlink()
        self.assertIn("script", self.command("card_registry", "--check", success=False))

    def test_promotion_requires_authored_card(self):
        records = json.loads(self.registry.read_text(encoding="utf-8"))
        key = next((k for k, v in records.items() if k.startswith("MRC-NET-") and v["status"] == "Stub"), None)
        if not key:
            self.skipTest("all network cards are authored")
        number = str(int(key[-3:]))
        self.command("card_registry", "--promote-net", number, success=False)
        card = self.cards / "network-infra" / (key + ".md")
        lines = card.read_text(encoding="utf-8").splitlines()
        lines[2] = "> **Draft status** test fixture"
        card.write_text("\n".join(lines) + "\n", encoding="utf-8")
        before = card.read_bytes()
        self.command("card_registry", "--promote-net", number)
        self.command("card_registry", "--check")
        self.command("build_network_infra_tasking")
        self.assertEqual(card.read_bytes(), before)
        index = (card.parent / "INDEX.md").read_text(encoding="utf-8")
        promoted = next(row for row in index.splitlines() if row.startswith(f"| [{key}]"))
        self.assertTrue(promoted.endswith("| Draft (grounded — Approach A) |"))
        self.assertEqual(index.count("Draft (hand-authored, grounded — Approach A)"), 2)
        self.assertEqual(json.loads(self.registry.read_text(encoding="utf-8"))[key]["status"], "Draft")

    def test_missing_card_and_duplicate_calendar_task(self):
        self.command("check_cadence")
        (self.cards / "master/MRC-001.md").unlink()
        self.assertIn("missing card", self.command("check_cadence", success=False))
        calendar = self.plan / "NETWORK-INFRASTRUCTURE-TASKING.md"
        calendar.write_bytes(calendar.read_bytes().replace(b"| 2 | Weekly", b"| 1 | Weekly"))
        self.assertIn("duplicate task", self.command("check_cadence", success=False))

    def test_links_portability_and_fence_line_numbers(self):
        shutil.rmtree(self.plan / "mrc-cards")
        shutil.rmtree(self.plan / "runbooks")
        for path in self.root.rglob("*.md"):
            path.unlink()
        (self.root / "test.md").write_text(
            "~~~\n[ignored](bad)\n~~~\n[bad](dir%5Cfile)\n[out](../)\n", encoding="utf-8")
        report = self.command("check_links", success=False)
        self.assertIn("test.md:4: [nonportable", report)
        self.assertIn("test.md:5: [outside", report)
        self.assertNotIn("test.md:2:", report)

    def test_manifest_strict_requires_git_and_safe_paths(self):
        manifest = self.root / "manifest.txt"
        manifest.write_bytes(b"manifest.txt\n")
        self.command("check_manifest", PATH="")
        self.assertIn("requires git", self.command("check_manifest", "--strict", PATH="", success=False))
        manifest.write_bytes(b"../outside\nmanifest.txt\n")
        self.assertIn("unsafe manifest", self.command("check_manifest", PATH="", success=False))
