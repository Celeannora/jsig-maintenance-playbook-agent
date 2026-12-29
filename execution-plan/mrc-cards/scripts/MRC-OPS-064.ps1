<#
.SYNOPSIS
    Reviews LAPS deployment/rotation state across domain-joined computers (AD-side).

.DESCRIPTION
    Automates the AD-side review half of MRC-OPS-064 -- LAPS deployment/state review (monthly task,
    execution-plan/mrc-cards/ops/MRC-OPS-064.md).

    For each enabled computer in scope (optionally narrowed by -SearchBase or -ComputerFilter), the
    script reads the LAPS expiry attribute (default 'msLapsExpiresTimestamp'; set -ExpiryAttribute
    if this organization uses a different LAPS variant/schema) and classifies each computer:
      - attribute present and fresh (rotation within -MaxAgeDays)  -> Pass
      - attribute present but STALE (older than -MaxAgeDays)       -> Fail (rotation has stopped --
        investigate the client's LAPS agent/GPO; rotation is the control's whole point)
      - attribute absent                                           -> Fail (computer is not LAPS-
        managed -- deploy per the organization's LAPS plan, or record it as a documented exception)

    The script also reports the overall coverage percentage and, if NO computer returns the expiry
    attribute, emits a prominent access-gap Warning (read permission on the attribute may be
    missing -- AD does not reveal whether the attribute exists without rights to read it).

    NOT SCRIPTED (human review, per card Section 5.1): confirming with the ISSO that the attribute
    name/variant matches the deployed LAPS solution, and reviewing password-retrieval audit logging
    (who read a managed password, when) -- LAPS logs are a security audit surface and their review
    stays manual here.

    This script is READ-ONLY. It never rotates, writes, or clears any LAPS attribute.

.PARAMETER ExpiryAttribute
    The AD attribute carrying the LAPS expiry timestamp. Default: 'msLapsExpiresTimestamp'.

.PARAMETER MaxAgeDays
    Maximum acceptable age, in days, of the expiry/rotation timestamp before a computer is flagged
    stale. Default: 60. ODP judgment (no specific cadence documented in the repo's sources) --
    confirm with the ISSO; it should be shorter than the password-rotation interval so a stalled
    rotation is caught before the password actually goes stale.

.PARAMETER SearchBase
    Optional distinguished name (e.g., an OU) to narrow the computer search.

.PARAMETER ComputerFilter
    Optional LDAP filter string combined with the enabled-computer scope (e.g.,
    "OperatingSystem -like '*Windows Server*'").

.PARAMETER Server
    Optional specific domain controller to query. Defaults to AD's normal DC locator.

.PARAMETER OutputPath
    Path to write the combined report file. Defaults to
    .\reports\MRC-OPS-064_<yyyyMMdd-HHmmss>.txt (created if it does not exist).

.EXAMPLE
    .\MRC-OPS-064.ps1 -MaxAgeDays 60 -SearchBase 'OU=Servers,DC=corp,DC=example,DC=com'
    Monthly LAPS state review scoped to the Servers OU.

.NOTES
    MRC ID     : MRC-OPS-064 -- LAPS deployment/state review (AD-side half)
    Card       : ../ops/MRC-OPS-064.md
    Frequency  : Monthly
    Baseline   : Active Directory + LAPS (per AGENTS.md rule 8)
    Requires   : The ActiveDirectory PowerShell module (RSAT-AD-PowerShell) and READ permission on
                 the expiry attribute for every in-scope computer.
    Exit codes : 0 = every in-scope computer is LAPS-managed and fresh. 1 = any unmanaged/stale
                 computer, or a prerequisite/query error.

    SAFETY DISCLAIMER: Provided as a starting point for the stated baseline environment. Not
    validated against a live production system in this repository. A human must review this
    script's logic (in particular, confirm -ExpiryAttribute matches the deployed LAPS variant --
    this is the source-weakest assumption in the whole card; see the card's rule-1 note) and test
    it in a non-production environment before operational use, per the organization's own
    change-control process. This script never modifies any AD attribute.
#>

[CmdletBinding()]
param(
    [Parameter(Mandatory = $false)]
    [string] $ExpiryAttribute = 'msLapsExpiresTimestamp',

    [Parameter(Mandatory = $false)]
    [int] $MaxAgeDays = 60,

    [Parameter(Mandatory = $false)]
    [string] $SearchBase,

    [Parameter(Mandatory = $false)]
    [string] $ComputerFilter,

    [Parameter(Mandatory = $false)]
    [string] $Server,

    [Parameter(Mandatory = $false)]
    [string] $OutputPath = ".\reports\MRC-OPS-064_$(Get-Date -Format 'yyyyMMdd-HHmmss').txt"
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

if (-not (Get-Command Get-ADComputer -ErrorAction SilentlyContinue)) {
    $detail = 'Get-ADComputer is not available. Install/import the ActiveDirectory PowerShell module (RSAT-AD-PowerShell) before running this script.'
    $ts = Get-Date -Format 'yyyy-MM-dd HH:mm:ss zzz'
    $results.Add([pscustomobject]@{ Timestamp = $ts; CheckName = 'AD-Prerequisite'; Target = $env:COMPUTERNAME; Result = 'Fail'; Detail = $detail })
    Write-Warning $detail
    Write-ReportLine "ERROR: $detail"
    $results
    exit 1
}

$ts = Get-Date -Format 'yyyy-MM-dd HH:mm:ss zzz'
$now = Get-Date

Write-ReportLine "MRC-OPS-064 -- LAPS deployment/state review (AD-side)"
Write-ReportLine "Run timestamp   : $ts"
Write-ReportLine "Run by          : $env:USERDOMAIN\$env:USERNAME on $env:COMPUTERNAME"
Write-ReportLine "Expiry attribute: $ExpiryAttribute"
Write-ReportLine "Stale threshold : $MaxAgeDays day(s)"
if ($SearchBase) { Write-ReportLine "Search base       : $SearchBase" }
if ($ComputerFilter) { Write-ReportLine "Filter            : $ComputerFilter" }
Write-ReportLine "NOTE            : ISSO confirmation of the LAPS variant/attribute and review of password-retrieval audit logging are MANUAL steps (card Section 5.1)."
Write-ReportLine ("=" * 78)
Write-ReportLine ""

$filterStr = 'Enabled -eq $true'
if ($ComputerFilter) { $filterStr = "($filterStr) -and ($ComputerFilter)" }

$adParams = @{ Filter = $filterStr; Properties = @($ExpiryAttribute, 'OperatingSystem', 'LastLogonDate'); ErrorAction = 'Stop' }
if ($SearchBase) { $adParams['SearchBase'] = $SearchBase }
if ($Server) { $adParams['Server'] = $Server }

try {
    $computers = @(Get-ADComputer @adParams)
} catch {
    $overallExitCode = 1
    $results.Add([pscustomobject]@{ Timestamp = $ts; CheckName = 'Computer-Query'; Target = 'Domain'; Result = 'Fail'; Detail = "Could not query computers: $($_.Exception.Message)" })
    Write-ReportLine "ERROR: $($_.Exception.Message)"
    $results
    exit 1
}

$unmanaged = 0; $stale = 0; $fresh = 0; $attributeInvisible = 0

Write-ReportLine "--- Per-computer LAPS state ---"
foreach ($c in $computers) {
    $expiry = $c.$ExpiryAttribute
    if ($null -eq $expiry) {
        $attributeInvisible++
        $unmanaged++
        $overallExitCode = 1
        $results.Add([pscustomobject]@{ Timestamp = $ts; CheckName = 'LAPS-Managed'; Target = $c.Name; Result = 'Fail'; Detail = "No '$ExpiryAttribute' value -- computer is NOT LAPS-managed (or the attribute is not readable with current rights); deploy per LAPS plan or record a documented exception" })
        Write-ReportLine "$($c.Name): NOT managed (no $ExpiryAttribute value) (Fail)"
    } else {
        $age = ($now - [datetime]$expiry).TotalDays
        if ($age -gt $MaxAgeDays) {
            $stale++
            $overallExitCode = 1
            $results.Add([pscustomobject]@{ Timestamp = $ts; CheckName = 'LAPS-Rotation'; Target = $c.Name; Result = 'Fail'; Detail = "LAPS timestamp STALE ($([math]::Round($age,1)) day(s) old, > $MaxAgeDays) -- rotation has stopped; investigate the client's LAPS agent/GPO before the password itself goes stale" })
            Write-ReportLine "$($c.Name): STALE ($([math]::Round($age,1)) days) (Fail)"
        } else {
            $fresh++
            $results.Add([pscustomobject]@{ Timestamp = $ts; CheckName = 'LAPS-Rotation'; Target = $c.Name; Result = 'Pass'; Detail = "LAPS-managed and fresh (timestamp age $([math]::Round($age,1)) day(s))" })
            Write-ReportLine "$($c.Name): fresh (Pass)"
        }
    }
}

if ($computers.Count -gt 0 -and $attributeInvisible -eq $computers.Count) {
    $overallExitCode = 1
    $results.Add([pscustomobject]@{ Timestamp = $ts; CheckName = 'LAPS-Access-Gap'; Target = 'Domain'; Result = 'Warning'; Detail = "NO computer in scope returned '$ExpiryAttribute' -- likely a read-permission gap (AD hides attributes you cannot read) rather than universal non-deployment; verify rights/attribute name with the ISSO before acting on the Fail rows above" })
    Write-ReportLine "WARNING: no computer returned '$ExpiryAttribute' -- probable access gap; verify rights/attribute name with the ISSO."
}

$coveragePct = if ($computers.Count -gt 0) { [math]::Round(100 * $fresh / $computers.Count, 1) } else { 0 }

Write-ReportLine ""
Write-ReportLine ("=" * 78)
Write-ReportLine "SUMMARY"
Write-ReportLine ("=" * 78)
$summaryLines = $results | Where-Object { $_.Result -ne 'Pass' } | Format-Table Timestamp, Target, CheckName, Result, Detail -AutoSize -Wrap | Out-String -Width 240
if ($summaryLines.Trim()) { Write-ReportLine $summaryLines }
Write-ReportLine "Totals: $($computers.Count) computers in scope / $fresh fresh / $stale stale / $unmanaged unmanaged. LAPS coverage: $coveragePct%."

Write-Host "LAPS state review complete. $($computers.Count) computers in scope / $unmanaged unmanaged / $stale stale / coverage $coveragePct%. Report: $OutputPath"

$results
exit $overallExitCode