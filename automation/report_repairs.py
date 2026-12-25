"""Pinned, presentation-only transforms. No checkout writes or model inputs."""

import hashlib
import os
from pathlib import Path
import shutil
import subprocess
import sys
import tempfile


GENERATOR = "execution-plan/tools/generate_variance.py"
TEMPLATE = "execution-plan/templates/VARIANCE-RISK-ACCEPTANCE-TEMPLATE.md"
BASES = {
    GENERATOR: "8b67c4dc834002b36562d254e530804c58ed2d0db27d5f32d88615f90b197eaf",
    TEMPLATE: "ef9ecfb22d380941a238f52fb328ae436e95522d0729d84f10cedd7231c95192",
}
GENERATOR_RESULT = "98ba5cc6f24ddb4fc41d649cb021f42af150472dd1e1cdf590f3b9e11bec529c"
OLD_WRAP = b"Detail -AutoSize | Out-String"
NEW_WRAP = b"Detail -AutoSize -Wrap | Out-String -Width 240"
SUMMARY_ONLY = "execution-plan/mrc-cards/scripts/MRC-OPS-002.ps1"  # No Detail column.

_LOCATION = b'''    # Markdown is authoritative when both formats are written. Do not publish
    # the operator's local directory in a portable report.
    extension = "html" if args.format == "html" else "md"
    relative = f"{ID_TYPE_SUBFOLDER[id_type]}/{record_id}.{extension}"
    if os.path.abspath(args.output_dir) == os.path.abspath(DEFAULT_OUTPUT_DIR):
        record_location = "execution-plan/variance-records/" + relative
    else:
        record_location = "Relative to output directory: " + relative

'''
_ID = b'    record_id = f"VAR-{id_value}-{asset_safe}-{detection_date.strftime(\'%Y%m%d\')}"\n\n'
_CHANGES = {
    GENERATOR: (
        (_ID, _ID + _LOCATION),
        (b'        "record_id": record_id,', b'        "record_id": record_id,\n        "record_location": record_location,'),
        (b"execution-plan/variance-records/{record_id}.md", b"{ctx['record_location']}"),
        (b"execution-plan/variance-records/{esc(record_id)}.md", b"{esc(ctx['record_location'])}"),
    ),
    TEMPLATE: (
        (b"` (subfolder matches the finding type)",
         b"`. Use the finding type subfolder. Cite the Markdown record when present, or `.html` for HTML-only output. "
         b"For a custom output directory, give the path relative to that directory."),
    ),
}


def paths():
    from code_repairs import PS_HASHES
    return (GENERATOR, TEMPLATE, *(p for p in sorted(PS_HASHES) if p != SUMMARY_ONLY))


def info(path):
    if path == GENERATOR:
        return dict(recipe="variance-record-location", priority=1,
                    title="Point variance reports to the record actually written",
                    evidence="HTML-only CVE output cites a flat .md path instead of CVE/<record>.html.",
                    steelman="Markdown is authoritative when both formats exist, not when it was never written.",
                    acceptance="Check all three type folders, three format modes and both output roots against emitted files.",
                    preserve="Keep authority, evidence fields, filenames, write and overwrite behavior unchanged.")
    if path == TEMPLATE:
        return dict(recipe="variance-template-location", priority=2,
                    title="Clarify variance template filing instructions",
                    evidence="The template shows only .md even for a standalone HTML record.",
                    steelman="Keep the canonical Markdown example for the default dual-format run.",
                    acceptance="Name HTML-only output and custom-root relative paths in the existing location row.",
                    preserve="Keep the template fields, approval language and evidence path intact.")
    if path not in paths():
        raise ValueError("Unsupported report target")
    return dict(recipe="ops-summary-wrap", priority=4,
                title="Wrap detailed check summaries at a fixed report width",
                evidence="A long Detail can lose its final words in an auto-sized table at console width.",
                steelman="The structured object retains Detail, but the filed text summary should too.",
                acceptance="Parse the script offline and retain both ends of a synthetic long Detail.",
                preserve="Keep every check, column, output encoding, object and exit condition unchanged.")


def examples(path: str) -> tuple[str, str]:
    if path == GENERATOR:
        return _CHANGES[path][-1][0].decode(), _LOCATION.decode().rstrip()
    if path == TEMPLATE:
        old, new = _CHANGES[path][0]
        return old.decode(), new.decode()
    if path not in paths():
        raise ValueError("Unsupported report target")
    return OLD_WRAP.decode(), NEW_WRAP.decode()


def _shell():
    # Avoid accepting a relative PATH or a local executable in the checkout.
    for name in ("pwsh", "powershell.exe"):
        found = shutil.which(name)
        if found and Path(found).is_absolute():
            if not Path(found).resolve().is_relative_to(Path(__file__).resolve().parents[1]):
                return found
    return None


