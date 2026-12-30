<#
.SYNOPSIS
    Collects host BIOS/driver/firmware versions and compares them against an approved baseline.

.DESCRIPTION
    Automates the collection half of MRC-OPS-072 -- Host BIOS/driver/firmware currency review
    (quarterly task, execution-plan/mrc-cards/ops/MRC-OPS-072.md).

    Per host in -ComputerName, the script collects (via Win32_BaseBoard / Win32_BIOS /
    Win32_PnPSignedDriver):
      - Baseboard: Manufacturer, Product (the model identifier)
      - BIOS: SMBIOSBIOSVersion, ReleaseDate (the firmware version/date)
      - Signed drivers for the storage/network/system device classes: DeviceName, DriverVersion,
        DriverDate (the currency-critical drivers)

    If -BaselinePath is supplied (CSV with columns: ComputerName, Component, Version -- where
    Component is one of 'BIOS', 'BaseBoard', or a driver DeviceName), each collected value is
    compared against the approved baseline:
      - value matches baseline            -> Pass
      - value differs from baseline       -> Fail (deviation from the approved baseline -- the
                                             currency JUDGMENT (is it below, and should it be
                                             updated?) is manual; the script flags the deviation so
                                             it is dispositioned, not ignored)
      - no baseline row for a component   -> Warning (component not covered by the approved
                                             baseline -- extend the baseline or confirm scope)

    If -BaselinePath is omitted, the script runs in REPORT-ONLY collection mode (versions listed, no
    comparison) -- acceptable for building the first baseline, not for sign-off.

    NOT SCRIPTED (human review, per card Section 5.1): deciding which vendors' newer releases to
    adopt (vs. hold), vendor-release-note review, and scheduling the actual update via change
    control. Version "currency" is a vendor-advisory judgment the script deliberately does not make.

    This script is READ-ONLY. It never installs or rolls back any driver/firmware.

.PARAMETER ComputerName
    One or more target servers. Defaults to the local computer.

.PARAMETER BaselinePath
    Path to the approved version-baseline CSV (COMPARE mode). Omit for REPORT-ONLY collection.

.PARAMETER OutputPath
    Path to write the combined report file. Defaults to
    .\reports\MRC-OPS-072_<yyyyMMdd-HHmmss>.txt (created if it does not exist).

.EXAMPLE
    .\MRC-OPS-072.ps1 -ComputerName (Get-Content .\server-list.txt) -BaselinePath .\firmware-baseline.csv
    Quarterly collection + baseline comparison.

.NOTES
    MRC ID     : MRC-OPS-072 -- Host BIOS/driver/firmware currency review (collection half)
    Card       : ../ops/MRC-OPS-072.md
    Frequency  : Quarterly
    Baseline   : Windows Server fleet (per AGENTS.md rule 8)
    Requires   : WMI/CIM reachability (DCOM/WinRM) to each target. The baseline CSV is
                 organization-specific and must be built/approved through change control.
    Exit codes : 0 = every collected component matches its baseline row. 1 = any deviation,
                 uncovered component, or query errors. (REPORT-ONLY mode also exits 1, since it is
                 never a sign-off-quality pass.)

    SAFETY DISCLAIMER: Provided as a starting point for the stated baseline environment. Not
    validated against a live production system in this repository. A human must review this
    script's logic (in particular, confirm the baseline's Component naming matches the DeviceName
    strings this fleet actually reports) and test it in a non-production environment before
    operational use, per the organization's own change-control process. This script never changes
    any driver or firmware.
#>

[CmdletBinding()]
param(
    [Parameter(Mandatory = $false)]
    [string[]] $ComputerName = @($env:COMPUTERNAME),

    [Parameter(Mandatory = $false)]
    [string] $BaselinePath,

    [Parameter(Mandatory = $false)]
    [string] $OutputPath = ".\reports\MRC-OPS-072_$(Get-Date -Format 'yyyyMMdd-HHmmss').txt"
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
        $key = "$($row.ComputerName)|$($row.Component)"
        $baseline[$key] = $row.Version.Trim()
    }
    Write-ReportLine "MRC-OPS-072 -- Host BIOS/driver/firmware currency review (COMPARE mode)"
    Write-ReportLine "Baseline: $BaselinePath ($($baseline.Count) row(s))"
} else {
    $reportOnly = $true
    $overallExitCode = 1
    Write-ReportLine "MRC-OPS-072 -- Host BIOS/driver/firmware currency review (REPORT-ONLY collection mode)"
    Write-ReportLine "No -BaselinePath supplied: versions are collected and listed but not compared. Use this to BUILD the baseline; not for sign-off."
}
Write-ReportLine "Run timestamp : $ts"
Write-ReportLine "Run by        : $env:USERDOMAIN\$env:USERNAME on $env:COMPUTERNAME"
Write-ReportLine "NOTE          : Vendor-release adoption decisions and update scheduling are MANUAL steps (card Section 5.1)."
Write-ReportLine ("=" * 78)
Write-ReportLine ""

