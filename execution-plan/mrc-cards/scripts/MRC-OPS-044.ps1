<#
.SYNOPSIS
    Verifies Windows audit-policy generation across one or more hosts with auditpol, optionally
    comparing the enabled categories/subcategories against an approved auditable-events list.

.DESCRIPTION
    Automates MRC-OPS-044 -- Audit-policy and audit-generation verification sweep (monthly task,
    execution-plan/mrc-cards/ops/MRC-OPS-044.md).

    On each -ComputerName, this script runs "auditpol /get /category:*" and captures the enabled
    auditing state of each category/subcategory. If -BaselineCsv is supplied (a CSV whose
    Subcategory column lists the auditable subcategories this organization requires to be enabled),
    the script checks that each required subcategory is present and is NOT "No Auditing"; a required
    subcategory that is disabled or missing is flagged Fail ("required category disabled"). Any
    subcategory that IS auditing-enabled but is NOT on the approved baseline is flagged Warning
    ("beyond-baseline"). If -BaselineCsv is omitted, the script captures and reports the current
    state for reference only (no pass/fail baseline evaluation) and notes that.

    This script is READ-ONLY. It never runs "auditpol /set", never enables/disables an audit
    category or subcategory, and never changes the audit policy.

.PARAMETER ComputerName
    One or more computer names to check. Defaults to the local computer ($env:COMPUTERNAME).
    Remote targets are queried via Invoke-Command (requires WinRM/PSRemoting access and auditpol
    available on the target).

