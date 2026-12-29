<#
.SYNOPSIS
    Audits SYSVOL script folders (logon scripts and per-GPO user/computer scripts) by hashing every
    script file and comparing against an approved baseline, reporting added / removed / modified.

.DESCRIPTION
    Automates MRC-OPS-056 -- SYSVOL script-folder content audit (monthly task,
    execution-plan/mrc-cards/ops/MRC-OPS-056.md).

    Given -SysvolPath (e.g. \\<domain>\SYSVOL\<domain>), this script enumerates:
      * the logon-scripts folder  (<SysvolPath>\scripts); and
      * each GPO's user/computer script folders (<SysvolPath>\Policies\{GPO}\User\Scripts\... and
        ...\Machine\Scripts\...).
    It computes a SHA256 hash of every script file and compares the resulting map (relative path ->
    hash) against an approved baseline JSON file (-BaselineFile):
      * first run: if -BaselineFile is omitted, or points at an empty/nonexistent path, the script
        CREATES the baseline from the current state and exits 0 (re-run afterwards to compare);
      * later runs: it reports ADDED (new), REMOVED, and MODIFIED (hash changed) files.

    NOTE: this script is READ-ONLY with respect to SYSVOL / the audited system -- it never writes,
    modifies, or deletes anything under -SysvolPath. The only file it writes is its own baseline JSON
    (-BaselineFile) and the report (-OutputPath). Refreshing the baseline to a newly approved state
    is a deliberate act (card Section 5.1 step 5), not something this script does automatically.

.PARAMETER SysvolPath
    Required path to the domain's SYSVOL share, e.g. \\<domain>\SYSVOL\<domain>. No default is
    embedded (domain-specific); you must supply it.

.PARAMETER BaselineFile
    Optional path to the approved-baseline JSON file. Omit (or point at an empty/new path) on the
    first run to create the baseline; supply it on later runs to compare.

.PARAMETER OutputPath
    Path to write the combined report file. Defaults to
    .\reports\MRC-OPS-056_<yyyyMMdd-HHmmss>.txt (created if it does not exist).

.EXAMPLE
    .\MRC-OPS-056.ps1 -SysvolPath "\\corp.example.mil\SYSVOL\corp.example.mil" -BaselineFile .\reports\MRC-OPS-056-baseline.json
    First run creates the baseline; later runs compare against it.

.NOTES
    MRC ID     : MRC-OPS-056 -- SYSVOL script-folder content audit
    Card       : ../ops/MRC-OPS-056.md
    Frequency  : Monthly
    Baseline   : Active Directory / Domain Controllers / SYSVOL (per AGENTS.md rule 8)
    Requires   : read access to the domain SYSVOL share and the Active Directory module's view of the
                 central store (Policies folder); Get-FileHash.
    Exit codes : 0 = content matches the approved baseline exactly (or the baseline was just created).
                 1 = any added / removed / modified script, or SYSVOL could not be read.

    SAFETY DISCLAIMER: Provided as a starting point for the stated baseline environment. Not
    validated against a live production system in this repository. A human must review this
    script's logic -- especially which folders count as "script folders" and the baseline format --
    and test it in a non-production environment before operational use, per the organization's own
    change-control process. This script never modifies SYSVOL.
#>

[CmdletBinding()]
param(
    [Parameter(Mandatory = $true)]
    [string] $SysvolPath,

    [Parameter(Mandatory = $false)]
    [string] $BaselineFile,

    [Parameter(Mandatory = $false)]
    [string] $OutputPath = ".\reports\MRC-OPS-056_$(Get-Date -Format 'yyyyMMdd-HHmmss').txt"
)

$ErrorActionPreference = 'Stop'
$results = New-Object System.Collections.Generic.List[object]
$overallExitCode = 0

function Write-ReportLine { param([string] $Line) Add-Content -LiteralPath $OutputPath -Value $Line -Encoding UTF8 }

$outDir = Split-Path -Path $OutputPath -Parent
if ($outDir -and -not (Test-Path -LiteralPath $outDir)) { New-Item -ItemType Directory -Path $outDir -Force | Out-Null }
New-Item -ItemType File -Path $OutputPath -Force | Out-Null

$ts = Get-Date -Format 'yyyy-MM-dd HH:mm:ss zzz'

Write-ReportLine "MRC-OPS-056 -- SYSVOL script-folder content audit"
Write-ReportLine "Run timestamp : $ts"
Write-ReportLine "Run by        : $env:USERDOMAIN\$env:USERNAME on $env:COMPUTERNAME"
Write-ReportLine "SysvolPath    : $SysvolPath"
Write-ReportLine "BaselineFile  : $(if ($BaselineFile) { $BaselineFile } else { '(not supplied)' })"
Write-ReportLine ("=" * 78)
Write-ReportLine ""

if (-not (Test-Path -LiteralPath $SysvolPath)) {
    $overallExitCode = 1
    $results.Add([pscustomobject]@{ Timestamp = $ts; CheckName = 'SYSVOL'; Target = $SysvolPath; Result = 'Fail'; Detail = 'SYSVOL path not reachable -- verify the path and read access' })
    Write-ReportLine "SYSVOL path not reachable (Fail)."
    Write-Host "SYSVOL script audit FAILED -- path not reachable. Report: $OutputPath"
    $results
    exit $overallExitCode
}

