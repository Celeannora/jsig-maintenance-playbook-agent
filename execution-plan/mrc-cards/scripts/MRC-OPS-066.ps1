<#
.SYNOPSIS
    Collects fleet disk-capacity readings, compares against thresholds, and projects time-to-full.

.DESCRIPTION
    Automates MRC-OPS-066 -- Fleet disk-capacity trend/projection review (monthly task,
    execution-plan/mrc-cards/ops/MRC-OPS-066.md).

    Per host in -ComputerName, the script reads fixed (local) volumes via Win32_LogicalDisk
    (DriveType 3) and, for each:
      - computes free-space percentage
      - flags VolumeCritical if free% <= -CritFreePct, VolumeWarn if <= -WarnFreePct
      - appends the reading to a CSV history file (-HistoryPath, default
        .\reports\disk-capacity-history.csv)
      - reads the PRIOR reading for the same host+volume from the history, computes the GB/day
        change rate, and projects days until the volume hits -CritFreePct free% at that rate. If the
        projection lands within -ProjectDays, the volume is flagged VolumeProjectionWarn even if it
        is not critical today (the point of this card is trend, not just snapshot).

    Thresholds and projection window are organization parameters (--WarnFreePct, -CritFreePct,
    -ProjectDays); the defaults are NOT policy -- confirm them with the ISSO/capacity owner
    (AGENTS.md rule 1: no in-repo source documents a capacity threshold).

    This script is READ-ONLY. Freeing space, extending volumes, or moving data is a remediation
    action belonging to change control / the card's Procedure.

.PARAMETER ComputerName
    One or more target servers. Defaults to the local computer.

.PARAMETER WarnFreePct / CritFreePct
    Free-space percentage thresholds for warning/critical flags. Defaults: 15 / 8.

.PARAMETER ProjectDays
    Days-until-full horizon that triggers a projection warning. Default: 30.

.PARAMETER HistoryPath
    CSV history file appended each run (columns: Timestamp, ComputerName, Volume, FreeGB, TotalGB,
    FreePct). Default: .\reports\disk-capacity-history.csv.

.PARAMETER OutputPath
    Path to write the combined report file. Defaults to
    .\reports\MRC-OPS-066_<yyyyMMdd-HHmmss>.txt (created if it does not exist).

.EXAMPLE
    .\MRC-OPS-066.ps1 -ComputerName (Get-Content .\server-list.txt) -WarnFreePct 15 -CritFreePct 8 -ProjectDays 30
    Monthly fleet capacity sweep with trend projection.

.NOTES
    MRC ID     : MRC-OPS-066 -- Fleet disk-capacity trend/projection review
    Card       : ../ops/MRC-OPS-066.md
    Frequency  : Monthly
    Baseline   : Windows Server fleet (per AGENTS.md rule 8)
    Requires   : WMI/CIM reachability (DCOM/WinRM) to each target. The history CSV accumulates over
                 cycles; keep it (do not reset it every month) or the trend detection has nothing to
                 compare against.
    Exit codes : 0 = no critical/warn/projection flags. 1 = any flag, or query errors.

    SAFETY DISCLAIMER: Provided as a starting point for the stated baseline environment. Not
    validated against a live production system in this repository. A human must review this
    script's logic (in particular, confirm the thresholds and projection window match this
    organization's capacity-management policy) and test it in a non-production environment before
    operational use, per the organization's own change-control process. This script never frees
    space or modifies any volume.
#>

