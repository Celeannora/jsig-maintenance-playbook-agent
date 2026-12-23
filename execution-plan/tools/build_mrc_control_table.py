#!/usr/bin/env python3
"""Build the MRC control-family cross-reference index (all cards).

Regenerates ``execution-plan/mrc-cards/MRC-CONTROL-FAMILY-INDEX.md``: a table of
every MRC and its associated JSIG control family. Card counts are derived at
runtime (never hard-coded) so the index regenerates cleanly as cards are added.

Sources (no fabrication — everything is read from existing tracked artifacts):
  * Master MRC rows: ``tools/data/role_task_index.json`` (the authoritative
    calendar mapping built by ``build_role_task_index.py`` — family + cited control
    ID(s) + frequency + title).
  * Ops MRC-OPS-001..084 and network MRC-NET-001..016: parsed from the cards
    themselves (H1 title, §1 Periodicity/Frequency, §2 "JSIG relationship" note).
    Per AGENTS.md these are operational / functional-health tasks with **no formal
    JSIG control requirement**; the "Operationally supports" column lists only the
    nearby control ID(s) each card's own §2 text names (informational, not an
    obligation). Cards that name none (generic "availability/integrity intent"
    wording) are shown as "— (operational)".

Read-only over all inputs; writes only the index file. Idempotent.
"""
import json
import os
import re
import sys
from collections import Counter, defaultdict

try:
    sys.stdout.reconfigure(encoding="utf-8")
except Exception:
    pass

HERE = os.path.dirname(os.path.abspath(__file__))          # .../execution-plan/tools
ROOT = os.path.dirname(os.path.dirname(HERE))              # repo root
MRC = os.path.join(ROOT, "execution-plan", "mrc-cards")
OUT = os.path.join(MRC, "MRC-CONTROL-FAMILY-INDEX.md")
ROLE_INDEX = os.path.join(HERE, "data", "role_task_index.json")

# Control ID like "SC-7", but NOT the tail of a 3-letter token such as "MRC-058"
# (negative lookbehind: the char before the 2-letter family code must not be A-Z).
CTRL = re.compile(r"(?<![A-Z])[A-Z]{2}-\d+")

# Frequency cell: the value is always the bolded token, e.g. "**Weekly**" or
# "**Weekly** (job-success review; ...)" — capture only the bolded word.
FREQ = re.compile(r"\|\s*Periodicity / Frequency\s*\|\s*\*\*(.+?)\*\*")
H1 = re.compile(r"^#\s+(MRC-[\w-]+)\s+—\s+(.+?)\s*$", re.M)


def fam_sort_key(fam):
    # "All 26" (program-wide) sorts last; otherwise alphabetical by family code.
    return (1, "") if fam.startswith("All") else (0, fam)


def load_master():
    with open(ROLE_INDEX, encoding="utf-8") as f:
        data = json.load(f)
    tasks = {}
    for _role, buckets in data.items():
        for _bucket, entries in buckets.items():
            for t in entries:
                tasks[int(t["num"])] = t
    if not tasks:
        raise SystemExit("no master tasks found in role_task_index.json — regenerate it with build_role_task_index.py")
    rows = []
    for num in sorted(tasks):
        t = tasks[num]
        rows.append({
            "id": f"MRC-{num:03d}",
            "title": t["task"].strip(),
            "family": t.get("family", "").strip(),
            "controls": t.get("controls", "").strip(),
            "freq": t.get("frequency", "").strip(),
        })
    return rows


def parse_card(path):
    with open(path, encoding="utf-8") as f:
        txt = f.read()
    m = H1.search(txt)
    cid, title = (m.group(1), m.group(2)) if m else ("?", "?")
    fm = FREQ.search(txt)
    freq = fm.group(1).strip() if fm else ""
    jm = re.search(r"\*\*JSIG relationship:\*\*(.*?)(?:\n\s*\n|\n\*\*Other references)", txt, re.S)
    jsig = jm.group(1).strip() if jm else ""
    return cid, title, freq, jsig


def cards_in(subdir, prefix):
    dd = os.path.join(MRC, subdir)
    fs = [f for f in os.listdir(dd)
          if f.startswith(prefix) and f.endswith(".md") and f != "INDEX.md"]
    return sorted(fs, key=lambda f: int(re.search(r"(\d+)", f).group(1)))


