<#
.SYNOPSIS
    Checks WSUS / update-infrastructure health: last synchronization, client count and staleness,
    and (optionally) content-directory size.

.DESCRIPTION
    Automates MRC-OPS-036 -- WSUS / update-infrastructure health check (weekly task,
    execution-plan/mrc-cards/ops/MRC-OPS-036.md).

    Run against the WSUS server (-ComputerName), this script uses the WSUS PowerShell API
    (Get-WsusServer) to report:
      * the subscription's LastSynchronizationTime, marked Ok if it is within -SyncStaleDays of now,
        else Failed (a WSUS that has not synchronized recently is not delivering updates);
      * the total number of WSUS-managed clients (Get-WsusComputer) and how many are stale (no status
        report within -StaleDays);
      * the content-directory size, if -ContentDirPath is supplied (computed read-only); otherwise it
        reports "unknown" and defers to the card's manual path.

    This script is READ-ONLY. It never synchronizes WSUS, never approves/declines an update, never
    deletes or repairs content, and never changes any WSUS configuration.

.PARAMETER ComputerName
    One or more computer names to check -- pass the WSUS server. Defaults to the local computer
    ($env:COMPUTERNAME). Remote targets are queried via Invoke-Command (requires WinRM/PSRemoting
    access and the UpdateServices module on the target).

.PARAMETER WsusServerName
    Optional name passed to Get-WsusServer -Name (for a named/remote WSUS server). If omitted,
    Get-WsusServer connects to the local WSUS installation.

.PARAMETER SyncStaleDays
    Maximum age (in days) of LastSynchronizationTime before the sync is marked Failed. Default 14.

.PARAMETER StaleDays
    Maximum age (in days) of a client's last status report before it is counted stale. Default 30.

.PARAMETER ContentDirPath
    Optional path to the WSUS content directory. If supplied, its size is computed (read-only) and
    reported in GB. If omitted, content-dir size is reported as "unknown" (verify via the WSUS console
    or disk usage -- see the card's Section 5.2).

.PARAMETER OutputPath
    Path to write the combined report file. Defaults to
    .\reports\MRC-OPS-036_<yyyyMMdd-HHmmss>.txt (created if it does not exist).

.EXAMPLE
    .\MRC-OPS-036.ps1 -ComputerName wsus01.example.mil -ContentDirPath 'D:\WsusContent'
    Checks WSUS health on wsus01 and reports the content-directory size.

.NOTES
    MRC ID     : MRC-OPS-036 -- WSUS / update-infrastructure health check
    Card       : ../ops/MRC-OPS-036.md
    Frequency  : Weekly
    Baseline   : Windows Server (General) / WSUS (per AGENTS.md rule 8)
    Requires   : the UpdateServices module (Get-WsusServer / Get-WsusComputer) on the WSUS server and,
                 for remote -ComputerName targets, WinRM/PSRemoting access.
    Exit codes : 0 = the last sync is within -SyncStaleDays and every host was queried. 1 = the sync
                 is stale/failed, or a host could not be queried. (Stale clients and content-dir size
                 are reported for review but do not by themselves force a non-zero exit; adjust to your
                 tolerance if desired.)

    SAFETY DISCLAIMER: Provided as a starting point for the stated baseline environment. Not
    validated against a live production system in this repository. A human must review this
    script's logic -- especially the WSUS API property names (LastSynchronizationTime /
    LastStatusReportTime) and the staleness thresholds, which vary by deployment -- and test it in a
    non-production environment before operational use, per the organization's own change-control
    process. This script never modifies WSUS state.
#>

[CmdletBinding()]
param(
    [Parameter(Mandatory = $false)]
    [string[]] $ComputerName = @($env:COMPUTERNAME),

    [Parameter(Mandatory = $false)]
    [string] $WsusServerName,

    [Parameter(Mandatory = $false)]
    [int] $SyncStaleDays = 14,

    [Parameter(Mandatory = $false)]
    [int] $StaleDays = 30,

    [Parameter(Mandatory = $false)]
    [string] $ContentDirPath,

    [Parameter(Mandatory = $false)]
    [string] $OutputPath = ".\reports\MRC-OPS-036_$(Get-Date -Format 'yyyyMMdd-HHmmss').txt"
)

