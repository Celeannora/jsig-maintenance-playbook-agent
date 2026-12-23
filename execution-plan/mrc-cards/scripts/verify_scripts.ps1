<#
.SYNOPSIS
    Verification harness for the MRC automation scripts in this folder.

.DESCRIPTION
    Statically verifies every <MRC-ID>.ps1 in this directory (and this harness
    itself) in two layers:

      1. Syntax check — the PowerShell language parser
         ([System.Management.Automation.Language.Parser]::ParseFile) is run on
         each script and every parse/token error is reported.
      2. Analyzer check — PSScriptAnalyzer (https://github.com/PowerShell/PSScriptAnalyzer)
         is run at the severity given by -Severity (default: Error). Findings are
         reported per script with rule name, line, and message.

    The harness READS AND REPORTS ONLY. It never modifies, remediates, or
    executes any target script — scripts are parsed and analyzed, never run.
    (PSScriptAnalyzer's own static analysis does not execute the scripts.)

    Results are emitted as structured objects on the pipeline (Timestamp,
    CheckName, Target, Result, Detail — per the folder's script standard) and
    written as a human-readable report to -OutputPath.

    Exit codes: 0 = every script passed both layers; 1 = one or more scripts
    have syntax errors or analyzer findings at the chosen severity;
    2 = the harness could not run (e.g., PSScriptAnalyzer requested but not
    installed and -InstallAnalyzer was not given).

.PARAMETER ScriptPath
    Directory containing the scripts to verify. Defaults to the directory of
    this harness.

.PARAMETER Severity
    Minimum PSScriptAnalyzer severity to treat as a failure. Default: Error.
    Valid values: Error, Warning, Information.

.PARAMETER InstallAnalyzer
    If PSScriptAnalyzer is not already available, install it for the current
    user from PSGallery (requires network + PSGallery trust) and continue.
    Without this switch, a missing analyzer produces an explicit "NotRun"
    result (never a silent pass) and exit code 2.

.PARAMETER OutputPath
    Report file path. Default: .\reports\verify_scripts_<yyyyMMdd-HHmmss>.txt
    (directory created if missing).

.EXAMPLE
    .\verify_scripts.ps1
    Verifies all scripts at Error severity and writes a timestamped report.

.EXAMPLE
    .\verify_scripts.ps1 -Severity Warning -InstallAnalyzer -OutputPath .\reports\full.txt
    Stricter run; auto-installs PSScriptAnalyzer if absent.

.NOTES
    Companion to the MRC script standard in README.md (this folder).
    Provided as a starting point for the stated baseline environment. Not
    validated against a live production system in this repository. A human
    must review this script's logic and test it in a non-production
    environment before operational use, per the organization's own
    change-control process. Static verification is NOT runtime verification:
    a clean result here means "parses and passes the chosen analyzer
    severity", not "produces correct checks against a live system".
#>

[CmdletBinding()]
param(
    [Parameter()]
    [string]$ScriptPath,

    [Parameter()]
    [ValidateSet('Error', 'Warning', 'Information')]
    [string]$Severity = 'Error',

    [Parameter()]
    [switch]$InstallAnalyzer,

    [Parameter()]
    [string]$OutputPath
)

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

# Default parameter values are evaluated in the caller's scope, so $PSScriptRoot
# cannot be used as the param default — resolve it in the script body instead.
if (-not $PSBoundParameters.ContainsKey('ScriptPath')) {
    $ScriptPath = $PSScriptRoot
}

$timestamp = (Get-Date).ToString('yyyy-MM-dd HH:mm:ss')

function New-Result {
    param(
        [string]$CheckName,
        [string]$Target,
        [ValidateSet('Pass', 'Fail', 'Warning')]
        [string]$Result,
        [string]$Detail
    )
    [pscustomobject]@{
        Timestamp = $timestamp
        CheckName = $CheckName
        Target    = $Target
        Result    = $Result
        Detail    = $Detail
    }
}

if (-not (Test-Path -LiteralPath $ScriptPath)) {
    Write-Error "ScriptPath not found: $ScriptPath"
    exit 2
}

$scripts = Get-ChildItem -LiteralPath $ScriptPath -Filter '*.ps1' -File | Sort-Object Name
if (-not $scripts) {
    Write-Error "No .ps1 scripts found in: $ScriptPath"
    exit 2
}

# --- Layer 1: syntax check (always runs) -----------------------------------
$results = [System.Collections.Generic.List[object]]::new()
$syntaxFail = @()

foreach ($script in $scripts) {
    $parseErrors = $null
    $parseTokens = $null
    try {
        [void][System.Management.Automation.Language.Parser]::ParseFile(
            $script.FullName, [ref]$parseTokens, [ref]$parseErrors)
    } catch {
        $parseErrors = @($_.Exception.Message)
    }
    if ($parseErrors -and $parseErrors.Count -gt 0) {
        $syntaxFail += $script.Name
        $results.Add((New-Result -CheckName 'Syntax' -Target $script.Name -Result 'Fail' `
            -Detail (($parseErrors | ForEach-Object { $_.Message }) -join ' | ')))
    } else {
        $results.Add((New-Result -CheckName 'Syntax' -Target $script.Name -Result 'Pass' `
            -Detail 'Parser: no errors'))
    }
}

# --- Layer 2: PSScriptAnalyzer at the chosen severity -----------------------
$analyzerAvailable = $null -ne (Get-Module -ListAvailable -Name PSScriptAnalyzer)
if (-not $analyzerAvailable -and $InstallAnalyzer) {
    try {
        [Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12
        Install-Module -Name PSScriptAnalyzer -Scope CurrentUser -Force
        $analyzerAvailable = $null -ne (Get-Module -ListAvailable -Name PSScriptAnalyzer)
    } catch {
        Write-Warning "Install-Module PSScriptAnalyzer failed: $($_.Exception.Message)"
    }
}

$analyzerRan = $false
if ($analyzerAvailable) {
    $analyzerRan = $true
    Import-Module PSScriptAnalyzer -ErrorAction Stop
    $severityRank = @{ Error = 0; Warning = 1; Information = 2 }
    $threshold = $severityRank[$Severity]

    foreach ($script in $scripts) {
        try {
            $findings = @(Invoke-ScriptAnalyzer -Path $script.FullName -Severity $Severity -ErrorAction Stop)
        } catch {
            $results.Add((New-Result -CheckName 'Analyzer' -Target $script.Name -Result 'Fail' `
                -Detail "Analyzer could not analyze the script: $($_.Exception.Message)"))
            continue
        }
        $relevant = @($findings | Where-Object { $severityRank[$_.Severity] -le $threshold })
        if ($relevant.Count -gt 0) {
            $detail = ($relevant | ForEach-Object {
                "[$($_.Severity)] $($_.RuleName) (line $($_.Line)): $($_.Message)"
            }) -join ' | '
            $results.Add((New-Result -CheckName 'Analyzer' -Target $script.Name -Result 'Fail' -Detail $detail))
        } else {
            $results.Add((New-Result -CheckName 'Analyzer' -Target $script.Name -Result 'Pass' `
                -Detail "No findings at severity >= $Severity"))
        }
    }
} else {
    foreach ($script in $scripts) {
        $results.Add((New-Result -CheckName 'Analyzer' -Target $script.Name -Result 'Warning' `
            -Detail 'NotRun: PSScriptAnalyzer is not installed. Re-run with -InstallAnalyzer or install it manually (Install-Module PSScriptAnalyzer -Scope CurrentUser). Syntax layer still ran.'))
    }
}

# --- Report ------------------------------------------------------------------
$failCount = @($results | Where-Object Result -eq 'Fail').Count
$warnCount = @($results | Where-Object Result -eq 'Warning').Count
$passCount = @($results | Where-Object Result -eq 'Pass').Count

if (-not $OutputPath) {
    $reportDir = Join-Path (Get-Location) 'reports'
    if (-not (Test-Path -LiteralPath $reportDir)) {
        [void](New-Item -ItemType Directory -Path $reportDir -Force)
    }
    $OutputPath = Join-Path $reportDir ("verify_scripts_{0}.txt" -f (Get-Date).ToString('yyyyMMdd-HHmmss'))
}

$lines = [System.Collections.Generic.List[string]]::new()
$lines.Add("MRC script verification report")
$lines.Add("Generated : $timestamp")
$lines.Add("Scripts   : $ScriptPath ($($scripts.Count) files)")
$lines.Add("Severity  : $Severity")
$lines.Add("Analyzer  : $(if ($analyzerRan) { 'ran' } else { 'NOT RUN (PSScriptAnalyzer unavailable)' })")
$lines.Add("Summary   : $passCount Pass / $failCount Fail / $warnCount Warning (across both layers)")
$lines.Add('')
$lines.Add('NOTE: static verification only — scripts were parsed/analyzed, never executed.')
$lines.Add('      A clean result does NOT imply runtime correctness against a live system.')
$lines.Add('')
foreach ($r in ($results | Sort-Object Target, CheckName)) {
    $lines.Add(('{0,-9} {1,-22} {2}' -f $r.Result, $r.Target, $r.CheckName))
    if ($r.Result -ne 'Pass') {
        $lines.Add(('          -> {0}' -f $r.Detail))
    }
}
Set-Content -LiteralPath $OutputPath -Value $lines -Encoding UTF8

$results | Where-Object Result -ne 'Pass' | ForEach-Object { Write-Warning ("{0} {1}: {2}" -f $_.Result, $_.Target, $_.Detail) }
Write-Host ("{0} script(s) checked; {1} Pass / {2} Fail / {3} Warning. Report: {4}" -f $scripts.Count, $passCount, $failCount, $warnCount, $OutputPath)

if (-not $analyzerRan) { exit 2 }
if ($failCount -gt 0) { exit 1 }
exit 0
