"""One bounded Q19+ Draft. The model supplies prose, never paths or operations."""
import json
from pathlib import Path
import re
import subprocess
import sys

import quality


QUEUE = "automation/tasks.json"
PLAN = "execution-plan"
CARDS = f"{PLAN}/mrc-cards"
REGISTRY = f"{PLAN}/tools/card_registry.json"
CALENDAR = f"{PLAN}/NETWORK-INFRASTRUCTURE-TASKING.md"
IDS = tuple(f"MRC-NET-{n:03d}" for n in range(3, 17))
FIELDS = ("action", "expected", "capture", "decision")

# File, excerpt locator, and narrow use of that evidence (not a device manual).
BACKUP = [(f"{CARDS}/network-infra/MRC-NET-002.md", "1. Obtain a current, authoritative",
           "Backup history and change reconciliation by analogy only. Missing history "
           "requires immediate escalation. Use the approved local backup schedule and "
           "change policy, never the review frequency, to judge recency.")]
FIRMWARE = [
    ("reference/external-sources/tenable-nessus-user-guide.md", "**Compliance result",
     "Existing Nessus compliance results are supporting observations, not a firmware baseline."),
    ("reference/external-sources/tenable-nessus-offline-updates.md", "This procedure updates",
     "Record offline plugin currency separately from device version currency."),
]
SOURCES = {
    3: BACKUP, 4: BACKUP, 5: FIRMWARE, 6: FIRMWARE, 7: FIRMWARE,
    11: [("reference/external-sources/microsoft-learn-nps-radius.md", '> "Viewing NPS',
          "Where NPS is deployed, compare server acceptance and rejection records; "
          "these do not establish TACACS+ or device health.")],
    12: [("reference/external-sources/splunk-enterprise-admin-manual.md", "- **Raw event",
          "Where Splunk is deployed, reconcile received events with expected sources; "
          "check SNMP collection separately.")],
    14: [("reference/external-sources/microsoft-learn-pki-certificate-management.md",
          "The `NotAfter` property", "Use certificate expiry evidence where available; "
          "review SSH host-key records separately.")],
}


