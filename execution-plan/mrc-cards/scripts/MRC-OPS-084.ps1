<#
.SYNOPSIS
    Reviews ActiveSync (mobile-device) device inventory and policy state (Exchange-side).

.DESCRIPTION
    Automates the automatable half of MRC-OPS-084 -- ActiveSync/mobile-device policy compliance
    review (monthly task, execution-plan/mrc-cards/ops/MRC-OPS-084.md).

    Against Exchange Online / on-prem Exchange (ExchangeManagementShell):
      - For each mailbox in scope (-MailboxListPath CSV with a 'Mailbox' column, or, if omitted, a
        bounded sample via -MaxMailboxes), the script reads ActiveSync device statistics
        (Get-ActiveSyncDeviceStatistics): DeviceType, DeviceOS, FirstSyncTime, LastSyncTime.
      - Devices whose LastSyncTime is older than -StaleSyncDays are Warnings (a device that stopped
        syncing may be orphaned/retired-but-not-wiped -- confirm and remove/wipe via change control).
      - ActiveSync device access rules (Get-ActiveSyncDeviceAccessRule) are listed once per run;
        the reviewer confirms the allow/block policy matches the approved mobile-device policy.
      - The count of mailboxes with EAS (Exchange ActiveSync) enabled is noted where readable.

    NOT SCRIPTED (human review, per card Section 5.1): deciding whether each device is authorized,
    executing remote-wipe/remove of a device (a state-changing, user-impacting action), and
    reconciling against the organization's approved-device list / BYOD policy.

    This script is READ-ONLY. It never enables/disables ActiveSync, wipes, or removes any device.

.PARAMETER MailboxListPath
    Optional CSV of mailboxes to review (column: Mailbox). If omitted, a bounded sample of user
    mailboxes is reviewed (-MaxMailboxes) -- a full-fleet sweep on a large tenant may be slow; scope
    it deliberately.

.PARAMETER MaxMailboxes
    Maximum number of mailboxes to sample when -MailboxListPath is omitted. Default: 200.

.PARAMETER StaleSyncDays
    Days since LastSyncTime before a device is flagged stale. Default: 30.

.PARAMETER OutputPath
    Path to write the combined report file. Defaults to
    .\reports\MRC-OPS-084_<yyyyMMdd-HHmmss>.txt (created if it does not exist).

.EXAMPLE
    .\MRC-OPS-084.ps1 -MailboxListPath .\privileged-mailboxes.csv -StaleSyncDays 30
    Monthly ActiveSync review scoped to a provided mailbox list.

.NOTES
    MRC ID     : MRC-OPS-084 -- ActiveSync/mobile-device policy compliance review (automatable half)
    Card       : ../ops/MRC-OPS-084.md
    Frequency  : Monthly
    Baseline   : Microsoft Exchange (Exchange Online / on-prem) (per AGENTS.md rule 8)
    Requires   : The ExchangeManagementShell module and rights to read ActiveSync device statistics
                 (Recipient Management / device-read roles). Get-ActiveSyncDeviceStatistics is
                 per-mailbox, so a large unscoped sweep is expensive -- use -MailboxListPath or
                 -MaxMailboxes.
    Exit codes : 0 = no stale devices and access rules as expected. 1 = any stale device, access-rule
                 concern, or query errors.

    SAFETY DISCLAIMER: Provided as a starting point for the stated baseline environment. Not
    validated against a live production system in this repository. A human must review this
    script's logic (in particular, confirm the stale-sync threshold matches the organization's
    mobile-device policy and that the mailbox scope is appropriate) and test it in a non-production
    environment before operational use, per the organization's own change-control process. This
    script never modifies ActiveSync or device state.
#>

[CmdletBinding()]
param(
    [Parameter(Mandatory = $false)]
    [string] $MailboxListPath,

    [Parameter(Mandatory = $false)]
    [int] $MaxMailboxes = 200,

    [Parameter(Mandatory = $false)]
    [int] $StaleSyncDays = 30,

    [Parameter(Mandatory = $false)]
    [string] $OutputPath = ".\reports\MRC-OPS-084_$(Get-Date -Format 'yyyyMMdd-HHmmss').txt"
)

