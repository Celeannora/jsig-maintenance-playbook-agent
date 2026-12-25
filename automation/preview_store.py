"""One approved preview under the runner lock, never a patch or executable.

The external log directory must be private to the runner. SHA-256 detects
accidental modification; it is not authentication against a local writer.
The orchestrator owns branch, base, queue, quarantine and delivery checks.
It selects the current job independently of the slot. A stored preview cannot
choose a recipe or supply file content. Card and change schemas are disjoint.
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
CHANGE_FIELDS = {"kind", "id", "fingerprint", "plan_sha256", "ref", "base",
                 "tree", "timestamp", "verdict", "sha256"}
CHANGE_REF = "refs/heads/agent/continuous-improvement"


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


def _validate_common(bundle, fields, base):
    _require(isinstance(bundle, dict) and bundle.keys() == fields, "has invalid fields or kind")
    _require(bundle["sha256"] == _checksum(bundle), "checksum mismatch")
    _require(bundle["base"] == base, "base changed")
    for key in ("base", "tree"):
        _require(isinstance(bundle[key], str) and re.fullmatch(r"[0-9a-f]{40}(?:[0-9a-f]{24})?", bundle[key]),
                 "has invalid Git object ID")
    for key in ("answer", "verdict") if "answer" in fields else ("verdict",):
        text = bundle[key]
        _require(isinstance(text, str) and 0 < len(text) <= 65536 and text.strip(),
                 "has invalid response")
    _fresh(bundle["timestamp"])


def _validate(bundle, task, base):
    _validate_common(bundle, FIELDS, base)
    _require(isinstance(task, dict) and task.keys() <= {"id", "status"}
             and isinstance(task.get("id"), str) and re.fullmatch(r"MRC-NET-\d{3}", task["id"])
             and task.get("status", "ready") in ("ready", "revise")
             and bundle["task"] == task, "task no longer eligible")


def save(root, logs, task, base, tree, timestamp, answer, verdict):
    """Publish only after prepare, the critic gate and the final checkout checks."""
    bundle = dict(task=task, base=base, tree=tree, timestamp=timestamp,
                  answer=answer, verdict=verdict)
    bundle["sha256"] = _checksum(bundle)
    _validate(bundle, task, base)
    _write(root, logs, bundle)


def _write(root, logs, bundle):
    path = _path(root, logs)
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


def _read(root, logs):
    """Read a bounded regular file. Never echo cached model output on failure."""
    path = _path(root, logs)
    try:
        before = path.lstat()
        _require(stat.S_ISREG(before.st_mode) and before.st_nlink == 1
                 and not getattr(before, "st_file_attributes", 0) & stat.FILE_ATTRIBUTE_REPARSE_POINT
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
    return bundle


def load(root, logs, task, base):
    bundle = _read(root, logs)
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


def _plan_digest(plan):
    """Bind all planner metadata plus the actual input and output, never save them."""
    text = {"id", "fingerprint", "path", "track", "recipe", "title", "evidence",
            "steelman", "acceptance", "preserve", "before_sha256", "after_sha256"}
    _require(isinstance(plan, dict) and plan.keys() == text | {"paths", "priority", "before", "after"}
             and all(isinstance(plan[k], str) and plan[k].strip() for k in text)
             and type(plan["priority"]) is int and plan["track"] in ("code", "report")
             and re.fullmatch(r"JOB-[0-9a-f]{16}", plan["id"])
             and re.fullmatch(r"[0-9a-f]{64}", plan["fingerprint"]), "invalid repair plan")
    path = plan["path"]
    _require(plan["paths"] == [path] and path.isprintable() and "\\" not in path and ":" not in path
             and all(part.casefold() not in ("", ".", "..", ".git") for part in path.split("/")),
             "invalid repair scope")
    for key in ("before", "after"):
        _require(isinstance(plan[key], bytes) and
                 hashlib.sha256(plan[key]).hexdigest() == plan[key + "_sha256"],
                 "repair content mismatch")
    _require(plan["before"] != plan["after"], "empty repair")
    metadata = {k: v for k, v in plan.items() if k not in ("before", "after")}
    return hashlib.sha256(_encode(metadata)).hexdigest()


def _validate_change(bundle, plan, base):
    _validate_common(bundle, CHANGE_FIELDS, base)
    _require(bundle["kind"] == "change" and bundle["ref"] == CHANGE_REF,
             "wrong repair kind or branch")
    _require(bundle["plan_sha256"] == _plan_digest(plan)
             and bundle["id"] == plan["id"] and bundle["fingerprint"] == plan["fingerprint"],
             "repair plan changed")


def save_change(root, logs, plan, base, tree, timestamp, verdict):
    """Store proof only after deterministic checks and independent review pass."""
    digest = _plan_digest(plan)
    bundle = dict(kind="change", id=plan["id"], fingerprint=plan["fingerprint"],
                  plan_sha256=digest, ref=CHANGE_REF, base=base, tree=tree,
                  timestamp=timestamp, verdict=verdict)
    bundle["sha256"] = _checksum(bundle)
    _validate_common(bundle, CHANGE_FIELDS, base)
    _write(root, logs, bundle)


def load_change(root, logs, plan, base):
    """Require the same eligible plan freshly selected by the trusted backlog."""
    bundle = _read(root, logs)
    _validate_change(bundle, plan, base)
    return bundle


def replay_change(bundle, work, plan, log, prepare_change, validate_review):
    """Reapply the local recipe and recheck its exact review, without inference."""
    from quality import Defer

    base = bundle["base"]
    _validate_change(bundle, plan, base)
    tree = prepare_change(work, plan, log, timestamp=bundle["timestamp"])
    _require(tree == bundle["tree"], "tree changed")
    try:
        approved = validate_review(bundle["verdict"], plan, base, tree) is None
    except (ValueError, Defer):
        approved = False
    _require(approved, "review no longer passes")
    _validate_change(bundle, plan, base)
    return tree
