<#
.SYNOPSIS
    Checks PowerShell script-block/module logging and WinRM service state against a logging baseline.

.DESCRIPTION
    Automates MRC-OPS-063 -- PowerShell/WinRM logging and security configuration check (monthly
    task, execution-plan/mrc-cards/ops/MRC-OPS-063.md).

    Per host in -ComputerName, the script reads (remote registry + service/event-log queries):
      - HKLM\SOFTWARE\Policies\Microsoft\Windows\PowerShell\ScriptBlockLogging\EnableScriptBlockLogging
        (and the ModuleLogging equivalents under ...\PowerShell\ModuleLogging)
      - WinRM service state (Win32_Service)
      - 'Microsoft-Windows-PowerShell/Operational' log enabled state (Get-WinEvent -ListLog)

    If -LoggingBaselinePath is supplied (CSV with columns: ComputerName, ScriptBlockLogging,
    ModuleLogging, WinRMRequired -- values 0/1/0-or-1), each host is compared against its row:
      - value matches baseline          -> Pass
      - value does not match baseline   -> Fail (logging/control gap -- remediate via GPO/change
                                           control, e.g. enable script-block logging if the
                                           baseline requires it)
      - host absent from the baseline   -> Warning (not covered by the approved baseline)

    If -LoggingBaselinePath is omitted, the script runs in REPORT-ONLY mode (current values listed,
    not judged) -- acceptable for a first cycle, not for sign-off.

    NOT SCRIPTED (human review, per card Section 5.1): the WinRM listener/SSL-certificate and
    TrustedHosts review, and confirmation that PowerShell logging actually reaches the SIEM
    (forwarding is covered by MRC-OPS-081).

    This script is READ-ONLY. It never enables or disables logging or changes WinRM configuration.

.PARAMETER ComputerName
    One or more target servers. Defaults to the local computer. Remote checks use the remote
    registry (DCOM) and Get-WinEvent -ComputerName (DCOM/WinRM).

.PARAMETER LoggingBaselinePath
    Path to the approved logging-baseline CSV (COMPARE mode). Omit for REPORT-ONLY mode.

.PARAMETER OutputPath
    Path to write the combined report file. Defaults to
    .\reports\MRC-OPS-063_<yyyyMMdd-HHmmss>.txt (created if it does not exist).

.EXAMPLE
    .\MRC-OPS-063.ps1 -ComputerName (Get-Content .\server-list.txt) -LoggingBaselinePath .\logging-baseline.csv
    Fleet comparison against the approved PowerShell/WinRM logging baseline.

.NOTES
    MRC ID     : MRC-OPS-063 -- PowerShell/WinRM logging and security configuration check
    Card       : ../ops/MRC-OPS-063.md
    Frequency  : Monthly
    Baseline   : Windows Server fleet with Group Policy (per AGENTS.md rule 8)
    Requires   : Remote registry access (DCOM) and Get-WinEvent -ComputerName reachability to each
                 target. The baseline CSV is organization-specific and must be maintained through
                 change control.
    Exit codes : 0 = all hosts match their baseline rows. 1 = any mismatch, unreachable host, or
                 report-only mode (which is never a sign-off-quality pass).

    SAFETY DISCLAIMER: Provided as a starting point for the stated baseline environment. Not
    validated against a live production system in this repository. A human must review this
    script's logic (in particular, confirm the baseline reflects this organization's approved
    logging posture) and test it in a non-production environment before operational use, per the
    organization's own change-control process. This script never changes logging or WinRM settings.
#>

