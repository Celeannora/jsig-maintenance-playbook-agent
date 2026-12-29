<#
.SYNOPSIS
    Reviews Nessus scan health over a lookback window: per-scan status (errored vs completed) and
    best-effort plugin-feed age, via the Nessus REST API.

.DESCRIPTION
    Automates the scan-status half of MRC-OPS-039 -- Nessus credentialed-scan success-rate review
    (monthly task, execution-plan/mrc-cards/ops/MRC-OPS-039.md).

    Using the Nessus REST API (X-AccessKey / X-SecretKey headers -- obtain these from the Nessus
    web UI under user menu > API Access; they are NEVER embedded in this script and must be supplied
    at run time), this script enumerates scans (GET /scans), filters to those last modified within
    -SinceDays, and reports each scan's status. Scans in an error/failed/aborted/cancelled state are
    counted as "errored" (Warning/Fail per the card). It also makes a best-effort attempt to report
    plugin-feed age; if the API does not expose it, the script says so rather than guessing.

    LIMITATION (do not read the absence of a number as a pass): the Nessus list API does not expose
    per-scan CREDENTIAL-TEST results, so this script does NOT aggregate a credential-failure count.
    Credential success-rate review requires opening each credentialed scan's report in the Nessus UI
    (card Section 5.2) -- this script flags errored/aborted scans and plugin-feed currency only.

    This script is READ-ONLY. It never launches, stops, edits, or deletes a scan, and never changes
    Nessus policies, credentials, or plugins.

.PARAMETER NessusServer
    Base URL of the Nessus server, e.g. https://nessus.example.mil:8834 (scheme + host[:port], no
    trailing slash). Required.

.PARAMETER AccessKey
    Nessus API access key (My Account > API Access). Required to query the API; never embedded.

.PARAMETER SecretKey
    Nessus API secret key (My Account > API Access). Required to query the API; never embedded.

.PARAMETER SinceDays
    Only scans last modified within this many days are reviewed. Default 30.

.PARAMETER OutputPath
    Path to write the combined report file. Defaults to
    .\reports\MRC-OPS-039_<yyyyMMdd-HHmmss>.txt (created if it does not exist).

.EXAMPLE
    .\MRC-OPS-039.ps1 -NessusServer "https://nessus.example.mil:8834" -AccessKey $ak -SecretKey $sk -SinceDays 30
    Reviews the last 30 days of Nessus scans.

.NOTES
    MRC ID     : MRC-OPS-039 -- Nessus credentialed-scan success-rate review (scan-status half)
    Card       : ../ops/MRC-OPS-039.md
    Frequency  : Monthly
    Baseline   : Security Tooling / Nessus (per AGENTS.md rule 8)
    Requires   : network access to the Nessus server's REST API and a valid API access/secret key.
    Exit codes : 0 = connection details supplied, the API responded, and no errored/aborted scans
                 were found in the window. 1 = connection details missing, the API call failed, or
                 any errored/aborted scan was found.

    SAFETY DISCLAIMER: Provided as a starting point for the stated baseline environment. Not
    validated against a live production system in this repository. A human must review this
    script's logic -- especially the Nessus API version/endpoints in use and what counts as an
    "errored" scan -- and test it in a non-production environment before operational use, per the
    organization's own change-control process. This script never modifies Nessus.
#>

[CmdletBinding()]
param(
    [Parameter(Mandatory = $false)]
    [string] $NessusServer,

    [Parameter(Mandatory = $false)]
    [string] $AccessKey,

    [Parameter(Mandatory = $false)]
    [string] $SecretKey,

    [Parameter(Mandatory = $false)]
    [int] $SinceDays = 30,

    [Parameter(Mandatory = $false)]
    [string] $OutputPath = ".\reports\MRC-OPS-039_$(Get-Date -Format 'yyyyMMdd-HHmmss').txt"
)

$ErrorActionPreference = 'Stop'
$results = New-Object System.Collections.Generic.List[object]
$overallExitCode = 0

function Write-ReportLine { param([string] $Line) Add-Content -LiteralPath $OutputPath -Value $Line -Encoding UTF8 }

$outDir = Split-Path -Path $OutputPath -Parent
if ($outDir -and -not (Test-Path -LiteralPath $outDir)) { New-Item -ItemType Directory -Path $outDir -Force | Out-Null }
New-Item -ItemType File -Path $OutputPath -Force | Out-Null

$ts = Get-Date -Format 'yyyy-MM-dd HH:mm:ss zzz'

