<#
.SYNOPSIS
    Checks DFSR replication health: per-member state, replication queue, staging space, and error events.

.DESCRIPTION
    Automates MRC-OPS-075 -- File-server DFSR replication health check (monthly task,
    execution-plan/mrc-cards/ops/MRC-OPS-075.md).

    Uses the DFSR module (RSAT-Dfs-Replication) to collect, for each replication group (or the
    groups named in -GroupName):
      - Per-replica-set, per-member state via Get-DfsrReplicatedFolderState: any member whose state
        is not 'Normal' is a Fail (replication is stalled/backed up for that member).
      - Replication queue length where the property is available: a large queue is a Warning
        (replication is behind -- watch for backlog growth).
      - Staging-folder free space: for each member's content/staging path, the hosting volume's free
        space is read (Win32_LogicalDisk); a staging volume below -StagingFreePctMin is a Fail
        (DFSR stalls when staging space runs out -- a classic silent file-share outage).
      - DFSR error events: recent 'DFS Replication' log Error-level entries are listed (a symptom
        source for the state above).

    NOT SCRIPTED (human review, per card Section 5.1): authoritative-source resolution decisions,
    and any DFSR repair (authoritative restore, re-seeding) -- those are change-controlled actions.

    This script is READ-ONLY. It never changes replication topology, state, or staging configuration.

.PARAMETER GroupName
    Optional list of DFSR replication group names to check. Defaults to all replication groups.

.PARAMETER StagingFreePctMin
    Minimum acceptable free-space percentage on a staging volume before it is flagged. Default: 15.

.PARAMETER OutputPath
    Path to write the combined report file. Defaults to
    .\reports\MRC-OPS-075_<yyyyMMdd-HHmmss>.txt (created if it does not exist).

.EXAMPLE
    .\MRC-OPS-075.ps1
    Monthly DFSR health check of all replication groups.

.EXAMPLE
    .\MRC-OPS-075.ps1 -GroupName 'DataShare-RG' -StagingFreePctMin 20
    Scoped check with a stricter staging-space threshold.

.NOTES
    MRC ID     : MRC-OPS-075 -- File-server DFSR replication health check
    Card       : ../ops/MRC-OPS-075.md
    Frequency  : Monthly
    Baseline   : Windows Server file services with DFSR (per AGENTS.md rule 8)
    Requires   : The DFSR PowerShell module (RSAT-Dfs-Replication) and rights to read replication
                 state. Run from a host that can reach the DFSR service/DCs. Get-DfsrReplicatedFolderState
                 property names vary by DFSR version; the script reads state/queue defensively.
    Exit codes : 0 = all members Normal and staging space adequate. 1 = any non-Normal member,
                 low staging space, or query errors.

    SAFETY DISCLAIMER: Provided as a starting point for the stated baseline environment. Not
    validated against a live production system in this repository. A human must review this
    script's logic (in particular, confirm the staging-free threshold and that the property names
    match this DFSR version) and test it in a non-production environment before operational use,
    per the organization's own change-control process. This script never modifies replication state.
#>

