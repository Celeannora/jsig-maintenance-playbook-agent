# Variance / Risk-Acceptance Tooling

**New to this repo?** Run `python3 start_here.py` from the repo root (or `python3 start_here.py` in this folder) for an interactive wizard that checks your environment, optionally records who holds each of the 17 JSIG roles, and walks you through Steps 1–2 below with your own data — see [Quickstart wizard](#quickstart-wizard) below.

Turns an official DISA STIG finding ID (e.g. `V-253259`) into a ready-to-review, ready-to-sign Variance/Risk-Acceptance Record — without any live scan-tool integration and without any internet access at generation time.

This folder also builds and maintains matching offline reference databases for two other identifier types a Nessus scan report can hand you: **CVE IDs** (e.g. `CVE-2021-44228`) — see [CVE reference tooling](#cve-reference-tooling-nessus-findings) below — and bare numeric **Nessus Plugin IDs** (e.g. `156327`) — see [Nessus Plugin ID reference tooling](#nessus-plugin-id-reference-tooling) below. Prefer the CVE path when your scan output names a specific CVE (NVD is the official source of record for CVE metadata); use the Plugin ID path when what you have is the scan report's numeric Plugin ID itself, or when the plugin cites no CVE at all (common for local version-check and informational plugins). `generate_variance.py` accepts all three identifier types in the same `--id` flag (STIG `V-NNNNNN`, CVE `CVE-YYYY-NNNN...`, or a bare-digits Plugin ID) and auto-detects which one you passed, so the same command renders a variance record from a STIG compliance-audit finding or either shape of a Nessus vulnerability-scan finding. It writes both a Markdown record (source of truth, meant to be committed) and a standalone HTML record (inline CSS, opens in any browser, no external assets) by default — see [Step 2](#step-2--generate-a-variancerisk-acceptance-record) below.

## Why this exists

When a configuration/vulnerability review turns up a finding, someone has to formally document what it is, what the official requirement actually says, and who accepts or rejects the risk. Doing that by hand invites transcription errors in check text, fix text, and CCI mappings, and inconsistent sign-off routing. This tool set removes both problems:

- Official finding text is pulled verbatim from DISA-published content, never retyped.
- The sign-off chain is derived automatically from the finding's severity (CAT I/II/III), per the severity-tiered RACI in `execution-plan/templates/VARIANCE-RISK-ACCEPTANCE-TEMPLATE.md`.

## Why there is no Nessus / SCC / OpenSCAP result parser here

An earlier iteration of this tool set planned to parse live scan-tool export files (`.nessus`, SCC `.ckl`, OpenSCAP XCCDF-results) to auto-detect findings. That was deliberately set aside in favor of a simpler, more robust design: **bulk-import the official reference documents themselves**, and let a human name the specific finding ID they're documenting. This avoids maintaining three separate, brittle XML parsers for tool-specific export formats that change across tool versions, and keeps the system's only input format tied to one stable, versioned, DISA-controlled standard (XCCDF). If a future need justifies re-adding scan-export parsing, it should sit as an optional layer that feeds finding IDs into `generate_variance.py` — it should not replace the reference database approach below.

## How the pieces fit together

```
 official DISA STIG .zip packages           (downloaded by a person, in bulk)
            |
            v
   stig_intake/  (drop zips or extracted *-xccdf.xml files here, unmodified)
            |
            v
   stig_reference_builder.py build   -->  data/stig_reference.json
            |                              (the offline reference database)
            v
   generate_variance.py --id V-253259 --asset ... --preparer ...
            |
            v
   ../variance-records/STIG/VAR-V-253259-<asset>-<date>.md   (source of truth, commit this)
   ../variance-records/STIG/VAR-V-253259-<asset>-<date>.html  (standalone, browser-ready copy)
            (CVE and Nessus Plugin ID findings land in ../variance-records/CVE/ and .../Nessus/ instead)
            |
            v
   routed for peer review + severity-tiered sign-off (Section 4/10 of the record)
```

The same pipeline works for a CVE ID (e.g. `CVE-2021-44228`) once it's been fetched into `data/cve_reference.json` by `cve_reference_builder.py` — see [CVE reference tooling](#cve-reference-tooling-nessus-findings) below — or for a bare Nessus Plugin ID (e.g. `156327`) once it's been fetched into `data/nessus_reference.json` by `nessus_reference_builder.py` — see [Nessus Plugin ID reference tooling](#nessus-plugin-id-reference-tooling) below.

## Quickstart wizard

`start_here.py` is a thin, transparent front end over everything below it — it shells out to the same `stig_reference_builder.py` / `cve_reference_builder.py` / `nessus_reference_builder.py` / `generate_variance.py` commands documented in this file (printing each command before running it), rather than reimplementing any logic. Use it when you want a guided first pass; use the commands directly, as documented below, once you know the tool set.

```
python3 start_here.py              # full interactive walkthrough, 6 steps
python3 start_here.py --check-only # environment/status check only, no prompts
python3 start_here.py --skip-roles --skip-cve --skip-nessus  # skip specific steps
```

It never edits `MAINTENANCE-PLAN.md` and never commits anything to git. Role assignments it collects (Step 2 of 6) are saved only to a local, gitignored file (`data/role_assignments.local.json`) — this repo's scope is unclassified, general-framework reference material, so named/program-specific data never gets committed. Safe to re-run any time; every step is idempotent or additive.

Step 4 (CVE) checks for an `NVD_API_KEY` environment variable first; if none is set, it offers to prompt for one and save it locally (`data/nvd_api_key.local.txt`, gitignored) — an NVD API key is free and raises the rate limit from 5 to 50 requests/30s, which is the difference between a ~20 minute and a ~3-4 minute full mirror. It's only offered when it actually matters (fetching more than one CVE, or the full mirror) — a single targeted `fetch` isn't worth the prompt. The key is masked as `*****` in every echoed command line.

## Step 1 — Bulk import official STIG documents

You have three official options — pick whichever fits how much you want to import at once:

**Option A — automated, everything in one command (recommended).** DISA hosts the quarterly **SRG-STIG Library Compilation** `.zip` (bundling *every* current unclassified STIG/SRG) at a stable, unauthenticated, script-safe URL on `dl.dod.cyber.mil` — confirmed by direct HEAD request, unlike the JS-rendered listing pages. Run:
   ```
   python3 stig_reference_builder.py fetch-compilation
   ```
   This walks backward from the current month to find the latest published release, downloads it (~350-400 MB) straight into `execution-plan/tools/stig_intake/`, and tells you to run `build` next. No browser, no manual download. `start_here.py` also offers this automatically during Step 3 if the intake folder is empty.

**Option B — targeted, one/few products at a time (manual).** From a normal (unclassified, no-CAC-required) connected workstation, visit [public.cyber.mil/stigs/downloads](https://public.cyber.mil/stigs/downloads/) and download the specific official STIG/SRG `.zip` package(s) you need.
   - CUI-marked content on `cyber.mil` requires a CAC. This tool only handles unclassified content; CUI STIGs are out of scope and should be handled per your organization's CUI process.
   - A live automated crawler against this per-product page was evaluated and rejected: the page is a dynamic, shadow-DOM-based experience with no stable link pattern to script against safely (unlike the compilation `.zip` in Option A, which is a plain static file). Manual download is the reliable path for a single product — this is a one-time or periodic action on a connected admin workstation, not a runtime dependency.

**Option C — everything in one shot, manual download.** Same quarterly **SRG-STIG Library Compilation** `.zip` as Option A, but downloaded by hand from [public.cyber.mil/stigs/compilations](https://public.cyber.mil/stigs/compilations/) instead of via `fetch-compilation` — useful if `dl.dod.cyber.mil` isn't reachable from your scripting environment but is reachable from a browser.

1. If you used Option A, the file is already in place — skip to step 2. Otherwise, copy the `.zip` file(s) — exactly as downloaded, no need to unzip, and no need to unpack the nested per-product zips inside a Library Compilation either — into `execution-plan/tools/stig_intake/`. You can also drop in already-extracted `*-xccdf.xml` files directly if you have them.
2. Run:
   ```
   python3 stig_reference_builder.py build
   ```
   This opens every `.zip` in the intake folder and **recursively** extracts only the `*-xccdf.xml` benchmark file(s) inside, at any nesting depth (so a single-product zip, or the one outer Library Compilation zip full of nested per-product zips, both work identically) — ignoring OVAL files, CPE dictionaries, PDFs, readme docs, etc. at every level. It then parses every `Group`/`Rule` pair in every benchmark found, and writes the consolidated offline database to `data/stig_reference.json`.
3. Sanity-check with:
   ```
   python3 stig_reference_builder.py lookup --id V-253259
   ```

Repeat this step periodically (e.g. each DISA quarterly SRG-STIG release cycle) to keep the reference database current — re-run with the same intake folder; matching finding IDs are simply overwritten with the latest official text. Everything downstream of this step requires zero network access.

## CVE reference tooling (Nessus findings)

A Nessus scan flags CVE IDs (e.g. `CVE-2021-44228`), not STIG IDs, so a parallel tool builds the equivalent offline reference database for that identifier type: `cve_reference_builder.py`, fetching authoritative metadata (CVSS score/severity, CWE weakness class, CISA Known Exploited Vulnerabilities status) from the official NIST NVD CVE API 2.0.

There are two workflows, same as the STIG side:

### Targeted (default, recommended)

Fetch exactly the CVE ID(s) you're actually documenting, and cache them into a small, git-friendly file:

```
# One CVE:
python3 cve_reference_builder.py fetch --id CVE-2021-44228

# A batch (e.g. everything a Nessus scan flagged on one asset), one ID per line in a text file:
python3 cve_reference_builder.py fetch-list --file cve_intake/cve_list.txt

# Sanity-check after fetching (no network):
python3 cve_reference_builder.py lookup --id CVE-2021-44228
```

This writes to `data/cve_reference.json` by default. Re-running `fetch`/`fetch-list` for an ID already cached refreshes it with NVD's latest score/description (NVD re-scores CVEs over time as more information becomes available).

### Full mirror (opt-in, for offline browsing beyond what's been reviewed)

If you want a complete local copy of the entire NVD catalog rather than only the CVEs you've specifically looked up:

```
# One-shot full bulk download of every CVE NVD has (~367,000 records as of mid-2026;
# ~20 min unauthenticated, ~2 min with an NVD_API_KEY):
python3 cve_reference_builder.py mirror

# Repeatable refresh -- fetches only what's been published/modified since the last
# mirror or mirror-update run. Safe to re-run manually on any cadence:
python3 cve_reference_builder.py mirror-update
```

These write to a **separate** file, `data/cve_mirror.json`, by default -- it is expected to be hundreds of MB at full scale, so treat it as a local cache to `.gitignore`, not something to commit. The small, curated `cve_reference.json` from the targeted workflow above stays the git-friendly, auditable file. `mirror-update` automatically respects NVD's 120-day maximum date-range-per-request limit by splitting any longer gap into multiple chunked requests, and only marks itself complete once every chunk succeeds.

`generate_variance.py` reads the curated `cve_reference.json` first, but if a CVE isn't there it automatically falls back to checking `data/cve_mirror.json` (same schema, so a hit there is a drop-in substitute) before reporting it as not found -- so once you've run a full mirror, every CVE in it is usable immediately, with no need to also `fetch` each one individually into the curated file.

An optional `NVD_API_KEY` environment variable (free, [request one here](https://nvd.nist.gov/developers/request-an-api-key)) raises NVD's rate limit from 5 requests/30s to 50 requests/30s -- worth it for `mirror`/`fetch-list`, unnecessary for one-off `fetch` calls.

#### Faster alternative source for a full mirror: `--source community-bulk`

Even with an API key, a full `mirror` against the live NVD API takes several minutes because each paginated request itself takes seconds to transfer (the bottleneck is NVD's response time per page, not the artificial rate-limit delay). If you want the full catalog faster and can accept a provenance tradeoff, `mirror` also accepts `--source community-bulk`:

```
python3 cve_reference_builder.py mirror --source community-bulk
```

This pulls the same catalog from [fkie-cad/nvd-json-data-feeds](https://github.com/fkie-cad/nvd-json-data-feeds), a community-maintained re-packaging of NVD's data as one release asset per year (`CVE-1999.json.xz` ... `CVE-<current year>.json.xz`), resynced from NVD roughly every 2 hours. Records are schema-identical to the NVD API's own `cve` object, so nothing about how a record is scored, categorized, or stored downstream changes -- only where the raw JSON comes from before parsing. Each yearly archive is downloaded and checked against its published sha256 checksum before being merged in; a year that fails its checksum or exhausts all retries is skipped and reported at the end rather than silently accepted, and is safe to retry by re-running the same command.

**Provenance caveat:** this feed is, in its own maintainers' words, "neither endorsed nor certified by the NVD" -- it is a third-party redistribution, not an NVD-operated service. `--source nvd` (the default, used when `--source` is omitted) stays the authoritative, NVD-direct path; reach for `--source community-bulk` only when mirror speed matters more than sourcing everything straight from NVD's own API for a given deployment. Whichever source was used is recorded in `data/cve_mirror.json`'s `last_mirror_source` field, and printed to the console during the run, so the provenance of any given mirror file stays auditable. `--api-key`, `--delay`, `--start-index`, `--max-pages`, and `--results-per-page` only apply to `--source nvd`; `--source community-bulk` always processes the full 1999-to-present year range in one run (there is no `mirror-update`-equivalent for this source yet -- re-run `mirror --source community-bulk` to refresh).

**Retrying transient network failures:** downloads over this feed go through GitHub release-asset URLs, and connection timeouts/resets (e.g. a Windows `WinError 10060`) or GitHub rate-limit/5xx responses are common on flaky or corporate networks -- they don't mean a year is actually unavailable. `--source community-bulk` retries automatically at two levels:

1. **Per-request retries** -- each individual `.meta`/`.json.xz` download retries transient failures (connection timeouts, resets, incomplete reads, and HTTP 429/500/502/503/504) with exponential backoff, controlled by `--retries` (default: 3 attempts) and `--retry-delay` (default: 5.0s base delay, doubling each attempt: 5s, 10s, 20s...). A genuine permanent error (HTTP 404 -- the asset doesn't exist) is never retried.
2. **Whole-year retry passes** -- if a year still fails after exhausting its per-request retries, it's queued and re-attempted in additional passes *after* the rest of the catalog has been fetched once, on the theory that a transient outage often clears within the time it takes to process the other ~25 years. Controlled by `--year-retry-passes` (default: 2 additional passes).

```
# More aggressive retry settings for an unstable connection
python3 cve_reference_builder.py mirror --source community-bulk --retries 5 --retry-delay 10 --year-retry-passes 3
```

Only a year that fails every retry pass is left skipped and reported at the end -- re-run the same command to pick up just the missing year(s).

CVSS severity is mapped to CAT level (CRITICAL/HIGH -> CAT I, MEDIUM -> CAT II, LOW -> CAT III, unscored -> CAT I provisional/fail-closed), and any CISA KEV-listed CVE is floored to CAT I regardless of CVSS score -- see `execution-plan/templates/ESCALATION-MATRIX.md` Sections 1a and 6 for the authoritative, cited definitions this logic implements.

## Nessus Plugin ID reference tooling

A Nessus scan report's *primary* identifier for every finding is a numeric **Plugin ID** (e.g. `156327`) — the CVE(s) a plugin cites, if any, are secondary metadata on that plugin, and many plugins (local version checks, informational checks, misconfigurations) cite no CVE at all. `nessus_reference_builder.py` builds the offline reference database for this identifier type, fetching authoritative plugin metadata (title, family, synopsis, description, solution/fix text, CVSS score/vector, related CVE IDs, VPR score, CISA KEV status) from Tenable's public [plugin detail pages](https://www.tenable.com/plugins) — no login or API key required.

Unlike the CVE side, there is no public bulk/mirror feed for the full plugin catalog (see [Why there's no CVE-style community mirror for Nessus](#why-theres-no-cve-style-community-mirror-for-nessus) below for why), so the everyday workflow is targeted, per-ID:

```
# One plugin:
python3 nessus_reference_builder.py fetch --id 156327

# A batch (e.g. everything a Nessus scan flagged on one asset), one Plugin ID per line in a text file:
python3 nessus_reference_builder.py fetch-list --file nessus_intake/plugin_list.txt

# Sanity-check after fetching (no network):
python3 nessus_reference_builder.py lookup --id 156327
```

This writes to `data/nessus_reference.json` by default. Re-running `fetch`/`fetch-list` for an ID already cached refreshes it with Tenable's latest plugin text (plugins are periodically revised as Tenable improves detection logic or updates references).

The same CVSS-severity-to-CAT mapping and CISA KEV escalation floor described above apply here too (see `execution-plan/templates/ESCALATION-MATRIX.md` Sections 1a and 6) — a plugin's own CVSS v3 score/vector is preferred over v2 when both are published, and KEV status is read from Tenable's own `cisaKnownExploitedDate`/`on_cisa_kev` fields. Unlike NVD, Tenable's plugin page does not republish CISA's verbatim required-action text, so a KEV-listed plugin's generated record points the preparer to the CVE-keyed record (via `cve_reference_builder.py`, if the plugin cites a CVE) or the official [CISA KEV catalog](https://www.cisa.gov/known-exploited-vulnerabilities-catalog) directly, rather than fabricating that text.

### Why there's no CVE-style community mirror for Nessus

NVD's CVE catalog is U.S. government public-domain data, which is exactly why community projects like [fkie-cad/nvd-json-data-feeds](https://github.com/fkie-cad/nvd-json-data-feeds) (see `--source community-bulk` above) are free to legally redistribute a full bulk re-packaging of it. Tenable's Nessus plugin catalog is different: the plugins themselves (the `.nasl`/`.nbin` detection logic, not just the metadata) are Tenable's proprietary, licensed content, gated behind either a paid subscription or a free **Nessus Essentials** activation code. There is no public-domain or NVD-equivalent "official" bulk source for the plugin catalog, and no known open community project maintains a redistributed mirror of it (unlike CVE/NVD) — doing so would mean redistributing Tenable's licensed content, which this tool deliberately does not attempt.

What a user *can* legitimately do is obtain their own copy of the full plugin feed under their own free Nessus Essentials license, using Tenable's own official offline-activation mechanism:

1. Sign up for a free [Nessus Essentials](https://www.tenable.com/products/nessus/nessus-essentials) activation code (Tenable's own registration flow — not something this tool automates).
2. On a machine with Nessus installed, run `nessuscli fetch --challenge` to generate a challenge code.
3. Submit that challenge code plus your Activation Code at Tenable's offline-update page (`https://plugins.nessus.org/v2/offline.php`, sometimes reached via `/offline.php`), which returns a download URL for `all-2.0.tar.gz` (Tenable's full plugin feed archive).
4. Download that archive (or use an already-`nessuscli fetch`-updated plugins directory, e.g. `/opt/nessus/lib/nessus/plugins` on Linux, `/Library/Nessus/run/lib/nessus/plugins` on macOS, `C:\ProgramData\Tenable\Nessus\nessus\plugins` on Windows).

This tool does **not** perform steps 1–3 for you (that would mean handling Tenable license credentials on the user's behalf, which is out of scope) — it only consumes the resulting feed once you already have it locally.

### Bulk import from your own Nessus Essentials feed (`import-bulk`)

Once you have a plugin feed archive or extracted directory (see above), import it into a local, separate mirror file:

```
# From the downloaded archive:
python3 nessus_reference_builder.py import-bulk --source all-2.0.tar.gz

# Or from an already-extracted/updated plugins directory:
python3 nessus_reference_builder.py import-bulk --source /opt/nessus/lib/nessus/plugins
```

This writes to a **separate** file, `data/nessus_mirror.json`, by default — mirroring the CVE side's curated-file-vs-mirror-file split, it is `.gitignore`d and never committed, since it's built from the user's own licensed download rather than a redistributable public dataset. `generate_variance.py` reads the curated `nessus_reference.json` first, but if a Plugin ID isn't there it automatically falls back to checking `data/nessus_mirror.json` (same schema, so a hit there is a drop-in substitute) before reporting it as not found — exactly like the CVE mirror fallback described above.

**Known, deliberate limitations of this import path** (all documented in-tool and per-record via each entry's `bulk_import_note` field):

- **Only `.nasl` (plain-text) plugins are parsed.** Tenable also ships compiled `.nbin` plugins in the same feed — their detection logic is not published as readable source, so this tool cannot extract metadata from them and skips them with a reported count (falling back to a live `fetch --id <ID>` is the option for any specific `.nbin`-only plugin you need). `.inc` files (shared include libraries, not individual plugins) are skipped too.
- **VPR score and CISA KEV status are always left blank** for bulk-imported entries. Both are metadata Tenable computes and maintains on tenable.com's own infrastructure — they are not stored inside a plugin's own `.nasl` script text, so there is no way to derive them offline. If either matters for a specific finding, run `fetch --id <ID>` (network) against that one plugin, or check the official [CISA KEV catalog](https://www.cisa.gov/known-exploited-vulnerabilities-catalog) directly.
- **CVSS extraction never computes a score from a bare vector.** Some older plugins publish only a CVSS vector string with no separately-stated base score; this parser leaves `cvss_base_score` as `null` in that case rather than calculating one, to avoid presenting a fabricated number as if Tenable had published it. If no CVSS data is published at all, the plugin's own `risk_factor` attribute (Critical/High/Medium/Low) is used as a severity proxy for CAT mapping instead (recorded per-record via a `cat_basis` field so the provenance of the severity call stays auditable); if even that's absent, the finding fails closed to CAT I provisional, matching this tool's existing CVSS-unscored convention.
- **`source_url` is `null`** for every bulk-imported entry, since there is no individual live Tenable page URL behind a locally parsed `.nasl` file — the generated variance record's source citation omits the link rather than rendering a broken one.

## Step 2 — Generate a Variance/Risk-Acceptance Record

Run it with no flags (or with `--interactive`/`-i`) for a guided wizard — it prompts for the finding ID (retrying on a bad format, and offering to fetch a missing CVE/Nessus Plugin ID on the spot), then asset/scope/detection/preparer, previews exactly what it's about to write, asks for confirmation, and offers to generate another record without restarting:

```
python3 generate_variance.py
```

Or pass every flag up front for a fully scriptable, non-interactive run (identical output either way):

```
python3 generate_variance.py \
    --id V-253259 \
    --asset WIN11-WKSTN-042 \
    --system-scope "Example Enclave A" \
    --detection-method "Manual STIG checklist review" \
    --detection-date 2026-07-17 \
    --preparer "J. Smith, ISSO"
```

This looks up `V-253259` in the offline database, determines its CAT level, computes the correct SLA due date from `execution-plan/templates/ESCALATION-MATRIX.md`, assigns the correct severity-tiered sign-off chain, and writes filled records to `execution-plan/variance-records/<STIG|CVE|Nessus>/` — a subfolder named for the finding's identifier type, so STIG, CVE, and Nessus Plugin ID records never share one flat folder. By default it writes **both**:

- `variance-records/STIG/VAR-V-253259-WIN11-WKSTN-042-20260717.md` — Markdown, diff-friendly, the source of truth meant to be committed to the repo.
- `variance-records/STIG/VAR-V-253259-WIN11-WKSTN-042-20260717.html` — a standalone HTML record with inline CSS and no external assets, so it opens directly in any browser, prints cleanly to PDF, or can be emailed/attached as-is. Official check/fix text, CVE descriptions, and NVD reference links are rendered read-only; a CISA KEV-listed CVE gets a highlighted "Required Action" callout in Section 8.

Same `--id` flag works for a CVE ID (e.g. `--id CVE-2021-44228`, written to `variance-records/CVE/`) once it's cached via `cve_reference_builder.py`, or a bare Nessus Plugin ID (e.g. `--id 156327`, written to `variance-records/Nessus/`) once it's cached via `nessus_reference_builder.py` — the identifier format is auto-detected, so no separate flag is needed to switch between a STIG finding, a CVE finding, or a Nessus Plugin ID finding.

Use `--format md` or `--format html` to restrict output to just one format; the default is `both`. Use `--output-dir` to change the base directory the `STIG/`/`CVE`/`Nessus/` subfolders are created under (default: `execution-plan/variance-records/`).

Any asset-specific flags you omit are left as explicit `*(fill in)*` prompts in the output — the tool never fabricates asset-specific facts, only official reference content.

## Step 3 — Route for peer review and sign-off

The generated record's Section 4 (RACI) states exactly who must review and who holds final accept/reject authority, based on severity:

| CAT Level | Final Accept/Reject Authority |
|---|---|
| CAT I | AO / DAO |
| CAT II | ISSM |
| CAT III | ISSO |

ISSM is a standing reviewer at every tier. Complete Sections 6–7 (actual observed state and evidence) by hand, route for the Consulted role's comments, then obtain the signatures in Section 10.

## Files in this folder

| File | Purpose |
|---|---|
| `start_here.py` | Interactive setup wizard — environment check, optional role assignment, and guided walkthrough of Steps 1–2 below (see [Quickstart wizard](#quickstart-wizard)) |
| `stig_reference_builder.py` | `fetch-compilation` auto-downloads the current quarterly Library Compilation; `build` bulk-imports official DISA `.zip`/XCCDF documents (single products or the full compilation, nested zips included) into the offline STIG reference database |
| `generate_variance.py` | Generates one Variance/Risk-Acceptance Record (Markdown + standalone HTML, `--format` to restrict) from a STIG or CVE finding ID + the matching offline reference database. Run with no flags, or `--interactive`/`-i`, for a guided wizard instead of passing every flag |
| `stig_intake/` | Drop zone for official `.zip` packages or extracted `*-xccdf.xml` files |
| `cve_reference_builder.py` | Fetches/mirrors official NVD CVE metadata into an offline CVE reference database (`fetch`, `fetch-list`, `lookup`, `mirror` [`--source nvd` default, or opt-in `community-bulk`], `mirror-update`) |
| `cve_intake/` | Drop zone for a text file of CVE IDs, one per line, for `fetch-list` |
| `data/cve_reference.json` | Small, curated CVE database (built by `fetch`/`fetch-list`) — git-friendly, meant to be committed |
| `data/cve_mirror.json` | Full-catalog CVE mirror (built by `mirror`/`mirror-update`) — large, local-only, .gitignore this |
| `nessus_reference_builder.py` | Fetches official Tenable Nessus Plugin ID metadata into an offline Nessus plugin reference database (`fetch`, `fetch-list`, `lookup` — no bulk mirror mode, Tenable publishes no bulk feed) |
| `nessus_intake/` | Drop zone for a text file of Nessus Plugin IDs, one per line, for `fetch-list` |
| `data/nessus_reference.json` | Small, curated Nessus plugin database (built by `fetch`/`fetch-list`) — git-friendly, meant to be committed |
| `data/stig_reference.json` | The built offline reference database (regenerate any time by re-running Step 1) |
| `data/role_assignments.local.json` | Who holds each JSIG role, captured by `start_here.py` — local-only, gitignored, never committed |
| `check_manifest.py` | Integrity gate — validates `manifest.txt` against ground truth: LC_ALL=C sort order, duplicates, disk existence, git parity (AGENTS.md rule 3). Prints PASS/FAIL per check |
| `check_links.py` | Integrity gate — reports broken local Markdown links repo-wide (plan §5.4). The 17 known pre-existing failures are tracked as queue items Q2 (depth bugs) and Q6 (Learn citations) |
| `check_cadence.py` | Integrity gate — reports MRC-card cadence drift across header prose vs §1 table vs §6 Next Due Date (plan §5.4; target 0 drift) |
