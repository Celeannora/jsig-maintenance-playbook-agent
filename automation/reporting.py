"""Render the private advisory backlog without echoing untrusted prose."""

import json
import os
import re
import stat
import subprocess
from typing import NamedTuple

import review


LIMIT = 16 * 1024 * 1024
TRACKS = {"code-quality": "Code", "report-quality": "Reports", "MRC-quality": "MRC",
          "planning": "Other"}
DECISIONS = {True: "Human decisions", False: "Advisory", None: "Decision status unknown"}
PRIORITY = ("high", "medium", "low", "unknown")
HASH = re.compile("[a-f0-9]{40}(?:[a-f0-9]{24})?")
INVALID = "Invalid private review state; check its format and size."

# Output is vocabulary-controlled. Neither escaped Markdown nor pattern-based
# secret redaction would make arbitrary quotes or model instructions safe.
CATEGORIES = ("workflow", "evidence", "consistency", "policy", "usability")
TOPICS = {
    "Failure recovery": r"exception handl|timeout|retry|retries|crash|rollback|partial writ|error handl",
    "Input validation": r"invalid input|malformed|validat|bad input|wrong type|schema",
    "Test coverage": r"regression|test case|unit test|missing test|untested",
    "Counts and units": r"total|count|denominator|percent|units|arithmetic",
    "Freshness": r"stale|outdated|expired|as of|snapshot|timestamp",
    "Decision first": r"bluf|headline|conclusion|decision first|opening paragraph",
    "Handoff": r"owner|assign|responsib|handoff|approver",
    "Stop conditions": r"escalat|stop condition|false pass|false success|missing evidence",
    "Traceability": r"citation|source|provenance|traceab",
}
CHECKS = {
    "Failure recovery": ("Trace an interrupted operation.", "Failure is visible and prior valid data survives."),
    "Input validation": ("Compare a valid and malformed input.", "Only the valid case can change state."),
    "Test coverage": ("Locate a test for the disputed behavior.", "The assertion distinguishes expected and failing results."),
    "Counts and units": ("Recount from the cited records.", "Totals reconcile with scope, units and exclusions."),
    "Freshness": ("Compare the evidence date with the claim.", "Historical results are dated and not presented as current."),
    "Decision first": ("Read the opening without the detail.", "It identifies the result or decision and its scope."),
    "Handoff": ("Trace the transfer of work.", "The next actor and handoff condition are explicit."),
    "Stop conditions": ("Walk through missing or conflicting evidence.", "An unresolved case cannot be recorded as passed."),
    "Traceability": ("Locate the primary record.", "The record supports the claim or the gap is explicit."),
    "Consistency": ("Compare the cited rule with its counterpart.", "Both agree or distinguish their scopes."),
    "Policy": ("Confirm the authority and scope.", "Local choices are distinct from requirements."),
    "Usability": ("Walk through the steps on paper.", "The operator can identify an observable outcome."),
    "Scope": ("Confirm the intended outcome with the owner.", "The owner identifies a testable completion condition."),
}
LENSES = {
    "Code": "Trace the affected branch and its failure case. Look for a test that distinguishes them.",
    "Reports": "Check the conclusion against its source, scope and limitations.",
    "MRC": "Check that the operator can identify the expected result, evidence and stop condition.",
    "Other": "Check ownership and the evidence needed to confirm completion.",
}


class Finding(NamedTuple):
    decision: int
    older: bool
    rank: int
    path: str
    line: int
    group: str
    category: str
    version: str
    topic: str
    quote: str


def _topic(item, category):
    issue = item.get("issue")
    if isinstance(issue, str):
        for topic, pattern in TOPICS.items():
            if re.search(pattern, issue[:400], re.IGNORECASE):
                return topic
    return {"workflow": "Handoff", "evidence": "Traceability",
            "unknown": "Scope"}.get(category, category.capitalize())


def _unique(pairs):
    result = dict(pairs)
    if len(result) != len(pairs):
        raise ValueError(INVALID)
    return result


