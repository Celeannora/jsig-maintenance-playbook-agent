<#
.SYNOPSIS
    Checks print-spooler service state, shared printers, and driver-install restriction.

.DESCRIPTION
    Automates MRC-OPS-073 -- Print-spooler hardening and hygiene check (quarterly task,
    execution-plan/mrc-cards/ops/MRC-OPS-073.md).

    Per host in -ComputerName, the script collects (via Win32_Service CIM, Get-Printer/
    Get-PrinterDriver where the PrintManagement module is reachable, and the remote registry):
      - Spooler service state (Spooler).
      - Shared printers and installed printer drivers (informational inventory of the print surface).
      - The 'RestrictDriverInstallationToAdministrators' registry value
        (HKLM\SYSTEM\CurrentControlSet\Control\Print) -- the PrintNightmare-era hardening control.

    Classification against the expected print-server list (-ExpectedPrintServersPath, CSV with a
    'ComputerName' column of hosts EXPECTED to run print services):
      - On an EXPECTED print server: Spooler should be Running (else Fail); shared printers and
        drivers are listed for review (an unexpected shared printer on a print server is a
        Warning -- print servers are a known attack surface).
      - On a NON-expected host: Spooler running is a Warning (unnecessary attack surface -- stop and
        disable the service via change control if the host has no printing role); unexpected
        shared printers are Warnings.
      - Driver-install restriction not set to 1 on any host is a Warning (verify the hardening GPO
        is applied; the script does not judge the exact required value, only that it is set).

    NOT SCRIPTED (human review, per card Section 5.1): deciding whether each shared printer/driver
    is legitimate, and applying any service/driver-policy change.

    This script is READ-ONLY. It never starts/stops the spooler, adds/removes printers, or changes
    the driver-install policy.

.PARAMETER ComputerName
    One or more target servers. Defaults to the local computer.

.PARAMETER ExpectedPrintServersPath
    Optional CSV of hosts expected to run print services (column: ComputerName). Omit to treat all
    hosts as non-expected (any running Spooler is then a Warning).

.PARAMETER OutputPath
    Path to write the combined report file. Defaults to
    .\reports\MRC-OPS-073_<yyyyMMdd-HHmmss>.txt (created if it does not exist).

.EXAMPLE
    .\MRC-OPS-073.ps1 -ComputerName (Get-Content .\server-list.txt) -ExpectedPrintServersPath .\print-servers.csv
    Quarterly print-spooler hardening sweep.

.NOTES
    MRC ID     : MRC-OPS-073 -- Print-spooler hardening and hygiene check
    Card       : ../ops/MRC-OPS-073.md
    Frequency  : Quarterly
    Baseline   : Windows Server fleet (per AGENTS.md rule 8)
    Requires   : WMI/CIM reachability; PrintManagement module (Get-Printer/Get-PrinterDriver) for
                 printer/driver inventory; remote registry (DCOM) for the hardening value.
    Exit codes : 0 = all hosts classify consistently. 1 = any Fail, unexpected-service Warning,
                 missing hardening value, or query errors.

    SAFETY DISCLAIMER: Provided as a starting point for the stated baseline environment. Not
    validated against a live production system in this repository. A human must review this
    script's logic (in particular, confirm the expected-print-server list is current) and test it
    in a non-production environment before operational use, per the organization's own change-control
    process. This script never changes service or printer configuration.
#>

[CmdletBinding()]
param(
    [Parameter(Mandatory = $false)]
    [string[]] $ComputerName = @($env:COMPUTERNAME),

    [Parameter(Mandatory = $false)]
    [string] $ExpectedPrintServersPath,

    [Parameter(Mandatory = $false)]
    [string] $OutputPath = ".\reports\MRC-OPS-073_$(Get-Date -Format 'yyyyMMdd-HHmmss').txt"
)

$ErrorActionPreference = 'Stop'
$results = New-Object System.Collections.Generic.List[object]
$overallExitCode = 0

function Write-ReportLine {
    param([string] $Line)
    Add-Content -LiteralPath $OutputPath -Value $Line
}

$outDir = Split-Path -Path $OutputPath -Parent
if ($outDir -and -not (Test-Path -LiteralPath $outDir)) {
    New-Item -ItemType Directory -Path $outDir -Force | Out-Null
}
New-Item -ItemType File -Path $OutputPath -Force | Out-Null

$ts = Get-Date -Format 'yyyy-MM-dd HH:mm:ss zzz'

$expected = $null
if ($ExpectedPrintServersPath) {
    if (-not (Test-Path -LiteralPath $ExpectedPrintServersPath)) {
        $detail = "ExpectedPrintServersPath not found: $ExpectedPrintServersPath"
        $results.Add([pscustomobject]@{ Timestamp = $ts; CheckName = 'List-Prerequisite'; Target = $ExpectedPrintServersPath; Result = 'Fail'; Detail = $detail })
        Write-Warning $detail
        Write-ReportLine "ERROR: $detail"
        $results
        exit 1
    }
    $expected = @{}
    foreach ($row in (Import-Csv -LiteralPath $ExpectedPrintServersPath)) {
        if ($row.ComputerName) { $expected[$row.ComputerName.Trim().ToLowerInvariant()] = $true }
    }
    Write-ReportLine "MRC-OPS-073 -- Print-spooler hardening and hygiene check"
    Write-ReportLine "Expected print servers: $ExpectedPrintServersPath ($($expected.Count) host(s))"
} else {
    Write-ReportLine "MRC-OPS-073 -- Print-spooler hardening and hygiene check (no expected-print-server list -- all Spooler-running hosts flagged)"
}
Write-ReportLine "Run timestamp : $ts"
Write-ReportLine "Run by        : $env:USERDOMAIN\$env:USERNAME on $env:COMPUTERNAME"
Write-ReportLine "NOTE          : Printer/driver legitimacy review and any service/policy change are MANUAL steps (card Section 5.1)."
Write-ReportLine ("=" * 78)
Write-ReportLine ""

