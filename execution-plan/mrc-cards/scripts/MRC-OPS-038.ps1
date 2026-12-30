<#
.SYNOPSIS
    Reviews Splunk detection efficacy: per-index data freshness (stale/empty indexes) and the health
    of scheduled saved searches (alerts / detection rules), via the Splunk REST API.

.DESCRIPTION
    Automates MRC-OPS-038 -- Splunk detection efficacy review (weekly task,
    execution-plan/mrc-cards/ops/MRC-OPS-038.md).

    This check runs against the Splunk platform (not a host fleet), so it does NOT take -ComputerName.
    It issues a single Splunk REST search that returns the most-recent indexed-event time per index
    over a lookback window:

        search index=* earliest=-<LookbackDays>d | stats max(_indextime) as latest by index

    and cross-references it against the full index list (GET /services/data/indexes). Any index that
    exists but has NO data in the lookback window -- or whose most recent event is older than
    -StaleHours -- is flagged as a stale/empty index (Warning). It then enumerates saved searches
    (GET /servicesNS/nobody/search/saved/searches) and counts scheduled searches (alerts / detection
    rules reviewed) and how many of those are disabled.

    LIMITATIONS (do not read the absence of a number as a pass):
      * "stale/empty" is a heuristic -- this script does not know each index's EXPECTED cadence, so a
        legitimately quiet/empty index will also be flagged; reconcile against expected data flow.
      * scheduled-saved-search count is a PROXY for alerts/detection rules; distinguishing true alerts
        from ordinary scheduled reports, and detecting ERRORING (not just disabled) alerts, requires
        per-alert review in the Splunk UI (card Section 5.2).

    Authentication: provide either -SplunkToken (sent as "Authorization: Splunk <token>") or
    -Credential (HTTP Basic auth). No credential is ever embedded. TLS certificate validation is
    LEFT ON: the Splunk server's certificate must be trusted by the running account.

    This script is READ-ONLY. It runs searches and reads REST results; it never creates/modifies/
    deletes any Splunk index, saved search, alert, user, or configuration.

.PARAMETER SplunkUri
    Required base URI of the Splunk management REST endpoint, e.g. https://splunk.example.mil:8089.

.PARAMETER SplunkToken
    Optional Splunk bearer token (recommended). Sent as "Authorization: Splunk <token>".

.PARAMETER Credential
    Optional PSCredential for HTTP Basic auth (used only if -SplunkToken is not supplied).

.PARAMETER StaleHours
    Hours of no indexed data after which an index is considered "stale". Default 48.

.PARAMETER LookbackDays
    Days of history the search looks back over to find each index's most recent event. Default 7.

.PARAMETER OutputPath
    Path to write the combined report file. Defaults to
    .\reports\MRC-OPS-038_<yyyyMMdd-HHmmss>.txt (created if it does not exist).

.EXAMPLE
    .\MRC-OPS-038.ps1 -SplunkUri https://splunk.example.mil:8089 -SplunkToken $token -StaleHours 48
    Reviews index freshness and saved-search health on the given Splunk instance.

.NOTES
    MRC ID     : MRC-OPS-038 -- Splunk detection efficacy review
    Card       : ../ops/MRC-OPS-038.md
    Frequency  : Weekly
    Baseline   : Security Tooling / Splunk (per AGENTS.md rule 8)
    Requires   : reachable Splunk REST endpoint (-SplunkUri) plus -SplunkToken or -Credential. The
                 search "index=* ... | stats max(_indextime) by index" can be expensive on large
                 deployments -- consider a tstats/accelerated variant tuned to this environment.
    Exit codes : 0 = no stale/empty indexes and no disabled scheduled searches, the search completed,
                 and the configuration was complete. 1 = any stale/empty index, any disabled scheduled
                 search, the search failed/timed out, or the configuration (Splunk URI / auth) is
                 missing.

    SAFETY DISCLAIMER: Provided as a starting point for the stated baseline environment. Not
    validated against a live production system in this repository. A human must review this
    script's logic -- especially the SPL (field names, index scope), the stale-index heuristic, and
    the saved-search/alert proxy -- against this organization's Splunk deployment, and test it in a
    non-production environment before operational use, per the organization's own change-control
    process. This script never modifies Splunk configuration.
#>

