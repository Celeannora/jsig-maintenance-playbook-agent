"""Rebuild work from committed evidence, never from model-supplied edits.

The runner serializes mutations. Discovery and rendering never advance state.
"""

from difflib import SequenceMatcher
from hashlib import sha256
import json
import os
import re
import stat
import subprocess

import code_repairs
import report_repairs
import reporting
import review


MODULES = {"code": code_repairs, "report": report_repairs}
LIMIT = 256
JOB = re.compile(r"JOB-[0-9a-f]{16}")
DIGEST = re.compile(r"[0-9a-f]{64}")
INVALID = "Invalid external backlog state."


def recipe(job):
    return MODULES[job["track"]]


def _digest(*values):
    return sha256(json.dumps(values, separators=(",", ":")).encode()).hexdigest()


def _history(logs):
    path = logs / "backlog-state.json"
    try:
        info = path.lstat()
    except FileNotFoundError:
        return dict(version=1, deliveries=0, last="", held={}, delivered={})
    if (not stat.S_ISREG(info.st_mode) or info.st_nlink != 1 or info.st_size > 131072
            or getattr(info, "st_file_attributes", 0) & stat.FILE_ATTRIBUTE_REPARSE_POINT):
        raise ValueError(INVALID)
    try:
        data = json.loads(path.read_bytes().decode(), object_pairs_hook=reporting._unique)
        if (set(data) != {"version", "deliveries", "last", "held", "delivered"}
                or type(data["version"]) is not int or data["version"] != 1
                or type(data["deliveries"]) is not int or not 0 <= data["deliveries"] <= 2
                or data["last"] not in ("", "report", "code")):
            raise ValueError(INVALID)
        for records in (data["held"], data["delivered"]):
            if (not isinstance(records, dict) or len(records) > LIMIT
                    or not all(JOB.fullmatch(k) and DIGEST.fullmatch(v) for k, v in records.items())):
                raise ValueError(INVALID)
        return data
    except (TypeError, ValueError, RecursionError, KeyError):
        raise ValueError(INVALID) from None


def _save(logs, state):
    review.save(logs / "backlog-state.json", state)


def hold(logs, job):
    state = _history(logs)
    state["held"][job["id"]] = job["fingerprint"]
    if len(state["held"]) > LIMIT:
        raise ValueError("Backlog hold capacity reached; operator review required.")
    _save(logs, state)


def release(logs, job_id):
    """Release one explicit implementation hold, never a private review veto."""
    if not isinstance(job_id, str) or not JOB.fullmatch(job_id):
        raise ValueError("Expected a JOB identifier.")
    state = _history(logs)
    if job_id not in state["held"]:
        raise ValueError("No recorded implementation hold for this job.")
    del state["held"][job_id]
    _save(logs, state)
    return job_id


def _evidence_hash(path, track, data):
    """Discount only the other approved edit on an exactly pinned OPS script.

    The preview still binds the full original and result bytes. Keep BOM and
    line endings in this comparison too; normalization only checks the pin.
    """
    if path in code_repairs.PS_HASHES and path != report_repairs.SUMMARY_ONLY:
        edits = {"code": (code_repairs.NEW_APPEND, code_repairs.OLD_APPEND),
                 "report": (report_repairs.NEW_WRAP, report_repairs.OLD_WRAP)}
        sibling = "report" if track == "code" else "code"
        new, old = edits[sibling]
        if data.count(new) == 1:
            candidate = data.replace(new, old, 1)
            baseline = candidate.replace(*edits[track], 1)
            if sha256(code_repairs.normalized_ps(baseline)).hexdigest() == code_repairs.PS_HASHES[path]:
                data = candidate
    return sha256(data).hexdigest()


def delivered(logs, job):
    state = _history(logs)
    state["last"] = job["track"]
    state["deliveries"] = min(2, state["deliveries"] + 1)
    state["held"].pop(job["id"], None)
    history = state["delivered"]
    history.pop(job["id"], None)
    history[job["id"]] = _evidence_hash(job["path"], job["track"], job["after"])
    if len(history) > LIMIT:
        del history[next(iter(history))]
    _save(logs, state)


def reviewed(logs):
    state = _history(logs)
    state["deliveries"] = 0
    _save(logs, state)


def review_due(logs):
    return _history(logs)["deliveries"] >= 2


def _git(root, *args, data=b""):
    return subprocess.run(
        ["git", "--no-optional-locks", "--no-replace-objects", *args], cwd=root,
        input=data, stdout=subprocess.PIPE, stderr=subprocess.DEVNULL, timeout=30, check=True,
        env=dict(os.environ, GIT_NO_LAZY_FETCH="1", GIT_TERMINAL_PROMPT="0")).stdout