# --- Enumerate script files and hash them -------------------------------------------------
$current = @{}   # relative path -> hash
function Add-ScriptFolder {
    param([string] $Folder, [string] $BasePath)
    if (Test-Path -LiteralPath $Folder) {
        Get-ChildItem -LiteralPath $Folder -Recurse -File -ErrorAction SilentlyContinue | ForEach-Object {
            $rel = $_.FullName.Substring($BasePath.Length).TrimStart('\')
            try {
                $hash = (Get-FileHash -LiteralPath $_.FullName -Algorithm SHA256 -ErrorAction Stop).Hash
                $script:current[$rel] = $hash
            } catch {
                Write-ReportLine "  (could not hash $($_.FullName): $($_.Exception.Message))"
            }
        }
    }
}

$logonDir = Join-Path $SysvolPath 'scripts'
Add-ScriptFolder -Folder $logonDir -BasePath $SysvolPath

$policiesDir = Join-Path $SysvolPath 'Policies'
if (Test-Path -LiteralPath $policiesDir) {
    Get-ChildItem -LiteralPath $policiesDir -Directory -ErrorAction SilentlyContinue | ForEach-Object {
        Add-ScriptFolder -Folder (Join-Path $_.FullName 'User\Scripts') -BasePath $SysvolPath
        Add-ScriptFolder -Folder (Join-Path $_.FullName 'Machine\Scripts') -BasePath $SysvolPath
    }
}

Write-ReportLine "Enumerated $($current.Count) script file(s) under SYSVOL script folders."
Write-ReportLine ""

# --- Baseline handling --------------------------------------------------------------------
$baselineExists = $false
if ($BaselineFile -and (Test-Path -LiteralPath $BaselineFile)) {
    $raw = Get-Content -LiteralPath $BaselineFile -Raw -ErrorAction SilentlyContinue
    if ($raw -and $raw.Trim()) { $baselineExists = $true }
}

if (-not $baselineExists) {
    # Create the baseline from the current state.
    if ($BaselineFile) {
        $current | ConvertTo-Json | Set-Content -LiteralPath $BaselineFile -Encoding UTF8
        $results.Add([pscustomobject]@{ Timestamp = $ts; CheckName = 'SYSVOL-Baseline'; Target = $BaselineFile; Result = 'Pass'; Detail = "Baseline CREATED from current state ($($current.Count) script(s)) -- re-run later to compare" })
        Write-ReportLine "Baseline created at $BaselineFile ($($current.Count) script(s)). Re-run with -BaselineFile to compare."
        Write-Host "SYSVOL script audit complete. $($current.Count) scripts / 0 changed / 0 new (baseline created). Report: $OutputPath"
        $results
        exit 0
    } else {
        $results.Add([pscustomobject]@{ Timestamp = $ts; CheckName = 'SYSVOL-Baseline'; Target = 'n/a'; Result = 'Warning'; Detail = 'No -BaselineFile supplied -- current state enumerated but NOT compared (informational only)' })
        Write-ReportLine "No baseline supplied -- current state reported for reference only."
        foreach ($k in ($current.Keys | Sort-Object)) { Write-ReportLine "  $k" }
        Write-Host "SYSVOL script audit complete. $($current.Count) scripts / 0 changed / 0 new (no baseline -- informational). Report: $OutputPath"
        $results
        exit 0
    }
}

# --- Compare against baseline -------------------------------------------------------------
$baseline = @{}
$rawJson = Get-Content -LiteralPath $BaselineFile -Raw
$parsed = $rawJson | ConvertFrom-Json
if ($parsed) {
    $parsed.PSObject.Properties | ForEach-Object { $baseline[$_.Name] = $_.Value }
}

$added = 0; $removed = 0; $modified = 0
foreach ($rel in ($current.Keys | Sort-Object)) {
    if (-not $baseline.ContainsKey($rel)) {
        $added++
        $overallExitCode = 1
        $results.Add([pscustomobject]@{ Timestamp = $ts; CheckName = 'SYSVOL-Scripts'; Target = $rel; Result = 'Warning'; Detail = 'NEW script file (not in approved baseline) -- locate the change ticket and review content for suspicious commands' })
        Write-ReportLine "NEW:      $rel (Warning -- review)"
    } elseif ($baseline[$rel] -ne $current[$rel]) {
        $modified++
        $overallExitCode = 1
        $results.Add([pscustomobject]@{ Timestamp = $ts; CheckName = 'SYSVOL-Scripts'; Target = $rel; Result = 'Warning'; Detail = 'MODIFIED script file (hash changed vs approved baseline) -- locate the change ticket and review content' })
        Write-ReportLine "MODIFIED: $rel (Warning -- review)"
    }
}
foreach ($rel in ($baseline.Keys | Sort-Object)) {
    if (-not $current.ContainsKey($rel)) {
        $removed++
        $overallExitCode = 1
        $results.Add([pscustomobject]@{ Timestamp = $ts; CheckName = 'SYSVOL-Scripts'; Target = $rel; Result = 'Warning'; Detail = 'REMOVED script file (was in approved baseline, now gone) -- confirm the removal is authorized' })
        Write-ReportLine "REMOVED:  $rel (Warning -- confirm authorized)"
    }
}

Write-ReportLine ""
Write-ReportLine "Totals: $($current.Count) script(s) / $modified modified / $added new / $removed removed."
Write-ReportLine ("=" * 78)
Write-ReportLine "SUMMARY"
Write-ReportLine ("=" * 78)
Write-ReportLine ($results | Format-Table Timestamp, Target, CheckName, Result, Detail -AutoSize -Wrap | Out-String -Width 240)

Write-Host "SYSVOL script audit complete. $($current.Count) scripts / $modified changed / $added new. Report: $OutputPath"

$results
exit $overallExitCode