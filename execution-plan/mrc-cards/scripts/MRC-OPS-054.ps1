<#
.SYNOPSIS
    Checks Exchange server update (HU/CU) compliance against an approved build and reports core
    service / database-mount health.

.DESCRIPTION
    Automates MRC-OPS-054 -- Exchange update (HU/CU) compliance and post-update health check (monthly
    task, execution-plan/mrc-cards/ops/MRC-OPS-054.md).

    Run on an Exchange management host with the Exchange Management Shell loaded, this script
    enumerates the in-scope Exchange servers (Get-ExchangeServer), reads each server's build
    (AdminDisplayVersion), and compares it against the approved build supplied via -ApprovedBuild or
    -BaselineFile. A server whose build does not match the approved build is flagged "off-approved-
    build" (Warning -- behind = a patch gap; ahead = in-flight update / version skew; the human
    disposition differs). As a best-effort health signal, the script also checks core MSExchange*
    services (Automatic-start services that are not Running) and mailbox-database mount state
    (Get-MailboxDatabase -Status; an unmounted database is flagged for review).

    If NEITHER -ApprovedBuild NOR -BaselineFile is supplied, the script does NOT fabricate a pass: it
    emits a single Warning ("approved build not specified -- informational only") and exits 1.

    This script is READ-ONLY. It never installs/uninstalls an update, never starts/stops a service,
    never mounts/dismounts a database, and never changes any Exchange configuration.

.PARAMETER ApprovedBuild
    The approved Exchange build string to compare against (matched as a substring of each server's
    AdminDisplayVersion, e.g. "15.2.1258.12"). MUST be validated against this organization's actual
    Exchange version/build format before use.

.PARAMETER BaselineFile
    Alternative to -ApprovedBuild: a file whose first non-empty, non-comment line is the approved
    build string (use when the organization stores the approved build in a file).

.PARAMETER OutputPath
    Path to write the combined report file. Defaults to
    .\reports\MRC-OPS-054_<yyyyMMdd-HHmmss>.txt (created if it does not exist).

.EXAMPLE
    .\MRC-OPS-054.ps1 -ApprovedBuild "15.2.1258.12"
    Checks every Exchange server against approved build 15.2.1258.12.

.NOTES
    MRC ID     : MRC-OPS-054 -- Exchange update (HU/CU) compliance and post-update health check
    Card       : ../ops/MRC-OPS-054.md
    Frequency  : Monthly
    Baseline   : Exchange Messaging / Exchange Server (per AGENTS.md rule 8)
    Requires   : the Exchange Management Shell (Get-ExchangeServer / Get-MailboxDatabase) and a
                 session with rights to query all in-scope Exchange servers.
    Exit codes : 0 = every server is on the approved build, core services/DBs are healthy, an
                 approved build was supplied, and the query completed. 1 = any server is off the
                 approved build, any unhealthy service/DB finding, no approved build was supplied, or
                 the query failed.

    SAFETY DISCLAIMER: Provided as a starting point for the stated baseline environment. Not
    validated against a live production system in this repository. A human must review this
    script's logic -- especially the build-comparison field (AdminDisplayVersion format varies by
    Exchange version/CU) and the definition of "core" services / expected DB mount state -- and test
    it in a non-production environment before operational use, per the organization's own
    change-control process. This script never modifies Exchange.
#>

[CmdletBinding()]
param(
    [Parameter(Mandatory = $false)]
    [string] $ApprovedBuild,

    [Parameter(Mandatory = $false)]
    [string] $BaselineFile,

    [Parameter(Mandatory = $false)]
    [string] $OutputPath = ".\reports\MRC-OPS-054_$(Get-Date -Format 'yyyyMMdd-HHmmss').txt"
)

$ErrorActionPreference = 'Stop'
$results = New-Object System.Collections.Generic.List[object]
$overallExitCode = 0

function Write-ReportLine { param([string] $Line) Add-Content -LiteralPath $OutputPath -Value $Line -Encoding UTF8 }

$outDir = Split-Path -Path $OutputPath -Parent
if ($outDir -and -not (Test-Path -LiteralPath $outDir)) { New-Item -ItemType Directory -Path $outDir -Force | Out-Null }
New-Item -ItemType File -Path $OutputPath -Force | Out-Null

$ts = Get-Date -Format 'yyyy-MM-dd HH:mm:ss zzz'

# Resolve the approved build from -ApprovedBuild or -BaselineFile.
$approved = $ApprovedBuild
if (-not $approved -and $BaselineFile) {
    if (Test-Path -LiteralPath $BaselineFile) {
        $approved = (Get-Content -LiteralPath $BaselineFile | Where-Object { $_.Trim() -and -not $_.Trim().StartsWith('#') } | Select-Object -First 1).Trim()
    } else {
        Write-Warning "BaselineFile '$BaselineFile' not found."
    }
}

Write-ReportLine "MRC-OPS-054 -- Exchange update (HU/CU) compliance and post-update health check"
Write-ReportLine "Run timestamp : $ts"
Write-ReportLine "Run by        : $env:USERDOMAIN\$env:USERNAME on $env:COMPUTERNAME"
Write-ReportLine "Approved build: $(if ($approved) { $approved } else { '(NOT SPECIFIED)' })"
Write-ReportLine ("=" * 78)
Write-ReportLine ""

