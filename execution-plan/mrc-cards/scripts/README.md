# MRC Automation Scripts — Standard & Index

Runnable PowerShell scripts that automate the check/report-generation portion of a Guide-status MRC card, so a system administrator can run one command instead of performing every step of the Procedure by hand.

**Scope:** only Guide-status cards get a script, and only where the underlying task is genuinely automatable (a check, scan, or report pull against Windows Server/AD/Exchange, Splunk, Tenable Nessus, or Trellix/McAfee ePO — the baseline stack in [`AGENTS.md`](../../../AGENTS.md) rule 8). Tasks that are inherently manual or judgment-based (physical walk-throughs, governance decisions, policy review) stay `N/A` in the [tracking matrix](../README.md) and never get a script here.

## Naming convention

One script per card: `<MRC-ID>.ps1`, e.g. `MRC-OPS-002.ps1` for MRC-OPS-002 — DCDIAG full domain controller health check.

## Required script structure

Every script in this folder must follow this shape so an admin unfamiliar with a specific script can still run any of them the same way:

1. **Comment-based help header** (`<# .SYNOPSIS / .DESCRIPTION / .PARAMETER / .EXAMPLE / .NOTES #>`) — `.NOTES` must cite the MRC ID, the card's title, and a link back to `../<family>/<MRC-ID>.md`.
2. **Standard parameters** — every script accepts at minimum:
   - `-OutputPath <string>` — where to write the report (default: `.\reports\<MRC-ID>_<yyyyMMdd-HHmmss>.txt` or `.html`, created if missing).
   - `-ComputerName <string[]>` — target host(s), where applicable; default `$env:COMPUTERNAME` or the local domain-joined scope.
3. **No destructive actions.** These scripts read/check/report only — they never remediate, delete, disable, or modify configuration. If a task's procedure includes a remediation step, the script covers only the detection/reporting half; remediation stays a manual, documented action per the card's Procedure.
4. **Structured output, not just console text.** Emit a PowerShell object (or array of objects) via the pipeline in addition to writing the human-readable report file, so the report can be piped into `Export-Csv`, `ConvertTo-Json`, or a monitoring system later. Minimum fields: `Timestamp`, `CheckName`, `Target`, `Result` (Pass/Fail/Warning), `Detail`.
5. **Exit codes.** `0` = all checks passed. `1` = one or more checks failed/warned (lets the script be wrapped in a scheduled task that alerts on non-zero exit). Never throw an unhandled exception for an expected failure condition (e.g., a host being unreachable) — catch it, record it as a `Fail` result, and continue to the next check/target.
6. **No embedded credentials, hostnames, or environment-specific values.** Parameterize everything; the script must run as-is in any JSIG-governed environment matching the baseline stack, not just the original author's lab.
7. **Never fabricate a check.** If a step in the card's Procedure can't actually be verified programmatically (e.g., a value that requires human judgment), do not fake a Pass — omit that step from the script and list it explicitly as a manual line item in the card, report, and structured output, with separate manual evidence recorded in the card, flagged clearly as "not scripted — human review required."

## Safety disclaimer (include in every script's `.NOTES` and in the card that links to it)

> Provided as a starting point for the stated baseline environment. Not validated against a live production system in this repository. A human must review this script's logic and test it in a non-production environment before operational use, per the organization's own change-control process.

## Verification

[`verify_scripts.ps1`](./verify_scripts.ps1) is the tracked verification harness for this folder. It **parses and statically analyzes every `.ps1` here — it never executes them** — in two layers:

