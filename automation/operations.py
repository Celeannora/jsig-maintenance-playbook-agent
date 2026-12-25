"""Offline operator actions. Caller supplies the private external directory and holds runner.lock."""

from collections import Counter
from datetime import datetime, timezone
import heapq
import json
import os
from pathlib import Path
import re
import stat
import tempfile
import uuid

import strata


TASK = re.compile(r"MRC-NET-(?:00[3-9]|01[0-6])")
BASE = re.compile(r"[a-f0-9]{40}")
STAMP = r"[0-9]{8}-[0-9]{6}-[0-9]{6}"
REJECTED = re.compile(rf"rejected-({STAMP})-[0-9a-f]{{32}}\.json")
RUN = re.compile(rf"run-(?:v2-)?({STAMP})-[0-9]{{1,10}}\.log")
MAX_REJECTED = 100
MAX_RUNS = 500
STATE_LIMIT = 128 * 1024


def _require(ok, message="Invalid quarantine; review the private state file"):
    if not ok:
        raise ValueError(message)


def _regular(path):
    info = path.lstat()
    return (stat.S_ISREG(info.st_mode) and info.st_nlink == 1 and
            not getattr(info, "st_file_attributes", 0) & stat.FILE_ATTRIBUTE_REPARSE_POINT)


def _unique(pairs):
    obj = dict(pairs)
    _require(len(obj) == len(pairs))
    return obj


def _snapshot(logs):
    path = logs / "quarantine.json"
    try:
        _require(_regular(path))
        with path.open("rb") as stream:
            raw = stream.read(STATE_LIMIT + 1)
        _require(len(raw) <= STATE_LIMIT)
        entries = json.loads(raw.decode("utf-8"), object_pairs_hook=_unique)
        _require(isinstance(entries, dict))
        for task, entry in entries.items():
            _require(TASK.fullmatch(task) and isinstance(entry, dict))
            _require(set(entry) in ({"time", "base", "reason"}, {"time", "base", "reason", "summary"}))
            _require(all(isinstance(s, str) and s.isprintable() and len(s) <= 1024
                         for s in entry.values()))
            _require(BASE.fullmatch(entry["base"]) and entry["reason"].strip())
            _require(re.fullmatch(r"[0-9]{4}-[0-9]{2}-[0-9]{2}T[0-9]{2}:[0-9]{2}:[0-9]{2}"
                                  r"(?:\.[0-9]{1,6})?(?:Z|[+-][0-9]{2}:[0-9]{2})", entry["time"]))
            datetime.fromisoformat(entry["time"].replace("Z", "+00:00"))
        return entries, raw
    except FileNotFoundError:
        return {}, None
    except (ValueError, RecursionError, OverflowError):
        raise ValueError("Invalid quarantine; review the private state file") from None


def load_quarantine(logs):
    return _snapshot(logs)[0]


# Match only known categories. Never interpolate arbitrary provider text, even
# when the text looks like ordinary feedback rather than a credential.
REASONS = (
    ("unexpected changes", "unexpected changes; check candidate scope"),
    ("diff or repository checks", "rerun diff or repository checks"),
    ("unresolved dependency", "unresolved dependency; confirm the missing authority"),
    ("missing:", "unresolved dependency; confirm the missing authority"),
    ("source", "verify source IDs and evidence"),
    ("json", "check JSON response structure"),
    ("criterion", "verify criterion coverage and review evidence"),
    ("coverage", "verify criterion coverage and review evidence"),
    ("step", "check step structure and action requirements"),
    ("escalat", "check stop and escalation instructions"),
    ("critic", "critic requested changes; review evidence"),
    ("review", "critic requested changes; review evidence"),
)


def safe_reason(feedback):
    text = feedback[:4096].lower()
    if text == "no source":
        return "no source"
    ids = sorted(set(re.findall(r"\bc[1-9][0-9]?\b", text)))[:12]
    fallback = "verify criterion coverage and review evidence" if ids else "check candidate against task requirements"
    reason = next((label for token, label in REASONS if token in text), fallback)
    return reason + (": " + ", ".join(ids).upper() if ids else "")


def inspect_quarantine(logs):
    entries = load_quarantine(logs)
    rows = [f"Quarantined tasks: {len(entries)}"]
    for task, entry in sorted(entries.items()):
        reason = safe_reason(entry["reason"])
        detail = safe_reason(entry.get("summary", ""))
        if entry.get("summary") and reason != detail:
            reason += "; " + detail
        rows.append(f"{task}  {entry['time']}  {entry['base'][:12]}  {reason}")
    return "\n".join(rows)


def _name(prefix, suffix):
    stamp = datetime.now(timezone.utc).strftime("%Y%m%d-%H%M%S-%f")
    return f"{prefix}-{stamp}-{uuid.uuid4().hex}.{suffix}"


