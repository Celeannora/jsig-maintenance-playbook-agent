<#
.SYNOPSIS
    Checks virtualization guest hygiene: Integration Services state and orphaned/stale snapshots.

.DESCRIPTION
    Automates the automatable half of MRC-OPS-068 -- Virtualization guest hygiene check
    (Integration Services, orphaned snapshots) (monthly task,
    execution-plan/mrc-cards/ops/MRC-OPS-068.md).

    Against a Hyper-V host (or a VMM server with the VMs visible), the script collects, per VM:
      - Integration Services state via Get-VMIntegrationService: any service not 'Enabled' on a
        running VM is a Fail (missing time-sync/heartbeat/shutdown integration degrades manageability
        and monitoring).
      - VM power state anomalies: VMs in 'Paused' or 'Saved' state are flagged (a paused VM is often
        an abandoned one).
      - Snapshots via Get-VMSnapshot: any snapshot older than -SnapshotAgeDays is a Fail (orphaned/
        stale snapshots consume host storage, degrade performance, and are a classic missed-cleanup
        item). Each stale snapshot is listed with its creation date and size if available.

    NOT SCRIPTED (human review, per card Section 5.1): deciding which stale snapshots to merge or
    delete (a snapshot delete/merge is a state-changing operation with performance implications --
    it belongs in change control, never inside this check), and confirming whether orphaned snapshots
    belong to VMs that were decommissioned without cleanup (route to MRC-OPS-071).

    This script is READ-ONLY. It never creates, merges, or deletes snapshots.

.PARAMETER SnapshotAgeDays
    Maximum acceptable snapshot age, in days, before a snapshot is flagged stale. Default: 7.

.PARAMETER VMNames
    Optional list of VM names to check. Defaults to all VMs visible to the Hyper-V module.

.PARAMETER OutputPath
    Path to write the combined report file. Defaults to
    .\reports\MRC-OPS-068_<yyyyMMdd-HHmmss>.txt (created if it does not exist).

.EXAMPLE
    .\MRC-OPS-068.ps1 -SnapshotAgeDays 7
    Monthly guest-hygiene check of all VMs on this Hyper-V host.

.NOTES
    MRC ID     : MRC-OPS-068 -- Virtualization guest hygiene check (automatable half)
    Card       : ../ops/MRC-OPS-068.md
    Frequency  : Monthly
    Baseline   : Hyper-V / Windows Server (per AGENTS.md rule 8)
    Requires   : The Hyper-V PowerShell module and visibility of the target VMs (run on the Hyper-V
                 host or a VMM server with sufficient rights). Snapshot size reporting depends on
                 what the provider exposes.
    Exit codes : 0 = all Integration Services enabled and no stale snapshots. 1 = any disabled
                 integration service, anomalous VM state, stale snapshot, or query errors.

    SAFETY DISCLAIMER: Provided as a starting point for the stated baseline environment. Not
    validated against a live production system in this repository. A human must review this
    script's logic (in particular, confirm -SnapshotAgeDays matches this organization's snapshot
    policy, and that legitimate in-progress snapshots -- e.g., during a backup window -- are not
    misflagged) and test it in a non-production environment before operational use, per the
    organization's own change-control process. This script never modifies any VM or snapshot.
#>

