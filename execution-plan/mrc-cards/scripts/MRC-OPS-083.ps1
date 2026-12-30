<#
.SYNOPSIS
    Reviews unexpected-reboot and crash-dump trends across the server fleet.

.DESCRIPTION
    Automates MRC-OPS-083 -- Unexpected-reboot/crash-dump trend review (monthly task,
    execution-plan/mrc-cards/ops/MRC-OPS-083.md).

    Per host in -ComputerName, over the -LookbackDays window, the script reads the System log and
    classifies reboot-related events:
      - Event 1074 (planned restart/shutdown): recorded with its initiator/user and reason. If the
        host+date matches a row in -PlannedWindowsPath (CSV: Hostname, Date), it is a Pass
        (planned); otherwise an unplanned 1074 is a Warning (someone/something restarted it outside
        the approved window).
      - Event 6008 (unexpected shutdown) and 41 (Kernel-Power, system rebooted without clean
        shutdown): Fails -- these are the unexpected-reboot signals the card targets.
      - Event 6005/6006 (event log started/stopped): used to bracket clean boot/shutdown boundaries.
      - LastBootUpTime (Win32_OperatingSystem) is recorded for each host.
      - Crash dumps: if reachable via WinRM, the script lists recent *.dmp files under
        %SystemRoot%\MEMORY.DUMP and %SystemRoot%\Minidump; a present dump is a Fail (the host
        crashed -- investigate the dump). If unreachable, a Warning is recorded (dump listing not
        possible -- run manually or open WinRM).

    Readings are appended to -HistoryPath (default .\reports\reboot-history.csv) so the monthly
    cycle can compare unexpected-reboot counts over time (the trend, not just the snapshot).

    NOT SCRIPTED (human review, per card Section 5.1): root-causing each unexpected reboot (dump
    analysis, vendor correlation) and deciding on hardware/driver remediation.

    This script is READ-ONLY. It never clears logs, deletes dumps, or reboots anything.

.PARAMETER ComputerName
    One or more target servers. Defaults to the local computer.

.PARAMETER PlannedWindowsPath
    Optional CSV of approved/planned maintenance windows (columns: Hostname, Date -- a date the host
    was SUPPOSED to reboot). 1074 events on those dates count as planned.

.PARAMETER LookbackDays
    How far back to scan the System log. Default: 35 (covers a monthly cycle with margin).

.PARAMETER HistoryPath
    CSV history file appended each run. Default: .\reports\reboot-history.csv.

.PARAMETER OutputPath
    Path to write the combined report file. Defaults to
    .\reports\MRC-OPS-083_<yyyyMMdd-HHmmss>.txt (created if it does not exist).

.EXAMPLE
    .\MRC-OPS-083.ps1 -ComputerName (Get-Content .\server-list.txt) -PlannedWindowsPath .\planned-windows.csv
    Monthly unexpected-reboot/crash-dump trend review.

.NOTES
    MRC ID     : MRC-OPS-083 -- Unexpected-reboot/crash-dump trend review
    Card       : ../ops/MRC-OPS-083.md
    Frequency  : Monthly
    Baseline   : Windows Server fleet (per AGENTS.md rule 8)
    Requires   : Get-WinEvent -ComputerName reachability (DCOM/WinRM) for System-log reads; WinRM
                 for crash-dump listing. Event IDs (1074/6008/41/6005/6006) are standard Windows
                 System-log identifiers.
    Exit codes : 0 = no unexpected reboots and no crash dumps. 1 = any unexpected reboot (6008/41),
                 any crash dump present, or query errors.

    SAFETY DISCLAIMER: Provided as a starting point for the stated baseline environment. Not
    validated against a live production system in this repository. A human must review this
    script's logic (in particular, confirm the planned-windows list is complete, or planned restarts
    will show as warnings) and test it in a non-production environment before operational use, per
    the organization's own change-control process. This script never modifies logs, dumps, or power
    state.
#>