def _blobs(root, base, targets, groups):
    """Batch only regular objects from the trusted inventories, never state paths."""
    if not reporting.HASH.fullmatch(base):
        raise ValueError("Expected pinned revision.")
    tree = _git(root, "ls-tree", "-rz", base).decode()
    files = {}
    for row in tree.rstrip("\0").split("\0"):
        header, _, path = row.partition("\t")
        if path in targets:
            mode, kind, oid = header.split()
            if mode in ("100644", "100755") and kind == "blob":
                files[path] = oid
    if groups:
        _, public = review.inventory(tree)
        for group in groups.values():
            for ref, item in group.items():
                for name in _names(ref, item):
                    if name in public and re.fullmatch(r"[A-Za-z0-9_./-]{1,240}", name):
                        files[name] = public[name]
    if not files:
        return {}
    request = "".join(f"{oid}\n" for oid in files.values()).encode()
    metadata = _git(root, "cat-file", "--batch-check", data=request).splitlines()
    if (len(metadata) != len(files) or any(len(line.split()) != 3 for line in metadata)
            or sum(int(line.split()[2]) for line in metadata) > 64 * 1024 * 1024):
        raise ValueError("Missing or oversized committed evidence.")
    batch = _git(root, "cat-file", "--batch", data=request)
    result = {}
    i = 0
    for path, oid in files.items():
        start = batch.index(b"\n", i) + 1
        actual, kind, size = batch[i:start].split()
        i = start + int(size)
        if actual.decode() != oid or kind != b"blob" or batch[i:i+1] != b"\n":
            raise ValueError("Invalid committed evidence.")
        result[path] = batch[start:i]
        i += 1
    return result


def _names(ref, item):
    yield ref.partition("@")[0].rpartition(":")[0]
    if isinstance(item, dict) and isinstance(item.get("path"), str):
        yield item["path"]


def _lines(path, data):
    text = review.public_text(data.decode("utf-8", errors="replace"))
    first = 1
    if path in review.SECTIONS:
        section = re.search(r"^## " + re.escape(review.SECTIONS[path]) + r"\r?$.*?(?=^#{2,3} |\Z)",
                            text, re.M | re.S)
        if not section:
            return {}
        first += text.count("\n", 0, section.start())
        text = section.group()
    return dict(enumerate(text.split("\n"), first))


def _references(groups, blobs, base):
    # Do not flatten groups by ref: the same key may carry opposing decisions.
    refs, veto, lines, criteria = {}, set(), {}, {}
    omitted = 0
    for project, group in groups.items():
        for ref, item in group.items():
            names = set(_names(ref, item)) & blobs.keys()
            entry = reporting._entry(project, ref, item, blobs, base)
            if not entry or item.get("needs_human_decision") is not False:
                veto.update(names)
            if not entry:
                omitted += 1
                continue
            (_, identity), row = entry
            path, line = row.path, row.line
            if path not in lines:
                lines[path] = _lines(path, blobs[path])
            source = lines[path].get(line, "")
            anchor = review.evidence_id(source)
            cited = bool(row.quote and row.quote in source and len(set(_names(ref, item))) == 1)
            current = cited and item.get("evidence_id") == anchor
            # Merge an old exact citation with its hashed equivalent without
            # upgrading the legacy record alone to verified evidence.
            legacy = cited and "evidence_id" not in item
            key = _digest(path, anchor if current or legacy else identity)
            criterion = item.get("acceptance_criteria")
            if isinstance(criterion, str) and criterion.strip():
                criteria.setdefault(key, set()).add(_digest(criterion))
            check, acceptance = reporting.CHECKS[row.topic]
            proposed = dict(id="REF-" + key[:16], path=path, line=line, track=row.group,
                            topic=row.topic, check=check, acceptance=acceptance, current=current,
                            priority=row.rank + 1, fingerprint=key, jobs=[])
            previous = refs.get(key)
            if not previous or (not current, row.rank, line, row.topic, row.group) < (
                    not previous["current"], previous["priority"] - 1, previous["line"],
                    previous["topic"], previous["track"]):
                refs[key] = proposed
    for ref in refs.values():
        ref["acceptance_ids"] = sorted(criteria.get(ref["fingerprint"], ()))
        ref["status"] = ("needs-decision" if ref["path"] in veto else
                         "proposed" if ref["current"] else "recheck")
    return sorted(refs.values(), key=lambda r: (r["priority"], r["id"])), veto, omitted