[CmdletBinding()]
param(
    [Parameter(Mandatory = $false)]
    [string[]] $ComputerName = @($env:COMPUTERNAME),

    [Parameter(Mandatory = $false)]
    [string] $LoggingBaselinePath,

    [Parameter(Mandatory = $false)]
    [string] $OutputPath = ".\reports\MRC-OPS-063_$(Get-Date -Format 'yyyyMMdd-HHmmss').txt"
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

$baseline = $null
$reportOnly = $false
if ($LoggingBaselinePath) {
    if (-not (Test-Path -LiteralPath $LoggingBaselinePath)) {
        $detail = "LoggingBaselinePath not found: $LoggingBaselinePath"
        $results.Add([pscustomobject]@{ Timestamp = $ts; CheckName = 'Baseline-Prerequisite'; Target = $LoggingBaselinePath; Result = 'Fail'; Detail = $detail })
        Write-Warning $detail
        Write-ReportLine "ERROR: $detail"
        $results
        exit 1
    }
    $baseline = @{}
    foreach ($row in (Import-Csv -LiteralPath $LoggingBaselinePath)) {
        if ($row.ComputerName) { $baseline[$row.ComputerName.Trim().ToLowerInvariant()] = $row }
    }
    Write-ReportLine "MRC-OPS-063 -- PowerShell/WinRM logging and security configuration check (COMPARE mode)"
    Write-ReportLine "Logging baseline: $LoggingBaselinePath ($($baseline.Count) host row(s))"
} else {
    $reportOnly = $true
    $overallExitCode = 1
    Write-ReportLine "MRC-OPS-063 -- PowerShell/WinRM logging and security configuration check (REPORT-ONLY mode)"
    Write-ReportLine "No -LoggingBaselinePath supplied: current values listed but not judged. Acceptable for a first cycle only; NOT for sign-off."
}
Write-ReportLine "Run timestamp : $ts"
Write-ReportLine "Run by        : $env:USERDOMAIN\$env:USERNAME on $env:COMPUTERNAME"
Write-ReportLine "NOTE          : WinRM listener/SSL-certificate/TrustedHosts review and SIEM arrival confirmation are MANUAL steps (card Section 5.1 / MRC-OPS-081)."
Write-ReportLine ("=" * 78)
Write-ReportLine ""

function Get-RemoteRegValue {
    param([string] $Target, [string] $RegPath, [string] $ValueName)
    try {
        $base = [Microsoft.Win32.RegistryKey]::OpenRemoteBaseKey([Microsoft.Win32.RegistryHive]::LocalMachine, $Target)
        $key = $base.OpenSubKey($RegPath)
        if (-not $key) { return $null }
        return $key.GetValue($ValueName)
    } catch {
        return "ERROR: $($_.Exception.Message)"
    }
}

foreach ($target in $ComputerName) {
    Write-ReportLine "--- Target: $target ---"

    $sbl = Get-RemoteRegValue -Target $target -RegPath 'SOFTWARE\Policies\Microsoft\Windows\PowerShell\ScriptBlockLogging' -ValueName 'EnableScriptBlockLogging'
    $ml  = Get-RemoteRegValue -Target $target -RegPath 'SOFTWARE\Policies\Microsoft\Windows\PowerShell\ModuleLogging' -ValueName 'EnableModuleLogging'
    $winrmSvc = $null
    $psLogEnabled = $null
    try {
        $svc = Get-CimInstance -ClassName Win32_Service -ComputerName $target -Filter "Name='WinRM'" -ErrorAction Stop
        $winrmSvc = $svc.State
    } catch {
        $winrmSvc = "ERROR: $($_.Exception.Message)"
    }
    try {
        $log = Get-WinEvent -ListLog 'Microsoft-Windows-PowerShell/Operational' -ComputerName $target -ErrorAction Stop
        $psLogEnabled = $log.IsEnabled
    } catch {
        $psLogEnabled = "ERROR: $($_.Exception.Message)"
    }

    Write-ReportLine "  ScriptBlockLogging=$sbl, ModuleLogging=$ml, WinRM service=$winrmSvc, PowerShell-Operational log enabled=$psLogEnabled"

    $baseRow = if ($baseline) { $baseline[$target.ToLowerInvariant()] } else { $null }

    if ($reportOnly) {
        $results.Add([pscustomobject]@{ Timestamp = $ts; CheckName = 'Logging-State'; Target = $target; Result = 'Warning'; Detail = "report-only mode -- ScriptBlockLogging=$sbl, ModuleLogging=$ml, WinRM=$winrmSvc, PS log enabled=$psLogEnabled" })
        continue
    }

    if (-not $baseRow) {
        $overallExitCode = 1
        $results.Add([pscustomobject]@{ Timestamp = $ts; CheckName = 'Baseline-Coverage'; Target = $target; Result = 'Warning'; Detail = 'Host not present in the approved logging baseline -- add it (or remove it from scope) through change control' })
        Write-ReportLine "  Host not in baseline (Warning)"
        continue
    }

    # Compare each control
    $checks = @(
        @{ Name = 'ScriptBlockLogging'; Actual = $sbl; Expected = $baseRow.ScriptBlockLogging },
        @{ Name = 'ModuleLogging'; Actual = $ml; Expected = $baseRow.ModuleLogging },
        @{ Name = 'WinRM'; Actual = $winrmSvc; Expected = if ($baseRow.WinRMRequired -eq '1') { 'Running' } else { 'Stopped' } }
    )
    foreach ($c in $checks) {
        $actualStr = "$($c.Actual)"
        $expectedStr = "$($c.Expected)"
        if ($actualStr -like 'ERROR:*') {
            $overallExitCode = 1
            $results.Add([pscustomobject]@{ Timestamp = $ts; CheckName = "Logging-$($c.Name)"; Target = $target; Result = 'Fail'; Detail = "Could not read $($c.Name): $($c.Actual)" })
            Write-ReportLine "  $($c.Name): unreadable ($($c.Actual)) (Fail)"
        } elseif ($actualStr -ne $expectedStr) {
            $overallExitCode = 1
            $results.Add([pscustomobject]@{ Timestamp = $ts; CheckName = "Logging-$($c.Name)"; Target = $target; Result = 'Fail'; Detail = "DEVIATION -- baseline expects '$expectedStr', found '$actualStr' -- remediate via GPO/change control (do not hand-edit); if logging is off, close the audit gap this cycle" })
            Write-ReportLine "  $($c.Name): DEVIATION expected='$expectedStr' actual='$actualStr' (Fail)"
        } else {
            $results.Add([pscustomobject]@{ Timestamp = $ts; CheckName = "Logging-$($c.Name)"; Target = $target; Result = 'Pass'; Detail = "$($c.Name) = $actualStr (matches baseline)" })
            Write-ReportLine "  $($c.Name) = $actualStr (Pass)"
        }
    }
}

Write-ReportLine ""
Write-ReportLine ("=" * 78)
Write-ReportLine "SUMMARY"
Write-ReportLine ("=" * 78)
$summaryLines = $results | Format-Table Timestamp, Target, CheckName, Result, Detail -AutoSize -Wrap | Out-String -Width 240
Write-ReportLine $summaryLines

$failCount = ($results | Where-Object { $_.Result -in @('Fail', 'Warning') }).Count
$passCount = ($results | Where-Object Result -eq 'Pass').Count
Write-ReportLine "Totals: $passCount passed, $failCount failed/warning."

Write-Host "PowerShell/WinRM logging check complete. $($ComputerName.Count) host(s) checked / $failCount failed/warning$(if ($reportOnly) { ' (REPORT-ONLY)' }). Report: $OutputPath"

$results
exit $overallExitCode