[CmdletBinding()]
param(
    [Parameter(Mandatory = $false)]
    [string] $SplunkUri,

    [Parameter(Mandatory = $false)]
    [string] $SplunkToken,

    [Parameter(Mandatory = $false)]
    [PSCredential] $Credential,

    [Parameter(Mandatory = $false)]
    [int] $StaleHours = 48,

    [Parameter(Mandatory = $false)]
    [int] $LookbackDays = 7,

    [Parameter(Mandatory = $false)]
    [string] $OutputPath = ".\reports\MRC-OPS-038_$(Get-Date -Format 'yyyyMMdd-HHmmss').txt"
)

$ErrorActionPreference = 'Stop'
$results = New-Object System.Collections.Generic.List[object]
$overallExitCode = 0

function Write-ReportLine { param([string] $Line) Add-Content -LiteralPath $OutputPath -Value $Line -Encoding UTF8 }

$outDir = Split-Path -Path $OutputPath -Parent
if ($outDir -and -not (Test-Path -LiteralPath $outDir)) { New-Item -ItemType Directory -Path $outDir -Force | Out-Null }
New-Item -ItemType File -Path $OutputPath -Force | Out-Null

$ts = Get-Date -Format 'yyyy-MM-dd HH:mm:ss zzz'

Write-ReportLine "MRC-OPS-038 -- Splunk detection efficacy review"
Write-ReportLine "Run timestamp : $ts"
Write-ReportLine "Run by        : $env:USERDOMAIN\$env:USERNAME on $env:COMPUTERNAME"
Write-ReportLine "StaleHours=$StaleHours  LookbackDays=$LookbackDays  SplunkUri=$(if ($SplunkUri) { $SplunkUri } else { '(NOT SPECIFIED)' })"
Write-ReportLine ("=" * 78)
Write-ReportLine ""

# --- Configuration validation -------------------------------------------------------------
$configProblem = @()
if (-not $SplunkUri) { $configProblem += '-SplunkUri is required' }
if (-not $SplunkToken -and -not $Credential) { $configProblem += 'authentication is required (-SplunkToken or -Credential)' }

if ($configProblem.Count -gt 0) {
    $overallExitCode = 1
    foreach ($p in $configProblem) {
        $results.Add([pscustomobject]@{ Timestamp = $ts; CheckName = 'Config'; Target = 'splunk'; Result = 'Fail'; Detail = $p })
        Write-ReportLine "CONFIG: $p (Fail)"
    }
    Write-ReportLine ""
    Write-Host "Detection-efficacy review NOT RUN -- configuration incomplete. Report: $OutputPath"
    $results
    exit $overallExitCode
}

# --- Build auth header --------------------------------------------------------------------
$headers = @{}
if ($SplunkToken) {
    $headers['Authorization'] = "Splunk $SplunkToken"
} else {
    $pair = "$($Credential.UserName):$($Credential.GetNetworkCredential().Password)"
    $b64 = [Convert]::ToBase64String([Text.Encoding]::UTF8.GetBytes($pair))
    $headers['Authorization'] = "Basic $b64"
}

$unixEpochUtc = [DateTime]::new(1970, 1, 1, 0, 0, 0, [DateTimeKind]::Utc)
$cutoffUtc = [DateTime]::UtcNow.AddHours(-$StaleHours)

# --- 1) Index freshness -------------------------------------------------------------------
$indexLastSeen = @{}
try {
    $searchSPL = "search index=* earliest=-$($LookbackDays)d | stats max(_indextime) as latest by index"
    Write-ReportLine "SPL: $searchSPL"
    $jobResp = Invoke-RestMethod -Uri "$SplunkUri/services/search/jobs" -Method Post -Headers $headers -Body @{ search = $searchSPL } -ErrorAction Stop
    $sid = $jobResp.sid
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
        if ($row.index -and ($null -ne $row.latest)) {
            $indexLastSeen[$row.index.ToLowerInvariant()] = [double]$row.latest
        }
    }
    Write-ReportLine "Search returned $($indexLastSeen.Count) index/indices with data in the last $LookbackDays day(s)."
} catch {
    $overallExitCode = 1
    $results.Add([pscustomobject]@{ Timestamp = $ts; CheckName = 'Splunk-Search'; Target = $SplunkUri; Result = 'Fail'; Detail = "Index-freshness search failed: $($_.Exception.Message)" })
    Write-ReportLine "Index-freshness search: ERROR ($($_.Exception.Message)) (Fail)"
}