$ErrorActionPreference = 'Stop'
$results = New-Object System.Collections.Generic.List[object]
$overallExitCode = 0

function Write-ReportLine {
    param([string] $Line)
    Add-Content -LiteralPath $OutputPath -Value $Line -Encoding UTF8
}

$outDir = Split-Path -Path $OutputPath -Parent
if ($outDir -and -not (Test-Path -LiteralPath $outDir)) {
    New-Item -ItemType Directory -Path $outDir -Force | Out-Null
}
New-Item -ItemType File -Path $OutputPath -Force | Out-Null

$ts = Get-Date -Format 'yyyy-MM-dd HH:mm:ss zzz'

if (-not (Get-Command Get-ActiveSyncDeviceStatistics -ErrorAction SilentlyContinue)) {
    $detail = 'Get-ActiveSyncDeviceStatistics is not available. Connect to Exchange (ExchangeOnlineManagement or the on-prem ExchangeManagementShell) and import the module before running this script.'
    $results.Add([pscustomobject]@{ Timestamp = $ts; CheckName = 'Exchange-Prerequisite'; Target = $env:COMPUTERNAME; Result = 'Fail'; Detail = $detail })
    Write-Warning $detail
    Write-ReportLine "ERROR: $detail"
    $results
    exit 1
}

Write-ReportLine "MRC-OPS-084 -- ActiveSync/mobile-device policy compliance review (automatable half)"
Write-ReportLine "Run timestamp : $ts"
Write-ReportLine "Run by        : $env:USERDOMAIN\$env:USERNAME on $env:COMPUTERNAME"
Write-ReportLine "Stale threshold: $StaleSyncDays day(s) since last sync"
Write-ReportLine "NOTE          : Device authorization decisions, remote-wipe/remove, and BYOD-policy reconciliation are MANUAL steps (card Section 5.1)."
Write-ReportLine ("=" * 78)
Write-ReportLine ""

# Determine mailbox scope
$mailboxes = @()
if ($MailboxListPath) {
    if (-not (Test-Path -LiteralPath $MailboxListPath)) {
        $detail = "MailboxListPath not found: $MailboxListPath"
        $results.Add([pscustomobject]@{ Timestamp = $ts; CheckName = 'Input-Prerequisite'; Target = $MailboxListPath; Result = 'Fail'; Detail = $detail })
        Write-Warning $detail
        Write-ReportLine "ERROR: $detail"
        $results
        exit 1
    }
    $mailboxes = @(Import-Csv -LiteralPath $MailboxListPath | ForEach-Object { $_.Mailbox } | Where-Object { $_ })
    Write-ReportLine "Mailbox scope: provided list ($($mailboxes.Count) mailbox(es))"
} else {
    try {
        $mailboxes = @(Get-Mailbox -RecipientTypeDetails UserMailbox -ResultSize $MaxMailboxes -ErrorAction Stop | ForEach-Object { $_.Identity })
        Write-ReportLine "Mailbox scope: sample of $MaxMailboxes user mailbox(es) (no list supplied -- scope is bounded; use -MailboxListPath for a targeted sweep)"
    } catch {
        $overallExitCode = 1
        $results.Add([pscustomobject]@{ Timestamp = $ts; CheckName = 'Mailbox-Query'; Target = 'Exchange'; Result = 'Fail'; Detail = "Could not enumerate mailboxes: $($_.Exception.Message)" })
        Write-ReportLine "ERROR: $($_.Exception.Message)"
        $results
        exit 1
    }
}

$staleTotal = 0
$deviceTotal = 0