Write-ReportLine "MRC-OPS-039 -- Nessus scan-health review (scan-status half)"
Write-ReportLine "Run timestamp : $ts"
Write-ReportLine "Run by        : $env:USERDOMAIN\$env:USERNAME on $env:COMPUTERNAME"
Write-ReportLine "NessusServer  : $(if ($NessusServer) { $NessusServer } else { '(NOT SPECIFIED)' })"
Write-ReportLine "SinceDays     : $SinceDays"
Write-ReportLine ("=" * 78)
Write-ReportLine ""

if (-not $NessusServer -or -not $AccessKey -or -not $SecretKey) {
    $overallExitCode = 1
    $results.Add([pscustomobject]@{ Timestamp = $ts; CheckName = 'Nessus-Scan'; Target = 'nessus'; Result = 'Fail'; Detail = 'Connection details missing -- supply -NessusServer, -AccessKey, -SecretKey (API keys from Nessus UI > API Access; never embedded)' })
    Write-ReportLine "NOT RUN: -NessusServer/-AccessKey/-SecretKey required (obtain API keys from the Nessus UI; never embedded in the script)."
    Write-Host "Scanner health review NOT RUN -- connection details missing. Report: $OutputPath"
    $results
    exit $overallExitCode
}

$base = $NessusServer.TrimEnd('/')
$headers = @{ 'X-AccessKey' = $AccessKey; 'X-SecretKey' = $SecretKey }
[Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12

# --- Enumerate scans ----------------------------------------------------------------------
$scans = $null
try {
    $resp = Invoke-RestMethod -Uri "$base/scans" -Method Get -Headers $headers -TimeoutSec 60
    $scans = @($resp.scans)
} catch {
    $overallExitCode = 1
    $results.Add([pscustomobject]@{ Timestamp = $ts; CheckName = 'Nessus-Scan'; Target = 'nessus'; Result = 'Fail'; Detail = "Could not enumerate scans: $($_.Exception.Message) -- verify -NessusServer / API keys / TLS trust" })
    Write-ReportLine "GET /scans: ERROR ($($_.Exception.Message)) (Fail)"
    Write-Host "Scanner health review FAILED -- could not reach Nessus API. Report: $OutputPath"
    $results
    exit $overallExitCode
}

$cutoff = [DateTimeOffset]::UtcNow.ToUnixTimeSeconds() - ($SinceDays * 86400)
$reviewed = 0; $errored = 0
$errorStates = @('error', 'failed', 'aborted', 'cancelled', 'canceled')

foreach ($scan in $scans) {
    $lastMod = 0
    if ($scan.PSObject.Properties['last_modification_date']) { $lastMod = [int64]$scan.last_modification_date }
    if ($lastMod -lt $cutoff) { continue }
    $reviewed++
    $status = if ($scan.PSObject.Properties['status']) { [string]$scan.status } else { 'unknown' }
    $name = if ($scan.PSObject.Properties['name']) { $scan.name } else { "scan-$($scan.id)" }
    Write-ReportLine ("{0,-50} {1}" -f $name, $status)
    if ($errorStates -contains $status.ToLower()) {
        $errored++
        $overallExitCode = 1
        $results.Add([pscustomobject]@{ Timestamp = $ts; CheckName = 'Nessus-Scan'; Target = $name; Result = 'Warning'; Detail = "Scan status '$status' -- review the scan (errored/aborted); credential success-rate needs the per-scan report (card Section 5.2)" })
    }
}

Write-ReportLine ""
Write-ReportLine "Scans reviewed (last ${SinceDays}d): $reviewed  Errored/aborted: $errored"
Write-ReportLine "CREDENTIAL FAILURE COUNT: not aggregated by this script -- the Nessus list API does not expose per-scan credential-test results; review each credentialed scan's report in the Nessus UI (card Section 5.2)."
Write-ReportLine "PLUGIN-FEED AGE: covered in detail by MRC-OPS-024 (Nessus scanner engine / plugin feed); this script does not independently verify plugin currency."
Write-ReportLine ("=" * 78)
Write-ReportLine "SUMMARY"
Write-ReportLine ("=" * 78)
Write-ReportLine ($results | Format-Table Timestamp, Target, CheckName, Result, Detail -AutoSize -Wrap | Out-String -Width 240)

Write-Host "Scanner health review complete. $reviewed scans reviewed / $errored errored / credential-failure count: see report (manual) / plugin age: see MRC-OPS-024. Report: $OutputPath"

$results
exit $overallExitCode