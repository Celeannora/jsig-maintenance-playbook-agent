<#
.SYNOPSIS
    Checks Exchange Database Availability Group (DAG) replication health and failover readiness.

.DESCRIPTION
    Automates MRC-OPS-014 -- Database Availability Group (DAG) health and failover readiness check
    (daily task, execution-plan/mrc-cards/ops/MRC-OPS-014.md).

    Must be run from an Exchange Management Shell session. For every DAG in the organization (or the
    one specified via -DagName), the script runs Test-ReplicationHealth against every member server,
    which exercises the cluster service, replay service, Active Manager, tasks RPC listener, TCP
    listener, DAG membership, cluster network, quorum, and per-database replication/availability
    checks in a single built-in Exchange cmdlet. Any result other than "Passed" is flagged Fail. It
    also cross-checks Get-MailboxDatabaseCopyStatus for a redundant, healthy copy of every database.

    This script is READ-ONLY. It never triggers a database copy switchover, evicts a DAG member, or
    changes quorum configuration -- Test-ReplicationHealth itself is a read-only diagnostic cmdlet.

    OPS-085 FOLD-IN (database-copy state & queue trend): beyond replication health and redundancy,
    this script now also reviews per-copy content-index state, snapshots each copy's CopyQueueLength
    into a history file and flags queue growth/lag versus the prior cycle, and (optionally) surfaces
    database-copy reseed events from the Exchange replication event log. Reseed-event detection is
    parameterized (-ReseedEventLog / -ReseedEventIds) because the exact reseed event IDs are
    organization/version-specific -- the script never guesses them (AGENTS.md rule 1).

.PARAMETER DagName
    Name of a specific Database Availability Group to check. If omitted, checks every DAG in the
    organization.

.PARAMETER OutputPath
    Path to write the combined report file. Defaults to
    .\reports\MRC-OPS-014_<yyyyMMdd-HHmmss>.txt (created if it does not exist).

.PARAMETER HistoryPath
    CSV history file used by the OPS-085 fold-in copy-queue-length trend check (appended each run).
    Default: .\reports\MRC-OPS-014-copyqueue-history.csv. Keep it across cycles or the trend check
    has nothing to compare against.

.PARAMETER CopyQueueWarnThreshold
    CopyQueueLength value above which a database copy is flagged as replication lag. Default: 1000.
    ODP judgment -- confirm with the Exchange administrator.

.PARAMETER ReseedEventLog
    Event log name to scan for database-copy reseed events (OPS-085 fold-in). Default:
    'MSExchangeRepl'.

.PARAMETER ReseedEventIds
    Array of reseed event IDs to look for in -ReseedEventLog. Default: empty (detection skipped with
    a note). Supply the organization's actual reseed event IDs to enable this check; the script does
    not guess them.

.PARAMETER ReseedLookbackDays
    How far back to scan -ReseedEventLog for reseed events. Default: 2.

.EXAMPLE
    .\MRC-OPS-014.ps1
    Checks replication health and failover readiness for every DAG in the organization.

.EXAMPLE
    .\MRC-OPS-014.ps1 -DagName DAG01
    Checks a single named DAG.

.NOTES
    MRC ID     : MRC-OPS-014 -- Database Availability Group (DAG) health and failover readiness check
    Card       : ../ops/MRC-OPS-014.md
    Frequency  : Daily
    Baseline   : Exchange Server DAG (per AGENTS.md rule 8)
    Requires   : Must be run in (or via a remote session to) Exchange Management Shell.
    Exit codes : 0 = Test-ReplicationHealth passes every check on every DAG member, every database
                 copy is in a healthy, redundant state, content indexes are healthy, and no copy
                 queue exceeds its threshold. 1 = any check fails/warns (including the OPS-085
                 fold-in content-index/queue checks), or the DAG(s) could not be queried.

    SAFETY DISCLAIMER: Provided as a starting point for the stated baseline environment. Not
    validated against a live production system in this repository. A human must review this script's
    logic and test it in a non-production environment before operational use, per the organization's
    own change-control process. This script never triggers a failover or modifies DAG configuration.
#>

