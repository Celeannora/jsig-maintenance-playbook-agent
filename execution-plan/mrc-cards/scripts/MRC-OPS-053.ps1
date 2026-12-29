<#
.SYNOPSIS
    Detects silent log sources on the Splunk side: expected sources that have not reported data
    within a staleness window, or that have not reported any data at all.

.DESCRIPTION
    Automates MRC-OPS-053 -- Silent log-source detection (Splunk side) (weekly task,
    execution-plan/mrc-cards/ops/MRC-OPS-053.md).

    This check runs against the Splunk platform (not a host fleet), so it does NOT take -ComputerName.
    It loads the expected log sources from -ExpectedSourceList (a CSV whose Source column lists the
    source/host names as Splunk sees them), then issues a single Splunk REST search that returns the
    most-recent event time per host over a lookback window:

        search index=* earliest=-<LookbackDays>d | stats max(_time) as lastTime by host

    For each expected source it then classifies:
      * OK            -- last event is within -StaleHours of now (Pass);
      * silent        -- the source reported data in the lookback window, but the most recent event
                         is older than -StaleHours (Warning);
      * no-data-at-all -- the source reported NO data within the lookback window (Warning).

    Authentication: provide either -SplunkToken (a Splunk bearer token; sent as
    "Authorization: Splunk <token>") or -Credential (a PSCredential; sent as HTTP Basic auth). No
    credential is ever embedded in the script. TLS certificate validation is LEFT ON: the Splunk
    server's certificate must be trusted by the account running this script (for a self-signed lab
    cert, trust it deliberately rather than bypassing validation).

    This script is READ-ONLY. It runs a search and reads results; it never creates/modifies/deletes
    any Splunk input, saved search, user, or configuration.

