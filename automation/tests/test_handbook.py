"""Optional renderer tests using disposable cards, never the tracked handbooks."""
import importlib.util
import tempfile
import unittest
from io import BytesIO
from pathlib import Path
from unittest.mock import patch
from zipfile import ZipFile


@unittest.skipUnless(importlib.util.find_spec("docx"), "install requirements-handbook.txt")
class HandbookTests(unittest.TestCase):
    def setUp(self):
        path = Path(__file__).resolve().parents[2] / "execution-plan/tools/render_mrc_handbook.py"
        spec = importlib.util.spec_from_file_location("handbook", path)
        self.renderer = importlib.util.module_from_spec(spec)
        spec.loader.exec_module(self.renderer)
        temp = tempfile.TemporaryDirectory()
        self.addCleanup(temp.cleanup)
        self.root = Path(temp.name)
        self.family = dict(self.renderer.FAMILIES[0], dir=str(self.root))
        self.index = self.root / "INDEX.md"
        self.row = "| [MRC-001](MRC-001.md) | Task |\n"
        self.index.write_text(self.row + "| [MRC-OPS-001](../ops/MRC-OPS-001.md) | Other |\n")
        self.card = self.root / "MRC-001.md"
        self.card.write_text("# MRC-001 Task\n## 1. Action\nCheck.\n")

    def test_count_and_navigation(self):
        data, count = self.renderer.build_handbook(self.family)
        self.assertEqual(count, 1)
        with ZipFile(BytesIO(data)) as book:
            xml = book.read("word/document.xml").decode()
        self.assertIn("1 JSIG-Driven Tasks", xml)
        self.assertIn('w:anchor="card_0"', xml)
        self.assertIn('w:name="card_0"', xml)
        self.assertEqual(xml.count("MRC-001 Task"), 2)

    def test_invalid_sources(self):
        self.index.write_text(self.row * 2)
        with self.assertRaisesRegex(ValueError, "index mismatch"):
            self.renderer.load_cards(self.family)
        self.index.write_text(self.row)
        self.card.write_text("# MRC-002 Other\n## 1. Action\n")
        with self.assertRaisesRegex(ValueError, "title"):
            self.renderer.load_cards(self.family)
        self.card.unlink()
        with self.assertRaisesRegex(ValueError, "index mismatch"):
            self.renderer.load_cards(self.family)

    def test_check_is_read_only_and_detects_body_drift(self):
        output = self.root / self.family["out"]
        with patch.object(self.renderer, "FAMILIES", [self.family]):
            self.assertEqual(self.renderer.main(["--check"]), 1)
            self.assertFalse(output.exists())
            self.assertEqual(self.renderer.main([]), 0)
            original = output.read_bytes()
            self.assertEqual(self.renderer.main(["--check"]), 0)
            self.card.write_text(self.card.read_text() + "Changed.\n")
            self.assertEqual(self.renderer.main(["--check"]), 1)
            self.assertEqual(output.read_bytes(), original)
