<#
.SYNOPSIS
    Enumerates locally-readable antivirus exclusions (Windows Defender) and flags high-risk
    patterns -- the scriptable half of the AV-exclusion audit.

.DESCRIPTION
    Automates the scriptable half of MRC-OPS-052 -- Antivirus exclusion audit (monthly task,
    execution-plan/mrc-cards/ops/MRC-OPS-052.md).

    On each -ComputerName, this script reads the Windows Defender exclusion configuration
    (Get-MpPreference: ExclusionPath / ExclusionProcess / ExclusionExtension / ExclusionFile /
    ExclusionDirectory) and enumerates every exclusion. It flags HIGH-RISK patterns for review:
    exclusions of a whole drive root (e.g. C:\), of a system-critical directory (C:\Windows,
    C:\WINNT, C:\Program Files, C:\Users, C:\ProgramData), or of any wildcard (*) pattern.

    SCOPE / LIMITATION (important): this script covers exclusions that are readable from the local
    Windows Defender configuration. It does NOT enumerate exclusions managed centrally by the
    Trellix/McAfee ePO (HBSS) console -- that review is the authoritative MANUAL half of this card
    (see the card's Section 5.2 console path). Hosts where the Defender preferences cannot be read
    (e.g. Defender is disabled/not present because a third-party AV is active) are counted as
    "unreachable for programmatic review" rather than silently passing.

    This script is READ-ONLY. It never adds, removes, or modifies any antivirus exclusion, and never
    changes any Defender or third-party AV configuration.

.PARAMETER ComputerName
    One or more computer names to check. Defaults to the local computer ($env:COMPUTERNAME).
    Remote targets are queried via Invoke-Command (requires WinRM/PSRemoting access; Get-MpPreference
    typically requires elevation).

.PARAMETER OutputPath
    Path to write the combined report file. Defaults to
    .\reports\MRC-OPS-052_<yyyyMMdd-HHmmss>.txt (created if it does not exist).

.EXAMPLE
    .\MRC-OPS-052.ps1 -ComputerName srv01.example.mil,srv02.example.mil
    Enumerates and risk-flags locally-readable AV exclusions on the listed hosts.

.NOTES
    MRC ID     : MRC-OPS-052 -- Antivirus exclusion audit (scriptable half)
    Card       : ../ops/MRC-OPS-052.md
    Frequency  : Monthly
    Baseline   : Windows Server (General) / Trellix ePO (HBSS) + Windows Defender (per AGENTS.md rule 8)
    Requires   : Get-MpPreference (Defender module) and, for remote -ComputerName targets,
                 WinRM/PSRemoting access.
    Exit codes : 0 = every queried host's Defender exclusions were readable, no high-risk pattern was
                 found, and every host was queried. 1 = any high-risk exclusion, any host whose
                 exclusions were unreachable for programmatic review, or a host could not be queried.

    SAFETY DISCLAIMER: Provided as a starting point for the stated baseline environment. Not
    validated against a live production system in this repository. A human must review this
    script's logic -- especially the high-risk pattern definition and the fact that centrally-managed
    (ePO/HBSS) exclusions are NOT covered here -- and complete the card's manual ePO review in
    addition to this script, per the organization's own change-control process. This script never
    modifies antivirus configuration.
#>

[CmdletBinding()]
param(
    [Parameter(Mandatory = $false)]
    [string[]] $ComputerName = @($env:COMPUTERNAME),

    [Parameter(Mandatory = $false)]
    [string] $OutputPath = ".\reports\MRC-OPS-052_$(Get-Date -Format 'yyyyMMdd-HHmmss').txt"
)

$ErrorActionPreference = 'Stop'
$results = New-Object System.Collections.Generic.List[object]
$overallExitCode = 0

function Write-ReportLine { param([string] $Line) Add-Content -LiteralPath $OutputPath -Value $Line -Encoding UTF8 }

# Returns $true if an exclusion value is a high-risk pattern.
function Test-HighRiskExclusion {
    param([string] $Value)
    if ([string]::IsNullOrWhiteSpace($Value)) { return $false }
    $v = $Value.Trim()
    if ($v -match '\*|\?') { return $true }                                  # wildcard
    $trimmed = $v.TrimEnd('\', '/')
    if ($trimmed -match '^[A-Za-z]:$') { return $true }                      # whole drive root (C:)
    if ($trimmed -match '(?i)^(C:)?\\(Windows|WINNT|Program Files|Program Files \(x86\)|Users|ProgramData)$') { return $true }
    return $false
}

$outDir = Split-Path -Path $OutputPath -Parent
if ($outDir -and -not (Test-Path -LiteralPath $outDir)) { New-Item -ItemType Directory -Path $outDir -Force | Out-Null }
New-Item -ItemType File -Path $OutputPath -Force | Out-Null

$ts = Get-Date -Format 'yyyy-MM-dd HH:mm:ss zzz'

Write-ReportLine "MRC-OPS-052 -- Antivirus exclusion audit (scriptable half: Windows Defender exclusions)"
Write-ReportLine "Run timestamp : $ts"
Write-ReportLine "Run by        : $env:USERDOMAIN\$env:USERNAME on $env:COMPUTERNAME"
Write-ReportLine "NOTE: ePO/HBSS centrally-managed exclusions are the MANUAL half -- see card Section 5.2."
Write-ReportLine ("=" * 78)
Write-ReportLine ""

$checkScript = {
    $out = [pscustomobject]@{ Exclusions = @(); DefenderReadable = $false; Error = $null }
    try {
        $pref = Get-MpPreference -ErrorAction Stop
        $out.DefenderReadable = $true
        $ex = @()
        foreach ($p in $pref.ExclusionPath) { if ($p) { $ex += [pscustomobject]@{ Type = 'Path'; Value = $p } } }
        foreach ($p in $pref.ExclusionProcess) { if ($p) { $ex += [pscustomobject]@{ Type = 'Process'; Value = $p } } }
        foreach ($p in $pref.ExclusionExtension) { if ($p) { $ex += [pscustomobject]@{ Type = 'Extension'; Value = $p } } }
        foreach ($p in $pref.ExclusionFile) { if ($p) { $ex += [pscustomobject]@{ Type = 'File'; Value = $p } } }
        foreach ($p in $pref.ExclusionDirectory) { if ($p) { $ex += [pscustomobject]@{ Type = 'Directory'; Value = $p } } }
        $out.Exclusions = $ex
    } catch {
        $out.Error = $_.Exception.Message
    }
    $out
}

$systems = 0; $totalExclusions = 0; $highRisk = 0; $unreachable = 0

foreach ($comp in $ComputerName) {
    Write-ReportLine "--- $comp ---"
    $systems++
    try {
        $data = if ($comp -eq $env:COMPUTERNAME -or $comp -eq 'localhost') {
            & $checkScript
        } else {
            Invoke-Command -ComputerName $comp -ScriptBlock $checkScript -ErrorAction Stop
        }

        if (-not $data.DefenderReadable) {
            $unreachable++
            $overallExitCode = 1
            $results.Add([pscustomobject]@{ Timestamp = $ts; CheckName = 'AV-Exclusions'; Target = $comp; Result = 'Warning'; Detail = "Defender exclusions not readable here ($($data.Error)) -- likely a third-party AV is active; review exclusions in the ePO/HBSS console (manual half)" })
            Write-ReportLine "AV exclusions: not readable via Get-MpPreference (Warning -- use ePO/HBSS manual path)"
        } else {
            $totalExclusions += $data.Exclusions.Count
            Write-ReportLine "Defender exclusions ($($data.Exclusions.Count)):"
            foreach ($e in $data.Exclusions) {
                $isHigh = Test-HighRiskExclusion -Value $e.Value
                if ($isHigh) {
                    $highRisk++
                    $overallExitCode = 1
                    $results.Add([pscustomobject]@{ Timestamp = $ts; CheckName = 'AV-Exclusions'; Target = "${comp} : $($e.Type)=$($e.Value)"; Result = 'Warning'; Detail = 'HIGH-RISK exclusion pattern (drive root / system directory / wildcard) -- confirm it is approved' })
                    Write-ReportLine "  [$($e.Type)] $($e.Value)  (Warning -- high-risk pattern)"
                } else {
                    $results.Add([pscustomobject]@{ Timestamp = $ts; CheckName = 'AV-Exclusions'; Target = "${comp} : $($e.Type)=$($e.Value)"; Result = 'Pass'; Detail = "Enumerated ($($e.Type) exclusion)" })
                    Write-ReportLine "  [$($e.Type)] $($e.Value)  (enumerated)"
                }
            }
            if ($data.Exclusions.Count -eq 0) {
                Write-ReportLine "  (No Defender exclusions configured.)"
            }
        }
    } catch {
        $unreachable++
        $overallExitCode = 1
        $results.Add([pscustomobject]@{ Timestamp = $ts; CheckName = 'AV-Exclusions'; Target = $comp; Result = 'Fail'; Detail = "Could not query host: $($_.Exception.Message)" })
        Write-ReportLine "ERROR: could not query ${comp}: $($_.Exception.Message)"
    }
    Write-ReportLine ""
}

Write-ReportLine ("=" * 78)
Write-ReportLine "SUMMARY"
Write-ReportLine ("=" * 78)
Write-ReportLine ($results | Format-Table Timestamp, Target, CheckName, Result, Detail -AutoSize -Wrap | Out-String -Width 240)
Write-ReportLine "Totals: $totalExclusions exclusion(s) enumerated; $highRisk high-risk; $unreachable system(s) unreachable for programmatic review."

Write-Host "Exclusion review (scriptable half) complete. $totalExclusions exclusions enumerated / $highRisk high-risk patterns / $unreachable systems unreachable for programmatic review. Report: $OutputPath"

$results
exit $overallExitCode