.PARAMETER ExpectedSourceList
    Required path to a CSV whose header includes a "Source" column listing the expected log
    sources (host names as Splunk sees them, matching the search's "host" field).

.PARAMETER SplunkUri
    Required base URI of the Splunk management REST endpoint, e.g. https://splunk.example.mil:8089.

.PARAMETER SplunkToken
    Optional Splunk bearer token (recommended). Sent as "Authorization: Splunk <token>".

.PARAMETER Credential
    Optional PSCredential for HTTP Basic auth (used only if -SplunkToken is not supplied).

.PARAMETER StaleHours
    Hours of no data after which a source is considered "silent". Default 48.

.PARAMETER LookbackDays
    Days of history the search looks back over to find each source's most recent event. Default 30.

.PARAMETER OutputPath
    Path to write the combined report file. Defaults to
    .\reports\MRC-OPS-053_<yyyyMMdd-HHmmss>.txt (created if it does not exist).

.EXAMPLE
    .\MRC-OPS-053.ps1 -ExpectedSourceList .\reports\expected-log-sources.csv -SplunkUri https://splunk.example.mil:8089 -SplunkToken $token -StaleHours 48
    Checks the expected sources for silence on the given Splunk instance.

.NOTES
    MRC ID     : MRC-OPS-053 -- Silent log-source detection (Splunk side)
    Card       : ../ops/MRC-OPS-053.md
    Frequency  : Weekly
    Baseline   : Security Tooling / Splunk (per AGENTS.md rule 8)
    Requires   : reachable Splunk REST endpoint (-SplunkUri) plus -SplunkToken or -Credential; a CSV
                 of expected sources. The search "index=* ... | stats max(_time) by host" can be
                 expensive on large deployments -- consider replacing it with a tstats/accelerated
                 variant tuned to this environment (see card Section 5.2).
    Exit codes : 0 = every expected source reported data within -StaleHours, the search completed,
                 and the configuration was complete. 1 = any silent or no-data source, the search
                 failed/timed out, or the configuration (source list / Splunk URI / auth) is missing.

    SAFETY DISCLAIMER: Provided as a starting point for the stated baseline environment. Not
    validated against a live production system in this repository. A human must review this
    script's logic -- especially the SPL (field names, index scope, host-vs-source matching) and the
    REST polling -- against this organization's Splunk deployment, and test it in a non-production
    environment before operational use, per the organization's own change-control process. This
    script never modifies Splunk configuration.
#>

[CmdletBinding()]
param(
    [Parameter(Mandatory = $false)]
    [string] $ExpectedSourceList,

    [Parameter(Mandatory = $false)]
    [string] $SplunkUri,

    [Parameter(Mandatory = $false)]
    [string] $SplunkToken,

    [Parameter(Mandatory = $false)]
    [PSCredential] $Credential,

    [Parameter(Mandatory = $false)]
    [int] $StaleHours = 48,

    [Parameter(Mandatory = $false)]
    [int] $LookbackDays = 30,

    [Parameter(Mandatory = $false)]
    [string] $OutputPath = ".\reports\MRC-OPS-053_$(Get-Date -Format 'yyyyMMdd-HHmmss').txt"
)

$ErrorActionPreference = 'Stop'
$results = New-Object System.Collections.Generic.List[object]
$overallExitCode = 0

function Write-ReportLine { param([string] $Line) Add-Content -LiteralPath $OutputPath -Value $Line -Encoding UTF8 }

$outDir = Split-Path -Path $OutputPath -Parent
if ($outDir -and -not (Test-Path -LiteralPath $outDir)) { New-Item -ItemType Directory -Path $outDir -Force | Out-Null }
New-Item -ItemType File -Path $OutputPath -Force | Out-Null

$ts = Get-Date -Format 'yyyy-MM-dd HH:mm:ss zzz'

Write-ReportLine "MRC-OPS-053 -- Silent log-source detection (Splunk side)"
Write-ReportLine "Run timestamp : $ts"
Write-ReportLine "Run by        : $env:USERDOMAIN\$env:USERNAME on $env:COMPUTERNAME"
Write-ReportLine ("=" * 78)
Write-ReportLine ""

# --- Configuration validation -------------------------------------------------------------
$configProblem = @()
if (-not $ExpectedSourceList) { $configProblem += '-ExpectedSourceList is required' }
elseif (-not (Test-Path -LiteralPath $ExpectedSourceList)) { $configProblem += "-ExpectedSourceList '$ExpectedSourceList' not found" }
if (-not $SplunkUri) { $configProblem += '-SplunkUri is required' }
if (-not $SplunkToken -and -not $Credential) { $configProblem += 'authentication is required (-SplunkToken or -Credential)' }

if ($configProblem.Count -gt 0) {
    $overallExitCode = 1
    foreach ($p in $configProblem) {
        $results.Add([pscustomobject]@{ Timestamp = $ts; CheckName = 'Config'; Target = 'splunk'; Result = 'Fail'; Detail = $p })
        Write-ReportLine "CONFIG: $p (Fail)"
    }
    Write-ReportLine ""
    Write-Host "Silent-source check NOT RUN -- configuration incomplete. Report: $OutputPath"
    $results
    exit $overallExitCode
}

# --- Load expected sources ----------------------------------------------------------------
$expected = @(Import-Csv -LiteralPath $ExpectedSourceList | ForEach-Object { ($_.Source).Trim() } | Where-Object { $_ })
Write-ReportLine "Expected sources: $($expected.Count) (from $ExpectedSourceList)"
Write-ReportLine "StaleHours=$StaleHours  LookbackDays=$LookbackDays  SplunkUri=$SplunkUri"
Write-ReportLine ""

# --- Build auth header --------------------------------------------------------------------
$headers = @{}
if ($SplunkToken) {
    $headers['Authorization'] = "Splunk $SplunkToken"
} else {
    $pair = "$($Credential.UserName):$($Credential.GetNetworkCredential().Password)"
    $b64 = [Convert]::ToBase64String([Text.Encoding]::UTF8.GetBytes($pair))
    $headers['Authorization'] = "Basic $b64"
}

# --- Run the Splunk search ----------------------------------------------------------------
$unixEpochUtc = [DateTime]::new(1970, 1, 1, 0, 0, 0, [DateTimeKind]::Utc)
$nowUtc = [DateTime]::UtcNow
$cutoffUtc = $nowUtc.AddHours(-$StaleHours)
$hostLastSeen = @{}

try {
    $searchSPL = "search index=* earliest=-$($LookbackDays)d | stats max(_time) as lastTime by host"
    Write-ReportLine "SPL: $searchSPL"
    $jobResp = Invoke-RestMethod -Uri "$SplunkUri/services/search/jobs" -Method Post -Headers $headers -Body @{ search = $searchSPL } -ErrorAction Stop
    $sid = $jobResp.sid
    Write-ReportLine "Search job started: $sid"

    $timeoutSeconds = 180
    $elapsed = 0
    do {
        Start-Sleep -Seconds 3
        $elapsed += 3
        $status = Invoke-RestMethod -Uri "$SplunkUri/services/search/jobs/$sid" -Headers $headers -ErrorAction Stop
        if ($elapsed -ge $timeoutSeconds) { throw "Splunk search '$sid' did not finalize within $timeoutSeconds seconds." }
    } while ($status.dispatchState -ne 'FINALIZED')

    $resultsResp = Invoke-RestMethod -Uri "$SplunkUri/services/search/jobs/$sid/results?output=json&count=0" -Headers $headers -ErrorAction Stop
    foreach ($row in $resultsResp.results) {
        if ($row.host -and ($null -ne $row.lastTime)) {
            $hostLastSeen[$row.host.ToLowerInvariant()] = [double]$row.lastTime
        }
    }
    Write-ReportLine "Search returned $($hostLastSeen.Count) host(s) with data in the last $LookbackDays day(s)."
    Write-ReportLine ""
} catch {
    $overallExitCode = 1
    $results.Add([pscustomobject]@{ Timestamp = $ts; CheckName = 'Splunk-Search'; Target = $SplunkUri; Result = 'Fail'; Detail = "Splunk search failed: $($_.Exception.Message)" })
    Write-ReportLine "Splunk search: ERROR ($($_.Exception.Message)) (Fail)"
    Write-Host "Silent-source check FAILED -- could not complete Splunk search. Report: $OutputPath"
    $results
    exit $overallExitCode
}

# --- Classify each expected source --------------------------------------------------------
$silent = 0; $noData = 0
foreach ($src in $expected) {
    $key = $src.ToLowerInvariant()
    if ($hostLastSeen.ContainsKey($key)) {
        $lastEpoch = $hostLastSeen[$key]
        $lastSeenUtc = $unixEpochUtc.AddSeconds($lastEpoch)
        if ($lastSeenUtc -lt $cutoffUtc) {
            $silent++
            $overallExitCode = 1
            $results.Add([pscustomobject]@{ Timestamp = $ts; CheckName = 'Silent-Source'; Target = $src; Result = 'Warning'; Detail = "Last event $lastSeenUtc (UTC) -- older than $StaleHours hours (SILENT)" })
            Write-ReportLine "Source '$src': last event $lastSeenUtc UTC -- SILENT (>$StaleHours h) (Warning)"
        } else {
            $results.Add([pscustomobject]@{ Timestamp = $ts; CheckName = 'Silent-Source'; Target = $src; Result = 'Pass'; Detail = "Last event $lastSeenUtc (UTC) -- within $StaleHours hours" })
            Write-ReportLine "Source '$src': last event $lastSeenUtc UTC (Pass)"
        }
    } else {
        $noData++
        $overallExitCode = 1
        $results.Add([pscustomobject]@{ Timestamp = $ts; CheckName = 'Silent-Source'; Target = $src; Result = 'Warning'; Detail = "No data at all in the last $LookbackDays day(s) -- NO-DATA-AT-ALL" })
        Write-ReportLine "Source '$src': no data in last $LookbackDays day(s) (Warning -- no-data-at-all)"
    }
}

Write-ReportLine ""
Write-ReportLine ("=" * 78)
Write-ReportLine "SUMMARY"
Write-ReportLine ("=" * 78)
Write-ReportLine ($results | Format-Table Timestamp, Target, CheckName, Result, Detail -AutoSize -Wrap | Out-String -Width 240)
Write-ReportLine "Totals: $silent silent (> $StaleHours h); $noData no-data-at-all (of $($expected.Count) expected sources)."

Write-Host "Silent-source check complete. $($expected.Count) expected sources / $silent silent (> $StaleHours hours) / $noData no-data-at-all. Report: $OutputPath"

$results
exit $overallExitCode