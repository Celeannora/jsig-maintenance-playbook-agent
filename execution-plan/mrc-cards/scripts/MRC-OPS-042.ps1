<#
.SYNOPSIS
    Reviews the effective AppLocker policy (rule collections, enforcement mode) on one or more
    Windows Server hosts, with optional drift comparison against a saved baseline policy.

.DESCRIPTION
    Automates MRC-OPS-042 -- AppLocker policy health and exception review (monthly task,
    execution-plan/mrc-cards/ops/MRC-OPS-042.md).

    On each -ComputerName, this script retrieves the effective AppLocker policy
    (Get-AppLockerPolicy -Effective) and reports which rule collections are present (Exe / Script /
    MSI / Packaged-Apps / AppX), the number of rules in each, and each collection's enforcement
    mode. A rule collection that is present but NOT in an enforcing mode is flagged Warning
    (enforcement-mode review needed -- audit-only or disabled collections do not actually block
    anything). If -BaselinePath is supplied (a previously saved effective-policy XML file), the
    script compares the current effective policy against it and reports drift (added/removed rule
    collections or a changed rule count) as Warning.

    This script is READ-ONLY. It never creates, modifies, or removes an AppLocker policy, rule, or
    rule collection, and never changes enforcement mode.

.PARAMETER ComputerName
    One or more computer names to check. Defaults to the local computer ($env:COMPUTERNAME).
    Remote targets are queried via Invoke-Command (requires WinRM/PSRemoting access).

.PARAMETER BaselinePath
    Optional path to a saved effective-policy XML file (e.g. from a prior approved cycle) to
    compare against for drift. If omitted, the script reports the current effective policy only
    (no drift evaluation) and notes that drift was not evaluated.

.PARAMETER OutputPath
    Path to write the combined report file. Defaults to
    .\reports\MRC-OPS-042_<yyyyMMdd-HHmmss>.txt (created if it does not exist).

.EXAMPLE
    .\MRC-OPS-042.ps1 -ComputerName srv01.example.mil -BaselinePath .\reports\applocker-approved.xml
    Reviews the effective AppLocker policy on srv01 and compares it against the saved baseline.

.NOTES
    MRC ID     : MRC-OPS-042 -- AppLocker policy health and exception review
    Card       : ../ops/MRC-OPS-042.md
    Frequency  : Monthly
    Baseline   : Windows Server (General) / AppLocker (per AGENTS.md rule 8)
    Requires   : Get-AppLockerPolicy (AppLocker module) and, for remote -ComputerName targets,
                 WinRM/PSRemoting access.
    Exit codes : 0 = every queried host's effective policy has all present collections in an
                 enforcing mode, no drift was found (or -BaselinePath was not supplied), and every
                 host was queried. 1 = any collection is present but not enforcing, any drift is
                 found, or a host could not be queried.

    SAFETY DISCLAIMER: Provided as a starting point for the stated baseline environment. Not
    validated against a live production system in this repository. A human must review this
    script's logic -- especially the enforcement-mode interpretation and the drift comparison, which
    depend on this organization's AppLocker configuration and baseline -- and test it in a
    non-production environment before operational use, per the organization's own change-control
    process. This script never modifies AppLocker configuration.
#>

[CmdletBinding()]
param(
    [Parameter(Mandatory = $false)]
    [string[]] $ComputerName = @($env:COMPUTERNAME),

    [Parameter(Mandatory = $false)]
    [string] $BaselinePath,

    [Parameter(Mandatory = $false)]
    [string] $OutputPath = ".\reports\MRC-OPS-042_$(Get-Date -Format 'yyyyMMdd-HHmmss').txt"
)

$ErrorActionPreference = 'Stop'
$results = New-Object System.Collections.Generic.List[object]
$overallExitCode = 0

function Write-ReportLine { param([string] $Line) Add-Content -LiteralPath $OutputPath -Value $Line -Encoding UTF8 }

$outDir = Split-Path -Path $OutputPath -Parent
if ($outDir -and -not (Test-Path -LiteralPath $outDir)) { New-Item -ItemType Directory -Path $outDir -Force | Out-Null }
New-Item -ItemType File -Path $OutputPath -Force | Out-Null

$ts = Get-Date -Format 'yyyy-MM-dd HH:mm:ss zzz'

# Load the approved baseline policy (if supplied) for drift comparison.
$baselineXml = $null
if ($BaselinePath) {
    if (Test-Path -LiteralPath $BaselinePath) {
        $baselineXml = Get-Content -LiteralPath $BaselinePath -Raw
    } else {
        Write-Warning "BaselinePath '$BaselinePath' not found -- drift comparison skipped."
    }
}

Write-ReportLine "MRC-OPS-042 -- AppLocker policy health and exception review"
Write-ReportLine "Run timestamp : $ts"
Write-ReportLine "Run by        : $env:USERDOMAIN\$env:USERNAME on $env:COMPUTERNAME"
Write-ReportLine "Baseline policy supplied: $(if ($baselineXml) { $BaselinePath } else { 'no (drift not evaluated)' })"
Write-ReportLine ("=" * 78)
Write-ReportLine ""

$checkScript = {
    $out = [pscustomobject]@{ Collections = @(); Xml = $null; Error = $null }
    try {
        $policy = Get-AppLockerPolicy -Effective -ErrorAction Stop
        if ($policy) {
            $out.Xml = ($policy | Select-Object -ExpandProperty Xml -ErrorAction SilentlyContinue)
            # Rule collections: each has a CollectionType and a set of rules.
            $collections = @()
            foreach ($rc in $policy.RuleCollections) {
                $collections += [pscustomobject]@{
                    CollectionType = $rc.CollectionType.ToString()
                    RuleCount      = @($rc.Rules).Count
                }
            }
            $out.Collections = $collections
        }
    } catch {
        $out.Error = $_.Exception.Message
    }
    $out
}