.PARAMETER BaselineCsv
    Optional path to a CSV file whose header includes a "Subcategory" column listing the auditable
    subcategories that must be enabled (use the exact subcategory names shown by "auditpol
    /get /category:*" on this organization's baseline). If omitted, only the current state is
    captured (no baseline pass/fail evaluation).

.PARAMETER OutputPath
    Path to write the combined report file. Defaults to
    .\reports\MRC-OPS-044_<yyyyMMdd-HHmmss>.txt (created if it does not exist).

.EXAMPLE
    .\MRC-OPS-044.ps1 -ComputerName srv01.example.mil -BaselineCsv .\reports\approved-auditable-events.csv
    Verifies audit generation on srv01 against the approved auditable-events list.

.NOTES
    MRC ID     : MRC-OPS-044 -- Audit-policy and audit-generation verification sweep
    Card       : ../ops/MRC-OPS-044.md
    Frequency  : Monthly
    Baseline   : Windows Server (General) / advanced audit policy (per AGENTS.md rule 8)
    Requires   : auditpol.exe (present on Windows Server) and, for remote -ComputerName targets,
                 WinRM/PSRemoting access.
    Exit codes : 0 = every required baseline subcategory is enabled on every queried host, no
                 beyond-baseline subcategories were found, -BaselineCsv was supplied, and every host
                 was queried. 1 = any required subcategory is disabled/missing, any beyond-baseline
                 subcategory is found, or a host could not be queried. (If -BaselineCsv is omitted,
                 the baseline checks are not evaluated and the exit code reflects query errors only.)

    SAFETY DISCLAIMER: Provided as a starting point for the stated baseline environment. Not
    validated against a live production system in this repository. A human must review this
    script's logic -- especially the auditpol output parsing, which is locale- and version-sensitive,
    and the baseline CSV schema -- and test it in a non-production environment before operational
    use, per the organization's own change-control process. This script never modifies audit policy.
#>

[CmdletBinding()]
param(
    [Parameter(Mandatory = $false)]
    [string[]] $ComputerName = @($env:COMPUTERNAME),

    [Parameter(Mandatory = $false)]
    [string] $BaselineCsv,

    [Parameter(Mandatory = $false)]
    [string] $OutputPath = ".\reports\MRC-OPS-044_$(Get-Date -Format 'yyyyMMdd-HHmmss').txt"
)

$ErrorActionPreference = 'Stop'
$results = New-Object System.Collections.Generic.List[object]
$overallExitCode = 0

function Write-ReportLine { param([string] $Line) Add-Content -LiteralPath $OutputPath -Value $Line -Encoding UTF8 }

$outDir = Split-Path -Path $OutputPath -Parent
if ($outDir -and -not (Test-Path -LiteralPath $outDir)) { New-Item -ItemType Directory -Path $outDir -Force | Out-Null }
New-Item -ItemType File -Path $OutputPath -Force | Out-Null

$ts = Get-Date -Format 'yyyy-MM-dd HH:mm:ss zzz'

# Load the approved auditable-events baseline (if supplied).
$baseline = @()
if ($BaselineCsv) {
    if (Test-Path -LiteralPath $BaselineCsv) {
        $baseline = @(Import-Csv -LiteralPath $BaselineCsv | ForEach-Object { ($_.Subcategory).Trim() } | Where-Object { $_ })
    } else {
        Write-Warning "BaselineCsv '$BaselineCsv' not found -- baseline comparison skipped."
    }
}

Write-ReportLine "MRC-OPS-044 -- Audit-policy and audit-generation verification sweep"
Write-ReportLine "Run timestamp : $ts"
Write-ReportLine "Run by        : $env:USERDOMAIN\$env:USERNAME on $env:COMPUTERNAME"
Write-ReportLine "Baseline CSV supplied: $(if ($baseline.Count -gt 0) { "$BaselineCsv ($($baseline.Count) subcategories)" } else { 'no (current state captured only)' })"
Write-ReportLine ("=" * 78)
Write-ReportLine ""

$checkScript = {
    $out = [pscustomobject]@{ Entries = @(); Error = $null }
    try {
        $raw = (auditpol /get /category:* 2>&1 | Out-String)
        foreach ($line in ($raw -split "`r?`n")) {
            # Best-effort parse of "<subcategory name>  <guid>  <state>" lines.
            if ($line -match '^\s*(.+?)\s+\{[0-9a-fA-F\-]+\}\s+(.+?)\s*$') {
                $out.Entries += [pscustomobject]@{ Subcategory = $Matches[1].Trim(); State = $Matches[2].Trim() }
            }
        }
    } catch {
        $out.Error = $_.Exception.Message
    }
    $out
}

$systems = 0; $requiredDisabled = 0; $beyondBaseline = 0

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
            $results.Add([pscustomobject]@{ Timestamp = $ts; CheckName = 'Audit-Policy'; Target = $comp; Result = 'Fail'; Detail = "Could not run auditpol: $($data.Error)" })
            Write-ReportLine "auditpol: ERROR ($($data.Error)) (Fail)"
        } elseif ($data.Entries.Count -eq 0) {
            $overallExitCode = 1
            $results.Add([pscustomobject]@{ Timestamp = $ts; CheckName = 'Audit-Policy'; Target = $comp; Result = 'Warning'; Detail = 'No category/subcategory lines parsed from auditpol output -- verify the parser against this host''s locale/format (see card Section 5.2)' })
            Write-ReportLine "auditpol: no entries parsed (Warning -- verify parser/locale)"
        } else {
            Write-ReportLine "Parsed $($data.Entries.Count) category/subcategory line(s)."
            # Required-baseline check.
            if ($baseline.Count -gt 0) {
                foreach ($req in $baseline) {
                    $match = $data.Entries | Where-Object { $_.Subcategory -ieq $req } | Select-Object -First 1
                    if (-not $match) {
                        $requiredDisabled++
                        $overallExitCode = 1
                        $results.Add([pscustomobject]@{ Timestamp = $ts; CheckName = 'Audit-Policy'; Target = "${comp} : $req"; Result = 'Fail'; Detail = 'Required auditable subcategory not found in auditpol output' })
                        Write-ReportLine "Required subcategory '$req': NOT FOUND (Fail)"
                    } elseif ($match.State -match 'No Auditing') {
                        $requiredDisabled++
                        $overallExitCode = 1
                        $results.Add([pscustomobject]@{ Timestamp = $ts; CheckName = 'Audit-Policy'; Target = "${comp} : $req"; Result = 'Fail'; Detail = "Required auditable subcategory is '$($match.State)' -- generation disabled" })
                        Write-ReportLine "Required subcategory '$req': $($match.State) (Fail -- disabled)"
                    } else {
                        $results.Add([pscustomobject]@{ Timestamp = $ts; CheckName = 'Audit-Policy'; Target = "${comp} : $req"; Result = 'Pass'; Detail = "Enabled ($($match.State))" })
                        Write-ReportLine "Required subcategory '$req': $($match.State) (Pass)"
                    }
                }
                # Beyond-baseline check: enabled subcategories not on the approved list.
                foreach ($e in $data.Entries) {
                    if ($e.State -notmatch 'No Auditing') {
                        $isBaseline = $baseline | Where-Object { $_ -ieq $e.Subcategory }
                        if (-not $isBaseline) {
                            $beyondBaseline++
                            $overallExitCode = 1
                            $results.Add([pscustomobject]@{ Timestamp = $ts; CheckName = 'Audit-Policy'; Target = "${comp} : $($e.Subcategory)"; Result = 'Warning'; Detail = "Auditing enabled ($($e.State)) but subcategory is not on the approved baseline -- confirm it is expected" })
                            Write-ReportLine "Beyond-baseline: '$($e.Subcategory)' = $($e.State) (Warning)"
                        }
                    }
                }
            } else {
                Write-ReportLine "No baseline CSV supplied -- current state captured for reference only (no pass/fail evaluation)."
                foreach ($e in $data.Entries) {
                    if ($e.State -notmatch 'No Auditing') {
                        Write-ReportLine "  Enabled: $($e.Subcategory) = $($e.State)"
                    }
                }
            }
        }
    } catch {
        $overallExitCode = 1
        $results.Add([pscustomobject]@{ Timestamp = $ts; CheckName = 'Audit-Policy'; Target = $comp; Result = 'Fail'; Detail = "Could not query host: $($_.Exception.Message)" })
        Write-ReportLine "ERROR: could not query ${comp}: $($_.Exception.Message)"
    }
    Write-ReportLine ""
}

Write-ReportLine ("=" * 78)
Write-ReportLine "SUMMARY"
Write-ReportLine ("=" * 78)
Write-ReportLine ($results | Format-Table Timestamp, Target, CheckName, Result, Detail -AutoSize -Wrap | Out-String -Width 240)
Write-ReportLine "Totals: $requiredDisabled required subcategory finding(s); $beyondBaseline beyond-baseline finding(s)."

Write-Host "Audit-policy sweep complete. $systems systems / $requiredDisabled with required category disabled / $beyondBaseline beyond-baseline categories. Report: $OutputPath"

$results
exit $overallExitCode