[CmdletBinding()]
param(
    [Parameter(Mandatory = $false)]
    [string] $DagName,

    [Parameter(Mandatory = $false)]
    [string] $OutputPath = ".\reports\MRC-OPS-014_$(Get-Date -Format 'yyyyMMdd-HHmmss').txt",

    [Parameter(Mandatory = $false)]
    [string] $HistoryPath = ".\reports\MRC-OPS-014-copyqueue-history.csv",

    [Parameter(Mandatory = $false)]
    [int] $CopyQueueWarnThreshold = 1000,

    [Parameter(Mandatory = $false)]
    [string] $ReseedEventLog = 'MSExchangeRepl',

    [Parameter(Mandatory = $false)]
    [int[]] $ReseedEventIds = @(),

    [Parameter(Mandatory = $false)]
    [int] $ReseedLookbackDays = 2
)

$ErrorActionPreference = 'Stop'
$results = New-Object System.Collections.Generic.List[object]
$overallExitCode = 0

function Write-ReportLine {
    param([string] $Line)
    Add-Content -LiteralPath $OutputPath -Value $Line -Encoding UTF8
}

if (-not (Get-Command Get-DatabaseAvailabilityGroup -ErrorAction SilentlyContinue)) {
    $detail = 'Get-DatabaseAvailabilityGroup is not available. Run this script from an Exchange Management Shell session (or a session with the Exchange management tools/remote PowerShell session loaded).'
    $outDir = Split-Path -Path $OutputPath -Parent
    if ($outDir -and -not (Test-Path -LiteralPath $outDir)) { New-Item -ItemType Directory -Path $outDir -Force | Out-Null }
    New-Item -ItemType File -Path $OutputPath -Force | Out-Null
    $results.Add([pscustomobject]@{ Timestamp = (Get-Date -Format 'yyyy-MM-dd HH:mm:ss zzz'); CheckName = 'Exchange-Prerequisite'; Target = $env:COMPUTERNAME; Result = 'Fail'; Detail = $detail })
    Write-Warning $detail
    Write-ReportLine "ERROR: $detail"
    $results
    exit 1
}

$outDir = Split-Path -Path $OutputPath -Parent
if ($outDir -and -not (Test-Path -LiteralPath $outDir)) {
    New-Item -ItemType Directory -Path $outDir -Force | Out-Null
}
New-Item -ItemType File -Path $OutputPath -Force | Out-Null

$ts = Get-Date -Format 'yyyy-MM-dd HH:mm:ss zzz'

Write-ReportLine "MRC-OPS-014 -- Database Availability Group (DAG) health and failover readiness check"
Write-ReportLine "Run timestamp : $ts"
Write-ReportLine "Run by        : $env:USERDOMAIN\$env:USERNAME on $env:COMPUTERNAME"
Write-ReportLine ("=" * 78)
Write-ReportLine ""

try {
    if ($DagName) {
        $dags = @(Get-DatabaseAvailabilityGroup -Identity $DagName -ErrorAction Stop)
    } else {
        $dags = Get-DatabaseAvailabilityGroup -ErrorAction Stop
    }
} catch {
    $results.Add([pscustomobject]@{
        Timestamp = $ts; CheckName = 'DAG-Discovery'; Target = '(organization)'
        Result = 'Fail'; Detail = "Could not enumerate DAGs: $($_.Exception.Message)"
    })
    Write-ReportLine "ERROR: could not enumerate DAGs: $($_.Exception.Message)"
    $results | Format-Table | Out-String | Write-Host
    exit 1
}

foreach ($dag in $dags) {
    Write-ReportLine "--- DAG: $($dag.Name) ---"
    foreach ($member in $dag.Servers) {
        try {
            $repHealth = Test-ReplicationHealth -Identity $member -ErrorAction Stop
            foreach ($check in $repHealth) {
                $checkResult = if ($check.Result -eq 'Passed') { 'Pass' } else { 'Fail' }
                if ($checkResult -eq 'Fail') { $overallExitCode = 1 }
                $results.Add([pscustomobject]@{
                    Timestamp = $ts; CheckName = "ReplHealth-$($check.Check)"; Target = $member
                    Result = $checkResult; Detail = "Result=$($check.Result); $($check.Error)"
                })
                Write-ReportLine "$member / $($check.Check): $($check.Result) ($checkResult)"
            }
        } catch {
            $results.Add([pscustomobject]@{
                Timestamp = $ts; CheckName = 'ReplHealth'; Target = $member
                Result = 'Fail'; Detail = "Could not run Test-ReplicationHealth: $($_.Exception.Message)"
            })
            $overallExitCode = 1
            Write-ReportLine "ERROR: could not run Test-ReplicationHealth against $member`: $($_.Exception.Message)"
        }
    }
    Write-ReportLine ""
}

