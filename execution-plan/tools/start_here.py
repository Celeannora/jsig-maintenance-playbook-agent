#!/usr/bin/env python3
"""
start_here.py

Interactive first-run setup wizard for this repository. Run this once after
cloning to get oriented and configure the parts of the toolchain that are
meant to be filled in locally: who holds each JSIG role, whether the STIG/
CVE/Nessus reference databases have data in them yet, and a one-shot
practice run of the variance-record generator so you can see real output
before you touch a real finding.

WHAT THIS DOES NOT DO
----------------------
This never edits MAINTENANCE-PLAN.md. The master calendar (task
list, frequencies, Control ID assignments) is a stable, shared reference
and is out of scope for this wizard, permanently.

This never commits anything to git and never fabricates data. Every step
either calls one of the existing generator scripts in this folder (so the
underlying tool's own fail-closed behavior applies) or writes a small,
clearly-labeled local file. Role assignments in particular are written to
a gitignored, local-only file (data/role_assignments.local.json) rather
than any committed file, because a person's name is program-specific data
and this repo's stated scope is unclassified, general-framework reference
material only (see the root README's "Scope note").

USAGE
-----
    python3 execution-plan/tools/start_here.py
    # or, from the repo root:
    python3 execution-plan/tools/start_here.py

Every step can be skipped interactively (press Enter) or up front with a
flag:
    --skip-roles       Don't ask about role assignments
    --skip-stig        Don't offer to (re)build the STIG reference DB
    --skip-cve         Don't offer to pre-fetch any CVE IDs
    --skip-nessus      Don't offer to pre-fetch any Nessus Plugin IDs
    --skip-sample      Don't offer to generate a practice variance record
    --offline          Skip network probes and all download prompts
    --check-only       Only run the environment check and print the
                        summary -- skip every interactive step. Useful for
                        a quick "what state is this checkout in" look, or
                        for scripted/CI use.

Safe to re-run at any time -- every step is idempotent or additive, and
nothing here is a one-way door.
"""

import argparse
import getpass
import json
import os
import shlex
import subprocess
import sys
import tempfile
import warnings
import textwrap
import urllib.error
import urllib.request
from datetime import datetime, timezone
from pathlib import Path

TOOLS_DIR = Path(__file__).resolve().parent
REPO_ROOT = TOOLS_DIR.parent.parent
DATA_DIR = TOOLS_DIR / "data"
STIG_INTAKE_DIR = TOOLS_DIR / "stig_intake"
NVD_API_KEY_FILE = DATA_DIR / "nvd_api_key.local.txt"
VARIANCE_DIR = TOOLS_DIR.parent / "variance-records"

# 17 JSIG Section 1.5 roles, grouped exactly as in playbooks/roles/INDEX.md.
ROLE_GROUPS = [
    ("Agency / Executive Roles", [
        "Agency/Component Head",
        "Risk Executive (Function) (REF)",
        "Chief Information Officer (CIO)",
        "Chief Information Security Officer (CISO)",
    ]),
    ("Authorization Roles", [
        "Authorizing Official (AO)",
        "Delegated Authorizing Official (DAO)",
        "Security Control Assessor (SCA)",
    ]),
    ("Common-Control & Program-Security Roles", [
        "Common Control Provider (CCP)",
        "Program Security Officer (PSO)",
    ]),
    ("Data & Mission Ownership Roles", [
        "Information Owner/Steward",
        "Mission/Business Owner (MBO)",
    ]),
    ("Technical / Operational Security Roles", [
        "Information System Owner (ISO)",
        "Information System Security Engineer (ISSE)",
        "Information System Security Manager (ISSM)",
        "Information System Security Officer (ISSO)",
    ]),
    ("User Roles", [
        "Privileged Users",
        "General Users",
    ]),
]
TOTAL_ROLE_COUNT = sum(len(roles) for _, roles in ROLE_GROUPS)