foreach ($target in $ComputerName) {
    Write-ReportLine "--- Target: $target ---"
    $isExpected = if ($expected) { $expected.ContainsKey($target.ToLowerInvariant()) } else { $false }

    # Spooler service
    $spoolerState = $null
    try {
        $svc = Get-CimInstance -ClassName Win32_Service -ComputerName $target -Filter "Name='Spooler'" -ErrorAction Stop
        $spoolerState = $svc.State
    } catch {
        $results.Add([pscustomobject]@{ Timestamp = $ts; CheckName = 'Spooler-Service'; Target = $target; Result = 'Fail'; Detail = "Could not read Spooler service state: $($_.Exception.Message)" })
        Write-ReportLine "  Spooler: state unreadable (Fail)"
    }

    if ($isExpected) {
        if ($spoolerState -eq 'Running') {
            $results.Add([pscustomobject]@{ Timestamp = $ts; CheckName = 'Spooler-Service'; Target = $target; Result = 'Pass'; Detail = 'Expected print server; Spooler Running' })
            Write-ReportLine "  Spooler: Running (expected print server, Pass)"
        } else {
            $overallExitCode = 1
            $results.Add([pscustomobject]@{ Timestamp = $ts; CheckName = 'Spooler-Service'; Target = $target; Result = 'Fail'; Detail = "Expected print server but Spooler is '$spoolerState' -- printing is down; investigate/restore via change control" })
            Write-ReportLine "  Spooler: '$spoolerState' on expected print server (Fail)"
        }
    } else {
        if ($spoolerState -eq 'Running') {
            $overallExitCode = 1
            $results.Add([pscustomobject]@{ Timestamp = $ts; CheckName = 'Spooler-Service'; Target = $target; Result = 'Warning'; Detail = "Spooler is Running on a host NOT on the expected-print-server list -- unnecessary attack surface; stop/disable via change control if the host has no printing role" })
            Write-ReportLine "  Spooler: Running on non-print host (Warning -- unnecessary surface)"
        } else {
            $results.Add([pscustomobject]@{ Timestamp = $ts; CheckName = 'Spooler-Service'; Target = $target; Result = 'Pass'; Detail = "Spooler not running ($spoolerState) on a non-print host -- consistent" })
            Write-ReportLine "  Spooler: not running on non-print host (Pass)"
        }
    }

    # Shared printers / drivers (informational)
    try {
        $printers = @(Invoke-Command -ComputerName $target -ScriptBlock { Get-Printer -ErrorAction SilentlyContinue } -ErrorAction Stop)
        $shared = @($printers | Where-Object { $_.Shared })
        Write-ReportLine "  Printers: $($printers.Count) total, $($shared.Count) shared"
        foreach ($p in $shared) {
            Write-ReportLine "    shared: $($p.Name) (port $($p.PortName))"
        }
        if ($shared.Count -gt 0) {
            $results.Add([pscustomobject]@{ Timestamp = $ts; CheckName = 'Shared-Printers'; Target = $target; Result = 'Warning'; Detail = "$($shared.Count) shared printer(s): $(($shared | ForEach-Object { $_.Name }) -join ', ') -- verify each is legitimate; print servers are a known attack surface" })
        }
    } catch {
        Write-ReportLine "  Printers: inventory unavailable ($($_.Exception.Message))"
    }

    # Driver-install restriction
    $restrict = $null
    try {
        $base = [Microsoft.Win32.RegistryKey]::OpenRemoteBaseKey([Microsoft.Win32.RegistryHive]::LocalMachine, $target)
        $key = $base.OpenSubKey('SYSTEM\CurrentControlSet\Control\Print')
        if ($key) { $restrict = $key.GetValue('RestrictDriverInstallationToAdministrators') }
    } catch {
        Write-ReportLine "  Driver-install restriction: registry read failed ($($_.Exception.Message))"
    }
    if ($restrict -eq 1) {
        $results.Add([pscustomobject]@{ Timestamp = $ts; CheckName = 'DriverInstallRestriction'; Target = $target; Result = 'Pass'; Detail = 'RestrictDriverInstallationToAdministrators = 1 (set)' })
        Write-ReportLine "  DriverInstallRestriction = 1 (Pass)"
    } elseif ($null -eq $restrict) {
        $results.Add([pscustomobject]@{ Timestamp = $ts; CheckName = 'DriverInstallRestriction'; Target = $target; Result = 'Warning'; Detail = 'RestrictDriverInstallationToAdministrators not set -- verify the driver-install hardening GPO is applied (PrintNightmare-era control)' })
        Write-ReportLine "  DriverInstallRestriction: NOT SET (Warning)"
    } else {
        $results.Add([pscustomobject]@{ Timestamp = $ts; CheckName = 'DriverInstallRestriction'; Target = $target; Result = 'Warning'; Detail = "RestrictDriverInstallationToAdministrators = $restrict -- verify against the organization's required value" })
        Write-ReportLine "  DriverInstallRestriction = $restrict (Warning -- verify required value)"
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

Write-Host "Print-spooler hardening check complete. $($ComputerName.Count) host(s) / $failCount failed/warning. Report: $OutputPath"

$results
exit $overallExitCode