def _private_write(path, data):
    fd = os.open(path, os.O_CREAT | os.O_EXCL | os.O_WRONLY | getattr(os, "O_BINARY", 0), 0o600)
    with os.fdopen(fd, "wb") as out:
        out.write(data)
        out.flush()
        os.fsync(out.fileno())


def release(logs, task_id):
    _require(TASK.fullmatch(task_id), "Expected a single queued MRC-NET ID")
    entries, raw = _snapshot(logs)
    _require(task_id in entries, "Task is not quarantined")
    del entries[task_id]
    backup = logs / _name("quarantine", "bak")
    _private_write(backup, raw)
    temp = tempfile.NamedTemporaryFile(dir=logs, delete=False)
    path = Path(temp.name)
    try:
        with temp:
            temp.write((json.dumps(entries, indent=2) + "\n").encode())
            temp.flush()
            os.fsync(temp.fileno())
        _require(_snapshot(logs)[1] == raw, "Quarantine changed; retry after review")
        path.replace(logs / "quarantine.json")
    finally:
        path.unlink(missing_ok=True)
    return f"Released {task_id}; {len(entries)} remain quarantined. Backup: {backup.name}"


def _files(logs, pattern):
    for path in logs.iterdir():
        match = pattern.fullmatch(path.name)
        if match:
            try:
                datetime.strptime(match[1], "%Y%m%d-%H%M%S-%f")
                if _regular(path):
                    yield match[1], path
            except (FileNotFoundError, ValueError):
                continue


def cleanup(logs, current=None):
    """Only rotate this runner's private diagnostics. Never remove legacy run logs."""
    removed = 0
    for _, path in sorted(_files(logs, REJECTED), reverse=True)[MAX_REJECTED:]:
        path.unlink(missing_ok=True)
        removed += 1
    if current:
        runs = sorted((item for item in _files(logs, RUN)
                       if item[1].name.startswith("run-v2-")), reverse=True)
        for _, path in runs[MAX_RUNS:]:
            if path.name != Path(current).name:
                path.unlink(missing_ok=True)
                removed += 1
    return f"Removed {removed} expired diagnostics."


def record_rejection(logs, task_id, base, attempt, stage, feedback):
    _require(TASK.fullmatch(task_id) and BASE.fullmatch(base) and type(attempt) is int
             and 1 <= attempt <= 8 and stage in ("author", "critic", "gate", "defer", "review"),
             "Invalid rejection metadata")
    reason = safe_reason(feedback)
    entry = dict(time=datetime.now(timezone.utc).isoformat(), task=task_id, base=base,
                 attempt=attempt, stage=stage, reason=reason)
    _private_write(logs / _name("rejected", "json"), (json.dumps(entry) + "\n").encode())
    cleanup(logs)
    return reason


def stats(logs):
    """Summarize only bounded, validated generation fields, never raw log lines."""
    totals = {}
    skipped = 0
    files = heapq.nlargest(100, _files(logs, RUN))
    for _, path in files:
        with path.open("rb") as stream:
            data = stream.read(2 * 1024 * 1024 + 1)
        if len(data) > 2 * 1024 * 1024:
            skipped += 1
            continue
        for line in data.splitlines():
            try:
                _require(len(line) <= 65536)
                event = json.loads(line.decode("utf-8"), object_pairs_hook=_unique)
                _require(isinstance(event, dict))
                if event.get("event") != "generation":
                    continue
                model = event["model"]
                _require(isinstance(model, str) and strata.SAFE_ID.fullmatch(model))
                _require(model in totals or len(totals) < 100)
                fields = ("input_tokens", "output_tokens", "elapsed_ms")
                _require(all(type(event[k]) is int and 0 <= event[k] <= 2**31 for k in fields))
                stop = event["stop"]
                if stop not in ("stop", "length", "error", "aborted", "toolUse", "unknown"):
                    stop = "other"
            except (KeyError, ValueError, RecursionError):
                skipped += 1
                continue
            counts = totals.setdefault(model, Counter())
            counts["calls"] += 1
            counts["stop:" + stop] += 1
            for field in fields:
                counts[field] += event[field]
    rows = [f"Generation stats: {len(files)} recent logs; skipped records or oversized files: {skipped}"]
    for model, counts in sorted(totals.items()):
        stops = " ".join(f"{k}={counts[k]}" for k in sorted(counts) if k.startswith("stop:"))
        rows.append(f"{model}: calls={counts['calls']} input_tokens={counts['input_tokens']} "
                    f"output_tokens={counts['output_tokens']} elapsed_ms={counts['elapsed_ms']} {stops}")
    return "\n".join(rows) if totals else rows[0] + "\nNo generation data."