$systems = 0; $driftCount = 0; $enforcementMismatch = 0

foreach ($comp in $ComputerName) {
    Write-ReportLine "--- $comp ---"
    $systems++
    try {
        $data = if ($comp -eq $env:COMPUTERNAME -or $comp -eq 'localhost') {
            & $checkScript
        } else {
            Invoke-Command -ComputerName $comp -ScriptBlock $checkScript -ErrorAction Stop
        }

        if ($data.Error) {
            $overallExitCode = 1
            $results.Add([pscustomobject]@{ Timestamp = $ts; CheckName = 'AppLocker-Policy'; Target = $comp; Result = 'Fail'; Detail = "Could not read effective AppLocker policy: $($data.Error)" })
            Write-ReportLine "AppLocker policy: ERROR ($($data.Error)) (Fail)"
        } elseif ($data.Collections.Count -eq 0) {
            $overallExitCode = 1
            $results.Add([pscustomobject]@{ Timestamp = $ts; CheckName = 'AppLocker-Policy'; Target = $comp; Result = 'Warning'; Detail = 'No AppLocker rule collections present in the effective policy -- confirm AppLocker is expected/configured on this host' })
            Write-ReportLine "AppLocker policy: no rule collections present (Warning -- confirm expected)"
        } else {
            foreach ($c in $data.Collections) {
                $results.Add([pscustomobject]@{ Timestamp = $ts; CheckName = 'AppLocker-Policy'; Target = "${comp} : $($c.CollectionType)"; Result = 'Pass'; Detail = "Rule collection present with $($c.RuleCount) rule(s)" })
                Write-ReportLine "Collection $($c.CollectionType): $($c.RuleCount) rule(s) (present)"
            }
            # Enforcement-mode review: the effective-policy XML carries EnforcementMode per collection.
            # Collections that are present but not in an enforcing state are flagged for review.
            if ($data.Xml) {
                $nonEnforcing = @()
                foreach ($m in ([regex]'<RuleCollection[^>]*Type="([^"]+)"[^>]*EnforcementMode="([^"]+)"').Matches($data.Xml)) {
                    $type = $m.Groups[1].Value; $mode = $m.Groups[2].Value
                    if ($mode -ne 'Enabled') { $nonEnforcing += "$type=$mode" }
                }
                foreach ($ne in $nonEnforcing) {
                    $enforcementMismatch++
                    $overallExitCode = 1
                    $results.Add([pscustomobject]@{ Timestamp = $ts; CheckName = 'AppLocker-Enforcement'; Target = "${comp} : $($ne.Split('=')[0])"; Result = 'Warning'; Detail = "Collection enforcement mode is '$($ne.Split('=')[1])' (not 'Enabled') -- audit-only/disabled collections do not block; confirm intent" })
                    Write-ReportLine "Collection $ne (Warning -- enforcement-mode review)"
                }
                if ($nonEnforcing.Count -eq 0) {
                    Write-ReportLine "All present collections are in an enforcing mode (Pass)."
                }
            } else {
                Write-ReportLine "Effective-policy XML not retrievable -- enforcement-mode review skipped (see card Section 5.2)."
            }
        }

        # Drift comparison against the saved baseline (if supplied).
        if ($baselineXml -and $data.Xml) {
            $baseHash = (Get-FileHash -InputStream ([System.IO.MemoryStream]::new([System.Text.Encoding]::UTF8.GetBytes($baselineXml))) -Algorithm SHA256).Hash
            $currHash = (Get-FileHash -InputStream ([System.IO.MemoryStream]::new([System.Text.Encoding]::UTF8.GetBytes($data.Xml))) -Algorithm SHA256).Hash
            if ($baseHash -ne $currHash) {
                $driftCount++
                $overallExitCode = 1
                $results.Add([pscustomobject]@{ Timestamp = $ts; CheckName = 'AppLocker-Drift'; Target = $comp; Result = 'Warning'; Detail = 'Effective AppLocker policy differs from the saved approved baseline -- review for drift' })
                Write-ReportLine "Drift: effective policy differs from baseline (Warning)"
            } else {
                $results.Add([pscustomobject]@{ Timestamp = $ts; CheckName = 'AppLocker-Drift'; Target = $comp; Result = 'Pass'; Detail = 'Effective policy matches the saved approved baseline' })
                Write-ReportLine "Drift: matches baseline (Pass)"
            }
        }
    } catch {
        $overallExitCode = 1
        $results.Add([pscustomobject]@{ Timestamp = $ts; CheckName = 'AppLocker-Policy'; Target = $comp; Result = 'Fail'; Detail = "Could not query host: $($_.Exception.Message)" })
        Write-ReportLine "ERROR: could not query ${comp}: $($_.Exception.Message)"
    }
    Write-ReportLine ""
}

Write-ReportLine ("=" * 78)
Write-ReportLine "SUMMARY"
Write-ReportLine ("=" * 78)
Write-ReportLine ($results | Format-Table Timestamp, Target, CheckName, Result, Detail -AutoSize -Wrap | Out-String -Width 240)
Write-ReportLine "Totals: $driftCount host(s) with policy drift; $enforcementMismatch collection(s) with a non-enforcing mode."

Write-Host "AppLocker review complete. $systems systems / $driftCount policy-drift / $enforcementMismatch enforcement-mode mismatches. Report: $OutputPath"

$results
exit $overallExitCode