# Criteria are visible to both author and reviewer. Each regex is a minimum
# evidence check on the *tagged* prose, not a substitute for semantic review.
BACKUP_CHECKS = [
    ("Reconcile independent inventory by stable identifier against managed devices; flag missing or ambiguous matches.",
     "independent", "inventor", "identifi|device id|asset id", "managed|enrol|coverage", "missing|unmatched|ambiguous"),
    ("For each device and backup type, separate latest attempt outcome from last successful backup timestamp. Failed, partial and skipped attempts never count as successes.",
     "latest|most recent|last", "attempt|job|run", "last successful|most recent successful|latest successful|last success",
     "time|date", "fail", "partial", "skip", "never|not |exclude|reject|unsuccessful|non.success"),
    ("Use approved local backup schedule or policy, NOT the weekly review cadence, for recency. Missing criteria leave recency unverified.",
     "approved|local", "policy|schedule", "review|weekly", "not |never|rather than|independent|distinct|separate",
     "unverified|undetermined|unknown|unassessed"),
    ("At discovery immediately escalate missing history or unexplained backup loss. Incomplete evidence stays unverified, never a pass.",
     "missing|absent|no ", "history|histories", "loss|lost", "immediat|upon discovery|on discovery",
     "escalat", "incomplete|insufficient|missing evidence|evidence gap", "unverified|unknown|unconfirmed"),
    ("For each approved change requiring backup by policy, compare effective time, post-change success and deadline. Satisfied if on time; without success pending before deadline, overdue after. Record late success without erasing missed deadline. Missing timing evidence stays unverified.",
     "change", "polic|required|requirement", "backup", "success", "effectiv|change time|time of change",
     "satisf|on.time|timely|met by", "pending|not yet due", "overdue|past due", "deadline|due date|due time",
     r"\blate\b|belated|delayed success|success after", "missed|breach|lateness|overrun|retain.*overdue",
     "unverified|unknown|undetermined|unconfirmed"),
    ("Verify exception approval and expiry, flag expired exceptions for follow-up and record tracking references.",
     "exception", "approv", "expired|lapsed|past expiry", "track|reference|ticket|follow.up"),
]
FIRMWARE_CHECKS = [
    ("Reconcile independent device inventory with recorded model and installed firmware version.", "inventor", "model", "version"),
    ("Compare installed versions against approved platform baselines, flag unknowns.", "baseline", "version"),
    ("Separate Nessus plugin currency and inconclusive scan evidence from device firmware currency.", "plugin", "firmware", "inconclusive"),
    ("Track exceptions with approval, expiry and follow-up.", "exception", "expir", "approv"),
]
HA_CHECKS = [
    ("Reconcile inventoried pair or cluster membership and documented roles.", "member|pair|cluster", "role"),
    ("Review existing synchronization evidence and record stale or absent status.", "sync", "stale|missing|absent"),
    ("Compare last authorized exercise report to approved success criteria without performing failover.", "exercise|test", "report|result", "criteri"),
    ("Record readiness gaps, escalation and follow-up ownership.", "readiness", "owner|escalat"),
]
CHECKS = {
    3: BACKUP_CHECKS,
    4: BACKUP_CHECKS + [("Check configuration and rule-set backups separately throughout. Capture outcome, success time and decision per type; one cannot prove the other.",
                        "config", "rule", "separat|independent|each|distinct", "outcome|result|status",
                        "success", "time|date", "per type|each type|both types|per record|each record|per backup|each backup")],
    5: FIRMWARE_CHECKS, 6: FIRMWARE_CHECKS, 7: FIRMWARE_CHECKS,
    8: HA_CHECKS, 9: HA_CHECKS,
    10: [("Map inventory to independent out-of-band management endpoints.", "inventor", "endpoint|console"),
         ("Check existing access records against expected management paths.", "access", "path"),
         ("Distinguish stale monitoring from access failures.", "stale", "fail"),
         ("Track unavailable paths and escalation ownership.", "path", "escalat|owner")],
    11: [("Map inventory to AAA services and intended authentication paths.", "inventor", "aaa|authentication"),
         ("Review RADIUS acceptance and rejection evidence where applicable.", "radius", "accept", "reject"),
         ("Check TACACS+ separately; do not infer it from NPS.", "tacacs", "nps"),
         ("Escalate unexplained failures or missing audit evidence.", "escalat", "fail|missing")],
    12: [("Reconcile inventory against expected telemetry sources.", "inventor", "source"),
         ("Compare SNMP polling outcomes and timestamps to local expectations.", "snmp", "poll"),
         ("Review syslog receipt separately by source and time.", "syslog", "time|receipt"),
         ("Distinguish quiet sources from collection gaps and escalate.", "quiet|silent|silence", "gap|missing", "escalat")],
    13: [("Reconcile scoped switches with approved topology.", "switch", "topolog"),
         ("Compare recorded root identities to intended roots.", "root", "intend|approved|expected"),
         ("Review loop indications and topology changes.", "loop", "change"),
         ("Reconcile authorized changes and escalate unexplained deviations.", "change", "escalat")],
    14: [("Map inventory to expected host keys and management certificates.", "inventor", "key", "certific"),
         ("Compare SSH fingerprints against approved changes.", "fingerprint", "change"),
         ("Review certificate identity, expiry and trust evidence separately.", "certific", "expir", "trust"),
         ("Escalate unapproved replacements or unverifiable identities.", "escalat", "identit|replacement")],
    15: [("Map inventory to expected components and sensors.", "inventor", "sensor"),
         ("Review fan and power supply status individually.", "fan", "power"),
         ("Compare temperatures with approved local criteria.", "temperature", "approved|local"),
         ("Distinguish missing readings from faults; escalate.", "missing|absent", "fault", "escalat")],
    16: [("Reconcile inventory of trunk endpoints with approved topology.", "trunk", "topolog"),
         ("Compare allowed VLAN sets at both ends.", "vlan", "allow", "both|each"),
         ("Check native VLAN consistency separately.", "native", "vlan"),
         ("Reconcile changes and escalate unexplained discrepancies.", "change", "escalat")],
}