def ask(prompt, default="", *, secret=False):
    """input() with EOF/interrupt safety so this degrades gracefully when
    run non-interactively (piped/truncated stdin) instead of crashing."""
    try:
        if secret:
            with warnings.catch_warnings():
                warnings.simplefilter("error", getpass.GetPassWarning)
                raw = getpass.getpass(prompt).strip()
        else:
            raw = input(prompt).strip()
    except getpass.GetPassWarning:
        sys.exit("Cannot hide input. Set NVD_API_KEY instead.")
    except EOFError:
        print("\nInput ended. Stopping without saving the unfinished step.")
        sys.exit(0)
    except KeyboardInterrupt:
        print("\n\nStopped. Nothing after this point was written.")
        sys.exit(130)
    return raw if raw else default


def yesno(prompt, default=True):
    hint = "Y/n" if default else "y/N"
    raw = ask(f"{prompt} [{hint}]: ")
    if raw == "":
        return default
    return raw.strip().lower() in ("y", "yes")


def print_header(title):
    print("\n" + "=" * 72)
    print(title)
    print("=" * 72)


def run_tool(cmd, api_key=None):
    """Pass keys only in the child's environment, never on the command line."""
    print(f"\n$ {shlex.join(map(str, cmd))}")
    env = os.environ.copy()
    env.pop("NVD_API_KEY", None)
    if api_key:
        env["NVD_API_KEY"] = api_key
    result = subprocess.run(cmd, cwd=str(REPO_ROOT), env=env)
    return result.returncode == 0


def print_banner():
    print_header("JSIG Maintenance & Sustainment Playbook -- Start Here")
    print(textwrap.dedent(f"""\
        This interactive wizard configures a fresh checkout of this repo. It will:
          1. Check your environment (Python version, network reachability, existing data)
          2. Optionally record who holds each of the {TOTAL_ROLE_COUNT} JSIG roles (local file only)
          3. Help you import official STIG data
          4. Optionally pre-fetch known CVE IDs
          5. Optionally pre-fetch known Nessus Plugin IDs
          6. Generate one practice Variance/Risk-Acceptance record so you can see real output

        MAINTENANCE-PLAN.md's master calendar is never touched by this script.
        Enter selects the displayed default. Ctrl-C or EOF stops the wizard.
        Safe to re-run any time -- nothing here is a one-way door.
        """))


def _check_reachable(url):
    """A plain, no-header GET to a bare domain root can get an HTTP-level
    403 from sites that block generic requests (confirmed for NVD) even
    though the actual API/page endpoints this repo's tools call work fine
    with a descriptive User-Agent. So: any HTTP response at all (even an
    error status) means the network path is up; only a connection-level
    failure (DNS, timeout, refused) means genuinely unreachable."""
    req = urllib.request.Request(url, headers={"User-Agent": "jsig-maintenance-playbook-start-here/1.0"})
    try:
        urllib.request.urlopen(req, timeout=4)
        return True
    except urllib.error.HTTPError:
        return True
    except Exception:
        return False


def _report_db(path, label):
    if not path.exists():
        print(f"  {label}: not built yet ({path.relative_to(REPO_ROOT)})")
        return
    try:
        data = json.loads(path.read_text(encoding="utf-8"))
        count = len(data.get("findings", {}))
        print(f"  {label}: {count} entries cached ({path.relative_to(REPO_ROOT)})")
    except Exception as exc:
        print(f"  {label}: present but unreadable ({exc})")


def check_environment(offline=False):
    print_header("Step 1 of 6 -- Environment check")
    py_ok = sys.version_info >= (3, 8)
    print(f"Python: {sys.version.split()[0]} ({'OK' if py_ok else 'older than the recommended 3.8+'})")

    marker = REPO_ROOT / "MAINTENANCE-PLAN.md"
    if marker.exists():
        print(f"Repo root: {REPO_ROOT} (found MAINTENANCE-PLAN.md)")
    else:
        print(f"Repo root: {REPO_ROOT} (WARNING: MAINTENANCE-PLAN.md not found here -- is this the right checkout?)")

    for label, url in (
        ("NVD (CVE lookups)", "https://services.nvd.nist.gov"),
        ("Tenable (Nessus Plugin lookups)", "https://www.tenable.com"),
    ):
        if offline:
            print(f"  Network to {label}: skipped (offline)")
            continue
        reachable = _check_reachable(url)
        state = "reachable" if reachable else "not reachable right now (fine if you're working offline)"
        print(f"  Network to {label}: {state}")

    _report_db(DATA_DIR / "stig_reference.json", "STIG reference DB")
    _report_db(DATA_DIR / "cve_reference.json", "CVE reference DB")
    _report_db(DATA_DIR / "nessus_reference.json", "Nessus Plugin reference DB")