if (-not $approved) {
    $overallExitCode = 1
    $results.Add([pscustomobject]@{ Timestamp = $ts; CheckName = 'Exchange-Build'; Target = 'all'; Result = 'Warning'; Detail = 'Approved build not specified (-ApprovedBuild or -BaselineFile) -- informational only; no pass/fail comparison performed' })
    Write-ReportLine "Approved build NOT specified -- informational only (Warning). Supply -ApprovedBuild or -BaselineFile."
    Write-Host "Exchange update-compliance check complete. 0 servers / 0 off-approved-build / 0 unhealthy. Report: $OutputPath"
    $results
    exit $overallExitCode
}

try {
    $servers = @(Get-ExchangeServer -ErrorAction Stop)
} catch {
    $overallExitCode = 1
    $results.Add([pscustomobject]@{ Timestamp = $ts; CheckName = 'Exchange-Build'; Target = 'all'; Result = 'Fail'; Detail = "Could not enumerate Exchange servers: $($_.Exception.Message)" })
    Write-ReportLine "Get-ExchangeServer: ERROR ($($_.Exception.Message)) (Fail)"
    Write-Host "Exchange update-compliance check FAILED -- could not enumerate servers. Report: $OutputPath"
    $results
    exit $overallExitCode
}

$serverCount = 0; $offBuild = 0; $unhealthy = 0

foreach ($srv in $servers) {
    $srvName = $srv.Name
    Write-ReportLine "--- $srvName ---"
    $serverCount++
    $srvUnhealthy = $false

    # Build compliance.
    $build = $null
    if ($srv.PSObject.Properties['AdminDisplayVersion']) { $build = $srv.AdminDisplayVersion }
    Write-ReportLine "AdminDisplayVersion: $build"
    if ($build -and ($build -like "*$approved*")) {
        $results.Add([pscustomobject]@{ Timestamp = $ts; CheckName = 'Exchange-Build'; Target = $srvName; Result = 'Pass'; Detail = "On approved build ($build)" })
        Write-ReportLine "Build: on approved build (Pass)"
    } else {
        $offBuild++
        $overallExitCode = 1
        $results.Add([pscustomobject]@{ Timestamp = $ts; CheckName = 'Exchange-Build'; Target = $srvName; Result = 'Warning'; Detail = "Build '$build' does NOT match approved '$approved' -- behind = patch gap; ahead = in-flight/skew; disposition required" })
        Write-ReportLine "Build: OFF approved build (Warning -- disposition required)"
    }

    # Best-effort core service health (Automatic-start MSExchange* services that are not Running).
    try {
        $svcs = @(Get-Service -ComputerName $srvName -Name 'MSExchange*' -ErrorAction Stop | Where-Object { $_.StartType -eq 'Automatic' })
        $stopped = @($svcs | Where-Object { $_.Status -ne 'Running' })
        if ($stopped.Count -gt 0) {
            $srvUnhealthy = $true
            $overallExitCode = 1
            $names = ($stopped | ForEach-Object { $_.Name }) -join ', '
            $results.Add([pscustomobject]@{ Timestamp = $ts; CheckName = 'Exchange-Services'; Target = $srvName; Result = 'Warning'; Detail = "Automatic MSExchange* service(s) not Running: $names -- confirm expected (some are role-dependent)" })
            Write-ReportLine "Services: $($stopped.Count) Automatic MSExchange* service(s) not Running: $names (Warning)"
        } else {
            $results.Add([pscustomobject]@{ Timestamp = $ts; CheckName = 'Exchange-Services'; Target = $srvName; Result = 'Pass'; Detail = 'All Automatic MSExchange* services Running' })
            Write-ReportLine "Services: all Automatic MSExchange* services Running (Pass)"
        }
    } catch {
        Write-ReportLine "Services: could not query on ${srvName} ($($_.Exception.Message)) -- verify manually."
    }

    # Best-effort mailbox-database mount state.
    try {
        $dbs = @(Get-MailboxDatabase -Server $srvName -Status -ErrorAction Stop)
        $unmounted = @($dbs | Where-Object { -not $_.Mounted })
        if ($unmounted.Count -gt 0) {
            $srvUnhealthy = $true
            $overallExitCode = 1
            $names = ($unmounted | ForEach-Object { $_.Name }) -join ', '
            $results.Add([pscustomobject]@{ Timestamp = $ts; CheckName = 'Exchange-DB'; Target = $srvName; Result = 'Warning'; Detail = "Mailbox database(s) not mounted: $names -- in a DAG an unmounted copy may be intentional; confirm" })
            Write-ReportLine "Databases: $($unmounted.Count) not mounted: $names (Warning -- confirm DAG intent)"
        } else {
            $results.Add([pscustomobject]@{ Timestamp = $ts; CheckName = 'Exchange-DB'; Target = $srvName; Result = 'Pass'; Detail = "All $($dbs.Count) mailbox database(s) mounted" })
            Write-ReportLine "Databases: all $($dbs.Count) mounted (Pass)"
        }
    } catch {
        Write-ReportLine "Databases: could not query on ${srvName} ($($_.Exception.Message)) -- verify manually."
    }

    if ($srvUnhealthy) { $unhealthy++ }
    Write-ReportLine ""
}

Write-ReportLine ("=" * 78)
Write-ReportLine "SUMMARY"
Write-ReportLine ("=" * 78)
Write-ReportLine ($results | Format-Table Timestamp, Target, CheckName, Result, Detail -AutoSize -Wrap | Out-String -Width 240)
Write-ReportLine "Totals: $offBuild off-approved-build; $unhealthy unhealthy."

Write-Host "Exchange update-compliance check complete. $serverCount servers / $offBuild off-approved-build / $unhealthy unhealthy. Report: $OutputPath"

$results
exit $overallExitCode