def repair(path: str, before: bytes) -> bytes | None:
    if not isinstance(before, bytes):
        return None
    if path in BASES:
        source = before.replace(b"\r\n", b"\n")
        if hashlib.sha256(source).hexdigest() != BASES[path]:
            return None
        newline = b"\r\n" if b"\r\n" in before else b"\n"
        if source.replace(b"\n", newline) != before:
            return None
        for old, new in _CHANGES[path]:
            if source.count(old) != 1:
                return None
            source = source.replace(old, new)
        return source.replace(b"\n", newline)

    from code_repairs import NEW_APPEND, OLD_APPEND, PS_HASHES, normalized_ps
    if path not in PS_HASHES or path == SUMMARY_ONLY or not _shell():
        return None
    # The one permitted alternate source is the pinned UTF-8 writer repair.
    canonical = normalized_ps(before).replace(NEW_APPEND, OLD_APPEND)
    if hashlib.sha256(canonical).hexdigest() != PS_HASHES[path] or before.count(OLD_WRAP) != 1:
        return None
    return before.replace(OLD_WRAP, NEW_WRAP)


# Run only the exact derivative of the pinned source in an isolated
# interpreter, never a checkout import, an operator's file or a proposed patch.
_FIXTURE = '''
from pathlib import Path
from types import SimpleNamespace
import runpy

module = runpy.run_path("execution-plan/tools/generate_variance.py")
for kind, folder, key, identifier in (
        ("STIG", "STIG", "vuln_id", "V-000000"),
        ("CVE", "CVE", "cve_id", "CVE-2999-0000"),
        ("NESSUS", "Nessus", "plugin_id", "000000")):
    for custom in (False, True):
        for fmt in ("html", "md", "both"):
            root = Path("private fixture") if custom else Path("execution-plan/variance-records")
            args = SimpleNamespace(asset="SYNTHETIC", detection_date="2020-01-02",
                format=fmt, output_dir=str(root), system_scope="", detection_method="", preparer="")
            files = module["_write_record"]({key: identifier}, kind, args)
            record = "VAR-" + identifier + "-SYNTHETIC-20200102."
            extensions = ["md", "html"] if fmt == "both" else [fmt]
            actual = [root / folder / (record + ext) for ext in extensions]
            if [Path(p) for p in files] != actual or set(actual[0].parent.iterdir()) != set(actual):
                raise ValueError("Incorrect output files")
            prefix = "Relative to output directory: " if custom else "execution-plan/variance-records/"
            location = prefix + actual[0].relative_to(root).as_posix()
            for path in actual:
                doc = path.read_text(encoding="utf-8")
                row = ("| Repository Location | `" + location + "` |" if path.suffix == ".md" else
                       "<tr><th>Repository Location</th><td><code>" + location + "</code></td></tr>")
                if doc.count(row) != 1 or "private fixture" in doc:
                    raise ValueError("Incorrect report location")
                path.unlink()
'''

_WRAP_CHECK = r"""
$ErrorActionPreference = 'Stop'
$tokens = $null
$errors = $null
[Console]::InputEncoding = [System.Text.Encoding]::UTF8
[void][System.Management.Automation.Language.Parser]::ParseInput([Console]::In.ReadToEnd(), [ref]$tokens, [ref]$errors)
if ($errors.Count) { exit 1 }
$detail = 'FIRST ' + ('synthetic detail ' * 45) + 'LAST'
$row = [pscustomobject]@{ Timestamp='test'; Target='sample'; CheckName='offline'; Result='Warning'; Detail=$detail }
$tables = @(
    $row | Format-Table Timestamp, Target, CheckName, Result, Detail -AutoSize -Wrap | Out-String -Width 240
    $row | Format-Table Timestamp, CheckName, Target, Result, Detail -AutoSize -Wrap | Out-String -Width 240
)
foreach ($table in $tables) {
    if (-not ($table -replace '\s','').Contains(($detail -replace '\s',''))) { exit 1 }
}
Write-Output 'WRAP_OK'
"""


def verify(path: str, before: bytes, after: bytes):
    expected = repair(path, before)
    if expected is None or not isinstance(after, bytes) or expected != after:
        raise ValueError("Report repair is not the exact approved change")
    old, new = examples(path)
    if old.encode() not in before or new.encode() not in after.replace(b"\r\n", b"\n"):
        raise ValueError("Missing approved report repair evidence")
    if path == TEMPLATE:
        rows = [row for row in after.splitlines() if row.startswith(b"| Repository Location |")]
        if len(rows) != 1 or not all(s in rows[0] for s in (b".md", b".html", b"relative to")):
            raise ValueError("Incomplete template location")
        return
    with tempfile.TemporaryDirectory() as directory:
        if path == GENERATOR:
            if hashlib.sha256(expected.replace(b"\r\n", b"\n")).hexdigest() != GENERATOR_RESULT:
                raise ValueError("Unrecognized generator result")
            fixture = Path(directory) / GENERATOR
            fixture.parent.mkdir(parents=True)
            fixture.write_bytes(expected)
            command = [sys.executable, "-I", "-B", "-S", "-c", _FIXTURE]
        else:
            shell = _shell()
            if not shell:
                raise ValueError("PowerShell is required to verify summary wrapping")
            command = [shell, "-NoProfile", "-NonInteractive", "-Command", _WRAP_CHECK]
        result = subprocess.run(command, cwd=directory, input=expected if path != GENERATOR else b"",
                                env=dict(os.environ, POWERSHELL_TELEMETRY_OPTOUT="1"),
                                capture_output=True, timeout=30, shell=False)
        if result.returncode or (path != GENERATOR and result.stdout.strip() != b"WRAP_OK"):
            raise ValueError("Offline report fixture failed")