def assign_roles():
    print_header(f"Step 2 of 6 -- Who holds each of the {TOTAL_ROLE_COUNT} JSIG roles? (optional, local-only)")
    print("Saved to a LOCAL, gitignored file -- a person's name is never committed to this")
    print("shared reference repo (see the root README's Scope note).")
    if not yesno(f"\nWalk through all {TOTAL_ROLE_COUNT} roles now? (You can also do this later.)", False):
        print("Skipped -- re-run this wizard anytime, or edit "
              f"{(DATA_DIR / 'role_assignments.local.json').relative_to(REPO_ROOT)} directly.")
        return {}

    out_path = DATA_DIR / "role_assignments.local.json"
    payload = {}
    if out_path.exists():
        try:
            payload = json.loads(out_path.read_text(encoding="utf-8"))
            if not isinstance(payload, dict) or not isinstance(payload.get("assignments"), dict):
                raise ValueError
            if not all(isinstance(v, str) for v in payload["assignments"].values()):
                raise ValueError
        except (OSError, ValueError):
            sys.exit(f"Invalid or unreadable role file; left unchanged: {out_path}")
    previous = payload.get("assignments", {})
    assignments = previous.copy()
    print("\nEnter a name/title, or press Enter to keep the existing assignment or blank.\n")
    for group_name, roles in ROLE_GROUPS:
        print(f"-- {group_name} --")
        for role in roles:
            value = ask(f"  {role}: ")
            if value:
                assignments[role] = value

    if assignments != previous:
        payload["generated_at"] = datetime.now(timezone.utc).isoformat()
        payload.setdefault("note", "Local, site-specific data. Not committed to the shared repo -- see .gitignore.")
        payload["assignments"] = assignments
        out_path.parent.mkdir(parents=True, exist_ok=True)
        with tempfile.NamedTemporaryFile(dir=out_path.parent, delete=False) as tmp:
            staged = Path(tmp.name)
        try:
            staged.write_text(json.dumps(payload, indent=2) + "\n", encoding="utf-8")
            staged.replace(out_path)
        finally:
            staged.unlink(missing_ok=True)
        print(f"\nSaved {len(assignments)}/{TOTAL_ROLE_COUNT} role assignments to "
              f"{out_path.relative_to(REPO_ROOT)} (local-only).")
    else:
        print("\nNo changes to role assignments.")

    unassigned = sum(not assignments.get(role) for _, roles in ROLE_GROUPS for role in roles)
    if unassigned:
        print(f"{unassigned} role(s) still unassigned. See PROGRESS.md's Phase 0 row "
              "when you're ready to formalize this in writing.")
    return assignments