1. **Syntax** — the PowerShell language parser (`[System.Management.Automation.Language.Parser]::ParseFile`) for parse/token errors.
2. **Analyzer** — [PSScriptAnalyzer](https://github.com/PowerShell/PSScriptAnalyzer) at `-Severity Error` by default (configurable to `Warning`/`Information`; `-InstallAnalyzer` auto-installs the module from PSGallery for the current user if absent — a missing analyzer is reported as `NotRun` with exit code 2, never a silent pass).

Run it from this folder: `powershell -NoProfile -ExecutionPolicy Bypass -File .\verify_scripts.ps1` (writes a timestamped report under `.\reports\` and exits 0 = all pass, 1 = failures, 2 = could not run). It follows the folder standard: `-OutputPath` parameter, structured pipeline objects (`Timestamp`/`CheckName`/`Target`/`Result`/`Detail`), and the safety disclaimer above.

> **Static ≠ runtime.** A clean result means "parses cleanly and has no analyzer findings at the chosen severity." It does **not** mean the script produces correct checks against a live system — none of the scripts in this folder has been runtime-verified against production (see the caveat column below and each script's `.NOTES`).

### Per-script status — verified 2026-12-22

Method: `verify_scripts.ps1 -Severity Error`, PSScriptAnalyzer 1.25.0, Windows PowerShell 5.1; 78 files (77 card scripts + the harness itself); result: 156/156 Pass, 0 Fail. The table below is generated from that run's report — re-run the harness to refresh it.

| Script | Syntax | Analyzer (Error) | Runtime verification |
|---|---|---|---|
| `MRC-OPS-001.ps1` | Pass | Pass | not runtime-verified |
| `MRC-OPS-002.ps1` | Pass | Pass | not runtime-verified |
| `MRC-OPS-003.ps1` | Pass | Pass | not runtime-verified |
| `MRC-OPS-004.ps1` | Pass | Pass | not runtime-verified |
| `MRC-OPS-005.ps1` | Pass | Pass | not runtime-verified |
| `MRC-OPS-006.ps1` | Pass | Pass | not runtime-verified |
| `MRC-OPS-007.ps1` | Pass | Pass | not runtime-verified |
| `MRC-OPS-008.ps1` | Pass | Pass | not runtime-verified |
| `MRC-OPS-009.ps1` | Pass | Pass | not runtime-verified |
| `MRC-OPS-010.ps1` | Pass | Pass | not runtime-verified |
| `MRC-OPS-011.ps1` | Pass | Pass | not runtime-verified |
| `MRC-OPS-012.ps1` | Pass | Pass | not runtime-verified |
| `MRC-OPS-013.ps1` | Pass | Pass | not runtime-verified |
| `MRC-OPS-014.ps1` | Pass | Pass | not runtime-verified |
| `MRC-OPS-015.ps1` | Pass | Pass | not runtime-verified |
| `MRC-OPS-016.ps1` | Pass | Pass | not runtime-verified |
| `MRC-OPS-017.ps1` | Pass | Pass | not runtime-verified |
| `MRC-OPS-018.ps1` | Pass | Pass | not runtime-verified |
| `MRC-OPS-019.ps1` | Pass | Pass | not runtime-verified |
| `MRC-OPS-020.ps1` | Pass | Pass | not runtime-verified |
| `MRC-OPS-021.ps1` | Pass | Pass | not runtime-verified |
| `MRC-OPS-023.ps1` | Pass | Pass | not runtime-verified |
| `MRC-OPS-024.ps1` | Pass | Pass | not runtime-verified |
| `MRC-OPS-025.ps1` | Pass | Pass | not runtime-verified |
| `MRC-OPS-026.ps1` | Pass | Pass | not runtime-verified |
| `MRC-OPS-027.ps1` | Pass | Pass | not runtime-verified |
| `MRC-OPS-029.ps1` | Pass | Pass | not runtime-verified |
| `MRC-OPS-031.ps1` | Pass | Pass | not runtime-verified |
| `MRC-OPS-032.ps1` | Pass | Pass | not runtime-verified |
| `MRC-OPS-033.ps1` | Pass | Pass | not runtime-verified |
| `MRC-OPS-034.ps1` | Pass | Pass | not runtime-verified |
| `MRC-OPS-035.ps1` | Pass | Pass | not runtime-verified |
| `MRC-OPS-036.ps1` | Pass | Pass | not runtime-verified |
| `MRC-OPS-038.ps1` | Pass | Pass | not runtime-verified |
| `MRC-OPS-039.ps1` | Pass | Pass | not runtime-verified |
| `MRC-OPS-040.ps1` | Pass | Pass | not runtime-verified |
| `MRC-OPS-041.ps1` | Pass | Pass | not runtime-verified |
| `MRC-OPS-042.ps1` | Pass | Pass | not runtime-verified |
| `MRC-OPS-043.ps1` | Pass | Pass | not runtime-verified |
| `MRC-OPS-044.ps1` | Pass | Pass | not runtime-verified |
| `MRC-OPS-045.ps1` | Pass | Pass | not runtime-verified |
| `MRC-OPS-046.ps1` | Pass | Pass | not runtime-verified |
| `MRC-OPS-047.ps1` | Pass | Pass | not runtime-verified |
| `MRC-OPS-048.ps1` | Pass | Pass | not runtime-verified |
| `MRC-OPS-049.ps1` | Pass | Pass | not runtime-verified |
| `MRC-OPS-050.ps1` | Pass | Pass | not runtime-verified |
| `MRC-OPS-051.ps1` | Pass | Pass | not runtime-verified |
| `MRC-OPS-052.ps1` | Pass | Pass | not runtime-verified |
| `MRC-OPS-053.ps1` | Pass | Pass | not runtime-verified |
| `MRC-OPS-054.ps1` | Pass | Pass | not runtime-verified |
| `MRC-OPS-055.ps1` | Pass | Pass | not runtime-verified |
| `MRC-OPS-056.ps1` | Pass | Pass | not runtime-verified |
| `MRC-OPS-057.ps1` | Pass | Pass | not runtime-verified |
| `MRC-OPS-058.ps1` | Pass | Pass | not runtime-verified |
| `MRC-OPS-059.ps1` | Pass | Pass | not runtime-verified |
| `MRC-OPS-060.ps1` | Pass | Pass | not runtime-verified |
| `MRC-OPS-061.ps1` | Pass | Pass | not runtime-verified |
| `MRC-OPS-062.ps1` | Pass | Pass | not runtime-verified |
| `MRC-OPS-063.ps1` | Pass | Pass | not runtime-verified |
| `MRC-OPS-064.ps1` | Pass | Pass | not runtime-verified |
| `MRC-OPS-065.ps1` | Pass | Pass | not runtime-verified |
| `MRC-OPS-066.ps1` | Pass | Pass | not runtime-verified |
| `MRC-OPS-067.ps1` | Pass | Pass | not runtime-verified |
| `MRC-OPS-068.ps1` | Pass | Pass | not runtime-verified |
| `MRC-OPS-069.ps1` | Pass | Pass | not runtime-verified |
| `MRC-OPS-070.ps1` | Pass | Pass | not runtime-verified |
| `MRC-OPS-071.ps1` | Pass | Pass | not runtime-verified |
| `MRC-OPS-072.ps1` | Pass | Pass | not runtime-verified |
| `MRC-OPS-073.ps1` | Pass | Pass | not runtime-verified |
| `MRC-OPS-074.ps1` | Pass | Pass | not runtime-verified |
| `MRC-OPS-075.ps1` | Pass | Pass | not runtime-verified |
| `MRC-OPS-076.ps1` | Pass | Pass | not runtime-verified |
| `MRC-OPS-077.ps1` | Pass | Pass | not runtime-verified |
| `MRC-OPS-081.ps1` | Pass | Pass | not runtime-verified |
| `MRC-OPS-082.ps1` | Pass | Pass | not runtime-verified |
| `MRC-OPS-083.ps1` | Pass | Pass | not runtime-verified |
| `MRC-OPS-084.ps1` | Pass | Pass | not runtime-verified |
| `verify_scripts.ps1` | Pass | Pass | not runtime-verified |

## Index

| MRC | Script | Card |
|---|---|---|
| MRC-OPS-001 | [`MRC-OPS-001.ps1`](MRC-OPS-001.ps1) | [AD replication health check](../ops/MRC-OPS-001.md) |
| MRC-OPS-002 | [`MRC-OPS-002.ps1`](MRC-OPS-002.ps1) | [DCDIAG full domain controller health check](../ops/MRC-OPS-002.md) |
| MRC-OPS-003 | [`MRC-OPS-003.ps1`](MRC-OPS-003.ps1) | [DNS zone health and scavenging review](../ops/MRC-OPS-003.md) |
| MRC-OPS-004 | [`MRC-OPS-004.ps1`](MRC-OPS-004.ps1) | [SYSVOL/DFSR replication health check](../ops/MRC-OPS-004.md) |
| MRC-OPS-005 | [`MRC-OPS-005.ps1`](MRC-OPS-005.ps1) | [FSMO role holder verification](../ops/MRC-OPS-005.md) |
| MRC-OPS-006 | [`MRC-OPS-006.ps1`](MRC-OPS-006.ps1) | [Domain/forest trust health check](../ops/MRC-OPS-006.md) |
| MRC-OPS-007 | [`MRC-OPS-007.ps1`](MRC-OPS-007.ps1) | [Domain controller System State backup verification](../ops/MRC-OPS-007.md) |
| MRC-OPS-008 | [`MRC-OPS-008.ps1`](MRC-OPS-008.ps1) | [Stale computer/user Active Directory object cleanup](../ops/MRC-OPS-008.md) |
| MRC-OPS-009 | [`MRC-OPS-009.ps1`](MRC-OPS-009.ps1) | [Domain controller disk space and event log health check](../ops/MRC-OPS-009.md) |
| MRC-OPS-010 | [`MRC-OPS-010.ps1`](MRC-OPS-010.ps1) | [Netlogon/KDC/DNS Server service health check](../ops/MRC-OPS-010.md) |
| MRC-OPS-011 | [`MRC-OPS-011.ps1`](MRC-OPS-011.ps1) | [Group Policy Object replication and health check](../ops/MRC-OPS-011.md) |
| MRC-OPS-012 | [`MRC-OPS-012.ps1`](MRC-OPS-012.ps1) | [Active Directory database (ntds.dit) size/health review](../ops/MRC-OPS-012.md) |
| MRC-OPS-013 | [`MRC-OPS-013.ps1`](MRC-OPS-013.ps1) | [Mailbox database health and whitespace review](../ops/MRC-OPS-013.md) |
| MRC-OPS-014 | [`MRC-OPS-014.ps1`](MRC-OPS-014.ps1) | [Database Availability Group (DAG) health and failover readiness check](../ops/MRC-OPS-014.md) |
| MRC-OPS-015 | [`MRC-OPS-015.ps1`](MRC-OPS-015.ps1) | [Mail queue / transport health check (stuck-queue check)](../ops/MRC-OPS-015.md) |
| MRC-OPS-016 | [`MRC-OPS-016.ps1`](MRC-OPS-016.ps1) | [Exchange/OWA/SMTP certificate expiration monitoring](../ops/MRC-OPS-016.md) |
| MRC-OPS-017 | [`MRC-OPS-017.ps1`](MRC-OPS-017.ps1) | [Exchange transaction log truncation and disk space check](../ops/MRC-OPS-017.md) |
| MRC-OPS-018 | [`MRC-OPS-018.ps1`](MRC-OPS-018.ps1) | [Client access (OWA/ActiveSync) availability check](../ops/MRC-OPS-018.md) |
| MRC-OPS-019 | [`MRC-OPS-019.ps1`](MRC-OPS-019.ps1) | [Exchange connector and transport rule health review](../ops/MRC-OPS-019.md) |
| MRC-OPS-020 | [`MRC-OPS-020.ps1`](MRC-OPS-020.ps1) | [Message tracking log review (mail-flow troubleshooting)](../ops/MRC-OPS-020.md) |
| MRC-OPS-021 | [`MRC-OPS-021.ps1`](MRC-OPS-021.ps1) | [Exchange application-aware backup verification](../ops/MRC-OPS-021.md) |
| MRC-OPS-023 | [`MRC-OPS-023.ps1`](MRC-OPS-023.ps1) | [Splunk forwarder health, index health, and license usage check](../ops/MRC-OPS-023.md) |
| MRC-OPS-024 | [`MRC-OPS-024.ps1`](MRC-OPS-024.ps1) | [Nessus scanner engine and plugin feed health check](../ops/MRC-OPS-024.md) |
| MRC-OPS-025 | [`MRC-OPS-025.ps1`](MRC-OPS-025.ps1) | [AD CS Certificate Authority health and enterprise certificate-expiration monitoring](../ops/MRC-OPS-025.md) |
| MRC-OPS-026 | [`MRC-OPS-026.ps1`](MRC-OPS-026.ps1) | [Scheduled task/job success monitoring](../ops/MRC-OPS-026.md) |
| MRC-OPS-027 | [`MRC-OPS-027.ps1`](MRC-OPS-027.ps1) | [Service account password expiration tracking](../ops/MRC-OPS-027.md) |
| MRC-OPS-029 | [`MRC-OPS-029.ps1`](MRC-OPS-029.ps1) | [Functional patching beyond security patches (feature/driver updates)](../ops/MRC-OPS-029.md) |
| MRC-OPS-031 | [`MRC-OPS-031.ps1`](MRC-OPS-031.ps1) | [File/print server share health and disk capacity check](../ops/MRC-OPS-031.md) |
| MRC-OPS-032 | [`MRC-OPS-032.ps1`](MRC-OPS-032.ps1) | [DHCP scope utilization and lease health check](../ops/MRC-OPS-032.md) |
| MRC-OPS-033 | [`MRC-OPS-033.ps1`](MRC-OPS-033.ps1) | [Server uptime and patch-reboot compliance tracking](../ops/MRC-OPS-033.md) |
| MRC-OPS-034 | [`MRC-OPS-034.ps1`](MRC-OPS-034.ps1) | [Core Windows service health check across servers](../ops/MRC-OPS-034.md) |
| MRC-OPS-035 | [`MRC-OPS-035.ps1`](MRC-OPS-035.ps1) | [Enterprise backup job success and catalog/retention verification](../ops/MRC-OPS-035.md) |
| MRC-OPS-036 | [`MRC-OPS-036.ps1`](MRC-OPS-036.ps1) | [WSUS / update-infrastructure health check (sync, capacity, stale clients)](../ops/MRC-OPS-036.md) |
| MRC-OPS-038 | [`MRC-OPS-038.ps1`](MRC-OPS-038.ps1) | [Splunk detection efficacy review (search health, correlation audits)](../ops/MRC-OPS-038.md) |
| MRC-OPS-039 | [`MRC-OPS-039.ps1`](MRC-OPS-039.ps1) | [Nessus credentialed-scan success-rate review](../ops/MRC-OPS-039.md) |
| MRC-OPS-040 | [`MRC-OPS-040.ps1`](MRC-OPS-040.ps1) | [BitLocker / encryption-at-rest fleet sweep](../ops/MRC-OPS-040.md) |
| MRC-OPS-041 | [`MRC-OPS-041.ps1`](MRC-OPS-041.ps1) | [Host firewall profile enforcement sweep](../ops/MRC-OPS-041.md) |
| MRC-OPS-042 | [`MRC-OPS-042.ps1`](MRC-OPS-042.ps1) | [AppLocker policy health and exception review](../ops/MRC-OPS-042.md) |
| MRC-OPS-043 | [`MRC-OPS-043.ps1`](MRC-OPS-043.ps1) | [NPS/RADIUS network-access health check](../ops/MRC-OPS-043.md) |
| MRC-OPS-044 | [`MRC-OPS-044.ps1`](MRC-OPS-044.ps1) | [Audit-policy and audit-generation verification sweep](../ops/MRC-OPS-044.md) |
| MRC-OPS-045 | [`MRC-OPS-045.ps1`](MRC-OPS-045.ps1) | [Enterprise certificate inventory and expiry discovery](../ops/MRC-OPS-045.md) |
| MRC-OPS-046 | [`MRC-OPS-046.ps1`](MRC-OPS-046.ps1) | [VSS writer and backup-prerequisite stability sweep](../ops/MRC-OPS-046.md) |
| MRC-OPS-047 | [`MRC-OPS-047.ps1`](MRC-OPS-047.ps1) | [Server DNS client configuration audit](../ops/MRC-OPS-047.md) |
| MRC-OPS-048 | [`MRC-OPS-048.ps1`](MRC-OPS-048.ps1) | [Local administrator group membership and hidden-account sweep](../ops/MRC-OPS-048.md) |
| MRC-OPS-049 | [`MRC-OPS-049.ps1`](MRC-OPS-049.ps1) | [Scheduled-task and autostart persistence audit](../ops/MRC-OPS-049.md) |
| MRC-OPS-050 | [`MRC-OPS-050.ps1`](MRC-OPS-050.ps1) | [SMB/RDP host-hardening configuration sweep](../ops/MRC-OPS-050.md) |
| MRC-OPS-051 | [`MRC-OPS-051.ps1`](MRC-OPS-051.ps1) | [Windows role/feature inventory drift review](../ops/MRC-OPS-051.md) |
| MRC-OPS-052 | [`MRC-OPS-052.ps1`](MRC-OPS-052.ps1) | [Antivirus exclusion audit](../ops/MRC-OPS-052.md) |
| MRC-OPS-053 | [`MRC-OPS-053.ps1`](MRC-OPS-053.ps1) | [Silent log-source detection (Splunk side)](../ops/MRC-OPS-053.md) |
| MRC-OPS-054 | [`MRC-OPS-054.ps1`](MRC-OPS-054.ps1) | [Exchange update (HU/CU) compliance and post-update health check](../ops/MRC-OPS-054.md) |
| MRC-OPS-055 | [`MRC-OPS-055.ps1`](MRC-OPS-055.ps1) | [AD Sites and Services / subnet definition review](../ops/MRC-OPS-055.md) |
| MRC-OPS-056 | [`MRC-OPS-056.ps1`](MRC-OPS-056.ps1) | [SYSVOL script-folder content audit](../ops/MRC-OPS-056.md) |
| MRC-OPS-057 | [`MRC-OPS-057.ps1`](MRC-OPS-057.ps1) | [Dormant-account detection sweep](../ops/MRC-OPS-057.md) |
| MRC-OPS-058 | [`MRC-OPS-058.ps1`](MRC-OPS-058.ps1) | [Domain privileged-group membership sweep](../ops/MRC-OPS-058.md) |
| MRC-OPS-059 | [`MRC-OPS-059.ps1`](MRC-OPS-059.ps1) | [Built-in/administrator account hygiene check](../ops/MRC-OPS-059.md) |
| MRC-OPS-060 | [`MRC-OPS-060.ps1`](MRC-OPS-060.ps1) | [Joiner/mover/leaver SLA audit](../ops/MRC-OPS-060.md) |
| MRC-OPS-061 | [`MRC-OPS-061.ps1`](MRC-OPS-061.ps1) | [Local security-policy baseline comparison](../ops/MRC-OPS-061.md) |
| MRC-OPS-062 | [`MRC-OPS-062.ps1`](MRC-OPS-062.ps1) | [Credential-protection state sweep (Credential Guard/VBS/LSASS PPL)](../ops/MRC-OPS-062.md) |
| MRC-OPS-063 | [`MRC-OPS-063.ps1`](MRC-OPS-063.ps1) | [PowerShell/WinRM logging and security configuration check](../ops/MRC-OPS-063.md) |
| MRC-OPS-064 | [`MRC-OPS-064.ps1`](MRC-OPS-064.ps1) | [LAPS deployment/state review](../ops/MRC-OPS-064.md) |
| MRC-OPS-065 | [`MRC-OPS-065.ps1`](MRC-OPS-065.ps1) | [Time-synchronization health check (PDCe + members)](../ops/MRC-OPS-065.md) |
| MRC-OPS-066 | [`MRC-OPS-066.ps1`](MRC-OPS-066.ps1) | [Fleet disk-capacity trend/projection review](../ops/MRC-OPS-066.md) |
| MRC-OPS-067 | [`MRC-OPS-067.ps1`](MRC-OPS-067.ps1) | [Storage path/multipath (MPIO) health check](../ops/MRC-OPS-067.md) |
| MRC-OPS-068 | [`MRC-OPS-068.ps1`](MRC-OPS-068.ps1) | [Virtualization guest hygiene check (Integration Services, orphaned snapshots)](../ops/MRC-OPS-068.md) |
| MRC-OPS-069 | [`MRC-OPS-069.ps1`](MRC-OPS-069.ps1) | [Performance baseline/trend review (PerfMon)](../ops/MRC-OPS-069.md) |
| MRC-OPS-070 | [`MRC-OPS-070.ps1`](MRC-OPS-070.ps1) | [Server inventory reconciliation sweep](../ops/MRC-OPS-070.md) |
| MRC-OPS-071 | [`MRC-OPS-071.ps1`](MRC-OPS-071.ps1) | [Decommission completeness audit](../ops/MRC-OPS-071.md) |
| MRC-OPS-072 | [`MRC-OPS-072.ps1`](MRC-OPS-072.ps1) | [Host BIOS/driver/firmware currency review](../ops/MRC-OPS-072.md) |
| MRC-OPS-073 | [`MRC-OPS-073.ps1`](MRC-OPS-073.ps1) | [Print-spooler hardening and hygiene check](../ops/MRC-OPS-073.md) |
| MRC-OPS-074 | [`MRC-OPS-074.ps1`](MRC-OPS-074.ps1) | [Shadow-copy/Previous-Versions state check on file shares](../ops/MRC-OPS-074.md) |
| MRC-OPS-075 | [`MRC-OPS-075.ps1`](MRC-OPS-075.ps1) | [File-server DFSR replication health check](../ops/MRC-OPS-075.md) |
| MRC-OPS-076 | [`MRC-OPS-076.ps1`](MRC-OPS-076.ps1) | [DNS zone-transfer and notification security review](../ops/MRC-OPS-076.md) |
| MRC-OPS-077 | [`MRC-OPS-077.ps1`](MRC-OPS-077.ps1) | [DNS conditional-forwarder/trust-point/root-hints audit](../ops/MRC-OPS-077.md) |
| MRC-OPS-081 | [`MRC-OPS-081.ps1`](MRC-OPS-081.ps1) | [Log-forwarding pipeline health check](../ops/MRC-OPS-081.md) |
| MRC-OPS-082 | [`MRC-OPS-082.ps1`](MRC-OPS-082.ps1) | [Sysmon/EDR sensor state sweep](../ops/MRC-OPS-082.md) |
| MRC-OPS-083 | [`MRC-OPS-083.ps1`](MRC-OPS-083.ps1) | [Unexpected-reboot/crash-dump trend review](../ops/MRC-OPS-083.md) |
| MRC-OPS-084 | [`MRC-OPS-084.ps1`](MRC-OPS-084.ps1) | [ActiveSync/mobile-device policy compliance review](../ops/MRC-OPS-084.md) |
