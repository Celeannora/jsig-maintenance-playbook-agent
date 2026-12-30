<#
.SYNOPSIS
    Samples key performance counters, compares against a baseline, and tracks trend direction.

.DESCRIPTION
    Automates MRC-OPS-069 -- Performance baseline/trend review (PerfMon) (monthly task,
    execution-plan/mrc-cards/ops/MRC-OPS-069.md).

    Per host in -ComputerName, the script samples (via Get-Counter, -SampleInterval x -SampleCount):
      - Processor(_Total)\% Processor Time
      - Memory\Available MBytes
      - PhysicalDisk(_Total)\Avg. Disk sec/Transfer
      - Network Interface(_Total)\Bytes Total/sec  (note: counter path is localized on non-English
        Windows; if the path is not found, a Warning is recorded and the other counters still run)

    Each sampled value is compared against -BaselinePath (CSV with columns: ComputerName, Counter,
    Threshold, Direction -- Direction 'Above' means breach when value > Threshold, 'Below' means
    breach when value < Threshold). Breaches are Fails with the value and threshold.
    Every reading is appended to -HistoryPath (default .\reports\perf-history.csv); the script also
    compares the current sample to the most recent prior reading for the same host+counter and
    notes the direction of change (worsening/improving/stable) so the monthly trend story is visible.

    If -BaselinePath is omitted, the script runs in REPORT-ONLY mode (current values + history
    direction only, no threshold judgment) -- acceptable for a first cycle, not for sign-off.

    This script is READ-ONLY. It never changes any configuration; capacity/perf remediation
    (adding resources, tuning, moving workloads) belongs in change control.

.PARAMETER ComputerName
    One or more target servers. Defaults to the local computer.

.PARAMETER BaselinePath
    Path to the approved performance-baseline CSV (COMPARE mode). Omit for REPORT-ONLY mode.

.PARAMETER SampleInterval / SampleCount
    Get-Counter sampling. Defaults: 2 seconds x 5 samples (average taken).

.PARAMETER HistoryPath
    CSV history file appended each run. Default: .\reports\perf-history.csv. Keep it across cycles
    or trend detection has nothing to compare against.

.PARAMETER OutputPath
    Path to write the combined report file. Defaults to
    .\reports\MRC-OPS-069_<yyyyMMdd-HHmmss>.txt (created if it does not exist).

.EXAMPLE
    .\MRC-OPS-069.ps1 -ComputerName (Get-Content .\server-list.txt) -BaselinePath .\perf-baseline.csv
    Monthly performance review with baseline comparison and trend direction.

.NOTES
    MRC ID     : MRC-OPS-069 -- Performance baseline/trend review (PerfMon)
    Card       : ../ops/MRC-OPS-069.md
    Frequency  : Monthly
    Baseline   : Windows Server fleet (per AGENTS.md rule 8)
    Requires   : WMI/DCOM reachability for remote Get-Counter. Counter paths are English-locale;
                 adjust $counters (or localize) for non-English hosts.
    Exit codes : 0 = no baseline breaches. 1 = any breach, missing counter path, or query errors.

    SAFETY DISCLAIMER: Provided as a starting point for the stated baseline environment. Not
    validated against a live production system in this repository. A human must review this
    script's logic (in particular, confirm the baseline thresholds and counter list match this
    organization's performance-management policy) and test it in a non-production environment
    before operational use, per the organization's own change-control process. This script never
    changes any configuration.
#>

