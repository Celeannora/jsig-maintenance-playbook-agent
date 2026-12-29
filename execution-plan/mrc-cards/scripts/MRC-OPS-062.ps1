<#
.SYNOPSIS
    Sweeps Credential Guard/VBS and LSASS-protection (RunAsPPL) state across the server fleet.

.DESCRIPTION
    Automates MRC-OPS-062 -- Credential-protection state sweep (Credential Guard/VBS/LSASS PPL)
    (quarterly task, execution-plan/mrc-cards/ops/MRC-OPS-062.md).

    Per host in -ComputerName, the script reads:
      - VBS/Credential Guard state via the Device Guard WMI namespace
        (root\Microsoft\Windows\DeviceGuard, Win32_DeviceGuard):
        VirtualizationBasedSecurityStatus (2 = running) and SecurityServicesRunning.
      - LSASS protection via the RunAsPPL registry value
        (HKLM\SYSTEM\CurrentControlSet\Control\Lsa), read through the remote registry.

    It classifies each host three ways against the approved intended-protection list
    (-IntendedProtectionListPath, a CSV with a 'ComputerName' column of hosts EXPECTED to have the
    protection):
      - intended + protection on      -> Pass
      - intended + protection off     -> Fail (protection expected but not active -- check firmware
                                         virtualization, GPO application, unsupported configuration)
      - not-intended + protection on  -> Warning (unexpected protection -- config drift or a stale
                                         exclusion record; investigate what changed)
      - not-intended + protection off -> Pass (with note)

    If -IntendedProtectionListPath is omitted, every host is reported in report-only mode
    (current state listed, no intended/unexpected judgment) -- acceptable for a first cycle, not
    for sign-off.

    This script is READ-ONLY. Enabling/disabling Credential Guard or VBS changes the host's
    virtualization security posture and belongs in change control with a rollback plan -- never
    inside this check.

.PARAMETER ComputerName
    One or more target servers. Defaults to the local computer. Uses WMI/CIM and the remote
    registry (DCOM/WinRM must be permitted).

.PARAMETER IntendedProtectionListPath
    Path to the approved intended-protection list CSV (column: ComputerName). Omit for report-only
    mode.

.PARAMETER OutputPath
    Path to write the combined report file. Defaults to
    .\reports\MRC-OPS-062_<yyyyMMdd-HHmmss>.txt (created if it does not exist).

.EXAMPLE
    .\MRC-OPS-062.ps1 -ComputerName (Get-Content .\server-list.txt) -IntendedProtectionListPath .\credential-guard-intended.csv
    Three-way classification sweep against the approved intended-protection list.

.NOTES
    MRC ID     : MRC-OPS-062 -- Credential-protection state sweep (Credential Guard/VBS/LSASS PPL)
    Card       : ../ops/MRC-OPS-062.md
    Frequency  : Quarterly
    Baseline   : Windows Server fleet, Server 2016+ (per AGENTS.md rule 8)
    Requires   : WMI/CIM reachability and remote-registry access (DCOM) to each target. The
                 intended-protection list is organization-specific and must be maintained through
                 change control.
    Exit codes : 0 = all hosts classify as Pass. 1 = any intended-but-off host, any query failure,
                 or report-only mode (which is never a sign-off-quality pass).

    SAFETY DISCLAIMER: Provided as a starting point for the stated baseline environment. Not
    validated against a live production system in this repository. A human must review this
    script's logic (in particular, confirm the intended-protection list is current and that
    deliberate exclusions -- e.g., legacy-compatibility hosts -- are recorded on it) and test it
    in a non-production environment before operational use, per the organization's own
    change-control process. This script never enables or disables any protection.
#>

