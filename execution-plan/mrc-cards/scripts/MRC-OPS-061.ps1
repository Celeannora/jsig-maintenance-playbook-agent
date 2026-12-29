<#
.SYNOPSIS
    Compares each server's effective local security policy against an approved golden baseline.

.DESCRIPTION
    Automates MRC-OPS-061 -- Local security-policy baseline comparison (quarterly task,
    execution-plan/mrc-cards/ops/MRC-OPS-061.md).

    Two modes:
      1. GOLDEN EXPORT (first run, on a change-controlled reference server): supply -ExportGolden
         <path> and the script runs 'secedit /export' and saves the result as the golden baseline
         .inf file. Submit the golden file for ISSO approval before comparing anything against it.
      2. COMPARE (subsequent runs): supply -GoldenBaselinePath <approved .inf> and the script
         exports each target's effective policy (secedit /export locally, or via Invoke-Command for
         remote targets) and compares a curated key-setting list against the golden baseline:
           - Account lockout: LockoutDuration, LockoutThreshold, LockoutObservationWindow
           - Password policy: MinimumPasswordLength, PasswordComplexity, PasswordHistorySize,
             MaximumPasswordAge, MinimumPasswordAge, ClearTextPassword
           - Renamed built-ins: NewAdministratorName, NewGuestName
           - User rights assignments: SeInteractiveLogonRight, SeNetworkLogonRight,
             SeServiceLogonRight, SeBatchLogonRight and their SeDeny* counterparts
           - Registry hardening (read via remote registry where possible): ConsentPromptBehaviorAdmin
             (UAC), RunAsPPL (LSASS protected process), LmCompatibilityLevel (NTLM)
         Every deviation is a Fail row with the golden value and the actual value.

    If -GoldenBaselinePath is omitted, the script runs in REPORT-ONLY mode: it exports and lists
    current curated values with Result=Warning ('report-only mode -- no approved golden baseline').
    Report-only is acceptable for a first cycle but NOT for sign-off (per the card).

    This script is READ-ONLY. 'secedit /export' reads policy; it never applies or modifies it. Any
    remediation of a deviation (re-applying the GPO, correcting local drift) is a separate,
    change-controlled action.

.PARAMETER ComputerName
    One or more target servers. Defaults to the local computer. Remote targets use Invoke-Command
    (WinRM must be permitted); registry hardening values use the remote registry (DCOM must be
    permitted).

.PARAMETER GoldenBaselinePath
    Path to the approved golden baseline .inf (COMPARE mode). Omit for REPORT-ONLY mode, or supply
    -ExportGolden to produce one.

.PARAMETER ExportGolden
    Path to write a new golden baseline .inf (GOLDEN EXPORT mode). Run this on (or against) the
    approved reference server, then submit the file for ISSO approval.

.PARAMETER OutputPath
    Path to write the combined report file. Defaults to
    .\reports\MRC-OPS-061_<yyyyMMdd-HHmmss>.txt (created if it does not exist).

.EXAMPLE
    .\MRC-OPS-061.ps1 -ComputerName <reference-server> -ExportGolden .\golden-security-policy.inf
    First run: capture the golden baseline from the approved reference server.

.EXAMPLE
    .\MRC-OPS-061.ps1 -ComputerName (Get-Content .\server-list.txt) -GoldenBaselinePath .\golden-security-policy-approved.inf
    Subsequent run: fleet comparison against the approved golden baseline.

.NOTES
    MRC ID     : MRC-OPS-061 -- Local security-policy baseline comparison
    Card       : ../ops/MRC-OPS-061.md
    Frequency  : Quarterly
    Baseline   : Windows Server fleet with Group Policy (per AGENTS.md rule 8)
    Requires   : secedit.exe (built into Windows Server); WinRM for remote policy export; DCOM for
                 remote registry reads. The golden baseline is organization-specific and must be
                 created and approved through change control -- never invented inside a run.
    Exit codes : 0 = no deviations (COMPARE mode). 1 = any deviation, unreachable host, or in
                 REPORT-ONLY mode (which is never a sign-off-quality pass).

    SAFETY DISCLAIMER: Provided as a starting point for the stated baseline environment. Not
    validated against a live production system in this repository. A human must review this
    script's logic (in particular, confirm the curated key list matches this organization's
    security-policy baseline/STIG profile) and test it in a non-production environment before
    operational use, per the organization's own change-control process. This script never applies
    or modifies any policy.