def setup_stig(offline=False):
    print_header("Step 3 of 6 -- STIG reference database")
    db_path = DATA_DIR / "stig_reference.json"
    if db_path.exists():
        try:
            existing = len(json.loads(db_path.read_text(encoding="utf-8")).get("findings", {}))
            print(f"Existing database already has {existing} findings ({db_path.relative_to(REPO_ROOT)}).")
        except Exception:
            pass

    intake_files = []
    if STIG_INTAKE_DIR.exists():
        intake_files = [p for p in STIG_INTAKE_DIR.iterdir() if p.is_file() and p.name != ".gitkeep"]

    if intake_files:
        print(f"\nFound {len(intake_files)} file(s) in {STIG_INTAKE_DIR.relative_to(REPO_ROOT)}:")
        for f in intake_files[:10]:
            print(f"  - {f.name}")
        if len(intake_files) > 10:
            print(f"  ... and {len(intake_files) - 10} more")
        print("\nNote: this rebuilds the database from everything currently in the intake folder --")
        print("if you removed files since the last build, their findings will drop out of the rebuild.")
        if yesno("Rebuild the STIG reference database from these files now?", False):
            ok = run_tool([sys.executable, str(TOOLS_DIR / "stig_reference_builder.py"), "build"])
            if ok:
                _print_generate_variance_tip("STIG", _first_id_in_db("stig_reference.json", "V-253259"))
    else:
        print(f"\nNo files in {STIG_INTAKE_DIR.relative_to(REPO_ROOT)}/ yet.")
        if offline:
            print("Offline: skipping download.")
            return
        print("This tool can fetch the current quarterly SRG-STIG Library Compilation")
        print("directly (unclassified, no CAC/login needed, currently ~350-400 MB) from:")
        print("  https://dl.dod.cyber.mil/wp-content/uploads/stigs/zip/U_SRG-STIG_Library_<Month>_<Year>.zip")
        if yesno(f"Download it now into {STIG_INTAKE_DIR.relative_to(REPO_ROOT)}/? (~350-400 MB)", False):
            ok = run_tool([sys.executable, str(TOOLS_DIR / "stig_reference_builder.py"), "fetch-compilation"])
            if ok and yesno("Build the STIG reference database from it now?", True):
                built = run_tool([sys.executable, str(TOOLS_DIR / "stig_reference_builder.py"), "build"])
                if built:
                    _print_generate_variance_tip("STIG", _first_id_in_db("stig_reference.json", "V-253259"))
            elif not ok:
                print("  Download failed -- see the error above. You can retry later with:")
                print("     python3 execution-plan/tools/stig_reference_builder.py fetch-compilation")
        else:
            print("\nTo populate it manually instead:")
            print("  1. From a normal (unclassified, no-CAC-required) connected workstation, download")
            print("     official STIG/SRG .zip packages from https://public.cyber.mil/stigs/downloads/")
            print("     (or the quarterly Library Compilation bundle at")
            print("     https://public.cyber.mil/stigs/compilations/ for everything at once)")
            print(f"  2. Copy them into {STIG_INTAKE_DIR.relative_to(REPO_ROOT)}/ , unmodified -- no need to unzip")
            print("  3. Re-run this wizard (python3 start_here.py), or run:")
            print("     python3 execution-plan/tools/stig_reference_builder.py build")
            print("Skipping for now -- this is expected on a fresh, offline checkout.")


def _first_id_in_db(filename, fallback):
    """Pull one real finding ID out of a just-built/updated reference
    database so the generate_variance.py example printed to the user is
    copy-pasteable against their own data, not a made-up placeholder.
    Falls back to a generic example ID if the file is missing/empty/
    unreadable, since this is cosmetic -- never worth failing the wizard
    over."""
    path = DATA_DIR / filename
    if not path.exists():
        return fallback
    try:
        findings = json.loads(path.read_text(encoding="utf-8")).get("findings", {})
        return next(iter(findings), fallback)
    except Exception:
        return fallback


def _print_generate_variance_tip(kind_label, id_example):
    """Printed right after a reference database finishes populating, so
    'the data is downloaded, now what?' is answered on the spot instead of
    only in the wizard's final summary (which a user who runs the builder
    scripts directly, or skips later steps, would never see). This cache
    is an input, not a deliverable -- the actual output preparers file is a
    Variance/Risk-Acceptance record, produced by generate_variance.py from
    a REAL finding on a REAL scan/audit, not from this cache by itself."""
    print(f"\n  This cache is an input, not a deliverable by itself. Once a real scan or audit")
    print(f"  names a {kind_label} finding, turn it into a Variance/Risk-Acceptance record with:")
    print(f"    python3 execution-plan/tools/generate_variance.py --id {id_example} \\")
    print(f"        --asset <hostname> --system-scope \"<enclave/system>\" \\")
    print(f"        --detection-method \"<how you found it>\" --preparer \"<your name, role>\"")
    print(f"  That pulls this cache's official text/CVSS/CAT data in automatically -- you only fill in")
    print(f"  the asset-specific facts. Step 6 of this wizard will run one for you as a live example.")


