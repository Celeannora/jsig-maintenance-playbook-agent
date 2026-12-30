<#
.SYNOPSIS
    Sweeps Sysmon and endpoint-protection sensor state across the server fleet.

.DESCRIPTION
    Automates MRC-OPS-082 -- Sysmon/EDR sensor state sweep (monthly task,
    execution-plan/mrc-cards/ops/MRC-OPS-082.md).

    Per host in -ComputerName, the script collects:
      - Sysmon service state (Sysmon64 / Sysmon service, via Win32_Service). A stopped/missing
        Sysmon service on a host that should run it is a Fail (telemetry gap).
      - Sysmon operational log freshness (Get-WinEvent -ListLog
        'Microsoft-Windows-Sysmon/Operational'): enabled? last write time? A disabled or stale log
        is a Fail (events not being produced/collected).
      - Sysmon config file hash, where reachable: the config path is read from the service
        ImagePath (sysmon -c <path>), the file is hashed, and compared to -SysmonConfigHashPath
        (CSV: ComputerName, ConfigHash). A mismatch is a Fail (config drift -- the sensor may be
        running with the wrong filtering); an unreachable config file is a Warning.
      - Known endpoint-protection (ePO/Trellix/McAfee) agent service states (cAgService, MacSvc,
        macOService). If NONE of the known agent services is present, a Warning is recorded (the
        script does not assume which agent the environment runs -- see NOTES).

    NOT SCRIPTED (human review, per card Section 5.1): confirming the SIEM is actually RECEIVING the
    Sysmon/EDR events (end-to-end arrival is covered with MRC-OPS-081), and reviewing sensor version
    currency against the approved baseline.

    This script is READ-ONLY. It never starts/stops services or changes Sysmon/EDR configuration.

.PARAMETER ComputerName
    One or more target servers. Defaults to the local computer.

.PARAMETER SysmonConfigHashPath
    Optional CSV of approved Sysmon config hashes (columns: ComputerName, ConfigHash). Omit to
    collect the config hash without comparison (report-only for the hash check).

.PARAMETER OutputPath
    Path to write the combined report file. Defaults to
    .\reports\MRC-OPS-082_<yyyyMMdd-HHmmss>.txt (created if it does not exist).

.EXAMPLE
    .\MRC-OPS-082.ps1 -ComputerName (Get-Content .\server-list.txt) -SysmonConfigHashPath .\sysmon-config-hashes.csv
    Monthly sensor-state sweep with config-hash comparison.

.NOTES
    MRC ID     : MRC-OPS-082 -- Sysmon/EDR sensor state sweep
    Card       : ../ops/MRC-OPS-082.md
    Frequency  : Monthly
    Baseline   : Windows Server fleet + Sysmon + ePO/Trellix/McAfee agent (per AGENTS.md rule 8)
    Requires   : WinRM/DCOM reachability to each target. Reading the Sysmon config file requires
                 the script's account to reach the file path (via Invoke-Command); if blocked, the
                 hash check degrades to a Warning rather than guessing. Endpoint-agent service names
                 are a best-effort known list -- extend it for the agent(s) actually deployed.
    Exit codes : 0 = all sensors running and (where supplied) configs match. 1 = any stopped/missing
                 sensor, stale log, config mismatch, or query errors.

    SAFETY DISCLAIMER: Provided as a starting point for the stated baseline environment. Not
    validated against a live production system in this repository. A human must review this
    script's logic (in particular, confirm the endpoint-agent service names match the agent actually
    deployed, and that the Sysmon config-hash list is current) and test it in a non-production
    environment before operational use, per the organization's own change-control process. This
    script never changes sensor state or configuration.
#>