$ErrorActionPreference = 'Stop'
$results = New-Object System.Collections.Generic.List[object]
$overallExitCode = 0

function Write-ReportLine { param([string] $Line) Add-Content -LiteralPath $OutputPath -Value $Line -Encoding UTF8 }

$outDir = Split-Path -Path $OutputPath -Parent
if ($outDir -and -not (Test-Path -LiteralPath $outDir)) { New-Item -ItemType Directory -Path $outDir -Force | Out-Null }
New-Item -ItemType File -Path $OutputPath -Force | Out-Null

$ts = Get-Date -Format 'yyyy-MM-dd HH:mm:ss zzz'

Write-ReportLine "MRC-OPS-036 -- WSUS / update-infrastructure health check"
Write-ReportLine "Run timestamp : $ts"
Write-ReportLine "Run by        : $env:USERDOMAIN\$env:USERNAME on $env:COMPUTERNAME"
Write-ReportLine "SyncStaleDays=$SyncStaleDays  StaleDays=$StaleDays  ContentDirPath=$(if ($ContentDirPath) { $ContentDirPath } else { '(not supplied)' })"
Write-ReportLine ("=" * 78)
Write-ReportLine ""

$checkScript = {
    param($WsusServerName, $StaleDays, $SyncStaleDays, $ContentDirPath)
    $out = [pscustomobject]@{ LastSync = $null; SyncOk = $null; TotalClients = 0; StaleClients = 0; ContentDirGB = $null; Error = $null }
    try {
        $sus = if ($WsusServerName) { Get-WsusServer -Name $WsusServerName -ErrorAction Stop } else { Get-WsusServer -ErrorAction Stop }
        $sub = $sus.GetSubscription()
        $out.LastSync = $sub.LastSynchronizationTime
        if ($out.LastSync) {
            $out.SyncOk = (($now = Get-Date) - $out.LastSync).TotalDays -le $SyncStaleDays
        }
        try {
            $computers = @(Get-WsusComputer -ErrorAction Stop)
            $out.TotalClients = $computers.Count
            $cutoff = (Get-Date).AddDays(-$StaleDays)
            foreach ($c in $computers) {
                $lastReport = $null
                if ($c.PSObject.Properties['LastStatusReportTime']) { $lastReport = $c.LastStatusReportTime }
                elseif ($c.PSObject.Properties['LastReport']) { $lastReport = $c.LastReport }
                if ($null -eq $lastReport -or $lastReport -lt $cutoff) { $out.StaleClients++ }
            }
        } catch {
            $out.ClientError = $_.Exception.Message
        }
        if ($ContentDirPath -and (Test-Path -LiteralPath $ContentDirPath)) {
            try {
                $bytes = (Get-ChildItem -LiteralPath $ContentDirPath -Recurse -File -ErrorAction SilentlyContinue | Measure-Object -Property Length -Sum).Sum
                if ($null -ne $bytes) { $out.ContentDirGB = [math]::Round($bytes / 1GB, 2) }
            } catch {
                $out.ContentDirError = $_.Exception.Message
            }
        }
    } catch {
        $out.Error = $_.Exception.Message
    }
    $out
}

