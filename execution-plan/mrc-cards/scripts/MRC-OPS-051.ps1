<#
.SYNOPSIS
    Reviews installed Windows roles/features and enabled optional features on one or more hosts
    against an approved baseline, reporting drift in both directions.

.DESCRIPTION
    Automates MRC-OPS-051 -- Windows role/feature inventory drift review (quarterly task,
    execution-plan/mrc-cards/ops/MRC-OPS-051.md).

    On each -ComputerName, this script enumerates the installed Windows roles/features
    (Get-WindowsFeature, where available) and the enabled optional features
    (Get-WindowsOptionalFeature -Online). If -BaselinePath is supplied (a CSV whose Feature column
    lists the approved set of installed feature names), the script reports drift in both directions:
      * "unexpected installed" -- a feature is installed on the host but is NOT on the approved
        baseline (Warning -- confirm it is expected); and
      * "expected-but-missing" -- a feature is on the approved baseline but is NOT installed on the
        host (Warning -- confirm it is expected).
    If -BaselinePath is omitted, the script inventories the installed/enabled features for reference
    only (no drift evaluation) and notes this.

    This script is READ-ONLY. It never installs, uninstalls, enables, or disables a role, feature,
    or optional feature.

.PARAMETER ComputerName
    One or more computer names to check. Defaults to the local computer ($env:COMPUTERNAME).
    Remote targets are queried via Invoke-Command (requires WinRM/PSRemoting access; Get-WindowsFeature
    / Get-WindowsOptionalFeature typically require elevation).

.PARAMETER BaselinePath
    Optional path to a CSV file whose header includes a "Feature" column listing the approved
    installed-feature names (use the names shown by Get-WindowsFeature / Get-WindowsOptionalFeature
    on this organization's baseline). If omitted, drift is not evaluated.

.PARAMETER OutputPath
    Path to write the combined report file. Defaults to
    .\reports\MRC-OPS-051_<yyyyMMdd-HHmmss>.txt (created if it does not exist).

.EXAMPLE
    .\MRC-OPS-051.ps1 -ComputerName srv01.example.mil -BaselinePath .\reports\approved-role-feature-baseline.csv
    Reviews srv01's installed roles/features against the approved baseline.

.NOTES
    MRC ID     : MRC-OPS-051 -- Windows role/feature inventory drift review
    Card       : ../ops/MRC-OPS-051.md
    Frequency  : Quarterly
    Baseline   : Windows Server (General) / roles + features (per AGENTS.md rule 8)
    Requires   : Get-WindowsFeature (ServerManager module; may be unavailable on Server Core) /
                 Get-WindowsOptionalFeature (DismManager) and, for remote -ComputerName targets,
                 WinRM/PSRemoting access.
    Exit codes : 0 = no drift found on any queried host (or -BaselinePath was not supplied) and
                 every host was queried. 1 = any unexpected-installed or expected-but-missing
                 feature, or a host could not be queried.

    SAFETY DISCLAIMER: Provided as a starting point for the stated baseline environment. Not
    validated against a live production system in this repository. A human must review this
    script's logic -- especially the baseline CSV schema and feature-name matching (Get-WindowsFeature
    vs Get-WindowsOptionalFeature naming differs) -- and test it in a non-production environment
    before operational use, per the organization's own change-control process. This script never
    modifies roles or features.
#>

[CmdletBinding()]
param(
    [Parameter(Mandatory = $false)]
    [string[]] $ComputerName = @($env:COMPUTERNAME),

    [Parameter(Mandatory = $false)]
    [string] $BaselinePath,

    [Parameter(Mandatory = $false)]
    [string] $OutputPath = ".\reports\MRC-OPS-051_$(Get-Date -Format 'yyyyMMdd-HHmmss').txt"
)

$ErrorActionPreference = 'Stop'
$results = New-Object System.Collections.Generic.List[object]
$overallExitCode = 0

function Write-ReportLine { param([string] $Line) Add-Content -LiteralPath $OutputPath -Value $Line -Encoding UTF8 }

$outDir = Split-Path -Path $OutputPath -Parent
if ($outDir -and -not (Test-Path -LiteralPath $outDir)) { New-Item -ItemType Directory -Path $outDir -Force | Out-Null }
New-Item -ItemType File -Path $OutputPath -Force | Out-Null

$ts = Get-Date -Format 'yyyy-MM-dd HH:mm:ss zzz'

# Load the approved role/feature baseline (if supplied).
$baseline = @()
if ($BaselinePath) {
    if (Test-Path -LiteralPath $BaselinePath) {
        $baseline = @(Import-Csv -LiteralPath $BaselinePath | ForEach-Object { ($_.Feature).Trim() } | Where-Object { $_ })
    } else {
        Write-Warning "BaselinePath '$BaselinePath' not found -- drift comparison skipped."
    }
}