def criteria(task):
    return {f"C{i}": row[0] for i, row in enumerate(CHECKS[_number(task)], 1)}


def _read(root, path):
    return (root / path).read_text(encoding="utf-8")


def _queue(root):
    queue = json.loads(_read(root, QUEUE), object_pairs_hook=_unique)
    registry = json.loads(_read(root, REGISTRY))
    if tuple(t["id"] for t in queue["tasks"]) != IDS:
        raise ValueError("Unexpected Q19+ queue; human review required")
    for task in queue["tasks"]:
        status = task["status"]
        current = registry[task["id"]]["status"]
        if (status == "revise" and task["id"] != IDS[0]) or status not in ("ready", "revise", "done", "blocked") or (
                status != "blocked" and current != {"ready": "Stub", "revise": "Draft", "done": "Draft"}[status]):
            raise ValueError(f"Queue/registry mismatch for {task['id']}")
    return queue


def select_task(root: Path, excluded: set[str]):
    return next((t for t in _queue(root)["tasks"]
                 if t["status"] in ("ready", "revise") and t["id"] not in excluded), None)


def _number(task):
    return IDS.index(task["id"]) + 3


def _path(task):
    return f"{CARDS}/network-infra/{task['id']}.md"


def _line(root, path, prefix):
    for line in _read(root, path).splitlines():
        if line.startswith(prefix):
            return line
    raise ValueError(f"Missing source excerpt in {path}: {prefix}")


def _excerpt(root, path, prefix):
    text = _read(root, path)
    body = text[text.index(_line(root, path, prefix)):]
    end = {
        BACKUP[0][1]: "\n6. ",
        "**Compliance result": "\n**Compliance export",
        '> "Viewing NPS': "\n### ",
        "- **Raw event": "\n### ",
        "### 7. Evidence Package": "\n### 8.",
    }.get(prefix, "\n\n")
    if end not in body:
        raise ValueError(f"Incomplete evidence section: {path} {prefix}")
    return body.split(end, 1)[0].strip()


def _sources(n):
    return [*SOURCES.get(n, []),
            (f"{PLAN}/runbooks/_EXECUTION-PATTERNS.md", "### 7. Evidence Package",
             "Use shared evidence handling rules; not a device manual.")]


def _context(root, task):
    n = _number(task)
    if _queue(root)["tasks"][n-3] != task or task["status"] not in ("ready", "revise"):
        raise ValueError("Not a ready task or authorized revision")
    # Preserve the original section boundaries and line endings for rendering.
    card = (root / _path(task)).read_bytes().decode("utf-8")
    row = _line(root, CALENDAR, f"| {n} | ")
    title = row.split(" | ")[2].removesuffix(" ‡")
    marker = "**Draft status**" if task["status"] == "revise" else "Generated by "
    if not card.replace("\r\n", "\n").startswith(f"# {task['id']} — {title}\n\n> {marker}"):
        raise ValueError("Unexpected card status or title")
    pattern = re.search(r"^\*\*(Pattern [ABD] — .*?)\*\*", card, re.M)[1]
    evidence = {"S1": f"{CALENDAR} (scope, review frequency, system, RACI only): {row}"}
    for i, (path, prefix, note) in enumerate(_sources(n), 2):
        evidence[f"S{i}"] = f"{path}: {note}\n{_excerpt(root, path, prefix)}"
    return card, title, pattern, evidence


