#!/usr/bin/env python3
"""
check_manifest.py

Repository-integrity gate: verifies manifest.txt (AGENTS.md rule 3) against
the repository's ground truth.

Checks performed (each failure is printed with the offending entry):

  1. LC_ALL=C sort order -- entries must appear in byte-wise (UTF-8 encoded)
     ascending order, the same order `LC_ALL=C sort` would produce.
  2. No duplicate entries.
  3. Every manifest entry exists on disk (relative to the repo root).
  4. Git-tracked parity (informational hardening of rule 3): the set of
     git-tracked files (`git ls-files`) must equal the manifest entry set.
     This catches the autonomous-cycle failure mode of adding/renaming a
     file without updating manifest.txt. Skipped with a notice if git is
     unavailable or the script is not run inside a git work tree.

manifest.txt is read as UTF-8 with CRLF-or-LF line endings; blank lines are
ignored. This script never modifies anything.

Exit codes (gate-able per IMPROVEMENT-PLAN.md section 5.4):
  0 -- all checks pass
  1 -- one or more failures

Usage:
  py execution-plan/tools/check_manifest.py [--strict]
  Strict mode requires git parity and no non-ignored untracked files.
"""

import argparse
import os
from pathlib import Path, PureWindowsPath
import subprocess
import sys

REPO_ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
MANIFEST = os.path.join(REPO_ROOT, "manifest.txt")


def read_manifest():
    with open(MANIFEST, encoding="utf-8") as fh:
        return [line.rstrip("\r\n") for line in fh if line.strip()]


def check_sort(entries):
    """LC_ALL=C (byte-wise) ascending order; returns list of problems."""
    problems = []
    keyed = [e.encode("utf-8") for e in entries]
    for i in range(1, len(keyed)):
        if keyed[i - 1] > keyed[i]:
            problems.append(f"line {i + 1}: {entries[i]!r} sorts before {entries[i - 1]!r}")
    return problems


def check_duplicates(entries):
    seen, dupes = set(), set()
    for e in entries:
        if e in seen:
            dupes.add(e)
        seen.add(e)
    return [f"duplicate entry: {e!r}" for e in sorted(dupes)]


def check_on_disk(entries):
    root = Path(REPO_ROOT).resolve()
    problems = []
    for entry in entries:
        if ("\\" in entry or PureWindowsPath(entry).drive
                or any(part in ("", ".", "..") for part in entry.split("/"))):
            problems.append(f"unsafe manifest path: {entry!r}")
            continue
        path = root / entry
        try:
            path.resolve().relative_to(root)
        except (OSError, RuntimeError, ValueError):
            problems.append(f"outside repository or invalid: {entry!r}")
            continue
        if not path.is_file():
            problems.append(f"entry missing on disk or not a file: {entry!r}")
    return problems


def check_git_parity(entries, strict=False):
    """Returns (problems, skipped_reason)."""
    try:
        proc = subprocess.run(
            ["git", "ls-files", "-z"],
            cwd=REPO_ROOT, capture_output=True, text=True, encoding="utf-8",
        )
    except FileNotFoundError:
        return [], "git not available on PATH -- parity check skipped"
    if proc.returncode != 0:
        return [], "not inside a git work tree (or git error) -- parity check skipped"
    tracked = set(filter(None, proc.stdout.split("\0")))
    manifest = set(entries)
    problems = [f"git-tracked but not in manifest.txt: {e!r}" for e in sorted(tracked - manifest)]
    problems.extend(f"in manifest.txt but not git-tracked: {e!r}" for e in sorted(manifest - tracked))
    if strict:
        extra = subprocess.run(
            ["git", "ls-files", "--others", "--exclude-standard", "-z"],
            cwd=REPO_ROOT, capture_output=True,
        )
        if extra.returncode:
            problems.append("could not verify untracked files")
        elif extra.stdout:
            count = extra.stdout.count(b"\0")
            problems.append(f"{count} non-ignored untracked file(s); review git status")
    return problems, None


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--strict", action="store_true", help="require git and reject non-ignored untracked files")
    args = parser.parse_args()
    if not os.path.exists(MANIFEST):
        print(f"FAIL: manifest.txt not found at {MANIFEST}")
        return 1

    entries = read_manifest()
    all_problems = [] if entries else ["empty manifest"]

    sort_problems = check_sort(entries)
    print(f"[1/4] LC_ALL=C sort order: {'PASS' if not sort_problems else 'FAIL'}")
    all_problems += sort_problems

    dupe_problems = check_duplicates(entries)
    print(f"[2/4] No duplicates ({len(entries)} entries): {'PASS' if not dupe_problems else 'FAIL'}")
    all_problems += dupe_problems

    disk_problems = check_on_disk(entries)
    print(f"[3/4] Every entry exists on disk: {'PASS' if not disk_problems else 'FAIL'}")
    all_problems += disk_problems

    git_problems, skipped = check_git_parity(entries, args.strict)
    if skipped and args.strict:
        git_problems.append(f"--strict requires git parity: {skipped}")
        skipped = None
    if skipped:
        print(f"[4/4] Git-tracked parity: SKIP ({skipped})")
    else:
        print(f"[4/4] Git-tracked parity: {'PASS' if not git_problems else 'FAIL'}")
        all_problems += git_problems

    if all_problems:
        print(f"\nFAIL: {len(all_problems)} problem(s):")
        for p in all_problems:
            print(f"  - {p}")
        return 1

    print(f"\nPASS: manifest.txt is valid ({len(entries)} entries).")
    return 0


if __name__ == "__main__":
    sys.exit(main())
