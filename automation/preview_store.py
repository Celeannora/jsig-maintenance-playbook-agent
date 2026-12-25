"""One approved preview under the runner lock, never a patch or executable.

The external log directory must be private to the runner. SHA-256 detects
accidental modification; it is not authentication against a local writer.
The orchestrator owns branch, base, queue, quarantine and delivery checks.
"""

from datetime import datetime, timedelta, timezone
import hashlib
import json
import os
from pathlib import Path
import re
import stat
import tempfile


FILENAME = "approved-preview.json"
TTL = timedelta(hours=24)
MAX_BYTES = 2 * 1024 * 1024
FIELDS = {"task", "base", "tree", "timestamp", "answer", "verdict", "sha256"}


def _require(ok, reason):
    if not ok:
        raise RuntimeError(f"preview {reason}; run a new --preview")


def _path(root, logs):
    directory = Path(logs).resolve(strict=True)
    _require(not directory.is_relative_to(Path(root).resolve(strict=True))
             and not any(p.name.casefold() == ".git" or (p / ".git").exists()
                         for p in (directory, *directory.parents)),
             "storage must be outside Git")
    if os.name == "posix":
        info = directory.stat()
        _require(info.st_uid == os.getuid() and not info.st_mode & 0o022,
                 "directory must be controlled by the runner")
    return directory / FILENAME


def invalidate(root, logs):
    """Call before any preview attempt (even if no task), and after shipping."""
    _path(root, logs).unlink(missing_ok=True)


def _encode(value):
    return (json.dumps(value, sort_keys=True, ensure_ascii=True, separators=(",", ":"),
                       allow_nan=False) + "\n").encode("ascii")


def _checksum(bundle):
    return hashlib.sha256(_encode({k: v for k, v in bundle.items() if k != "sha256"})).hexdigest()


def _fresh(timestamp):
    try:
        instant = datetime.fromisoformat(timestamp)
    except (TypeError, ValueError):
        raise RuntimeError("invalid preview timestamp") from None
    # fromisoformat alone also accepts non-T separators (including a newline).
    _require(instant.tzinfo == timezone.utc and instant.isoformat() == timestamp,
             "timestamp must be canonical UTC")
    _require(timedelta(0) <= datetime.now(timezone.utc) - instant < TTL,
             "expired or future-dated")


def _validate(bundle, task, base):
    _require(isinstance(bundle, dict) and bundle.keys() == FIELDS, "has invalid fields")
    _require(bundle["sha256"] == _checksum(bundle), "checksum mismatch")
    _require(isinstance(task, dict) and task.keys() <= {"id", "status"}
             and isinstance(task.get("id"), str) and re.fullmatch(r"MRC-NET-\d{3}", task["id"])
             and task.get("status", "ready") in ("ready", "revise")
             and bundle["task"] == task, "task no longer eligible")
    _require(bundle["base"] == base, "base changed")
    for key in ("base", "tree"):
        _require(isinstance(bundle[key], str) and re.fullmatch(r"[0-9a-f]{40}(?:[0-9a-f]{24})?", bundle[key]),
                 "has invalid Git object ID")
    for key in ("answer", "verdict"):
        text = bundle[key]
        _require(isinstance(text, str) and 0 < len(text) <= 65536 and text.strip(),
                 "has invalid response")
    _fresh(bundle["timestamp"])


def save(root, logs, task, base, tree, timestamp, answer, verdict):
    """Publish only after prepare, the critic gate and the final checkout checks."""
    path = _path(root, logs)
    bundle = dict(task=task, base=base, tree=tree, timestamp=timestamp,
                  answer=answer, verdict=verdict)
    bundle["sha256"] = _checksum(bundle)
    _validate(bundle, task, base)
    raw = _encode(bundle)
    _require(len(raw) <= MAX_BYTES, "too large")
    stream = tempfile.NamedTemporaryFile(dir=path.parent, delete=False)
    temp = Path(stream.name)
    try:
        with stream:
            stream.write(raw)
            stream.flush()
            os.fsync(stream.fileno())
        temp.replace(path)
    finally:
        temp.unlink(missing_ok=True)


def load(root, logs, task, base):
    """Read a bounded regular file. Never echo cached model output on failure."""
    path = _path(root, logs)
    try:
        before = path.lstat()
        _require(stat.S_ISREG(before.st_mode) and before.st_nlink == 1
                 and before.st_size <= MAX_BYTES, "file is unsafe or too large")
        if os.name == "posix":
            _require(before.st_uid == os.getuid() and not before.st_mode & 0o077,
                     "file is not private")
        with path.open("rb") as stream:
            _require(os.path.samestat(before, os.fstat(stream.fileno())), "file changed")
            raw = stream.read(MAX_BYTES + 1)
        _require(len(raw) <= MAX_BYTES, "too large")
        bundle = json.loads(raw)
        # Require the exact canonical encoding, including unique field names.
        _require(_encode(bundle) == raw, "encoding changed")
    except (OSError, ValueError, RecursionError):
        raise RuntimeError("missing or unreadable approved preview; run a new --preview") from None
    _validate(bundle, task, base)
    return bundle


def replay(bundle, work, worker, task, log, prepare, validate_review):
    """Rebuild from the original answer without inference. Never apply a saved diff."""
    from quality import Defer

    _validate(bundle, task, bundle["base"])
    tree = prepare(work, worker, task, bundle["answer"], log, timestamp=bundle["timestamp"])
    _require(tree == bundle["tree"], "tree changed")
    try:
        approved = validate_review(bundle["verdict"], bundle["answer"], task) is None
    except (ValueError, Defer):
        approved = False
    _require(approved, "review no longer passes")
    _fresh(bundle["timestamp"])
    return tree