def get_or_prompt_nvd_api_key(prompt=True):
    """Resolve an NVD API key to speed up CVE fetches (5 req/30s -> 50 req/30s,
    i.e. the full mirror drops from ~20 min to ~2-4 min). Precedence:
      1. NVD_API_KEY environment variable, if set (never overwritten or persisted here).
      2. A previously-saved local key at data/nvd_api_key.local.txt (gitignored).
      3. Interactive prompt, with an offer to save it locally for future runs.
    Returns the key string, or None if unauthenticated requests should be used.
    """
    env_key = os.environ.get("NVD_API_KEY")
    if env_key:
        print("Detected NVD_API_KEY in your environment -- using it (50 requests/30s).")
        return env_key

    if NVD_API_KEY_FILE.exists():
        saved = NVD_API_KEY_FILE.read_text().strip()
        if saved:
            print(f"Using saved NVD API key from {NVD_API_KEY_FILE.relative_to(REPO_ROOT)} (50 requests/30s).")
            return saved

    if not prompt or not sys.stdin.isatty():
        return None
    print("An NVD API key raises NVD's rate limit from 5 requests/30s to 50 requests/30s --")
    print("about 6-7x faster for the full mirror (~20 min -> ~3-4 min). Free, instant, no")
    print("cost: https://nvd.nist.gov/developers/request-an-api-key")
    key = ask("NVD API key to use now (Enter to skip and stay unauthenticated): ", secret=True)
    if not key:
        return None

    if yesno(f"Save this key in plaintext ({NVD_API_KEY_FILE.relative_to(REPO_ROOT)}, gitignored)?", False):
        NVD_API_KEY_FILE.parent.mkdir(parents=True, exist_ok=True)
        fd = os.open(NVD_API_KEY_FILE, os.O_WRONLY | os.O_CREAT | os.O_EXCL, 0o600)
        with os.fdopen(fd, "w", encoding="utf-8") as stream:
            stream.write(key + "\n")
        print(f"Saved. Delete {NVD_API_KEY_FILE.relative_to(REPO_ROOT)} anytime to forget it, or set")
        print("the NVD_API_KEY environment variable instead if you'd rather not store it in a file.")
    return key


def setup_cve():
    print_header("Step 4 of 6 -- CVE reference database (optional)")
    raw = ask("Comma-separated CVE IDs to fetch now, e.g. CVE-2021-44228 (Enter to skip): ")
    if raw:
        cve_ids = [x.strip() for x in raw.split(",") if x.strip()]
        api_key = get_or_prompt_nvd_api_key(prompt=len(cve_ids) > 1)
        first_ok = None
        for cve_id in cve_ids:
            cmd = [sys.executable, str(TOOLS_DIR / "cve_reference_builder.py"), "fetch", "--id", cve_id]
            ok = run_tool(cmd, api_key=api_key)
            if ok:
                first_ok = first_ok or cve_id
            else:
                print(f"  Could not fetch {cve_id} -- check the ID and your network connection, or try again later.")
        if first_ok:
            _print_generate_variance_tip("CVE", first_ok)
        return

    print("Skipped targeted fetch.")
    print("There's also an opt-in full mirror of the entire NVD catalog (~367,000 records,")
    print("hundreds of MB, ~20 min unauthenticated or ~3-4 min with a free NVD API key) if")
    print("you'd rather have everything offline instead of looking up CVEs one at a time.")
    print("It's written to a separate cve_mirror.json so the small, git-friendly")
    print("cve_reference.json used day to day is untouched.")
    if yesno("Download the full NVD CVE mirror now?", False):
        source = "nvd"
        print("  Two ways to build it: directly from NVD (official, default) or from a")
        print("  community-maintained bulk snapshot (much faster, but a third-party")
        print("  redistribution -- not an NVD-operated source; see execution-plan/tools/")
        print("  README.md for the provenance caveat).")
        if yesno("  Use the faster community-maintained snapshot instead of the official NVD API?", False):
            source = "community-bulk"
        api_key = None
        cmd = [sys.executable, str(TOOLS_DIR / "cve_reference_builder.py"), "mirror", "--source", source]
        if source == "nvd":
            api_key = get_or_prompt_nvd_api_key()
        ok = run_tool(cmd, api_key=api_key)
        if ok:
            print("Mirror saved.")
            if source == "nvd":
                print("Refresh it later any time with:")
                print("  python3 execution-plan/tools/cve_reference_builder.py mirror-update")
            else:
                print("Refresh it later by re-running:")
                print("  python3 execution-plan/tools/cve_reference_builder.py mirror --source community-bulk")
            _print_generate_variance_tip("CVE", _first_id_in_db("cve_mirror.json", "CVE-2021-44228"))
        else:
            print("  Mirror failed partway through -- see the error above.")
            if source == "nvd":
                print("  Retry from the beginning: python3 execution-plan/tools/cve_reference_builder.py mirror")
            else:
                print("  Retry with: python3 execution-plan/tools/cve_reference_builder.py mirror --source community-bulk")
    else:
        print("Skipped -- fetch any CVE later with: cve_reference_builder.py fetch --id <ID>")
        print("or build the full mirror any time with: cve_reference_builder.py mirror")
        print("(add --source community-bulk for a faster, third-party alternative to the NVD API)")