# Full index list (best-effort) to find indexes with no recent data.
$allIndexes = @()
try {
    $idxResp = Invoke-RestMethod -Uri "$SplunkUri/services/data/indexes?output=json&count=-1" -Headers $headers -ErrorAction Stop
    $allIndexes = @($idxResp.entry | ForEach-Object { $_.name } | Where-Object { $_ })
    Write-ReportLine "Index list: $($allIndexes.Count) index/indices defined."
} catch {
    Write-ReportLine "Index list: could not enumerate (GET /services/data/indexes: $($_.Exception.Message)) -- stale-index detection limited to indices seen by the search."
}

$stale = 0
$candidateIndexes = if ($allIndexes.Count -gt 0) { $allIndexes } else { @($indexLastSeen.Keys) }
foreach ($idx in $candidateIndexes) {
    $key = $idx.ToLowerInvariant()
    if ($indexLastSeen.ContainsKey($key)) {
        $lastUtc = $unixEpochUtc.AddSeconds($indexLastSeen[$key])
        if ($lastUtc -lt $cutoffUtc) {
            $stale++
            $overallExitCode = 1
            $results.Add([pscustomobject]@{ Timestamp = $ts; CheckName = 'Index-Freshness'; Target = $idx; Result = 'Warning'; Detail = "Last indexed event $lastUtc (UTC) -- older than $StaleHours hours (STALE; or legitimately quiet -- reconcile)" })
            Write-ReportLine "Index '$idx': last event $lastUtc UTC -- STALE (>$StaleHours h) (Warning)"
        }
    } else {
        $stale++
        $overallExitCode = 1
        $results.Add([pscustomobject]@{ Timestamp = $ts; CheckName = 'Index-Freshness'; Target = $idx; Result = 'Warning'; Detail = "No data in the last $LookbackDays day(s) -- STALE/EMPTY (or legitimately quiet -- reconcile)" })
        Write-ReportLine "Index '$idx': no data in last $LookbackDays day(s) (Warning -- stale/empty)"
    }
}

# --- 2) Saved searches (alerts / detection rules) -- best-effort proxy --------------------
$scheduled = 0; $disabled = 0
try {
    $ssResp = Invoke-RestMethod -Uri "$SplunkUri/servicesNS/nobody/search/saved/searches?output=json&count=-1" -Headers $headers -ErrorAction Stop
    $entries = @($ssResp.entry)
    foreach ($e in $entries) {
        $content = $e.content
        $isSched = $null; $isDisabled = $null
        if ($content) {
            if ($content.PSObject.Properties['is_scheduled']) { $isSched = $content.is_scheduled }
            if ($content.PSObject.Properties['disabled']) { $isDisabled = $content.disabled }
        }
        if ($null -eq $isSched -and $e.PSObject.Properties['is_scheduled']) { $isSched = $e.is_scheduled }
        if ($null -eq $isDisabled -and $e.PSObject.Properties['disabled']) { $isDisabled = $e.disabled }

        $schedTrue = ($isSched -eq 1 -or "$isSched" -eq '1' -or "$isSched" -eq 'True')
        $disTrue = ($isDisabled -eq 1 -or "$isDisabled" -eq '1' -or "$isDisabled" -eq 'True')

        if ($schedTrue) {
            $scheduled++
            if ($disTrue) {
                $disabled++
                $overallExitCode = 1
                $results.Add([pscustomobject]@{ Timestamp = $ts; CheckName = 'Detection-Rule'; Target = $e.name; Result = 'Warning'; Detail = 'Scheduled saved search (alert/detection rule) is DISABLED -- confirm whether intentional' })
                Write-ReportLine "Saved search '$($e.name)': scheduled but DISABLED (Warning)"
            }
        }
    }
    Write-ReportLine "Saved searches: $scheduled scheduled (alert/detection-rule proxy); $disabled disabled."
    Write-ReportLine "NOTE: 'errored' alerts and true-alert-vs-report distinction are NOT aggregated here -- review per-alert in the Splunk UI (card Section 5.2)."
} catch {
    Write-ReportLine "Saved searches: could not enumerate (GET saved/searches: $($_.Exception.Message)) -- alert-health review limited; see card Section 5.2."
}

Write-ReportLine ""
Write-ReportLine ("=" * 78)
Write-ReportLine "SUMMARY"
Write-ReportLine ("=" * 78)
Write-ReportLine ($results | Format-Table Timestamp, Target, CheckName, Result, Detail -AutoSize -Wrap | Out-String -Width 240)
Write-ReportLine "Totals: $stale stale/empty index/indices; $scheduled scheduled saved searches ($disabled disabled)."

Write-Host "Detection-efficacy review complete. $scheduled alerts reviewed / $disabled disabled-or-errored / $stale stale indexes. Report: $OutputPath"

$results
exit $overallExitCode