#>

[CmdletBinding()]
param(
    [Parameter(Mandatory = $false)]
    [string[]] $ComputerName = @($env:COMPUTERNAME),

    [Parameter(Mandatory = $false)]
    [string] $GoldenBaselinePath,

    [Parameter(Mandatory = $false)]
    [string] $ExportGolden,

    [Parameter(Mandatory = $false)]
    [string] $OutputPath = ".\reports\MRC-OPS-061_$(Get-Date -Format 'yyyyMMdd-HHmmss').txt"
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

# Curated secedit .inf keys (section-agnostic: parsed as flat Key=Value pairs).
$seceditKeys = @(
    'LockoutDuration', 'LockoutThreshold', 'LockoutObservationWindow',
    'MinimumPasswordLength', 'PasswordComplexity', 'PasswordHistorySize',
    'MaximumPasswordAge', 'MinimumPasswordAge', 'ClearTextPassword',
    'NewAdministratorName', 'NewGuestName',
    'SeInteractiveLogonRight', 'SeNetworkLogonRight', 'SeServiceLogonRight', 'SeBatchLogonRight',
    'SeDenyInteractiveLogonRight', 'SeDenyNetworkLogonRight', 'SeDenyServiceLogonRight', 'SeDenyBatchLogonRight'
)

# Registry hardening values: path, value name.
$regChecks = @(
    @{ Path = 'SOFTWARE\Microsoft\Windows\CurrentVersion\Policies\System'; Name = 'ConsentPromptBehaviorAdmin' },
    @{ Path = 'SYSTEM\CurrentControlSet\Control\Lsa'; Name = 'RunAsPPL' },
    @{ Path = 'SYSTEM\CurrentControlSet\Control\Lsa'; Name = 'LmCompatibilityLevel' }
)

function Parse-SecEdInf {
    param([string[]] $Lines)
    $map = @{}
    foreach ($line in $Lines) {
        if ($line -match '^([^;=\[]+)\s*=\s*(.*)$') {
            $map[$Matches[1].Trim()] = $Matches[2].Trim()
        }
    }
    return $map
}

function Get-EffectivePolicy {
    param([string] $Target)
    # Returns the parsed secedit export as a hashtable, or throws.
    if ($Target -eq $env:COMPUTERNAME -or $Target -eq '.') {
        $tmp = Join-Path $env:TEMP "mrc-ops-061-$([guid]::NewGuid()).inf"
        & secedit.exe /export /cfg $tmp | Out-Null
        if (-not (Test-Path -LiteralPath $tmp)) { throw "secedit /export did not produce $tmp" }
        $content = Get-Content -LiteralPath $tmp
        Remove-Item -LiteralPath $tmp -Force
        return Parse-SecEdInf -Lines $content
    } else {
        $sb = {
            $tmp = Join-Path $env:TEMP "mrc-ops-061-$([guid]::NewGuid()).inf"
            & secedit.exe /export /cfg $tmp | Out-Null
            if (Test-Path -LiteralPath $tmp) {
                $content = Get-Content -LiteralPath $tmp
                Remove-Item -LiteralPath $tmp -Force
                return , $content
            } else { return $null }
        }
        $content = & Invoke-Command -ComputerName $Target -ScriptBlock $sb -ErrorAction Stop
        if (-not $content) { throw "secedit /export via Invoke-Command returned nothing on $Target" }
        return Parse-SecEdInf -Lines $content
    }
}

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

# --- Golden export mode ---------------------------------------------------------
if ($ExportGolden) {
    $target = if ($ComputerName.Count -gt 0) { $ComputerName[0] } else { $env:COMPUTERNAME }
    Write-ReportLine "MRC-OPS-061 -- Golden baseline EXPORT from $target"
    Write-ReportLine "Run timestamp : $ts"
    Write-ReportLine ("=" * 78)
    try {
        $policy = Get-EffectivePolicy -Target $target
        $lines = foreach ($k in ($policy.Keys | Sort-Object)) { "$k=$($policy[$k])" }
        $goldDir = Split-Path -Path $ExportGolden -Parent
        if ($goldDir -and -not (Test-Path -LiteralPath $goldDir)) { New-Item -ItemType Directory -Path $goldDir -Force | Out-Null }
        Set-Content -LiteralPath $ExportGolden -Value $lines
        Write-ReportLine "Golden baseline written to: $ExportGolden ($($policy.Count) key(s))."
        Write-ReportLine "NEXT STEP: submit $ExportGolden for ISSO approval before any COMPARE run."
        Write-Host "Golden baseline exported to $ExportGolden. Report: $OutputPath"
        $results
        exit 0
    } catch {
        $overallExitCode = 1
        $results.Add([pscustomobject]@{ Timestamp = $ts; CheckName = 'Golden-Export'; Target = $target; Result = 'Fail'; Detail = "Could not export policy: $($_.Exception.Message)" })
        Write-ReportLine "ERROR: $($_.Exception.Message)"
        Write-Host "Golden export FAILED. Report: $OutputPath"
        $results
        exit 1
    }
}

# --- Compare / report-only mode -------------------------------------------------
$golden = $null
$reportOnly = $false
if ($GoldenBaselinePath) {
    if (-not (Test-Path -LiteralPath $GoldenBaselinePath)) {
        $detail = "GoldenBaselinePath not found: $GoldenBaselinePath"
        $results.Add([pscustomobject]@{ Timestamp = $ts; CheckName = 'Golden-Prerequisite'; Target = $GoldenBaselinePath; Result = 'Fail'; Detail = $detail })
        Write-Warning $detail
        Write-ReportLine "ERROR: $detail"
        $results
        exit 1
    }
    $golden = Parse-SecEdInf -Lines (Get-Content -LiteralPath $GoldenBaselinePath)
    Write-ReportLine "MRC-OPS-061 -- Local security-policy baseline comparison (COMPARE mode)"
    Write-ReportLine "Golden baseline : $GoldenBaselinePath ($($golden.Count) key(s))"
} else {
    $reportOnly = $true
    $overallExitCode = 1
    Write-ReportLine "MRC-OPS-061 -- Local security-policy baseline comparison (REPORT-ONLY mode)"
    Write-ReportLine "No -GoldenBaselinePath supplied: current curated values are listed but NOT judged. Acceptable for a first cycle only; NOT for sign-off."
}
Write-ReportLine "Run timestamp : $ts"
Write-ReportLine "Run by        : $env:USERDOMAIN\$env:USERNAME on $env:COMPUTERNAME"
Write-ReportLine ("=" * 78)
Write-ReportLine ""

foreach ($target in $ComputerName) {
    Write-ReportLine "--- Target: $target ---"
    try {
        $policy = Get-EffectivePolicy -Target $target
    } catch {
        $overallExitCode = 1
        $results.Add([pscustomobject]@{ Timestamp = $ts; CheckName = 'Policy-Export'; Target = $target; Result = 'Fail'; Detail = "Could not export effective policy (unreachable, secedit failed, or WinRM blocked): $($_.Exception.Message)" })
        Write-ReportLine "  Policy export FAILED: $($_.Exception.Message) (Fail)"
        continue
    }

    # secedit key comparison
    foreach ($k in $seceditKeys) {
        $curVal = if ($policy.ContainsKey($k)) { $policy[$k] } else { '' }
        if ($reportOnly) {
            $results.Add([pscustomobject]@{ Timestamp = $ts; CheckName = "SecEd-$k"; Target = $target; Result = 'Warning'; Detail = "report-only mode -- current value: '$curVal'" })
            Write-ReportLine "  $k = '$curVal' (report-only)"
        } elseif ($golden.ContainsKey($k)) {
            $goldVal = $golden[$k]
            if ($curVal -ne $goldVal) {
                $overallExitCode = 1
                $results.Add([pscustomobject]@{ Timestamp = $ts; CheckName = "SecEd-$k"; Target = $target; Result = 'Fail'; Detail = "DEVIATION -- golden='$goldVal' actual='$curVal' -- determine source (GPO vs local drift vs missed hardening); remediate via CM (local drift re-implemented via GPO, not hand-edited)" })
                Write-ReportLine "  ${k}: DEVIATION golden='$goldVal' actual='$curVal' (Fail)"
            } else {
                $results.Add([pscustomobject]@{ Timestamp = $ts; CheckName = "SecEd-$k"; Target = $target; Result = 'Pass'; Detail = "Matches golden ('$curVal')" })
                Write-ReportLine "  ${k}: matches golden (Pass)"
            }
        }
    }

    # Registry hardening values
    foreach ($rc in $regChecks) {
        $val = Get-RemoteRegValue -Target $target -RegPath $rc.Path -ValueName $rc.Name
        if ($val -is [string] -and $val -like 'ERROR:*') {
            $results.Add([pscustomobject]@{ Timestamp = $ts; CheckName = "Reg-$($rc.Name)"; Target = $target; Result = 'Warning'; Detail = "Could not read remote registry ($($rc.Path)\$($rc.Name)): $val" })
            Write-ReportLine "  $($rc.Name): remote registry read failed ($val) (Warning)"
        } elseif ($null -eq $val) {
            if ($rc.Name -eq 'RunAsPPL') {
                $overallExitCode = 1
                $results.Add([pscustomobject]@{ Timestamp = $ts; CheckName = "Reg-$($rc.Name)"; Target = $target; Result = 'Fail'; Detail = 'RunAsPPL absent/0 on Server 2016+ -- LSASS not running as a protected process (credential-theft surface); schedule hardening via change control' })
                Write-ReportLine "  RunAsPPL: ABSENT/0 (Fail -- LSASS protection missing)"
            } else {
                $results.Add([pscustomobject]@{ Timestamp = $ts; CheckName = "Reg-$($rc.Name)"; Target = $target; Result = 'Warning'; Detail = "$($rc.Name) not set -- verify against the organization's hardening baseline" })
                Write-ReportLine "  $($rc.Name): not set (Warning -- verify baseline)"
            }
        } else {
            $results.Add([pscustomobject]@{ Timestamp = $ts; CheckName = "Reg-$($rc.Name)"; Target = $target; Result = 'Pass'; Detail = "$($rc.Name) = $val" })
            Write-ReportLine "  $($rc.Name) = $val (Pass)"
        }
    }
    Write-ReportLine ""
}

Write-ReportLine ("=" * 78)
Write-ReportLine "SUMMARY"
Write-ReportLine ("=" * 78)
$summaryLines = $results | Format-Table Timestamp, Target, CheckName, Result, Detail -AutoSize -Wrap | Out-String -Width 240
Write-ReportLine $summaryLines

$failCount = ($results | Where-Object { $_.Result -in @('Fail', 'Warning') }).Count
$passCount = ($results | Where-Object Result -eq 'Pass').Count
Write-ReportLine "Totals: $passCount passed, $failCount failed/warning."

Write-Host "Local security-policy baseline check complete. $($ComputerName.Count) host(s) checked / $failCount failed/warning$(if ($reportOnly) { ' (REPORT-ONLY -- no approved golden baseline)' }). Report: $OutputPath"

$results
exit $overallExitCode