def setup_nessus():
    print_header("Step 5 of 6 -- Nessus Plugin reference database (optional)")
    raw = ask("Comma-separated Nessus Plugin IDs to fetch now, e.g. 156327 (Enter to skip): ")
    if not raw:
        print("Skipped -- fetch any plugin later with: nessus_reference_builder.py fetch --id <ID>")
        print("Note: Tenable does not publish a bulk/mirror feed for its plugin catalog (unlike")
        print("NVD for CVEs), so there is no full-database option here -- only targeted fetches,")
        print("one ID or a batch list at a time, from https://www.tenable.com/plugins/nessus/<id>")
        return
    for plugin_id in (x.strip() for x in raw.split(",") if x.strip()):
        ok = run_tool([sys.executable, str(TOOLS_DIR / "nessus_reference_builder.py"), "fetch", "--id", plugin_id])
        if not ok:
            print(f"  Could not fetch plugin {plugin_id} -- check the ID and your network connection, or try again later.")


def _pick_sample_id():
    """Prefer whatever the user just fetched (CVE, then Nessus), fall back to
    the first STIG entry, so the practice record reflects real work just done
    when possible instead of always defaulting to the same STIG ID."""
    for filename, kind in (
        ("cve_reference.json", "CVE"),
        ("nessus_reference.json", "Nessus Plugin"),
        ("stig_reference.json", "STIG"),
    ):
        path = DATA_DIR / filename
        if not path.exists():
            continue
        try:
            findings = json.loads(path.read_text(encoding="utf-8")).get("findings", {})
        except Exception:
            continue
        if findings:
            return next(iter(findings)), kind
    return None, None


def generate_sample():
    print_header("Step 6 of 6 -- Generate one practice Variance/Risk-Acceptance record")
    candidate_id, candidate_kind = _pick_sample_id()
    if not candidate_id:
        print("No reference data available yet (no STIG/CVE/Nessus entries cached) -- nothing to practice with.")
        print("Come back and re-run this wizard, or generate_variance.py directly, once you've built a database.")
        return

    print(f"Using {candidate_kind} ID {candidate_id} as a practice finding.")
    if not yesno(f"Generate a practice record for {candidate_id} now?", False):
        print("Skipped.")
        return

    asset = ask("  Asset/hostname for this practice record [SAMPLE-ASSET-01]: ", "SAMPLE-ASSET-01")
    scope = ask("  System/enclave scope [Example Enclave]: ", "Example Enclave")
    preparer = ask("  Preparer name and role [(fill in)]: ", "(fill in)")

    cmd = [
        sys.executable, str(TOOLS_DIR / "generate_variance.py"),
        "--id", candidate_id,
        "--asset", asset,
        "--system-scope", scope,
        "--detection-method", "Start-here wizard practice run",
        "--preparer", preparer,
        "--format", "md",
    ]
    ok = run_tool(cmd)
    if ok:
        subfolder = {"STIG": "STIG", "CVE": "CVE", "Nessus Plugin": "Nessus"}[candidate_kind]
        practice_dir = VARIANCE_DIR.relative_to(REPO_ROOT) / subfolder
        print(f"\nPractice record written to {practice_dir}/ -- open it to see the real,")
        print("official finding text rendered into the template. Delete it once you're done reviewing:")
        print("variance-records/ is meant for real, reviewed findings, not practice output.")