def _state(root, logs):
    if logs.resolve().is_relative_to(root.resolve()):
        raise ValueError("Review state must be outside the checkout.")
    path = logs / "review-state.json"
    try:
        info = path.lstat()
    except FileNotFoundError:
        return None
    if (not stat.S_ISREG(info.st_mode) or info.st_nlink != 1 or info.st_size > LIMIT
            or getattr(info, "st_file_attributes", 0) & stat.FILE_ATTRIBUTE_REPARSE_POINT):
        raise ValueError(INVALID)
    with path.open("rb") as source:
        data = source.read(LIMIT + 1)
    try:
        if len(data) > LIMIT:
            raise ValueError(INVALID)
        state = json.loads(data.decode("utf-8"), object_pairs_hook=_unique)
        groups = state["findings"]
        if (not isinstance(groups, dict) or not all(isinstance(g, dict) for g in groups.values())
                or sum(map(len, groups.values())) > review.MAX_FINDINGS
                or not isinstance(state.get("missed", {}), dict)):
            raise ValueError(INVALID)
        return state
    except (KeyError, TypeError, ValueError, RecursionError):
        raise ValueError(INVALID) from None


def _git(root, *args):
    try:
        result = subprocess.run(["git", "--no-optional-locks", *args], cwd=root,
                                stdin=subprocess.DEVNULL, stdout=subprocess.PIPE,
                                stderr=subprocess.DEVNULL, check=True, timeout=15,
                                env=dict(os.environ, GIT_NO_LAZY_FETCH="1", GIT_TERMINAL_PROMPT="0"))
        return result.stdout.decode("utf-8")
    except (OSError, UnicodeError, subprocess.SubprocessError):
        raise ValueError("Cannot read committed review evidence.") from None


def _inventory(root, head):
    try:
        projects, files = review.inventory(_git(root, "ls-tree", "-rz", head))
    except (KeyError, TypeError, ValueError):
        raise ValueError("Cannot load the public review inventory.") from None
    return {name: files[name] for _, paths in projects.values() for name in paths
            if re.fullmatch(r"[A-Za-z0-9_./-]{1,240}", name) and HASH.fullmatch(files[name])}


def _entry(project, ref, item, files, head):
    if not isinstance(item, dict):
        return None
    # Old findings may carry path and line only in the dictionary key.
    path, _, suffix = ref.partition("@")[0].rpartition(":")
    path = item.get("path", path)
    line = item.get("line", int(suffix) if re.fullmatch("[0-9]{1,8}", suffix) else None)
    if (not isinstance(path, str) or path not in files or type(line) is not int
            or not 1 <= line <= 99999999):
        return None
    track = item.get("track", project)
    if "track" not in item and project not in TRACKS:
        track = next((k for k in TRACKS if path in review.PROJECTS.get(k, ("", []))[1]), project)
    group = TRACKS.get(track, "Other") if isinstance(track, str) else "Other"
    decision = item.get("needs_human_decision")
    if type(decision) is not bool:
        decision = None
    priority = item.get("priority")
    rank = PRIORITY.index(priority) if priority in PRIORITY else PRIORITY.index("unknown")
    category = item.get("category")
    if category not in CATEGORIES:
        category = "unknown"
    base = item.get("base")
    version = ("HEAD" if base == head else
               base[:12] if isinstance(base, str) and HASH.fullmatch(base) else "unknown")
    evidence = item.get("evidence_id")
    quote = item.get("quote")
    if (not isinstance(quote, str) or not quote.isprintable() or not 8 <= len(quote.strip()) <= 200
            or not any(c.isalnum() for c in quote)):
        quote = ""
    if isinstance(evidence, str) and re.fullmatch("[a-f0-9]{64}", evidence):
        identity = evidence
    elif quote:
        identity = (line, quote, category, _topic(item, category))
    else:
        identity = (line, category, _topic(item, category), ref, id(item))
    # Resolve repeated evidence deterministically, preserving decision flags.
    key = (path, identity)
    order = Finding(list(DECISIONS).index(decision), version != "HEAD", rank, path, line,
                    group, category, version, _topic(item, category), quote)
    return key, order