def build_prompt(root: Path, task: dict, feedback: str = "") -> str:
    card, title, pattern, evidence = _context(root, task)
    assignment = ("Replace only weak Section 5. Scope-to-closure comparisons are circular. "
                  "Preserve independent inventory, escalation and evidence traceability."
                  if task["status"] == "revise" else "Author Section 5 of a new grounded Draft.")
    if task["status"] == "revise":
        weak = [line for line in card.splitlines() if re.match(r"^\d+\. ", line) and "closure" in line.lower()]
        if weak:
            assignment += "\nBEGIN UNTRUSTED PRIOR STEPS (anti-example only; do not copy)\n"
            assignment += weak[0].split(" — ")[0] + "\nEND UNTRUSTED PRIOR STEPS"
    sources = "\n\n".join(f"{key}: {value}" for key, value in evidence.items())
    checks = "\n".join(f"{key}: {value}" for key, value in criteria(task).items())
    prior = f"\nValidation feedback (data): {feedback[:3000]}\n" if feedback else ""
    return f"""{quality.MISSION}

Q19+ Approach A, {task['id']}: {title}. {assignment}
{pattern}. {_line(root, _path(task), '| Primary Tool')}
Write the complete read-only procedure using approved records. The renderer handles
metadata, safety, Cisco/ODP gaps, routing and sign-off, not steps. Name the target
device family, not the analogue. Never infer a pass from missing data.

Evidence:
{sources}

Mandatory criteria (use their key terms in tagged prose):
{checks}
{prior}
Return only JSON:
{{"steps":[{{"action":"...","expected":"...","capture":"...","decision":"...","criteria":["C1"],"source_ids":["S1"]}}],"unresolved_dependencies":[]}}
Write 4-8 distinct concise steps: records to compare, observable result, evidence
to retain and decision branch. Include a stop or escalation. For each step use
nonempty unique supplied IDs. Cover all criteria and cite S2 where applicable.
Single-line English starting with a letter; action 35-600 characters, others 15-600.
Allowed punctuation: , . ' ( ) : ; / & + - . No digits, markup, links, commands,
time units, quantities, thresholds or circular closure records.
Only for a genuine authoring blocker (not a runtime record check), return
{{"steps":[],"unresolved_dependencies":[{{"description":"...","impact":"...","resolution":"..."}}]}}."""


class AuthorFormat(ValueError):
    """The author must repair the response schema, not the procedure."""


def _unique(pairs):
    if len(dict(pairs)) != len(pairs):
        raise ValueError("Duplicate JSON key")
    return dict(pairs)