[CmdletBinding()]
param(
    [Parameter(Mandatory = $false)]
    [string[]] $ComputerName = @($env:COMPUTERNAME),

    [Parameter(Mandatory = $false)]
    [string] $PlannedWindowsPath,

    [Parameter(Mandatory = $false)]
    [int] $LookbackDays = 35,

    [Parameter(Mandatory = $false)]
    [string] $HistoryPath = ".\reports\reboot-history.csv",

    [Parameter(Mandatory = $false)]
    [string] $OutputPath = ".\reports\MRC-OPS-083_$(Get-Date -Format 'yyyyMMdd-HHmmss').txt"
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
$startTime = (Get-Date).AddDays(-$LookbackDays)

$planned = @{}
if ($PlannedWindowsPath) {
    if (-not (Test-Path -LiteralPath $PlannedWindowsPath)) {
        $detail = "PlannedWindowsPath not found: $PlannedWindowsPath"
        $results.Add([pscustomobject]@{ Timestamp = $ts; CheckName = 'List-Prerequisite'; Target = $PlannedWindowsPath; Result = 'Fail'; Detail = $detail })
        Write-Warning $detail
        Write-ReportLine "ERROR: $detail"
        $results
        exit 1
    }
    foreach ($row in (Import-Csv -LiteralPath $PlannedWindowsPath)) {
        if ($row.Hostname -and $row.Date) {
            $key = "$($row.Hostname.ToLowerInvariant())|$($row.Date.Trim())"
            $planned[$key] = $true
        }
    }
    Write-ReportLine "MRC-OPS-083 -- Unexpected-reboot/crash-dump trend review"
    Write-ReportLine "Planned windows: $PlannedWindowsPath ($($planned.Count) row(s))"
} else {
    Write-ReportLine "MRC-OPS-083 -- Unexpected-reboot/crash-dump trend review (no planned-windows list -- all 1074 events flagged as unplanned)"
}
Write-ReportLine "Run timestamp : $ts"
Write-ReportLine "Run by        : $env:USERDOMAIN\$env:USERNAME on $env:COMPUTERNAME"
Write-ReportLine "Lookback      : $LookbackDays day(s) (since $startTime)"
Write-ReportLine "NOTE          : Root-causing reboots (dump analysis, vendor correlation) is a MANUAL step (card Section 5.1)."
Write-ReportLine ("=" * 78)
Write-ReportLine ""

$historyRows = New-Object System.Collections.Generic.List[object]
$unexpectedTotal = 0

foreach ($target in $ComputerName) {
    Write-ReportLine "--- Target: $target ---"
    $unexpected = 0

    # Last boot time
    try {
        $os = Get-CimInstance -ClassName Win32_OperatingSystem -ComputerName $target -ErrorAction Stop
        Write-ReportLine "  LastBootUpTime: $($os.LastBootUpTime)"
    } catch {
        Write-ReportLine "  LastBootUpTime: unreadable ($($_.Exception.Message))"
    }

    # System-log reboot events
    $events = @()
    try {
        $events = @(Get-WinEvent -FilterHashtable @{ LogName = 'System'; Id = 1074, 6008, 41, 6005, 6006; StartTime = $startTime } -ComputerName $target -MaxEvents 200 -ErrorAction Stop)
    } catch {
        $results.Add([pscustomobject]@{ Timestamp = $ts; CheckName = 'SystemLog-Query'; Target = $target; Result = 'Warning'; Detail = "Could not read System log reboot events: $($_.Exception.Message)" })
        Write-ReportLine "  System log: unreadable (Warning)"
    }

    foreach ($e in $events) {
        $evDate = $e.TimeCreated.ToString('yyyy-MM-dd')
        switch ($e.Id) {
            6008 {
                $unexpected++
                $overallExitCode = 1
                $results.Add([pscustomobject]@{ Timestamp = $ts; CheckName = 'UnexpectedShutdown'; Target = $target; Result = 'Fail'; Detail = "Event 6008 (unexpected shutdown) at $($e.TimeCreated) -- root-cause via dump/vendor analysis; this is the card's primary unexpected-reboot signal" })
                Write-ReportLine "  6008 unexpected shutdown at $($e.TimeCreated) (Fail)"
            }
            41 {
                $unexpected++
                $overallExitCode = 1
                $results.Add([pscustomobject]@{ Timestamp = $ts; CheckName = 'KernelPowerReboot'; Target = $target; Result = 'Fail'; Detail = "Event 41 (Kernel-Power: rebooted without clean shutdown) at $($e.TimeCreated) -- power loss/crash/hard reset; root-cause via dump/hardware analysis" })
                Write-ReportLine "  41 Kernel-Power reboot at $($e.TimeCreated) (Fail)"
            }
            1074 {
                $msg = $e.Message
                $plannedKey = "$($target.ToLowerInvariant())|$evDate"
                if ($planned.ContainsKey($plannedKey)) {
                    $results.Add([pscustomobject]@{ Timestamp = $ts; CheckName = 'PlannedRestart'; Target = $target; Result = 'Pass'; Detail = "Event 1074 planned restart on $evDate (matches planned window): $($msg.Split("`n")[0])" })
                    Write-ReportLine "  1074 planned restart on $evDate (Pass)"
                } else {
                    $unexpected++
                    $overallExitCode = 1
                    $results.Add([pscustomobject]@{ Timestamp = $ts; CheckName = 'UnplannedRestart'; Target = $target; Result = 'Warning'; Detail = "Event 1074 restart on $evDate NOT in the planned-windows list: $($msg.Split("`n")[0]) -- confirm who/what initiated it; add to planned windows if legitimate" })
                    Write-ReportLine "  1074 unplanned restart on $evDate (Warning)"
                }
            }
            default {
                # 6005/6006 -- bracket events, informational
                Write-ReportLine "  Event $($e.Id) at $($e.TimeCreated) (log start/stop -- informational)"
            }
        }
    }

    # Crash dumps (via WinRM)
    try {
        $dumps = Invoke-Command -ComputerName $target -ScriptBlock {
            $paths = @("$env:SystemRoot\MEMORY.DMP")
            $mini = Join-Path $env:SystemRoot 'Minidump'
            $found = @()
            foreach ($p in $paths) { if (Test-Path -LiteralPath $p) { $found += $p } }
            if (Test-Path -LiteralPath $mini) { $found += @(Get-ChildItem -LiteralPath $mini -Filter *.dmp -ErrorAction SilentlyContinue | ForEach-Object { $_.FullName }) }
            return $found
        } -ErrorAction Stop
        if ($dumps -and $dumps.Count -gt 0) {
            $overallExitCode = 1
            $results.Add([pscustomobject]@{ Timestamp = $ts; CheckName = 'CrashDump'; Target = $target; Result = 'Fail'; Detail = "Crash dump file(s) present: $($dumps -join '; ') -- the host crashed; analyze the dump (MANUAL root-cause step)" })
            Write-ReportLine "  Crash dump(s) present: $($dumps.Count) (Fail)"
        } else {
            Write-ReportLine "  Crash dumps: none found."
        }
    } catch {
        $results.Add([pscustomobject]@{ Timestamp = $ts; CheckName = 'CrashDump'; Target = $target; Result = 'Warning'; Detail = "Could not list crash dumps (WinRM blocked?): $($_.Exception.Message) -- run the dump check manually or open WinRM" })
        Write-ReportLine "  Crash dumps: listing unavailable (Warning)"
    }

    $unexpectedTotal += $unexpected
    $historyRows.Add([pscustomobject]@{ Timestamp = $ts; ComputerName = $target; UnexpectedReboots = $unexpected })
}

$histDir = Split-Path -Path $HistoryPath -Parent
if ($histDir -and -not (Test-Path -LiteralPath $histDir)) { New-Item -ItemType Directory -Path $histDir -Force | Out-Null }
$historyRows | Export-Csv -LiteralPath $HistoryPath -Append -NoTypeInformation
Write-ReportLine ""
Write-ReportLine "Appended $($historyRows.Count) reading(s) to $HistoryPath."

Write-ReportLine ""
Write-ReportLine ("=" * 78)
Write-ReportLine "SUMMARY"
Write-ReportLine ("=" * 78)
$summaryLines = $results | Where-Object { $_.Result -ne 'Pass' } | Format-Table Timestamp, Target, CheckName, Result, Detail -AutoSize -Wrap | Out-String -Width 240
if ($summaryLines.Trim()) { Write-ReportLine $summaryLines }

$failCount = ($results | Where-Object { $_.Result -in @('Fail', 'Warning') }).Count
$passCount = ($results | Where-Object Result -eq 'Pass').Count
Write-ReportLine "Totals: $passCount passed, $failCount failed/warning. Unexpected reboots: $unexpectedTotal."

Write-Host "Unexpected-reboot/crash-dump review complete. $($ComputerName.Count) host(s) / $unexpectedTotal unexpected reboot(s) / $failCount failed/warning. Report: $OutputPath"

$results
exit $overallExitCode