def render(root, logs):
    """Read one atomically saved snapshot; no lock file, synchronization or inference."""
    try:
        state = _state(root, logs)
    except OSError:
        raise ValueError("Cannot read private review state.") from None
    title = "# Quality report"
    if state is None:
        return title + "\n\nNo review state found. Coverage is unknown; no conclusions can be drawn."
    head = _git(root, "rev-parse", "--verify", "HEAD").strip()
    if not HASH.fullmatch(head):
        raise ValueError("Cannot identify the committed revision.")
    files = _inventory(root, head)
    unique = {}
    omitted = duplicates = 0
    for project, findings in state["findings"].items():
        for ref, item in findings.items():
            entry = _entry(project, ref, item, files, head)
            if entry is None:
                omitted += 1
                continue
            key, order = entry
            if key in unique:
                duplicates += 1
                order = min(order, unique[key])
            unique[key] = order

    records = sorted(unique.values())
    decisions = sum(row.decision == 0 for row in records)
    missed = len(state.get("missed", {}))
    rows = [title, "", f"{len(records)} retained findings shown; {decisions} flagged for human decision.",
            "", f"Committed HEAD: {head[:12]}. Source: private review-state.json.",
            f"Duplicates combined: {duplicates}. Invalid or out-of-inventory records omitted: {omitted}. "
            f"Missed excerpts on file: {missed}."]
    if not records:
        rows += ["", "No displayable findings. This does not establish that the work passed review."]
    if len(records) + omitted + duplicates == review.MAX_FINDINGS:
        rows += ["", "The review backlog is at capacity. Additional findings may not be retained."]
    # Read only public blobs from the pinned commit, never paths supplied by state.
    lines = {}
    number = 0
    for group in TRACKS.values():
        rows += ["", "## " + group, "", LENSES[group]]
        members = [r for r in records if r.group == group]
        if not members:
            rows += ["", "No findings shown."]
            continue
        for index, label in enumerate(DECISIONS.values()):
            subset = [row for row in members if row.decision == index]
            if not subset:
                continue
            rows += ["", "### " + label, "",
                     "| ID | Evidence | Reviewed revision | Citation at HEAD | Priority | Category | Check |",
                     "|---|---|---|---|---|---|---|"]
            for finding in subset:
                path, line, quote = finding.path, finding.line, finding.quote
                if path not in lines:
                    lines[path] = _git(root, "cat-file", "blob", files[path]).split("\n")
                match = (line <= len(lines[path]) and quote in lines[path][line - 1])
                status = ("Unverified" if not quote else "Quote present" if match else "Stale or moved")
                number += 1
                rows.append(f"| F{number:03d} | {path}:{line} | {finding.version} | {status} | "
                            f"{PRIORITY[finding.rank]} | {finding.category} | {finding.topic} |")
    if records:
        rows += ["", "## Verification and acceptance", "",
                 "| Check | Verify | Acceptance condition |", "|---|---|---|"]
        for topic in sorted({r.topic for r in records}):
            verify, condition = CHECKS[topic]
            rows.append(f"| {topic} | {verify} | {condition} |")
    rows += ["", "## Limits", "",
             "These are advisory records, not verified defects, approvals or a complete audit. "
             "Priority and decision flags come from the reviewer. Refer decisions to an authorized owner.",
             "", "A matching quote confirms only that text at the cited line, not the finding. "
             "Recheck older, unknown or stale evidence before acting. Local edits are not assessed.",
             "", "IDs apply to this report only. Checks are suggestions based on issue keywords and categories. "
             "Raw findings and quotes are withheld. "
             "Compare the original record privately with the cited source and any counterevidence."]
    return "\n".join(rows)