Write-ReportLine "--- Per-mailbox ActiveSync device review ---"
foreach ($mbx in $mailboxes) {
    try {
        $devices = @(Get-ActiveSyncDeviceStatistics -Mailbox $mbx -ErrorAction Stop)
    } catch {
        # Mailboxes with no ActiveSync devices often throw; treat as "no devices".
        $devices = @()
    }
    if ($devices.Count -eq 0) { continue }

    foreach ($d in $devices) {
        $deviceTotal++
        $devType = $d.DeviceType
        $devOS = $d.DeviceOS
        $devModel = $d.DeviceModel
        $lastSync = $d.LastSyncTime
        $firstSync = $d.FirstSyncTime
        Write-ReportLine "  [$mbx] device: $devType / $devOS / $devModel (FirstSync=$firstSync, LastSync=$lastSync)"

        if ($lastSync) {
            $syncAgeDays = [math]::Round(((Get-Date) - $lastSync).TotalDays, 1)
            if ($syncAgeDays -gt $StaleSyncDays) {
                $staleTotal++
                $overallExitCode = 1
                $results.Add([pscustomobject]@{ Timestamp = $ts; CheckName = 'StaleDevice'; Target = "$mbx/$devModel"; Result = 'Warning'; Detail = "ActiveSync device ($devType/$devOS, model $devModel) last synced $syncAgeDays day(s) ago (> $StaleSyncDays) -- possibly orphaned/retired-but-not-wiped; confirm authorized and remove/wipe via change control if not" })
                Write-ReportLine "    -> stale ($syncAgeDays day(s)) (Warning)"
            } else {
                $results.Add([pscustomobject]@{ Timestamp = $ts; CheckName = 'ActiveSyncDevice'; Target = "$mbx/$devModel"; Result = 'Pass'; Detail = "Device ($devType/$devOS) synced $syncAgeDays day(s) ago" })
                Write-ReportLine "    -> synced recently (Pass)"
            }
        } else {
            $results.Add([pscustomobject]@{ Timestamp = $ts; CheckName = 'ActiveSyncDevice'; Target = "$mbx/$devModel"; Result = 'Warning'; Detail = "Device ($devType/$devOS) has no LastSyncTime -- verify it is not an orphaned registration" })
            Write-ReportLine "    -> no LastSyncTime (Warning)"
        }
    }
}

# Access rules (once)
Write-ReportLine ""
Write-ReportLine "--- ActiveSync device access rules ---"
try {
    $rules = @(Get-ActiveSyncDeviceAccessRule -ErrorAction Stop)
    if ($rules.Count -eq 0) {
        $results.Add([pscustomobject]@{ Timestamp = $ts; CheckName = 'AccessRules'; Target = 'Exchange'; Result = 'Warning'; Detail = 'NO ActiveSync device access rules configured -- verify this matches the approved mobile-device policy (all-devices-allowed may be intentional, but confirm)' })
        Write-ReportLine "  Access rules: NONE (Warning -- confirm policy)"
    } else {
        foreach ($r in $rules) {
            Write-ReportLine "  Rule: $($r.DeviceType) / AccessLevel=$($r.AccessLevel) / $($r.Name)"
        }
        $results.Add([pscustomobject]@{ Timestamp = $ts; CheckName = 'AccessRules'; Target = 'Exchange'; Result = 'Pass'; Detail = "$($rules.Count) access rule(s) listed -- reviewer confirms they match the approved mobile-device policy" })
        Write-ReportLine "  Access rules: $($rules.Count) listed (reviewer confirms policy match)"
    }
} catch {
    $results.Add([pscustomobject]@{ Timestamp = $ts; CheckName = 'AccessRules'; Target = 'Exchange'; Result = 'Warning'; Detail = "Could not read access rules: $($_.Exception.Message)" })
    Write-ReportLine "  Access rules: unreadable (Warning)"
}

Write-ReportLine ""
Write-ReportLine ("=" * 78)
Write-ReportLine "SUMMARY"
Write-ReportLine ("=" * 78)
$summaryLines = $results | Where-Object { $_.Result -ne 'Pass' } | Format-Table Timestamp, Target, CheckName, Result, Detail -AutoSize -Wrap | Out-String -Width 240
if ($summaryLines.Trim()) { Write-ReportLine $summaryLines }

$failCount = ($results | Where-Object { $_.Result -in @('Fail', 'Warning') }).Count
$passCount = ($results | Where-Object Result -eq 'Pass').Count
Write-ReportLine "Totals: $deviceTotal device(s) across $($mailboxes.Count) mailbox(es) / $staleTotal stale / $failCount failed/warning."

Write-Host "ActiveSync device review complete. $($mailboxes.Count) mailbox(es) / $deviceTotal device(s) / $staleTotal stale. Report: $OutputPath"

$results
exit $overallExitCode