[CmdletBinding()]
param(
    [Parameter(Mandatory = $false)]
    [string[]] $ComputerName = @($env:COMPUTERNAME),

    [Parameter(Mandatory = $false)]
    [string] $SysmonConfigHashPath,

    [Parameter(Mandatory = $false)]
    [string] $OutputPath = ".\reports\MRC-OPS-082_$(Get-Date -Format 'yyyyMMdd-HHmmss').txt"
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

$ts = Get-Date -Format 'yyyy-MM-dd HH:mm:ss zzz'

$approvedHashes = @{}
if ($SysmonConfigHashPath) {
    if (-not (Test-Path -LiteralPath $SysmonConfigHashPath)) {
        $detail = "SysmonConfigHashPath not found: $SysmonConfigHashPath"
        $results.Add([pscustomobject]@{ Timestamp = $ts; CheckName = 'List-Prerequisite'; Target = $SysmonConfigHashPath; Result = 'Fail'; Detail = $detail })
        Write-Warning $detail
        Write-ReportLine "ERROR: $detail"
        $results
        exit 1
    }
    foreach ($row in (Import-Csv -LiteralPath $SysmonConfigHashPath)) {
        if ($row.ComputerName) { $approvedHashes[$row.ComputerName.Trim().ToLowerInvariant()] = $row.ConfigHash.Trim().ToLowerInvariant() }
    }
    Write-ReportLine "MRC-OPS-082 -- Sysmon/EDR sensor state sweep (with config-hash comparison)"
    Write-ReportLine "Approved config hashes: $SysmonConfigHashPath ($($approvedHashes.Count) host(s))"
} else {
    Write-ReportLine "MRC-OPS-082 -- Sysmon/EDR sensor state sweep (config-hash check is report-only)"
    Write-ReportLine "NOTE: SIEM arrival confirmation and sensor version-currency review are MANUAL steps (card Section 5.1)."
}
Write-ReportLine "Run timestamp : $ts"
Write-ReportLine "Run by        : $env:USERDOMAIN\$env:USERNAME on $env:COMPUTERNAME"
Write-ReportLine ("=" * 78)
Write-ReportLine ""

$epAgentServices = @('cAgService', 'MacSvc', 'macOService')

foreach ($target in $ComputerName) {
    Write-ReportLine "--- Target: $target ---"

    # --- Sysmon service ---
    $sysmonSvc = $null
    foreach ($svcName in @('Sysmon64', 'Sysmon')) {
        try {
            $svc = Get-CimInstance -ClassName Win32_Service -ComputerName $target -Filter "Name='$svcName'" -ErrorAction Stop
            if ($svc) { $sysmonSvc = $svc; break }
        } catch { }
    }
    if ($sysmonSvc) {
        if ($sysmonSvc.State -eq 'Running') {
            $results.Add([pscustomobject]@{ Timestamp = $ts; CheckName = 'Sysmon-Service'; Target = $target; Result = 'Pass'; Detail = "Sysmon service ($($sysmonSvc.Name)) Running" })
            Write-ReportLine "  Sysmon service: Running (Pass)"
        } else {
            $overallExitCode = 1
            $results.Add([pscustomobject]@{ Timestamp = $ts; CheckName = 'Sysmon-Service'; Target = $target; Result = 'Fail'; Detail = "Sysmon service ($($sysmonSvc.Name)) is '$($sysmonSvc.State)' -- telemetry gap; restart/investigate via change control" })
            Write-ReportLine "  Sysmon service: '$($sysmonSvc.State)' (Fail)"
        }
    } else {
        $results.Add([pscustomobject]@{ Timestamp = $ts; CheckName = 'Sysmon-Service'; Target = $target; Result = 'Warning'; Detail = 'No Sysmon service detected -- if this host should run Sysmon, that is a Fail-level telemetry gap; confirm scope' })
        Write-ReportLine "  Sysmon service: not detected (Warning -- confirm scope)"
    }

    # --- Sysmon log freshness ---
    try {
        $log = Get-WinEvent -ListLog 'Microsoft-Windows-Sysmon/Operational' -ComputerName $target -ErrorAction Stop
        if ($log.IsEnabled) {
            if ($log.LastWriteTime) {
                $ageMins = [math]::Round(((Get-Date) - $log.LastWriteTime).TotalMinutes, 1)
                if ($ageMins -gt 2880) {
                    $overallExitCode = 1
                    $results.Add([pscustomobject]@{ Timestamp = $ts; CheckName = 'Sysmon-Log'; Target = $target; Result = 'Fail'; Detail = "Sysmon log last written $ageMins min ago (> 48h) -- events not being produced/collected; investigate the sensor" })
                    Write-ReportLine "  Sysmon log: stale ($ageMins min) (Fail)"
                } else {
                    $results.Add([pscustomobject]@{ Timestamp = $ts; CheckName = 'Sysmon-Log'; Target = $target; Result = 'Pass'; Detail = "Sysmon log enabled, written $ageMins min ago" })
                    Write-ReportLine "  Sysmon log: fresh ($ageMins min) (Pass)"
                }
            } else {
                $results.Add([pscustomobject]@{ Timestamp = $ts; CheckName = 'Sysmon-Log'; Target = $target; Result = 'Warning'; Detail = 'Sysmon log enabled but empty -- verify events are expected from this host' })
                Write-ReportLine "  Sysmon log: enabled but empty (Warning)"
            }
        } else {
            $overallExitCode = 1
            $results.Add([pscustomobject]@{ Timestamp = $ts; CheckName = 'Sysmon-Log'; Target = $target; Result = 'Fail'; Detail = 'Sysmon operational log is DISABLED -- events not recorded; enable via change control' })
            Write-ReportLine "  Sysmon log: DISABLED (Fail)"
        }
    } catch {
        $results.Add([pscustomobject]@{ Timestamp = $ts; CheckName = 'Sysmon-Log'; Target = $target; Result = 'Warning'; Detail = "Could not read Sysmon log state: $($_.Exception.Message)" })
        Write-ReportLine "  Sysmon log: unreadable (Warning)"
    }

    # --- Sysmon config hash ---
    $configHash = $null
    $configPath = $null
    if ($sysmonSvc -and $sysmonSvc.PathName) {
        # Parse '-c <path>' from the service ImagePath.
        if ($sysmonSvc.PathName -match '-c\s+"?([^"\s]+\.xml)"?') { $configPath = $Matches[1] }
    }
    if ($configPath) {
        try {
            $hashOut = Invoke-Command -ComputerName $target -ScriptBlock {
                param($p) (Get-FileHash -LiteralPath $p -Algorithm SHA256 -ErrorAction Stop).Hash
            } -ArgumentList $configPath -ErrorAction Stop
            $configHash = "$hashOut".Trim()
            Write-ReportLine "  Sysmon config: $configPath (SHA256 $($configHash.Substring(0,16))...)"
            if ($approvedHashes.ContainsKey($target.ToLowerInvariant())) {
                $expected = $approvedHashes[$target.ToLowerInvariant()]
                if ($configHash.ToLowerInvariant() -eq $expected) {
                    $results.Add([pscustomobject]@{ Timestamp = $ts; CheckName = 'Sysmon-ConfigHash'; Target = $target; Result = 'Pass'; Detail = 'Sysmon config hash matches approved baseline' })
                    Write-ReportLine "  Config hash: matches approved (Pass)"
                } else {
                    $overallExitCode = 1
                    $results.Add([pscustomobject]@{ Timestamp = $ts; CheckName = 'Sysmon-ConfigHash'; Target = $target; Result = 'Fail'; Detail = "Sysmon config hash MISMATCH (actual $configHash) -- config drift; the sensor may run with wrong filtering; reconcile config via change control" })
                    Write-ReportLine "  Config hash: MISMATCH (Fail)"
                }
            } else {
                $results.Add([pscustomobject]@{ Timestamp = $ts; CheckName = 'Sysmon-ConfigHash'; Target = $target; Result = 'Warning'; Detail = "No approved config hash on file for $target (actual $configHash) -- add it to the baseline or confirm scope" })
                Write-ReportLine "  Config hash: no approved baseline (Warning)"
            }
        } catch {
            $results.Add([pscustomobject]@{ Timestamp = $ts; CheckName = 'Sysmon-ConfigHash'; Target = $target; Result = 'Warning'; Detail = "Could not hash Sysmon config file ($configPath): $($_.Exception.Message)" })
            Write-ReportLine "  Config hash: unreadable (Warning)"
        }
    } else {
        Write-ReportLine "  Sysmon config path: not parseable from service ImagePath"
    }

    # --- Endpoint protection agent services ---
    $epFound = @()
    foreach ($svcName in $epAgentServices) {
        try {
            $svc = Get-CimInstance -ClassName Win32_Service -ComputerName $target -Filter "Name='$svcName'" -ErrorAction Stop
            if ($svc) {
                $epFound += $svc
                if ($svc.State -eq 'Running') {
                    $results.Add([pscustomobject]@{ Timestamp = $ts; CheckName = "EP-Agent-$svcName"; Target = $target; Result = 'Pass'; Detail = "Endpoint agent service $svcName Running" })
                    Write-ReportLine "  EP agent ${svcName}: Running (Pass)"
                } else {
                    $overallExitCode = 1
                    $results.Add([pscustomobject]@{ Timestamp = $ts; CheckName = "EP-Agent-$svcName"; Target = $target; Result = 'Fail'; Detail = "Endpoint agent service $svcName is '$($svc.State)' -- endpoint protection may be down on this host; restart via change control" })
                    Write-ReportLine "  EP agent ${svcName}: '$($svc.State)' (Fail)"
                }
            }
        } catch { }
    }
    if ($epFound.Count -eq 0) {
        $results.Add([pscustomobject]@{ Timestamp = $ts; CheckName = 'EP-Agent'; Target = $target; Result = 'Warning'; Detail = 'No known endpoint-protection agent service (cAgService/MacSvc/macOService) detected -- if this host should run an ePO/Trellix/McAfee agent, that is a coverage gap; add the actual agent service name to the script if different' })
        Write-ReportLine "  EP agent: none of the known services detected (Warning -- confirm scope/agent name)"
    }
}

Write-ReportLine ""
Write-ReportLine ("=" * 78)
Write-ReportLine "SUMMARY"
Write-ReportLine ("=" * 78)
$summaryLines = $results | Where-Object { $_.Result -ne 'Pass' } | Format-Table Timestamp, Target, CheckName, Result, Detail -AutoSize -Wrap | Out-String -Width 240
if ($summaryLines.Trim()) { Write-ReportLine $summaryLines }

$failCount = ($results | Where-Object { $_.Result -in @('Fail', 'Warning') }).Count
$passCount = ($results | Where-Object Result -eq 'Pass').Count
Write-ReportLine "Totals: $passCount passed, $failCount failed/warning."

Write-Host "Sysmon/EDR sensor sweep complete. $($ComputerName.Count) host(s) / $failCount failed/warning. Report: $OutputPath"

$results
exit $overallExitCode