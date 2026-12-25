"""Check the committed control crosswalk without rewriting the checkout."""

from contextlib import redirect_stdout
from io import StringIO
from pathlib import Path
import sys
import tempfile
import unittest
from unittest.mock import patch


PLAN = Path(__file__).resolve().parents[2] / "execution-plan"
with patch.object(sys, "path", [str(PLAN / "tools"), *sys.path]):
    import build_control_language_crosswalk as crosswalk


class CrosswalkTest(unittest.TestCase):
    def test_committed_crosswalk_matches_calendar(self):
        committed = PLAN / "CONTROL-LANGUAGE-CROSSWALK.md"
        with tempfile.TemporaryDirectory() as directory:
            rendered = Path(directory) / committed.name
            with patch.object(crosswalk, "OUT_FILE", str(rendered)), redirect_stdout(StringIO()):
                crosswalk.main()
            # read_text uses universal newlines; preserve all other whitespace.
            self.assertEqual(
                committed.read_text(encoding="utf-8"),
                rendered.read_text(encoding="utf-8"),
                "Regenerate with python3 execution-plan/tools/build_control_language_crosswalk.py",
            )