[CmdletBinding()]
param(
    [Parameter(Mandatory = $false)]
    [int] $SnapshotAgeDays = 7,

    [Parameter(Mandatory = $false)]
    [string[]] $VMNames,

    [Parameter(Mandatory = $false)]
    [string] $OutputPath = ".\reports\MRC-OPS-068_$(Get-Date -Format 'yyyyMMdd-HHmmss').txt"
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

if (-not (Get-Command Get-VM -ErrorAction SilentlyContinue)) {
    $detail = 'Get-VM is not available. The Hyper-V PowerShell module is required -- run this script on the Hyper-V host or a VMM server with the module installed.'
    $results.Add([pscustomobject]@{ Timestamp = $ts; CheckName = 'HyperV-Prerequisite'; Target = $env:COMPUTERNAME; Result = 'Fail'; Detail = $detail })
    Write-Warning $detail
    Write-ReportLine "ERROR: $detail"
    $results
    exit 1
}

Write-ReportLine "MRC-OPS-068 -- Virtualization guest hygiene check (Integration Services, snapshots)"
Write-ReportLine "Run timestamp : $ts"
Write-ReportLine "Run by        : $env:USERDOMAIN\$env:USERNAME on $env:COMPUTERNAME"
Write-ReportLine "Snapshot age threshold: $SnapshotAgeDays day(s)"
Write-ReportLine "NOTE          : Snapshot merge/delete decisions and decommission-orphan routing are MANUAL steps (card Section 5.1 / MRC-OPS-071)."
Write-ReportLine ("=" * 78)
Write-ReportLine ""

try {
    $vms = if ($VMNames) { Get-VM -Name $VMNames -ErrorAction Stop } else { Get-VM -ErrorAction Stop }
} catch {
    $overallExitCode = 1
    $results.Add([pscustomobject]@{ Timestamp = $ts; CheckName = 'VM-Query'; Target = 'Hyper-V'; Result = 'Fail'; Detail = "Could not enumerate VMs: $($_.Exception.Message)" })
    Write-ReportLine "ERROR: $($_.Exception.Message)"
    $results
    exit 1
}

$staleSnapTotal = 0
$integFailTotal = 0

foreach ($vm in $vms) {
    Write-ReportLine "--- VM: $($vm.Name) (state: $($vm.Status)) ---"

    # Anomalous power state
    if ($vm.Status -eq 'Paused' -or $vm.Status -eq 'Saved') {
        $overallExitCode = 1
        $results.Add([pscustomobject]@{ Timestamp = $ts; CheckName = 'VM-State'; Target = $vm.Name; Result = 'Warning'; Detail = "VM is '$($vm.Status)' -- often an abandoned/paused VM; confirm intended state and resume or decommission accordingly" })
        Write-ReportLine "  State '$($vm.Status)' (Warning -- confirm intended)"
    }

    # Integration Services
    if ($vm.Status -eq 'Running') {
        try {
            $services = @(Get-VMIntegrationService -VMName $vm.Name -ErrorAction Stop)
            $disabled = @($services | Where-Object { $_.Enabled -eq $false })
            if ($disabled.Count -gt 0) {
                $integFailTotal += $disabled.Count
                $overallExitCode = 1
                foreach ($d in $disabled) {
                    $results.Add([pscustomobject]@{ Timestamp = $ts; CheckName = 'IntegrationService'; Target = "$vm.Name/$($d.Name)"; Result = 'Fail'; Detail = "Integration Service '$($d.Name)' is DISABLED on a running VM -- degrades time-sync/heartbeat/shutdown integration and monitoring; enable via change control" })
                    Write-ReportLine "  IntegrationService '$($d.Name)': DISABLED (Fail)"
                }
            } else {
                $results.Add([pscustomobject]@{ Timestamp = $ts; CheckName = 'IntegrationService'; Target = $vm.Name; Result = 'Pass'; Detail = "All $($services.Count) Integration Services enabled" })
                Write-ReportLine "  Integration Services: all enabled (Pass)"
            }
        } catch {
            $results.Add([pscustomobject]@{ Timestamp = $ts; CheckName = 'IntegrationService'; Target = $vm.Name; Result = 'Warning'; Detail = "Could not read Integration Services: $($_.Exception.Message)" })
            Write-ReportLine "  IntegrationService read failed: $($_.Exception.Message) (Warning)"
        }
    }

    # Snapshots
    try {
        $snaps = @(Get-VMSnapshot -VMName $vm.Name -ErrorAction Stop)
        if ($snaps.Count -eq 0) {
            Write-ReportLine "  Snapshots: none."
        } else {
            foreach ($s in $snaps) {
                $created = $s.CreationTime
                $ageDays = if ($created) { [math]::Round(((Get-Date) - $created).TotalDays, 1) } else { $null }
                if ($ageDays -ne $null -and $ageDays -gt $SnapshotAgeDays) {
                    $staleSnapTotal++
                    $overallExitCode = 1
                    $results.Add([pscustomobject]@{ Timestamp = $ts; CheckName = 'StaleSnapshot'; Target = "$vm.Name/$($s.Name)"; Result = 'Fail'; Detail = "Snapshot '$($s.Name)' is $ageDays day(s) old (> $SnapshotAgeDays) -- orphaned/stale; consumes host storage and degrades performance; decide merge/delete via change control (do NOT delete inside this check)" })
                    Write-ReportLine "  Snapshot '$($s.Name)': $ageDays day(s) old (Fail -- stale)"
                } else {
                    $results.Add([pscustomobject]@{ Timestamp = $ts; CheckName = 'Snapshot'; Target = "$vm.Name/$($s.Name)"; Result = 'Pass'; Detail = "Snapshot '$($s.Name)' age $(if ($ageDays -ne $null) { "$ageDays day(s)" } else { 'unknown' }) -- within threshold" })
                    Write-ReportLine "  Snapshot '$($s.Name)': age $(if ($ageDays -ne $null) { "$ageDays day(s)" } else { 'unknown' }) (Pass)"
                }
            }
        }
    } catch {
        $results.Add([pscustomobject]@{ Timestamp = $ts; CheckName = 'Snapshot'; Target = $vm.Name; Result = 'Warning'; Detail = "Could not read snapshots: $($_.Exception.Message)" })
        Write-ReportLine "  Snapshot read failed: $($_.Exception.Message) (Warning)"
    }
}

Write-ReportLine ""
Write-ReportLine ("=" * 78)
Write-ReportLine "SUMMARY"
Write-ReportLine ("=" * 78)
$summaryLines = $results | Where-Object { $_.Result -ne 'Pass' } | Format-Table Timestamp, Target, CheckName, Result, Detail -AutoSize -Wrap | Out-String -Width 240
if ($summaryLines.Trim()) { Write-ReportLine $summaryLines }

$failCount = ($results | Where-Object { $_.Result -in @('Fail', 'Warning') }).Count
$passCount = ($results | Where-Object Result -eq 'Pass').Count
Write-ReportLine "Totals: $passCount passed, $failCount failed/warning. Stale snapshots: $staleSnapTotal; disabled integration services: $integFailTotal."

Write-Host "Virtualization guest hygiene check complete. $($vms.Count) VM(s) / $integFailTotal integration failures / $staleSnapTotal stale snapshots. Report: $OutputPath"

$results
exit $overallExitCode