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
  py execution-plan/tools/check_manifest.py
"""

import os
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
    return [
        f"entry missing on disk: {e!r}"
        for e in entries
        if not os.path.exists(os.path.join(REPO_ROOT, e.replace("/", os.sep)))
    ]


def check_git_parity(entries):
    """Returns (problems, skipped_reason)."""
    try:
        proc = subprocess.run(
            ["git", "-c", "core.quotepath=false", "ls-files"],
            cwd=REPO_ROOT, capture_output=True, text=True, encoding="utf-8",
        )
    except FileNotFoundError:
        return [], "git not available on PATH -- parity check skipped"
    if proc.returncode != 0:
        return [], "not inside a git work tree (or git error) -- parity check skipped"
    tracked = sorted(t for t in proc.stdout.splitlines() if t)
    manifest_sorted = sorted(entries)
    problems = []
    for e in tracked:
        if e not in set(manifest_sorted):
            problems.append(f"git-tracked but not in manifest.txt: {e!r}")
    for e in manifest_sorted:
        if e not in set(tracked):
            problems.append(f"in manifest.txt but not git-tracked: {e!r}")
    return problems, None


def main():
    if not os.path.exists(MANIFEST):
        print(f"FAIL: manifest.txt not found at {MANIFEST}")
        return 1

    entries = read_manifest()
    all_problems = []

    sort_problems = check_sort(entries)
    print(f"[1/4] LC_ALL=C sort order: {'PASS' if not sort_problems else 'FAIL'}")
    all_problems += sort_problems

    dupe_problems = check_duplicates(entries)
    print(f"[2/4] No duplicates ({len(entries)} entries): {'PASS' if not dupe_problems else 'FAIL'}")
    all_problems += dupe_problems

    disk_problems = check_on_disk(entries)
    print(f"[3/4] Every entry exists on disk: {'PASS' if not disk_problems else 'FAIL'}")
    all_problems += disk_problems

    git_problems, skipped = check_git_parity(entries)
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