[CmdletBinding()]
param(
    [Parameter(Mandatory = $false)]
    [string[]] $ComputerName = @($env:COMPUTERNAME),

    [Parameter(Mandatory = $false)]
    [string] $BaselinePath,

    [Parameter(Mandatory = $false)]
    [int] $SampleInterval = 2,

    [Parameter(Mandatory = $false)]
    [int] $SampleCount = 5,

    [Parameter(Mandatory = $false)]
    [string] $HistoryPath = ".\reports\perf-history.csv",

    [Parameter(Mandatory = $false)]
    [string] $OutputPath = ".\reports\MRC-OPS-069_$(Get-Date -Format 'yyyyMMdd-HHmmss').txt"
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

$baseline = @{}
$reportOnly = $false
if ($BaselinePath) {
    if (-not (Test-Path -LiteralPath $BaselinePath)) {
        $detail = "BaselinePath not found: $BaselinePath"
        $results.Add([pscustomobject]@{ Timestamp = $ts; CheckName = 'Baseline-Prerequisite'; Target = $BaselinePath; Result = 'Fail'; Detail = $detail })
        Write-Warning $detail
        Write-ReportLine "ERROR: $detail"
        $results
        exit 1
    }
    foreach ($row in (Import-Csv -LiteralPath $BaselinePath)) {
        $key = "$($row.ComputerName)|$($row.Counter)"
        $baseline[$key] = $row
    }
    Write-ReportLine "MRC-OPS-069 -- Performance baseline/trend review (COMPARE mode)"
    Write-ReportLine "Baseline: $BaselinePath ($($baseline.Count) row(s))"
} else {
    $reportOnly = $true
    Write-ReportLine "MRC-OPS-069 -- Performance baseline/trend review (REPORT-ONLY mode -- no baseline supplied)"
    Write-ReportLine "Current values and history direction are listed but not judged. Acceptable for a first cycle only; NOT for sign-off."
}
Write-ReportLine "Run timestamp : $ts"
Write-ReportLine "Run by        : $env:USERDOMAIN\$env:USERNAME on $env:COMPUTERNAME"
Write-ReportLine ("=" * 78)
Write-ReportLine ""

# Load history for trend direction
$history = @{}
if (Test-Path -LiteralPath $HistoryPath) {
    foreach ($row in (Import-Csv -LiteralPath $HistoryPath)) {
        $key = "$($row.ComputerName)|$($row.Counter)"
        if (-not $history.ContainsKey($key) -or [datetime]$row.Timestamp -gt [datetime]$history[$key].Timestamp) {
            $history[$key] = $row
        }
    }
}
$historyRows = New-Object System.Collections.Generic.List[object]

$counters = @(
    '\Processor(_Total)\% Processor Time',
    '\Memory\Available MBytes',
    '\PhysicalDisk(_Total)\Avg. Disk sec/Transfer',
    '\Network Interface(_Total)\Bytes Total/sec'
)

foreach ($target in $ComputerName) {
    Write-ReportLine "--- Target: $target ---"
    foreach ($counter in $counters) {
        $key = "$target|$counter"
        try {
            $sample = Get-Counter -Counter $counter -ComputerName $target -SampleInterval $SampleInterval -MaxSamples $SampleCount -ErrorAction Stop
            $values = @($sample.CounterSamples | Where-Object { $_.Path -eq $counter } | ForEach-Object { $_.CookedValue })
            if ($values.Count -eq 0) {
                $results.Add([pscustomobject]@{ Timestamp = $ts; CheckName = "Perf-$counter"; Target = $target; Result = 'Warning'; Detail = 'Counter returned no samples (path may not exist / localized OS)' })
                Write-ReportLine "  ${counter}: no samples (Warning)"
                continue
            }
            $avg = [math]::Round(($values | Measure-Object -Average).Average, 2)
        } catch {
            $results.Add([pscustomobject]@{ Timestamp = $ts; CheckName = "Perf-$counter"; Target = $target; Result = 'Warning'; Detail = "Counter sample failed (path not found, or target unreachable): $($_.Exception.Message)" })
            Write-ReportLine "  ${counter}: sample failed (Warning)"
            continue
        }

        $historyRows.Add([pscustomobject]@{ Timestamp = $ts; ComputerName = $target; Counter = $counter; Value = $avg })

        # Trend direction vs last reading
        $trendNote = 'first reading (no prior data)'
        if ($history.ContainsKey($key)) {
            $prevVal = [double]$history[$key].Value
            if ($prevVal -ne 0) {
                $changePct = [math]::Round(100 * ($avg - $prevVal) / [math]::Abs($prevVal), 1)
                $trendNote = "$(if ($changePct -ge 0) { '+' } else { '' })$changePct% vs last cycle"
            }
        }

        # Baseline comparison
        if ($reportOnly) {
            $results.Add([pscustomobject]@{ Timestamp = $ts; CheckName = "Perf-$counter"; Target = $target; Result = 'Warning'; Detail = "report-only -- value=$avg, $trendNote" })
            Write-ReportLine "  ${counter}: $avg ($trendNote) (report-only)"
        } elseif ($baseline.ContainsKey($key)) {
            $row = $baseline[$key]
            $threshold = [double]$row.Threshold
            $direction = $row.Direction
            $breach = ($direction -eq 'Below' -and $avg -lt $threshold) -or ($direction -ne 'Below' -and $avg -gt $threshold)
            if ($breach) {
                $overallExitCode = 1
                $results.Add([pscustomobject]@{ Timestamp = $ts; CheckName = "Perf-$counter"; Target = $target; Result = 'Fail'; Detail = "BREACH -- value=$avg $direction threshold $threshold ($trendNote); investigate load/capacity; remediation via change control" })
                Write-ReportLine "  ${counter}: BREACH value=$avg vs $direction $threshold ($trendNote) (Fail)"
            } else {
                $results.Add([pscustomobject]@{ Timestamp = $ts; CheckName = "Perf-$counter"; Target = $target; Result = 'Pass'; Detail = "value=$avg within baseline ($direction $threshold) ($trendNote)" })
                Write-ReportLine "  ${counter}: $avg OK ($trendNote) (Pass)"
            }
        } else {
            $results.Add([pscustomobject]@{ Timestamp = $ts; CheckName = "Perf-$counter"; Target = $target; Result = 'Warning'; Detail = "No baseline row for this host+counter -- add it through change control or confirm scope; value=$avg ($trendNote)" })
            Write-ReportLine "  ${counter}: no baseline row, value=$avg ($trendNote) (Warning)"
        }
    }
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
Write-ReportLine "Totals: $passCount passed, $failCount failed/warning."

Write-Host "Performance baseline/trend review complete. $($ComputerName.Count) host(s) / $failCount failed/warning$(if ($reportOnly) { ' (REPORT-ONLY)' }). Report: $OutputPath"

$results
exit $overallExitCode