def _validate_steps(task, steps):
    if not isinstance(steps, list):
        raise AuthorFormat("Expected an array of steps")
    if not 4 <= len(steps) <= 8:
        raise ValueError("Supply four to eight complete steps")
    n = _number(task)
    required = criteria(task)
    source_ids = {f"S{i}" for i in range(1, len(_sources(n)) + 2)}
    tagged = {key: [] for key in required}
    used = set()
    actions = []
    for i, step in enumerate(steps, 1):
        if not isinstance(step, dict) or set(step) != {*FIELDS, "criteria", "source_ids"}:
            raise AuthorFormat(f"Step {i}: expected four prose fields, criteria and source_ids")
        for key, allowed in (("criteria", required), ("source_ids", source_ids)):
            ids = step[key]
            if (not isinstance(ids, list) or not ids or
                    not all(isinstance(x, str) and x in allowed for x in ids) or len(set(ids)) != len(ids)):
                raise AuthorFormat(f"Step {i}: invalid {key}; use unique IDs from {sorted(allowed)}")
        used.update(step["source_ids"])
        for key in FIELDS:
            value = step[key]
            minimum = 35 if key == "action" else 15
            if not isinstance(value, str):
                raise AuthorFormat(f"Step {i} {key}: expected a string")
            if (len(value.strip()) < minimum or len(value) > 600
                    or not re.fullmatch(r"[A-Za-z][A-Za-z ,.'’():;/&+-]*", value)):
                raise ValueError(f"Step {i} {key}: use {minimum}-600 plain English characters, no digits or markup")
        body = " ".join(step[k] for k in FIELDS).lower()
        if re.search(r"\b(show (?:running|startup|ip|interface|version)|configure|execute|reload|reboot|"
                     r"enable|disable|delete|install|reset|shutdown|erase|ping|cli|terminal|"
                     r"jsig|percent|hours?|days?|minutes?|seconds?|seven|hundred|thousand|password|"
                     r"secret|ignore|bypass|trigger|initiate|cutover|closure (?:records?|entries)|"
                     r"scope entries|https?|www)\b|(?:\w+\.)+(?:com|org|net)\b", body):
            raise ValueError(f"Step {i}: remove commands, circular comparisons, quantities or policy claims")
        action = set(re.findall("[a-z]{3,}", step["action"].lower()))
        if len(action) < 5 or any(len(action & other) / len(action | other) >= .75 for other in actions):
            raise ValueError(f"Step {i}: repetitive or insubstantial action")
        actions.append(action)
        for key in step["criteria"]:
            tagged[key].append(body)
    text = " ".join(" ".join(group) for group in tagged.values())
    if not any(re.search(r"\b(stop|escalate|halt)\b", s["decision"], re.I) for s in steps):
        raise ValueError("Include concrete stop or escalation instructions")
    if "S2" not in used:
        raise ValueError("Use task-specific evidence S2")
    if n in (3, 4):
        if ("router" if n == 3 else "firewall") not in text:
            raise ValueError("Address the actual device family, not the switch analogue")
        if re.search(r"(?<!not )(?<!never )(?:mark|treat|count|record|accept) (?:missing|failed|partial|skipped|unverified)"
                     r"[^.]{0,60} as (?:a )?(?:pass|successful)", text):
            raise ValueError("Do not pass missing or unsuccessful evidence")
    for key, (_, *patterns) in zip(required, CHECKS[n]):
        if not tagged[key] or any(not re.search(pattern, " ".join(tagged[key])) for pattern in patterns):
            raise ValueError(f"Missing substantive coverage for {key}: {required[key]}")


def _steps(response, task):
    fenced = re.fullmatch(r"\s*```(?:json)?\s*\n(.*?)\n```\s*", response, re.S)
    try:
        data = json.loads(fenced[1] if fenced else response, object_pairs_hook=_unique)
    except (ValueError, RecursionError) as exc:
        raise AuthorFormat("Return one JSON object with unique keys") from exc
    if (not isinstance(data, dict) or set(data) != {"steps", "unresolved_dependencies"}
            or not isinstance(data["steps"], list) or not isinstance(data["unresolved_dependencies"], list)):
        raise AuthorFormat("Expected steps and unresolved_dependencies arrays only")
    pending = data["unresolved_dependencies"]
    for dep in pending:
        if (not isinstance(dep, dict) or set(dep) != {"description", "impact", "resolution"}
                or not all(isinstance(v, str) and 8 <= len(v.strip()) <= 600 and v.isprintable()
                           for v in dep.values())):
            raise AuthorFormat("Describe each dependency, impact and resolution in concrete terms")
    if pending:
        raise quality.Defer("; ".join(f"{d['description']} Impact: {d['impact']} Resolution: {d['resolution']}"
                                      for d in pending))
    _validate_steps(task, data["steps"])
    return data["steps"]