foreach ($comp in $ComputerName) {
    Write-ReportLine "--- $comp ---"
    try {
        $data = if ($comp -eq $env:COMPUTERNAME -or $comp -eq 'localhost') {
            & $checkScript -WsusServerName $WsusServerName -StaleDays $StaleDays -SyncStaleDays $SyncStaleDays -ContentDirPath $ContentDirPath
        } else {
            Invoke-Command -ComputerName $comp -ScriptBlock $checkScript -ArgumentList $WsusServerName, $StaleDays, $SyncStaleDays, $ContentDirPath -ErrorAction Stop
        }

        if ($data.Error) {
            $overallExitCode = 1
            $results.Add([pscustomobject]@{ Timestamp = $ts; CheckName = 'WSUS-Sync'; Target = $comp; Result = 'Fail'; Detail = "Could not read WSUS server/subscription: $($data.Error)" })
            Write-ReportLine "WSUS: ERROR ($($data.Error)) (Fail)"
        } else {
            # Sync health.
            if ($null -eq $data.LastSync) {
                $overallExitCode = 1
                $results.Add([pscustomobject]@{ Timestamp = $ts; CheckName = 'WSUS-Sync'; Target = $comp; Result = 'Fail'; Detail = 'WSUS has never synchronized (LastSynchronizationTime is null)' })
                Write-ReportLine "Sync: never synchronized (Fail)"
            } elseif ($data.SyncOk) {
                $results.Add([pscustomobject]@{ Timestamp = $ts; CheckName = 'WSUS-Sync'; Target = $comp; Result = 'Pass'; Detail = "Last sync $($data.LastSync) (within $SyncStaleDays days)" })
                Write-ReportLine "Sync: Ok -- last sync $($data.LastSync) (Pass)"
            } else {
                $overallExitCode = 1
                $results.Add([pscustomobject]@{ Timestamp = $ts; CheckName = 'WSUS-Sync'; Target = $comp; Result = 'Fail'; Detail = "Last sync $($data.LastSync) is older than $SyncStaleDays days -- WSUS may not be delivering updates" })
                Write-ReportLine "Sync: FAILED -- last sync $($data.LastSync) older than $SyncStaleDays days (Fail)"
            }

            # Clients.
            if ($data.PSObject.Properties['ClientError'] -and $data.ClientError) {
                $results.Add([pscustomobject]@{ Timestamp = $ts; CheckName = 'WSUS-Clients'; Target = $comp; Result = 'Warning'; Detail = "Could not enumerate WSUS clients: $($data.ClientError)" })
                Write-ReportLine "Clients: enumeration error ($($data.ClientError)) (Warning)"
            } else {
                $results.Add([pscustomobject]@{ Timestamp = $ts; CheckName = 'WSUS-Clients'; Target = $comp; Result = 'Pass'; Detail = "$($data.TotalClients) client(s); $($data.StaleClients) stale (>$StaleDays days)" })
                Write-ReportLine "Clients: $($data.TotalClients) total / $($data.StaleClients) stale (>$StaleDays days)"
            }

            # Content directory.
            if ($null -ne $data.ContentDirGB) {
                $results.Add([pscustomobject]@{ Timestamp = $ts; CheckName = 'WSUS-Content'; Target = $comp; Result = 'Pass'; Detail = "Content dir size: $($data.ContentDirGB) GB" })
                Write-ReportLine "Content dir: $($data.ContentDirGB) GB"
            } else {
                Write-ReportLine "Content dir: unknown (supply -ContentDirPath or verify via the WSUS console -- see card Section 5.2)"
            }
        }
    } catch {
        $overallExitCode = 1
        $results.Add([pscustomobject]@{ Timestamp = $ts; CheckName = 'WSUS-Sync'; Target = $comp; Result = 'Fail'; Detail = "Could not query host: $($_.Exception.Message)" })
        Write-ReportLine "ERROR: could not query ${comp}: $($_.Exception.Message)"
    }
    Write-ReportLine ""
}

Write-ReportLine ("=" * 78)
Write-ReportLine "SUMMARY"
Write-ReportLine ("=" * 78)
Write-ReportLine ($results | Format-Table Timestamp, Target, CheckName, Result, Detail -AutoSize -Wrap | Out-String -Width 240)

$syncLabel = if ($results | Where-Object { $_.CheckName -eq 'WSUS-Sync' -and $_.Result -ne 'Pass' }) { 'Failed' } else { 'Ok' }
Write-Host "WSUS health check complete. Sync: $syncLabel. Report: $OutputPath"

$results
exit $overallExitCode