[CmdletBinding()]
param(
    [Parameter(Mandatory = $false)]
    [string[]] $ComputerName = @($env:COMPUTERNAME),

    [Parameter(Mandatory = $false)]
    [string] $IntendedProtectionListPath,

    [Parameter(Mandatory = $false)]
    [string] $OutputPath = ".\reports\MRC-OPS-062_$(Get-Date -Format 'yyyyMMdd-HHmmss').txt"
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

$intended = $null
$reportOnly = $false
if ($IntendedProtectionListPath) {
    if (-not (Test-Path -LiteralPath $IntendedProtectionListPath)) {
        $detail = "IntendedProtectionListPath not found: $IntendedProtectionListPath"
        $results.Add([pscustomobject]@{ Timestamp = $ts; CheckName = 'List-Prerequisite'; Target = $IntendedProtectionListPath; Result = 'Fail'; Detail = $detail })
        Write-Warning $detail
        Write-ReportLine "ERROR: $detail"
        $results
        exit 1
    }
    $intended = @{}
    foreach ($row in (Import-Csv -LiteralPath $IntendedProtectionListPath)) {
        if ($row.ComputerName) { $intended[$row.ComputerName.Trim().ToLowerInvariant()] = $true }
    }
    Write-ReportLine "MRC-OPS-062 -- Credential-protection state sweep (three-way classification)"
    Write-ReportLine "Intended-protection list: $IntendedProtectionListPath ($($intended.Count) host(s))"
} else {
    $reportOnly = $true
    $overallExitCode = 1
    Write-ReportLine "MRC-OPS-062 -- Credential-protection state sweep (REPORT-ONLY mode)"
    Write-ReportLine "No -IntendedProtectionListPath supplied: current state is listed but not judged intended/unexpected. Acceptable for a first cycle only; NOT for sign-off."
}
Write-ReportLine "Run timestamp : $ts"
Write-ReportLine "Run by        : $env:USERDOMAIN\$env:USERNAME on $env:COMPUTERNAME"
Write-ReportLine ("=" * 78)
Write-ReportLine ""

$unintendedOn = 0

foreach ($target in $ComputerName) {
    $isIntended = if ($intended) { $intended.ContainsKey($target.ToLowerInvariant()) } else { $null }

    # --- VBS / Device Guard state ---
    $vbsStatus = $null
    $servicesRunning = @()
    try {
        $dg = Get-CimInstance -Namespace 'root\Microsoft\Windows\DeviceGuard' -ClassName Win32_DeviceGuard -ComputerName $target -ErrorAction Stop
        $vbsStatus = $dg.VirtualizationBasedSecurityStatus
        $servicesRunning = @($dg.SecurityServicesRunning)
    } catch {
        $results.Add([pscustomobject]@{ Timestamp = $ts; CheckName = 'VBS-State'; Target = $target; Result = 'Fail'; Detail = "Could not read Device Guard WMI state (unreachable or namespace missing): $($_.Exception.Message)" })
        Write-ReportLine "${target}: Device Guard WMI read FAILED -- $($_.Exception.Message) (Fail)"
    }

    $vbsOn = ($vbsStatus -eq 2)

    # --- RunAsPPL registry ---
    $runAsPpl = $null
    $runAsPplReadable = $false
    try {
        $base = [Microsoft.Win32.RegistryKey]::OpenRemoteBaseKey([Microsoft.Win32.RegistryHive]::LocalMachine, $target)
        $lsa = $base.OpenSubKey('SYSTEM\CurrentControlSet\Control\Lsa')
        if ($lsa) { $runAsPpl = $lsa.GetValue('RunAsPPL'); $runAsPplReadable = $true }
    } catch {
        $results.Add([pscustomobject]@{ Timestamp = $ts; CheckName = 'RunAsPPL'; Target = $target; Result = 'Warning'; Detail = "Could not read RunAsPPL via remote registry: $($_.Exception.Message)" })
        Write-ReportLine "${target}: RunAsPPL registry read failed (Warning)"
    }
    $pplOn = ($runAsPpl -eq 1)
    $protectionOn = ($vbsOn -or $pplOn)

    if ($null -eq $isIntended) {
        # Report-only mode
        $results.Add([pscustomobject]@{ Timestamp = $ts; CheckName = 'Protection-State'; Target = $target; Result = 'Warning'; Detail = "report-only mode -- VBS status=$vbsStatus, services=[$($servicesRunning -join ',')], RunAsPPL=$runAsPPL" })
        Write-ReportLine "${target}: VBS status=$vbsStatus, SecurityServicesRunning=[$($servicesRunning -join ',')], RunAsPPL=$runAsPPL (report-only)"
        continue
    }

    if ($isIntended -and -not $protectionOn) {
        $overallExitCode = 1
        $results.Add([pscustomobject]@{ Timestamp = $ts; CheckName = 'Intended-But-Off'; Target = $target; Result = 'Fail'; Detail = "Protection EXPECTED per approved list but NOT active (VBS status=$vbsStatus, RunAsPPL=$runAsPPL) -- check firmware virtualization support/enablement, GPO application, and unsupported-configuration exclusions; remediate via change control if it should be on" })
        Write-ReportLine "${target}: intended protection OFF (Fail -- expected active, found inactive)"
    }
    elseif ($isIntended -and $protectionOn) {
        $results.Add([pscustomobject]@{ Timestamp = $ts; CheckName = 'Intended-And-On'; Target = $target; Result = 'Pass'; Detail = "Protection expected per approved list and ACTIVE (VBS status=$vbsStatus, services=[$($servicesRunning -join ',')], RunAsPPL=$runAsPPL)" })
        Write-ReportLine "${target}: intended and ON (Pass)"
    }
    elseif (-not $isIntended -and $protectionOn) {
        $unintendedOn++
        $overallExitCode = 1
        $results.Add([pscustomobject]@{ Timestamp = $ts; CheckName = 'Unexpected-On'; Target = $target; Result = 'Warning'; Detail = "Protection NOT expected per approved list but ACTIVE (VBS status=$vbsStatus, RunAsPPL=$runAsPPL) -- config drift or a stale exclusion record; investigate what changed and update the list through change control if intentional" })
        Write-ReportLine "${target}: UNEXPECTED protection ON (Warning -- not on intended list)"
    }
    else {
        $results.Add([pscustomobject]@{ Timestamp = $ts; CheckName = 'NotIntended-Off'; Target = $target; Result = 'Pass'; Detail = "Protection not expected per approved list and not active (consistent)" })
        Write-ReportLine "${target}: not intended, not on (Pass -- consistent)"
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
Write-ReportLine "Totals: $passCount passed, $failCount failed/warning. Unexpected-protection-on hosts: $unintendedOn."

Write-Host "Credential-protection sweep complete. $($ComputerName.Count) host(s) checked / $failCount failed/warning / $unintendedOn unexpected-on. Report: $OutputPath"

$results
exit $overallExitCode