# --- Redundancy cross-check: every database should have at least 2 healthy copies in a DAG ---
try {
    $copyGroups = Get-MailboxDatabaseCopyStatus -Identity * -ErrorAction Stop | Group-Object DatabaseName
    foreach ($group in $copyGroups) {
        $healthyCount = ($group.Group | Where-Object { $_.Status -in @('Mounted', 'Healthy') }).Count
        $redundancyResult = if ($healthyCount -ge 2) { 'Pass' } elseif ($healthyCount -eq 1) { 'Warning' } else { 'Fail' }
        if ($redundancyResult -ne 'Pass' -and $overallExitCode -eq 0) { $overallExitCode = 1 }
        $results.Add([pscustomobject]@{
            Timestamp = $ts; CheckName = 'DB-Redundancy'; Target = $group.Name
            Result = $redundancyResult; Detail = "$healthyCount of $($group.Count) copies healthy"
        })
        Write-ReportLine "$($group.Name) redundancy: $healthyCount of $($group.Count) copies healthy ($redundancyResult)"
    }
} catch {
    $results.Add([pscustomobject]@{
        Timestamp = $ts; CheckName = 'DB-Redundancy'; Target = '(organization)'
        Result = 'Warning'; Detail = "Could not query database copy status for redundancy check: $($_.Exception.Message)"
    })
    if ($overallExitCode -eq 0) { $overallExitCode = 1 }
    Write-ReportLine "WARNING: could not query database copy status for redundancy check: $($_.Exception.Message)"
}

# --- OPS-085 fold-in: database-copy state, content-index state, and copy-queue-length trend ---
try {
    $copyStatus = @(Get-MailboxDatabaseCopyStatus -Identity * -ErrorAction Stop)

    # Content-index state per copy
    foreach ($copy in $copyStatus) {
        $ciState = $copy.ContentIndexState
        if ($ciState -and $ciState -ne 'Healthy') {
            if ($overallExitCode -eq 0) { $overallExitCode = 1 }
            $results.Add([pscustomobject]@{
                Timestamp = $ts; CheckName = 'DB-ContentIndex'; Target = "$($copy.DatabaseName)/$($copy.Name)"
                Result = 'Warning'; Detail = "Content index state '$ciState' (not Healthy) -- search/indexing for this copy is degraded; investigate the content index"
            })
            Write-ReportLine "$($copy.DatabaseName)/$($copy.Name) content index: $ciState (Warning)"
        }
    }

    # Copy-queue-length snapshot + trend vs prior cycle (history file)
    $history = @{}
    if (Test-Path -LiteralPath $HistoryPath) {
        foreach ($row in (Import-Csv -LiteralPath $HistoryPath)) {
            $key = "$($row.Database)/$($row.Server)"
            if (-not $history.ContainsKey($key) -or [datetime]$row.Timestamp -gt [datetime]$history[$key].Timestamp) {
                $history[$key] = $row
            }
        }
    }
    $historyRows = New-Object System.Collections.Generic.List[object]
    foreach ($copy in $copyStatus) {
        $cql = $copy.CopyQueueLength
        if ($null -eq $cql) { continue }
        $key = "$($copy.Database)/$($copy.Name)"
        $historyRows.Add([pscustomobject]@{
            Timestamp = $ts; Database = $copy.DatabaseName; Server = $copy.Name; CopyQueueLength = $cql
        })
        $lagResult = if ($cql -gt $CopyQueueWarnThreshold) { 'Warning' } else { $null }
        $trendNote = ''
        if ($history.ContainsKey($key)) {
            $prevCql = [int]$history[$key].CopyQueueLength
            $delta = $cql - $prevCql
            if ($delta -gt 0) { $trendNote = " (queue GREW by $delta vs prior cycle: $prevCql -> $cql)" }
            elseif ($delta -lt 0) { $trendNote = " (queue draining: $prevCql -> $cql)" }
            else { $trendNote = " (queue stable at $cql)" }
        } else {
            $trendNote = ' (first recorded reading for this copy)'
        }
        if ($lagResult) {
            if ($overallExitCode -eq 0) { $overallExitCode = 1 }
            $results.Add([pscustomobject]@{
                Timestamp = $ts; CheckName = 'DB-CopyQueue'; Target = $key
                Result = $lagResult; Detail = "CopyQueueLength $cql exceeds threshold $CopyQueueWarnThreshold$trendNote -- replication lag; check network/log generation on this copy"
            })
            Write-ReportLine "$key copy queue: $cql > $CopyQueueWarnThreshold$trendNote (Warning)"
        } elseif ($trendNote -like '*GREW*') {
            $results.Add([pscustomobject]@{
                Timestamp = $ts; CheckName = 'DB-CopyQueue'; Target = $key
                Result = 'Warning'; Detail = "CopyQueueLength growing$trendNote (now $cql, below threshold) -- watch for backlog growth next cycle"
            })
            Write-ReportLine "$key copy queue growing$trendNote (Warning)"
        }
    }
    $histDir = Split-Path -Path $HistoryPath -Parent
    if ($histDir -and -not (Test-Path -LiteralPath $histDir)) { New-Item -ItemType Directory -Path $histDir -Force | Out-Null }
    $historyRows | Export-Csv -LiteralPath $HistoryPath -Append -NoTypeInformation
    Write-ReportLine "Appended $($historyRows.Count) copy-queue reading(s) to $HistoryPath."
} catch {
    $results.Add([pscustomobject]@{
        Timestamp = $ts; CheckName = 'DB-CopyState'; Target = '(organization)'
        Result = 'Warning'; Detail = "Could not query database copy state/queue for OPS-085 fold-in: $($_.Exception.Message)"
    })
    if ($overallExitCode -eq 0) { $overallExitCode = 1 }
    Write-ReportLine "WARNING: could not query database copy state/queue: $($_.Exception.Message)"
}