Write-ReportLine "MRC-OPS-051 -- Windows role/feature inventory drift review"
Write-ReportLine "Run timestamp : $ts"
Write-ReportLine "Run by        : $env:USERDOMAIN\$env:USERNAME on $env:COMPUTERNAME"
Write-ReportLine "Baseline CSV supplied: $(if ($baseline.Count -gt 0) { "$BaselinePath ($($baseline.Count) features)" } else { 'no (inventory only)' })"
Write-ReportLine ("=" * 78)
Write-ReportLine ""

$checkScript = {
    $out = [pscustomobject]@{ Installed = @(); GwfError = $null; GwofError = $null }
    $names = @()
    try {
        $names += @(Get-WindowsFeature -ErrorAction Stop | Where-Object Installed | ForEach-Object { $_.Name })
    } catch {
        $out.GwfError = $_.Exception.Message
    }
    try {
        $names += @(Get-WindowsOptionalFeature -Online -ErrorAction Stop | Where-Object { $_.State -eq 'Enabled' } | ForEach-Object { $_.FeatureName })
    } catch {
        $out.GwofError = $_.Exception.Message
    }
    $out.Installed = @($names | Sort-Object -Unique)
    $out
}

$systems = 0; $unexpectedInstalled = 0; $expectedMissing = 0

foreach ($comp in $ComputerName) {
    Write-ReportLine "--- $comp ---"
    $systems++
    try {
        $data = if ($comp -eq $env:COMPUTERNAME -or $comp -eq 'localhost') {
            & $checkScript
        } else {
            Invoke-Command -ComputerName $comp -ScriptBlock $checkScript -ErrorAction Stop
        }

        if ($data.Installed.Count -eq 0) {
            $overallExitCode = 1
            $results.Add([pscustomobject]@{ Timestamp = $ts; CheckName = 'Role-Feature'; Target = $comp; Result = 'Warning'; Detail = "No installed/enabled features enumerated (Get-WindowsFeature: $($data.GwfError); Get-WindowsOptionalFeature: $($data.GwofError)) -- verify module availability/elevation" })
            Write-ReportLine "Role/feature: nothing enumerated (Warning -- verify modules/elevation)"
        } else {
            Write-ReportLine "Installed/enabled features ($($data.Installed.Count)): $($data.Installed -join ', ')"
            if ($baseline.Count -gt 0) {
                # Unexpected installed: on host but not on baseline.
                foreach ($f in $data.Installed) {
                    $isBaseline = $baseline | Where-Object { $_ -ieq $f }
                    if (-not $isBaseline) {
                        $unexpectedInstalled++
                        $overallExitCode = 1
                        $results.Add([pscustomobject]@{ Timestamp = $ts; CheckName = 'Role-Feature'; Target = "${comp} : $f"; Result = 'Warning'; Detail = 'Installed on host but NOT on the approved baseline -- confirm it is expected' })
                        Write-ReportLine "  UNEXPECTED installed: $f (Warning)"
                    }
                }
                # Expected-but-missing: on baseline but not installed.
                foreach ($f in $baseline) {
                    $isInstalled = $data.Installed | Where-Object { $_ -ieq $f }
                    if (-not $isInstalled) {
                        $expectedMissing++
                        $overallExitCode = 1
                        $results.Add([pscustomobject]@{ Timestamp = $ts; CheckName = 'Role-Feature'; Target = "${comp} : $f"; Result = 'Warning'; Detail = 'On the approved baseline but NOT installed on host -- confirm it is expected' })
                        Write-ReportLine "  EXPECTED-BUT-MISSING: $f (Warning)"
                    }
                }
                if ($unexpectedInstalled -eq 0 -and $expectedMissing -eq 0) {
                    $results.Add([pscustomobject]@{ Timestamp = $ts; CheckName = 'Role-Feature'; Target = $comp; Result = 'Pass'; Detail = 'Installed features match the approved baseline (no drift)' })
                    Write-ReportLine "  No drift from baseline (Pass)."
                }
            } else {
                Write-ReportLine "  (No baseline CSV supplied -- inventory reported for reference only; drift not evaluated.)"
            }
        }
    } catch {
        $overallExitCode = 1
        $results.Add([pscustomobject]@{ Timestamp = $ts; CheckName = 'Role-Feature'; Target = $comp; Result = 'Fail'; Detail = "Could not query host: $($_.Exception.Message)" })
        Write-ReportLine "ERROR: could not query ${comp}: $($_.Exception.Message)"
    }
    Write-ReportLine ""
}

Write-ReportLine ("=" * 78)
Write-ReportLine "SUMMARY"
Write-ReportLine ("=" * 78)
Write-ReportLine ($results | Format-Table Timestamp, Target, CheckName, Result, Detail -AutoSize -Wrap | Out-String -Width 240)
Write-ReportLine "Totals: $unexpectedInstalled unexpected-installed; $expectedMissing expected-but-missing."

Write-Host "Role/feature drift check complete. $systems systems / $unexpectedInstalled unexpected installed / $expectedMissing expected-but-missing. Report: $OutputPath"

$results
exit $overallExitCode