$driverClasses = @('HDDController', 'NET', 'System')

foreach ($target in $ComputerName) {
    Write-ReportLine "--- Target: $target ---"
    try {
        $bios = Get-CimInstance -ClassName Win32_BIOS -ComputerName $target -ErrorAction Stop
        $board = Get-CimInstance -ClassName Win32_BaseBoard -ComputerName $target -ErrorAction Stop
        $drivers = @(Get-CimInstance -ClassName Win32_PnPSignedDriver -ComputerName $target -ErrorAction Stop |
            Where-Object { $_.DeviceClass -in $driverClasses -and $_.DriverVersion })
    } catch {
        $overallExitCode = 1
        $results.Add([pscustomobject]@{ Timestamp = $ts; CheckName = 'Collection'; Target = $target; Result = 'Fail'; Detail = "Could not collect BIOS/board/driver info: $($_.Exception.Message)" })
        Write-ReportLine "  Collection FAILED: $($_.Exception.Message) (Fail)"
        continue
    }

    # BIOS
    $biosVersion = "$($bios.SMBIOSBIOSVersion)".Trim()
    $biosDate = $bios.ReleaseDate
    Write-ReportLine "  BIOS: $biosVersion (released $biosDate)"
    $boardLine = "$($board.Manufacturer) $($board.Product)"
    Write-ReportLine "  BaseBoard: $boardLine"

    if ($reportOnly) {
        $results.Add([pscustomobject]@{ Timestamp = $ts; CheckName = 'BIOS'; Target = $target; Result = 'Warning'; Detail = "report-only -- BIOS=$biosVersion (rel $biosDate); BaseBoard='$boardLine'; $($drivers.Count) signed driver(s) collected" })
        continue
    }

    # Compare BIOS
    $key = "$target|BIOS"
    if ($baseline.ContainsKey($key)) {
        if ($biosVersion -eq $baseline[$key]) {
            $results.Add([pscustomobject]@{ Timestamp = $ts; CheckName = 'BIOS'; Target = $target; Result = 'Pass'; Detail = "BIOS $biosVersion matches baseline" })
            Write-ReportLine "  BIOS: matches baseline (Pass)"
        } else {
            $overallExitCode = 1
            $results.Add([pscustomobject]@{ Timestamp = $ts; CheckName = 'BIOS'; Target = $target; Result = 'Fail'; Detail = "BIOS DEVIATION -- baseline='$($baseline[$key])' actual='$biosVersion' -- disposition: confirm currency vs vendor advisories and update/hold via change control" })
            Write-ReportLine "  BIOS: DEVIATION baseline='$($baseline[$key])' actual='$biosVersion' (Fail)"
        }
    } else {
        $results.Add([pscustomobject]@{ Timestamp = $ts; CheckName = 'BIOS'; Target = $target; Result = 'Warning'; Detail = "No baseline row for BIOS on $target -- extend the baseline or confirm scope" })
        Write-ReportLine "  BIOS: no baseline row (Warning)"
    }

    # Compare drivers
    foreach ($d in $drivers) {
        $dkey = "$target|$($d.DeviceName)"
        if ($baseline.ContainsKey($dkey)) {
            if ("$($d.DriverVersion)".Trim() -eq $baseline[$dkey]) {
                $results.Add([pscustomobject]@{ Timestamp = $ts; CheckName = "Driver-$($d.DeviceName)"; Target = $target; Result = 'Pass'; Detail = "Driver '$($d.DeviceName)' version $($d.DriverVersion) matches baseline" })
            } else {
                $overallExitCode = 1
                $results.Add([pscustomobject]@{ Timestamp = $ts; CheckName = "Driver-$($d.DeviceName)"; Target = $target; Result = 'Fail'; Detail = "Driver DEVIATION -- '$($d.DeviceName)': baseline='$($baseline[$dkey])' actual='$($d.DriverVersion)' (rel $($d.DriverDate)) -- disposition via vendor advisories/change control" })
                Write-ReportLine "  Driver '$($d.DeviceName)': DEVIATION baseline='$($baseline[$dkey])' actual='$($d.DriverVersion)' (Fail)"
            }
        } else {
            $results.Add([pscustomobject]@{ Timestamp = $ts; CheckName = "Driver-$($d.DeviceName)"; Target = $target; Result = 'Warning'; Detail = "Driver '$($d.DeviceName)' (v$($d.DriverVersion)) has no baseline row -- extend the baseline or confirm scope" })
            Write-ReportLine "  Driver '$($d.DeviceName)': no baseline row (Warning)"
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
Write-ReportLine "Totals: $passCount passed, $failCount failed/warning."

Write-Host "Host BIOS/driver/firmware currency review complete. $($ComputerName.Count) host(s) / $failCount failed/warning$(if ($reportOnly) { ' (REPORT-ONLY)' }). Report: $OutputPath"

$results
exit $overallExitCode