# --- OPS-085 fold-in: database-copy reseed events (parameterized; never guessed) ---
if ($ReseedEventIds.Count -gt 0) {
    try {
        $reseedEvents = @(Get-WinEvent -FilterHashtable @{ LogName = $ReseedEventLog; Id = $ReseedEventIds; StartTime = (Get-Date).AddDays(-$ReseedLookbackDays) } -MaxEvents 100 -ErrorAction Stop)
        if ($reseedEvents.Count -gt 0) {
            foreach ($ev in $reseedEvents) {
                $results.Add([pscustomobject]@{
                    Timestamp = $ts; CheckName = 'DB-Reseed'; Target = $ev.MachineName
                    Result = 'Warning'; Detail = "Database-copy reseed event (ID $($ev.Id)) at $($ev.TimeCreated): $($ev.Message.Split("`n")[0]) -- a reseed often signals log-truncation/disk problems (see MRC-OPS-017); confirm cause"
                })
                Write-ReportLine "Reseed event ID $($ev.Id) at $($ev.TimeCreated) on $($ev.MachineName) (Warning)"
            }
        } else {
            Write-ReportLine "No database-copy reseed events in the last $ReseedLookbackDays day(s)."
        }
    } catch {
        $results.Add([pscustomobject]@{
            Timestamp = $ts; CheckName = 'DB-Reseed'; Target = $ReseedEventLog
            Result = 'Warning'; Detail = "Could not read reseed events from '$ReseedEventLog': $($_.Exception.Message)"
        })
        Write-ReportLine "WARNING: could not read reseed events: $($_.Exception.Message)"
    }
} else {
    Write-ReportLine "NOTE: reseed-event detection skipped -- supply -ReseedEventIds (the organization's actual reseed event IDs) to enable it; the script does not guess event IDs."
}

Write-ReportLine ""
Write-ReportLine ("=" * 78)
Write-ReportLine "SUMMARY"
Write-ReportLine ("=" * 78)
$summaryLines = $results | Format-Table Timestamp, Target, CheckName, Result, Detail -AutoSize -Wrap | Out-String -Width 240
Write-ReportLine $summaryLines

$failCount = ($results | Where-Object Result -eq 'Fail').Count
$warnCount = ($results | Where-Object Result -eq 'Warning').Count
$passCount = ($results | Where-Object Result -eq 'Pass').Count
Write-ReportLine "Totals: $passCount passed, $failCount failed, $warnCount warning(s)."

Write-Host "DAG health/failover readiness check (incl. OPS-085 copy-state/queue fold-in) complete. $passCount passed / $failCount failed / $warnCount warning(s). Report: $OutputPath"

$results
exit $overallExitCode
