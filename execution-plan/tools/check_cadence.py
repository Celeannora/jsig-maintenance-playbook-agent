#!/usr/bin/env python3
"""
check_cadence.py

Repository-integrity gate: verifies cadence ("Periodicity / Frequency")
consistency across all MRC cards, per IMPROVEMENT-PLAN.md section 5.4
("0 drift (header prose vs S1 table vs S6)").

For every card in mrc-cards/{master,ops,network-infra}/ the checker
extracts and cross-compares four places where the cadence must agree:

  1. Header prose   -- the card's status blockquote, where Wave-2/3 cards
                       carry a "Cadence source: <X> ..." (or "Cadence: <X>")
                       sentence. Checked only where present. The Section-1
                       cadence must be the LEADING WORD(S) of that phrase:
                       e.g. "Cadence source: Weekly job-success review, ..."
                       agrees with a Section-1 cadence of "Weekly" (the
                       remainder is descriptive prose, not a competing
                       cadence). Anything else -- a different leading
                       cadence, or a phrase that does not open with the
                       Section-1 value -- is reported as drift.
  2. Section 1 table -- the "| Periodicity / Frequency | **<X>** ... |" row
                       (first bold span is the canonical value; trailing
                       parenthetical notes such as "(sync status; ...)" are
                       not part of the cadence).
  3. Section 6 table -- the "| Next Due Date (Closure) | This task's
                       frequency (**<X>**) ... |" row.
  4. Authoritative source of record for the card's calendar task:
       - master cards  -> tools/data/role_task_index.json (per task number)
       - ops cards     -> execution-plan/OPERATIONAL-TASKING.md Calendar row
       - network cards -> execution-plan/NETWORK-INFRASTRUCTURE-TASKING.md
                          Calendar row

Comparison is case-insensitive and whitespace-insensitive on the extracted
cadence values. A card missing any required element (S1 row, task number,
S6 row) is reported as a failure, not skipped.

This script never modifies anything.

Exit codes (gate-able per IMPROVEMENT-PLAN.md section 5.4):
  0 -- 0 drift across all cards
  1 -- one or more cards drift or are malformed

Usage:
  py execution-plan/tools/check_cadence.py
"""

import json
import os
import re
import sys

REPO_ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
CARDS_ROOT = os.path.join(REPO_ROOT, "execution-plan", "mrc-cards")

FAMILY_DIRS = {
    "master": ("master", r"MRC-\d{3}\.md"),
    "ops": ("ops", r"MRC-OPS-\d{3}\.md"),
    "network-infra": ("network-infra", r"MRC-NET-\d{3}\.md"),
}

S1_RE = re.compile(r"^\|\s*Periodicity / Frequency\s*\|(.+?)\|\s*$", re.MULTILINE)
TASKNUM_RE = re.compile(
    r"^\|\s*(?:Master|Operational|Network Infrastructure) Calendar Task #\s*\|\s*\[(\d+)\]",
    re.MULTILINE,
)
S6_RE = re.compile(r"^\|\s*Next Due Date \(Closure\)\s*\|(.+?)\|\s*$", re.MULTILINE)
BOLD_RE = re.compile(r"\*\*([^*]+)\*\*")
HEADER_CADENCE_RE = re.compile(r"Cadence(?: source)?:\s*([^,;.\u2014]+)")
CAL_ROW_RE = re.compile(r"^\|\s*(\d+)\s*\|\s*([^|]+?)\s*\|", re.MULTILINE)


def norm(value):
    return " ".join(value.split()).casefold()


def first_bold(text):
    m = BOLD_RE.search(text)
    return m.group(1).strip() if m else None


def load_cards():
    for family, (dirname, pattern) in FAMILY_DIRS.items():
        folder = os.path.join(CARDS_ROOT, dirname)
        for fn in sorted(os.listdir(folder)):
            if re.fullmatch(pattern, fn):
                yield family, fn, os.path.join(folder, fn)


