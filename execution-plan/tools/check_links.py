#!/usr/bin/env python3
"""
check_links.py

Repository-integrity gate: scans every Markdown file on disk and reports
broken local (relative or absolute) links, per IMPROVEMENT-PLAN.md
section 5.4 ("0 broken relative links").

What is checked:
  - Every `![alt](target)` / `[text](target)` link whose target is not an
    external URL (http/https/mailto), not a pure in-page anchor (#...),
    and not inside a fenced code block or inline code span.
  - Relative targets are resolved against the containing file's directory
    (percent-decoded, fragment stripped); backslashes, absolute paths
    and paths resolving outside the repository fail on every platform.

Known, deliberate exceptions (whitelist):
  - execution-plan/runbooks/_AUTHORING-BRIEF.md contains the documented
    template placeholder link `../../playbooks/roles/<file>.md` inside its
    quoted example structure. That is the sole exception the section 5.4
    gate allows; it is skipped here by exact target match.

Known-broken items that are queued for repair (WS-A in IMPROVEMENT-PLAN.md
section 6) will be reported as failures until their queue items land --
this checker deliberately does NOT whitelist them, so the gate turns green
only when the backlog is actually fixed.

Limitations (documented, accepted):
  - Link targets containing raw spaces with a title (`(path "title")`) are
    read as the first whitespace-delimited token; this repo percent-encodes
    or angle-brackets such paths, so none occur in practice.
  - Reference-style links (`[text][ref]` + `[ref]: url`) are not resolved;
    this repo uses inline links only.

Exit codes (gate-able per IMPROVEMENT-PLAN.md section 5.4):
  0 -- no broken links (outside the whitelist)
  1 -- one or more broken links

Usage:
  py execution-plan/tools/check_links.py
"""

import os
from pathlib import Path, PureWindowsPath
import re
import sys
import urllib.parse

REPO_ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))

SKIP_DIRS = {".git", "__pycache__"}

# Inline link / image link with one level of bracket nesting allowed in the
# link text. Target is everything up to the closing paren; a trailing
# "title" (if any) is stripped by taking the first whitespace token.
LINK_RE = re.compile(r"!?\[(?:[^\[\]]|\[[^\[\]]*\])*\]\(((?:[^()]|\([^()]*\))+)\)")
FENCE_RE = re.compile(r"^\s*(```+|~~~+)")
INLINE_CODE_RE = re.compile(r"`[^`]*`")

# (repo-relative file, exact target) pairs that are documented placeholders.
WHITELIST = {
    ("execution-plan/runbooks/_AUTHORING-BRIEF.md", "../../playbooks/roles/<file>.md"),
}


def iter_markdown_files():
    for root, dirs, files in os.walk(REPO_ROOT):
        dirs[:] = sorted(d for d in dirs if d not in SKIP_DIRS)
        for fn in sorted(files):
            if fn.endswith(".md"):
                yield os.path.join(root, fn)


def strip_code(text):
    """Blank out fenced code blocks and inline code spans so links inside
    documentation examples are not scanned. Replaces the content with equal
    numbers of spaces/newlines to keep line numbers stable."""
    out, fence = [], None
    for line in text.splitlines():
        match = FENCE_RE.match(line)
        if fence or match:
            if not fence:
                fence = match.group(1)
            elif match and match.group(1).startswith(fence) and not line[match.end():].strip():
                fence = None
            out.append("")
            continue
        out.append(INLINE_CODE_RE.sub(lambda m: " " * len(m.group(0)), line))
    return "\n".join(out)


def is_external(target):
    t = target.lower()
    return t.startswith(("http://", "https://", "mailto:")) or t.startswith("#")


def scan_file(rel_path, abs_path):
    problems = []
    with open(abs_path, encoding="utf-8", errors="replace") as fh:
        raw = fh.read()
    text = strip_code(raw)
    for lineno, line in enumerate(text.splitlines(), 1):
        for m in LINK_RE.finditer(line):
            target = m.group(1).strip()
            if target.startswith("<") and ">" in target:
                target = target[1:target.index(">")]
            elif target:
                target = target.split()[0]
            if not target or is_external(target):
                continue
            if (rel_path, target) in WHITELIST:
                continue
            path_part = urllib.parse.unquote(target.split("#")[0])
            if not path_part:
                continue  # pure anchor
            if "\\" in path_part:
                problems.append((rel_path, lineno, target, "nonportable backslash"))
                continue
            if path_part.startswith("/") or PureWindowsPath(path_part).drive:
                problems.append((rel_path, lineno, target, "absolute path"))
                continue
            try:
                resolved = (Path(abs_path).parent / path_part).resolve()
                resolved.relative_to(Path(REPO_ROOT).resolve())
            except (ValueError, OSError, RuntimeError):
                problems.append((rel_path, lineno, target, "outside repo or invalid"))
                continue
            if not resolved.exists():
                problems.append((rel_path, lineno, target, "relative"))
    return problems


def main():
    all_problems = []
    scanned = 0
    for abs_path in iter_markdown_files():
        rel_path = os.path.relpath(abs_path, REPO_ROOT).replace(os.sep, "/")
        scanned += 1
        all_problems += scan_file(rel_path, abs_path)

    print(f"Scanned {scanned} Markdown files.")
    if not scanned:
        print("FAIL: no Markdown files found.")
        return 1
    if all_problems:
        print(f"\nFAIL: {len(all_problems)} broken link(s):")
        for rel_path, lineno, target, kind in all_problems:
            print(f"  - {rel_path}:{lineno}: [{kind}] {target}")
        return 1

    print("\nPASS: no broken local links.")
    return 0


if __name__ == "__main__":
    sys.exit(main())