def print_summary(assignments):
    print_header("The data you just built is an input, not a deliverable")
    print("  Your STIG/CVE/Nessus reference caches (data/*.json) are official-text lookups that feed")
    print("  ONE tool: generate_variance.py. They don't do anything by themselves. The loop is:")
    print("    1. A real STIG audit, Nessus scan, or vulnerability scan flags a finding on an asset.")
    print("    2. Look up that finding's ID (a STIG Vuln ID, a CVE ID, or a Nessus Plugin ID) --")
    print("       generate_variance.py auto-detects which kind it is and pulls the official")
    print("       description/CVSS score/CAT level from the cache you just built:")
    print("         python3 execution-plan/tools/generate_variance.py --id <ID> --asset <hostname> \\")
    print("             --system-scope \"<enclave/system>\" --detection-method \"<how you found it>\" \\")
    print("             --preparer \"<your name, role>\"")
    print("    3. That writes a Variance/Risk-Acceptance record (Markdown + HTML) to variance-records/ --")
    print("       route THAT through your program's normal review/approval chain.")
    print("    4. If accepting the finding also requires an actual system/config change, that's a")
    print("       separate Configuration Change Request, not something this repo's tools generate.")
    print_header("What to read next")
    print("  - MAINTENANCE-PLAN.md, sections 1 and 1A: the daily-ops checklist")
    print("  - playbooks/roles/INDEX.md: what each of the 17 JSIG roles owns")
    if assignments:
        print("    (locally assigned roles):")
        for role in assignments:
            print(f"      - {role}")
    print("  - execution-plan/README.md: full tooling reference (RACI matrix, runbooks, escalation routing)")
    print("  - execution-plan/runbooks/<Role>.md: your day-to-day task runbook once you know your role")
    print("  - PROGRESS.md: fill in by hand as you actually stand up each phase -- this wizard doesn't edit it")
    print("\nRe-run this wizard anytime: python3 start_here.py")


def main():
    parser = argparse.ArgumentParser(
        description="Interactive first-run setup wizard for this repository.",
        formatter_class=argparse.RawDescriptionHelpFormatter,
    )
    parser.add_argument("--skip-roles", action="store_true", help="Don't ask about role assignments")
    parser.add_argument("--skip-stig", action="store_true", help="Don't offer to (re)build the STIG reference DB")
    parser.add_argument("--skip-cve", action="store_true", help="Don't offer to pre-fetch any CVE IDs")
    parser.add_argument("--skip-nessus", action="store_true", help="Don't offer to pre-fetch any Nessus Plugin IDs")
    parser.add_argument("--skip-sample", action="store_true", help="Don't offer to generate a practice variance record")
    parser.add_argument("--offline", action="store_true", help="Skip all network checks and downloads")
    parser.add_argument("--check-only", action="store_true",
                         help="Only run the environment check and summary; skip every interactive step")
    args = parser.parse_args()

    print_banner()
    check_environment(offline=args.offline)

    if args.check_only:
        print_summary({})
        return

    assignments = {} if args.skip_roles else assign_roles()
    if not args.skip_stig:
        setup_stig(offline=args.offline)
    if not args.skip_cve and not args.offline:
        setup_cve()
    if not args.skip_nessus and not args.offline:
        setup_nessus()
    if not args.skip_sample:
        generate_sample()

    print_summary(assignments)


if __name__ == "__main__":
    main()