[CmdletBinding()]
param(
    [Parameter(Mandatory = $false)]
    [string[]] $GroupName,

    [Parameter(Mandatory = $false)]
    [int] $StagingFreePctMin = 15,

    [Parameter(Mandatory = $false)]
    [string] $OutputPath = ".\reports\MRC-OPS-075_$(Get-Date -Format 'yyyyMMdd-HHmmss').txt"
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

if (-not (Get-Command Get-DfsrReplicationGroup -ErrorAction SilentlyContinue)) {
    $detail = 'Get-DfsrReplicationGroup is not available. Install/import the DFSR PowerShell module (RSAT-Dfs-Replication) before running this script.'
    $results.Add([pscustomobject]@{ Timestamp = $ts; CheckName = 'DFSR-Prerequisite'; Target = $env:COMPUTERNAME; Result = 'Fail'; Detail = $detail })
    Write-Warning $detail
    Write-ReportLine "ERROR: $detail"
    $results
    exit 1
}

Write-ReportLine "MRC-OPS-075 -- File-server DFSR replication health check"
Write-ReportLine "Run timestamp : $ts"
Write-ReportLine "Run by        : $env:USERDOMAIN\$env:USERNAME on $env:COMPUTERNAME"
if ($GroupName) { Write-ReportLine "Groups          : $($GroupName -join ', ')" } else { Write-ReportLine "Groups          : (all replication groups)" }
Write-ReportLine "Staging free threshold: $StagingFreePctMin%"
Write-ReportLine "NOTE          : Authoritative-resolution and DFSR-repair decisions are MANUAL steps (card Section 5.1)."
Write-ReportLine ("=" * 78)
Write-ReportLine ""

try {
    $rgs = if ($GroupName) { Get-DfsrReplicationGroup -Name $GroupName -ErrorAction Stop } else { Get-DfsrReplicationGroup -ErrorAction Stop }
} catch {
    $overallExitCode = 1
    $results.Add([pscustomobject]@{ Timestamp = $ts; CheckName = 'RG-Query'; Target = 'DFSR'; Result = 'Fail'; Detail = "Could not enumerate replication groups: $($_.Exception.Message)" })
    Write-ReportLine "ERROR: $($_.Exception.Message)"
    $results
    exit 1
}

$unhealthyTotal = 0

foreach ($rg in $rgs) {
    Write-ReportLine "--- Replication group: $($rg.GroupName) ---"

    # Members
    $members = @()
    try {
        $members = @(Get-DfsrMembership -GroupName $rg.GroupName -ErrorAction Stop)
    } catch {
        $results.Add([pscustomobject]@{ Timestamp = $ts; CheckName = 'Membership'; Target = $rg.GroupName; Result = 'Warning'; Detail = "Could not read membership: $($_.Exception.Message)" })
        Write-ReportLine "  Membership read failed (Warning)"
    }

    foreach ($m in $members) {
        $memberName = $m.ComputerName
        $contentPath = $m.ContentPath

        # Replicated-folder state for this member
        try {
            $states = @(Get-DfsrReplicatedFolderState -GroupName $rg.GroupName -ComputerName $memberName -ErrorAction Stop)
            foreach ($st in $states) {
                $state = $st.State
                if ($state -ne 'Normal') {
                    $unhealthyTotal++
                    $overallExitCode = 1
                    $queueNote = if ($st.PSObject.Properties['ReplicationQueueLength']) { " (queue: $($st.ReplicationQueueLength))" } else { '' }
                    $results.Add([pscustomobject]@{ Timestamp = $ts; CheckName = 'Replication-State'; Target = "$($rg.GroupName)/$memberName"; Result = 'Fail'; Detail = "Replication state '$state'$queueNote on member $memberName -- replication stalled/backed up; investigate (connectivity, staging space, authoritative state)" })
                    Write-ReportLine "  ${memberName}: state '$state'$queueNote (Fail)"
                } elseif ($st.PSObject.Properties['ReplicationQueueLength'] -and $st.ReplicationQueueLength -gt 0) {
                    $overallExitCode = 1
                    $results.Add([pscustomobject]@{ Timestamp = $ts; CheckName = 'Replication-Queue'; Target = "$($rg.GroupName)/$memberName"; Result = 'Warning'; Detail = "Replication queue length $($st.ReplicationQueueLength) on $memberName -- replication is behind; watch for backlog growth" })
                    Write-ReportLine "  ${memberName}: queue $($st.ReplicationQueueLength) (Warning -- behind)"
                } else {
                    $results.Add([pscustomobject]@{ Timestamp = $ts; CheckName = 'Replication-State'; Target = "$($rg.GroupName)/$memberName"; Result = 'Pass'; Detail = "State Normal" })
                    Write-ReportLine "  ${memberName}: Normal (Pass)"
                }
            }
        } catch {
            $results.Add([pscustomobject]@{ Timestamp = $ts; CheckName = 'Replication-State'; Target = "$($rg.GroupName)/$memberName"; Result = 'Warning'; Detail = "Could not read replicated-folder state: $($_.Exception.Message)" })
            Write-ReportLine "  ${memberName}: state read failed (Warning)"
        }

        # Staging free space on the member's content-path volume
        if ($contentPath -and $contentPath -match '^([A-Za-z]):') {
            $drive = "$($Matches[1]):"
            try {
                $vol = Get-CimInstance -ClassName Win32_LogicalDisk -ComputerName $memberName -Filter "DeviceID='$drive'" -ErrorAction Stop
                if ($vol -and $vol.Size -gt 0) {
                    $freePct = [math]::Round(100 * $vol.FreeSpace / $vol.Size, 1)
                    if ($freePct -lt $StagingFreePctMin) {
                        $unhealthyTotal++
                        $overallExitCode = 1
                        $results.Add([pscustomobject]@{ Timestamp = $ts; CheckName = 'Staging-Space'; Target = "$($rg.GroupName)/$memberName"; Result = 'Fail'; Detail = "Staging/content volume $drive on $memberName is only $freePct% free (< $StagingFreePctMin%) -- DFSR stalls when staging space runs out; free space via change control before it becomes an outage" })
                        Write-ReportLine "  ${memberName} ${drive}: $freePct% free (Fail -- staging space low)"
                    } else {
                        $results.Add([pscustomobject]@{ Timestamp = $ts; CheckName = 'Staging-Space'; Target = "$($rg.GroupName)/$memberName"; Result = 'Pass'; Detail = "Volume $drive $freePct% free" })
                        Write-ReportLine "  ${memberName} ${drive}: $freePct% free (Pass)"
                    }
                }
            } catch {
                Write-ReportLine "  ${memberName}: could not read volume $drive free space ($($_.Exception.Message))"
            }
        }
    }

    # Recent DFSR error events (on the first member, as a symptom source)
    if ($members.Count -gt 0) {
        $firstMember = $members[0].ComputerName
        try {
            $errEvents = @(Get-WinEvent -FilterHashtable @{ LogName = 'DFS Replication'; Level = 2; StartTime = (Get-Date).AddDays(-30) } -ComputerName $firstMember -MaxEvents 20 -ErrorAction Stop)
            if ($errEvents.Count -gt 0) {
                $results.Add([pscustomobject]@{ Timestamp = $ts; CheckName = 'DFSR-ErrorEvents'; Target = $rg.GroupName; Result = 'Warning'; Detail = "$($errEvents.Count) DFS Replication Error-level event(s) in the last 30 days on $firstMember (top: $($errEvents[0].Id) $($errEvents[0].Message.Split("`n")[0])) -- correlate with the state findings above" })
                Write-ReportLine "  Error events (30d): $($errEvents.Count) on $firstMember (Warning)"
            } else {
                Write-ReportLine "  Error events (30d): none on $firstMember."
            }
        } catch {
            Write-ReportLine "  Error events: could not read ('DFS Replication' log may be named differently / inaccessible: $($_.Exception.Message))"
        }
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
Write-ReportLine "Totals: $passCount passed, $failCount failed/warning. Unhealthy members: $unhealthyTotal."

Write-Host "DFSR replication health check complete. $($rgs.Count) group(s) / $unhealthyTotal unhealthy member(s) / $failCount failed/warning. Report: $OutputPath"

$results
exit $overallExitCode