def build_rows(subdir, prefix):
    rows = []
    for f in cards_in(subdir, prefix):
        cid, title, freq, jsig = parse_card(os.path.join(MRC, subdir, f))
        supports = sorted(set(CTRL.findall(jsig)))
        rows.append({"id": cid, "title": title, "freq": freq,
                     "supports": ", ".join(supports)})
    return rows


def main():
    master = load_master()
    ops = build_rows("ops", "MRC-OPS-")
    net = build_rows("network-infra", "MRC-NET-")
    if not ops or not net:
        raise SystemExit(f"expected non-empty ops + net card sets, got {len(ops)} + {len(net)}")

    fam_count = Counter(r["family"] for r in master)
    fam_members = defaultdict(list)
    for r in master:
        fam_members[r["family"]].append(r["id"])

    L = []
    L.append(f"# MRC Control-Family Index — all {len(master) + len(ops) + len(net)} cards")
    L.append("")
    L.append("> Generated cross-reference of every MRC and its associated JSIG control family. "
             f"Master rows (MRC-001…{len(master):03d}) are sourced from "
             "[`tools/data/role_task_index.json`](../tools/data/role_task_index.json) (the "
             "authoritative calendar mapping: family + cited control ID(s) + frequency). Ops "
             "(MRC-OPS-001…084) and network (MRC-NET-001…016) rows are parsed from the cards "
             "themselves: per AGENTS.md these are **operational / functional-health tasks with no "
             "formal JSIG control requirement** — the \"Operationally supports\" column lists only "
             "the nearby control(s) each card's §2 names as operationally supported "
             "(informational only, **not** a control obligation). Hand-maintained companion to "
             "[`README.md`](README.md) and the per-family `INDEX.md` files. Regenerate with "
             "`execution-plan/tools/build_mrc_control_table.py`.")
    L.append("")
    n_ops_sup = sum(1 for r in ops if r["supports"])
    L.append(f"**Totals:** {len(master)} master + {len(ops)} ops + {len(net)} network = "
             f"{len(master) + len(ops) + len(net)} cards. All {len(ops)} ops and {len(net)} "
             f"network cards are operational (no formal JSIG control); {n_ops_sup} ops cards name "
             f"a nearby control they operationally support.")
    L.append("")

    L.append("## Master MRCs by control family (summary)")
    L.append("")
    L.append("| Family | Cards | MRC IDs |")
    L.append("|---|---:|---|")
    for fam in sorted(fam_members, key=fam_sort_key):
        L.append(f"| {fam} | {fam_count[fam]} | {', '.join(fam_members[fam])} |")
    L.append("")

    L.append(f"## Master MRC detail (MRC-001…{len(master):03d})")
    L.append("")
    L.append("| MRC | Title | Family | Control ID(s) | Frequency |")
    L.append("|---|---|---|---|---|")
    for r in sorted(master, key=lambda r: int(r["id"].split("-")[1])):
        L.append(f"| {r['id']} | {r['title']} | {r['family']} | {r['controls']} | {r['freq']} |")
    L.append("")

    L.append("## Ops MRC detail (MRC-OPS-001…084) — operational, no formal JSIG control")
    L.append("")
    L.append("| MRC | Title | Frequency | Operationally supports |")
    L.append("|---|---|---|---|")
    for r in ops:
        L.append(f"| {r['id']} | {r['title']} | {r['freq']} | {r['supports'] or '— (operational)'} |")
    L.append("")

    L.append("## Network MRC detail (MRC-NET-001…016) — operational, no formal JSIG control")
    L.append("")
    L.append("| MRC | Title | Frequency | Operationally supports |")
    L.append("|---|---|---|---|")
    for r in net:
        L.append(f"| {r['id']} | {r['title']} | {r['freq']} | {r['supports'] or '— (operational)'} |")
    L.append("")

    with open(OUT, "w", encoding="utf-8", newline="\n") as f:
        f.write("\n".join(L))

    print(f"wrote {OUT}")
    print(f"master={len(master)} ops={len(ops)} net={len(net)} "
          f"total={len(master) + len(ops) + len(net)}")
    print("ops with a named supported control:", n_ops_sup)


if __name__ == "__main__":
    main()