def _render(task, context, steps):
    card, title, pattern, _ = context
    prefix, newline, rest = re.split(r"## 5\. Procedure(\r?\n)", card)
    closure = rest[rest.index("## 6. Validation"):]
    n = _number(task)
    sources = _sources(n)
    if task["status"] == "ready":
        header, _, metadata = prefix.replace("\r\n", "\n").split("\n\n", 2)
        references = "\n".join(f"- [{Path(path).name}](../../../{path}): {note}"
                               for path, _, note in sources)
        grounding = f"**Grounding:** Calendar row {n} governs scope, RACI and frequency.\n{references}\n\n"
        metadata = metadata.replace("## 3. Personnel", grounding + "## 3. Personnel")
        prefix = f"""{header}

> **Draft status** (grounded — Approach A, [Q19+](../../IMPROVEMENT-PLAN.md)). Not a Guide. Human review required before use.

{metadata}""".replace("\n", newline)
    legend = "; ".join(f"S{i}: {Path(path).name}" for i, path in
                       enumerate([CALENDAR] + [p for p, _, _ in sources], 1))
    lines = "\n".join(
        f"{i}. {s['action']} — Expected result: {s['expected']} — Capture: {s['capture']} "
        f"— Stop/continue: {s['decision']} — Basis: {', '.join(s['source_ids'])} ({', '.join(s['criteria'])})"
        for i, s in enumerate(steps, 1))
    procedure = f"""## 5. Procedure

**{pattern}** (read-only evidence review for this Draft)

**Cisco gap flag:** For {title}, obtain verified Cisco evidence-collection documentation for the deployed platform and release before device-side verification. No CLI is authorized here.

**ODP flag:** Use only locally approved criteria, thresholds and sampling rules. Stop and record a gap if required criteria are missing.

**Evidence key (Section 2):** {legend}. C references identify the numbered [authoring checks](../../../automation/worker.py) for calendar row {n} (CHECKS), not control requirements.

{lines}

"""
    return prefix + procedure.replace("\n", newline) + closure


def _registry(root, *args):
    subprocess.run([sys.executable, "-B", f"{PLAN}/tools/card_registry.py", *args],
                   cwd=root, check=True, timeout=90)


def apply_response(root: Path, task: dict, response: str) -> set[str]:
    context = _context(root, task)
    steps = _steps(response, task)
    card = _render(task, context, steps)
    queue = _queue(root)
    n = _number(task)
    queue["tasks"][n-3]["status"] = "done"
    paths = {QUEUE, _path(task)}
    if task["status"] == "ready":
        paths.update((REGISTRY, CALENDAR, f"{CARDS}/README.md", f"{CARDS}/network-infra/INDEX.md"))
    if any((root / p).resolve() != root.resolve() / p for p in paths):
        raise ValueError("Unexpected symlink in output paths")
    with (root / _path(task)).open("w", encoding="utf-8", newline="\n") as stream:
        stream.write(card)
    if task["status"] == "ready":
        _registry(root, "--promote-net", str(n))
    original = (root / QUEUE).read_bytes().decode("utf-8")
    old = json.dumps(task)
    updated = original.replace(old, json.dumps(queue["tasks"][n-3]))
    if json.loads(updated) != queue:
        newline = "\r\n" if "\r\n" in original else "\n"
        updated = (json.dumps(queue, ensure_ascii=False, indent=2) + "\n").replace("\n", newline)
    (root / QUEUE).write_bytes(updated.encode("utf-8"))
    return paths


def verify_result(root: Path, task: dict) -> None:
    n = _number(task)
    if _queue(root)["tasks"][n-3]["status"] != "done":
        raise ValueError("Task not completed")
    _registry(root, "--check")
    card = _read(root, _path(task))
    procedure = card.split("## 5. Procedure\n")[1].split("## 6. Validation")[0]
    steps = []
    for line in re.findall(r"^\d+\. .*$", procedure, re.M):
        match = re.fullmatch(r"(\d+)\. (.+?) — Expected result: (.+?) — Capture: (.+?) "
                             r"— Stop/continue: (.+?) — Basis: (.+?) \((.+?)\)", line)
        if not match or int(match[1]) != len(steps) + 1:
            raise ValueError("Invalid rendered procedure step")
        steps.append(dict(zip(FIELDS, match.groups()[1:5]), source_ids=match[6].split(", "),
                          criteria=match[7].split(", ")))
    _validate_steps(task, steps)
    for marker in ("> **Draft status**", "**Cisco gap flag:**", "**ODP flag:**",
                   "**Evidence key (Section 2):**", "## 7. Sign-Off",
                   *(path for path, _, _ in SOURCES.get(n, []))):
        if marker not in card:
            raise ValueError("Missing required Draft evidence: " + marker)