def _link(job, refs):
    candidates = [r for r in refs if r["path"] == job["path"] and r["status"] in ("proposed", "linked")]
    if not candidates:
        return
    diff = SequenceMatcher(None, job["before"].split(b"\n"), job["after"].split(b"\n"))
    changes = [(a, b) for op, a, b, _, _ in diff.get_opcodes() if op != "equal"]
    for ref in candidates:
        if any(a < ref["line"] <= b for a, b in changes):
            ref["jobs"].append(job["id"])
            ref["status"] = "linked"


def scan(root, logs, base):
    state = reporting._state(root, logs) or {"findings": {}}
    overflow = state.get("decision_overflow", [])
    if not isinstance(overflow, list) or len(overflow) > LIMIT or not all(isinstance(p, str) for p in overflow):
        raise ValueError("Invalid decision overflow.")
    history = _history(logs)
    targets = {track: sorted(set(module.paths())) for track, module in MODULES.items()}
    blobs = _blobs(root, base, set().union(*targets.values()), state["findings"])
    refs, veto, omitted = _references(state["findings"], blobs, base)
    veto.update(blobs if "*" in overflow else set(overflow) & blobs.keys())
    for ref in refs:
        if ref["path"] in veto:
            ref["status"] = "needs-decision"
    queues = {track: [] for track in MODULES}
    held, resolved = [], []
    for track, paths in targets.items():
        module = MODULES[track]
        for path in paths:
            if path not in blobs:
                continue
            before = blobs[path]
            info = module.info(path)
            key = "JOB-" + _digest(track, info["recipe"], path)[:16]
            original = _evidence_hash(path, track, before)
            after = module.repair(path, before)
            if after is None or after == before:
                if history["delivered"].get(key) == original:
                    resolved.append(dict(id=key, path=path, track=track))
                continue
            # Only the selected implementation runs verify (may invoke offline
            # fixtures and subprocesses). Discovery itself is read-only.
            output = _evidence_hash(path, track, after)
            fingerprint = _digest(key, original, output)
            job = dict(**info, id=key, track=track, path=path, paths=[path], before=before,
                       after=after, before_sha256=sha256(before).hexdigest(),
                       after_sha256=sha256(after).hexdigest(),
                       fingerprint=fingerprint)
            _link(job, refs)
            if path in veto or history["held"].get(key) == fingerprint:
                job["reason"] = "needs-decision" if path in veto else "unchanged-evidence"
                held.append(job)
            else:
                queues[track].append(job)
    linked = {job for ref in refs for job in ref["jobs"]}
    for queue in queues.values():
        queue.sort(key=lambda job: (job["priority"], job["id"] not in linked, job["path"]))
    if history["last"]:
        order = sorted(queues, key=lambda t: t == history["last"])
    else:
        order = sorted(queues, key=lambda t: queues[t][0]["priority"] if queues[t] else 6)
    ready = review.interleave(*(queues[t] for t in order))
    result = dict(ready=ready, held=held, referred=refs, resolved=resolved)
    counts = {key: len(value) for key, value in result.items()}
    return dict(**result, counts=counts, omitted=omitted, review_due=history["deliveries"] >= 2)


def select(snapshot):
    if snapshot["ready"] and not snapshot["review_due"]:
        return snapshot["ready"][0]
    return None


def render(snapshot):
    rows = ["# Implementation backlog", " ".join(f"{k}={v}" for k, v in snapshot["counts"].items()),
            f"Review due: {snapshot['review_due']}. Omitted invalid/out-of-inventory: {snapshot['omitted']}."]
    for key in ("ready", "held", "referred", "resolved"):
        rows.append("## " + key)
        for item in snapshot[key]:
            prefix = f"{item['id']} {item['track']} {item['path']}"
            if key == "referred":
                rows.append(f"{prefix}:{item['line']} {item['status']} {item['topic']} "
                            f"{' '.join(item['jobs'])} | {item['check']} Acceptance: {item['acceptance']} "
                            f"Private criteria: {len(item['acceptance_ids'])}.")
            elif key == "resolved":
                rows.append(prefix)
            else:
                rows.append(f"{prefix} P{item['priority']} {item['recipe']} {item.get('reason', '')} "
                            f"| {item['title']} Acceptance: {item['acceptance']}")
    rows.extend(["Proposed: no verified repair at this line. Recheck: stale or unverified citation.",
                 "Needs-decision: human or unknown authority. Linked: overlapping edit, not proof of closure.",
                 "Compare each referral with its private original acceptance criteria. No model text shown.",
                 "Resolved requires delivered bytes except the independent pinned OPS sibling edit."])
    return "\n".join(rows)