def master_frequencies():
    """task number -> frequency, from role_task_index.json (conflicts flagged)."""
    path = os.path.join(REPO_ROOT, "execution-plan", "tools", "data", "role_task_index.json")
    with open(path, encoding="utf-8") as fh:
        data = json.load(fh)
    freqs = {}
    conflicts = []

    def walk(node):
        if isinstance(node, dict):
            if "num" in node and "frequency" in node:
                num, freq = str(node["num"]), str(node["frequency"]).strip()
                if num in freqs and freqs[num] != freq:
                    conflicts.append((num, freqs[num], freq))
                freqs[num] = freq
                return
            for value in node.values():
                walk(value)
        elif isinstance(node, list):
            for item in node:
                walk(item)

    walk(data)
    return freqs, conflicts


def calendar_frequencies(rel_path):
    """task number -> frequency, from a tasking document's Calendar table."""
    path = os.path.join(REPO_ROOT, rel_path)
    with open(path, encoding="utf-8") as fh:
        text = fh.read()
    cal = text.split("## Calendar", 1)
    if len(cal) < 2:
        raise RuntimeError(f"no '## Calendar' section in {rel_path}")
    # Only the Calendar section itself: cut at the next level-2 heading.
    section = re.split(r"^## ", cal[1], flags=re.MULTILINE)[0]
    freqs = {}
    for m in CAL_ROW_RE.finditer(section):
        freqs[m.group(1)] = m.group(2).strip()
    return freqs


def header_prose_cadence(text):
    """Cadence stated in the status blockquote before '## 1.', if any."""
    cut = text.find("## 1.")
    head = text[:cut] if cut != -1 else text
    for line in head.splitlines():
        if line.startswith(">"):
            m = HEADER_CADENCE_RE.search(line)
            if m:
                return m.group(1).strip()
    return None


def main():
    problems = []
    checked = 0

    master_freqs, conflicts = master_frequencies()
    for num, a, b in conflicts:
        problems.append(f"role_task_index.json task {num}: conflicting frequencies {a!r} vs {b!r}")
    ops_freqs = calendar_frequencies("execution-plan/OPERATIONAL-TASKING.md")
    net_freqs = calendar_frequencies("execution-plan/NETWORK-INFRASTRUCTURE-TASKING.md")
    sources = {"master": master_freqs, "ops": ops_freqs, "network-infra": net_freqs}

    for family, fn, path in load_cards():
        checked += 1
        with open(path, encoding="utf-8") as fh:
            text = fh.read()
        label = f"{family}/{fn}"

        m1 = S1_RE.search(text)
        mnum = TASKNUM_RE.search(text)
        m6 = S6_RE.search(text)
        if not m1:
            problems.append(f"{label}: no 'Periodicity / Frequency' row in Section 1")
            continue
        if not mnum:
            problems.append(f"{label}: no calendar task-number row in Section 1")
            continue
        if not m6:
            problems.append(f"{label}: no 'Next Due Date (Closure)' row in Section 6")
            continue

        s1 = first_bold(m1.group(1))
        s6 = first_bold(m6.group(1))
        num = mnum.group(1)
        if s1 is None:
            problems.append(f"{label}: Section 1 cadence value is not bolded: {m1.group(1).strip()!r}")
            continue
        if s6 is None:
            problems.append(f"{label}: Section 6 cadence value is not bolded: {m6.group(1).strip()!r}")
            continue

        if norm(s6) != norm(s1):
            problems.append(f"{label}: Section 6 cadence {s6!r} != Section 1 cadence {s1!r}")

        header = header_prose_cadence(text)
        if header is not None and not norm(header).startswith(norm(s1)):
            problems.append(
                f"{label}: header prose cadence {header!r} does not start with "
                f"Section 1 cadence {s1!r}"
            )

        src = sources[family].get(num)
        if src is None:
            problems.append(f"{label}: task number {num} not found in authoritative source for {family} cards")
        elif norm(src) != norm(s1):
            problems.append(f"{label}: Section 1 cadence {s1!r} != authoritative source {src!r} (task {num})")

    print(f"Checked {checked} cards (master + ops + network-infra).")
    if problems:
        print(f"\nFAIL: {len(problems)} cadence problem(s):")
        for p in problems:
            print(f"  - {p}")
        return 1

    print("\nPASS: 0 cadence drift.")
    return 0


if __name__ == "__main__":
    sys.exit(main())