[CmdletBinding()]
param(
    [Parameter(Mandatory = $false)]
    [string[]] $ComputerName = @($env:COMPUTERNAME),

    [Parameter(Mandatory = $false)]
    [int] $WarnFreePct = 15,

    [Parameter(Mandatory = $false)]
    [int] $CritFreePct = 8,

    [Parameter(Mandatory = $false)]
    [int] $ProjectDays = 30,

    [Parameter(Mandatory = $false)]
    [string] $HistoryPath = ".\reports\disk-capacity-history.csv",

    [Parameter(Mandatory = $false)]
    [string] $OutputPath = ".\reports\MRC-OPS-066_$(Get-Date -Format 'yyyyMMdd-HHmmss').txt"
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

Write-ReportLine "MRC-OPS-066 -- Fleet disk-capacity trend/projection review"
Write-ReportLine "Run timestamp : $ts"
Write-ReportLine "Run by        : $env:USERDOMAIN\$env:USERNAME on $env:COMPUTERNAME"
Write-ReportLine "Thresholds    : warn <= $WarnFreePct% free, critical <= $CritFreePct% free, projection window $ProjectDays day(s)"
Write-ReportLine "History file  : $HistoryPath"
Write-ReportLine ("=" * 78)
Write-ReportLine ""

# --- Load history --------------------------------------------------------------
$history = @{}
if (Test-Path -LiteralPath $HistoryPath) {
    foreach ($row in (Import-Csv -LiteralPath $HistoryPath)) {
        $key = "$($row.ComputerName)|$($row.Volume)"
        if (-not $history.ContainsKey($key) -or [datetime]$row.Timestamp -gt [datetime]$history[$key].Timestamp) {
            $history[$key] = $row
        }
    }
}

$historyRows = New-Object System.Collections.Generic.List[object]

foreach ($target in $ComputerName) {
    Write-ReportLine "--- Target: $target ---"
    try {
        $vols = @(Get-CimInstance -ClassName Win32_LogicalDisk -ComputerName $target -Filter "DriveType=3" -ErrorAction Stop)
    } catch {
        $overallExitCode = 1
        $results.Add([pscustomobject]@{ Timestamp = $ts; CheckName = 'Disk-Query'; Target = $target; Result = 'Fail'; Detail = "Could not query logical disks: $($_.Exception.Message)" })
        Write-ReportLine "  Disk query FAILED: $($_.Exception.Message) (Fail)"
        continue
    }

    foreach ($v in $vols) {
        $vol = $v.DeviceID
        if ($v.Size -le 0) { continue }
        $freeGB = [math]::Round($v.FreeSpace / 1GB, 1)
        $totalGB = [math]::Round($v.Size / 1GB, 1)
        $freePct = [math]::Round(100 * $v.FreeSpace / $v.Size, 1)

        $historyRows.Add([pscustomobject]@{
            Timestamp = $ts; ComputerName = $target; Volume = $vol; FreeGB = $freeGB; TotalGB = $totalGB; FreePct = $freePct
        })

        # Trend / projection
        $key = "$target|$vol"
        $projectionNote = ''
        $projFail = $false
        if ($history.ContainsKey($key)) {
            $prev = $history[$key]
            $prevTime = [datetime]$prev.Timestamp
            $nowTime = Get-Date $ts
            $daysElapsed = ($nowTime - $prevTime).TotalDays
            $freeDeltaGB = $freeGB - [double]$prev.FreeGB
            if ($daysElapsed -gt 0) {
                $gbPerDay = -$freeDeltaGB / $daysElapsed   # positive = consuming
                if ($gbPerDay -gt 0) {
                    $freeUntilCritGB = $v.Size / 100 * $CritFreePct
                    $gbToCrit = $freeGB - $freeUntilCritGB
                    $daysToCrit = [math]::Round($gbToCrit / $gbPerDay, 1)
                    if ($daysToCrit -lt $ProjectDays) {
                        $projFail = $true
                        $projectionNote = " projected FULL in $daysToCrit day(s) at $([math]::Round($gbPerDay,2)) GB/day consumption"
                    }
                }
            }
        }

        if ($freePct -le $CritFreePct) {
            $overallExitCode = 1
            $results.Add([pscustomobject]@{ Timestamp = $ts; CheckName = 'VolumeCritical'; Target = "$target/$vol"; Result = 'Fail'; Detail = "Only $freePct% free ($freeGB GB of $totalGB GB) <= critical threshold $CritFreePct%$projectionNote -- act this cycle (extend/move/archive via change control)" })
            Write-ReportLine "  ${vol}: CRITICAL $freePct% free ($freeGB/$totalGB GB)$projectionNote (Fail)"
        } elseif ($freePct -le $WarnFreePct) {
            $overallExitCode = 1
            $results.Add([pscustomobject]@{ Timestamp = $ts; CheckName = 'VolumeWarn'; Target = "$target/$vol"; Result = 'Warning'; Detail = "Only $freePct% free ($freeGB GB of $totalGB GB) <= warn threshold $WarnFreePct%$projectionNote -- schedule capacity action" })
            Write-ReportLine "  ${vol}: WARN $freePct% free ($freeGB/$totalGB GB)$projectionNote (Warning)"
        } elseif ($projFail) {
            $overallExitCode = 1
            $results.Add([pscustomobject]@{ Timestamp = $ts; CheckName = 'VolumeProjectionWarn'; Target = "$target/$vol"; Result = 'Warning'; Detail = "$freePct% free now but trend projects crossing the critical threshold within $ProjectDays day(s)$projectionNote -- plan capacity now, before it becomes urgent" })
            Write-ReportLine "  ${vol}: PROJECTION WARN$projectionNote (Warning)"
        } else {
            $results.Add([pscustomobject]@{ Timestamp = $ts; CheckName = 'VolumeOK'; Target = "$target/$vol"; Result = 'Pass'; Detail = "$freePct% free ($freeGB/$totalGB GB)$projectionNote" })
            Write-ReportLine "  ${vol}: OK $freePct% free$projectionNote (Pass)"
        }
    }
}

# --- Append history -------------------------------------------------------------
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

Write-Host "Fleet disk-capacity review complete. $($ComputerName.Count) host(s) checked / $failCount failed/warning. Report: $OutputPath"

$results
exit $overallExitCode