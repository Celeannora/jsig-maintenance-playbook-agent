<#
.SYNOPSIS
    Checks log-forwarding pipeline health: WEF collectors/subscriptions and forwarder service state.

.DESCRIPTION
    Automates the automatable half of MRC-OPS-081 -- Log-forwarding pipeline health check (weekly
    task, execution-plan/mrc-cards/ops/MRC-OPS-081.md).

    On each COLLECTOR host (-CollectorHosts):
      - Windows Event Collector service (Wecsvc) state (Win32_Service).
      - WEF subscriptions (Get-WEFSubscription): name and status; a subscription that is not
        Running is a Fail (events are not being collected).
      - ForwardedEvents log freshness (Get-WinEvent -ListLog): last write time; a stale log means no
        events are arriving.

    On each FORWARDER host (-ForwarderHosts):
      - WinRM and Windows Event Collector (Wecsvc) service states.
      - Known SIEM forwarder service states (Splunk Universal Forwarder / SplunkForwarder service
        names are checked; other SIEM agents are not assumed -- see NOTES).
      - The script does NOT attempt to confirm events ARRIVED in the SIEM -- that confirmation is a
        manual SIEM-side step (see below).

    NOT SCRIPTED (human review, per card Section 5.1): confirming forwarded events actually land in
    the SIEM (query the SIEM for the forwarder's recent events), reviewing SIEM-side parse/index
    health, and any collector/forwarder reconfiguration. Pipeline "health" here means the local
    forwarding machinery is up -- end-to-end arrival is the manual half.

    This script is READ-ONLY. It never changes service state, subscriptions, or forwarding config.

.PARAMETER CollectorHosts
    One or more Windows Event Collector hosts to check.

.PARAMETER ForwarderHosts
    One or more forwarder hosts to check.

.PARAMETER OutputPath
    Path to write the combined report file. Defaults to
    .\reports\MRC-OPS-081_<yyyyMMdd-HHmmss>.txt (created if it does not exist).

.EXAMPLE
    .\MRC-OPS-081.ps1 -CollectorHosts siem-collector01 -ForwarderHosts (Get-Content .\forwarders.txt)
    Weekly pipeline health check across collectors and forwarders.

.NOTES
    MRC ID     : MRC-OPS-081 -- Log-forwarding pipeline health check (automatable half)
    Card       : ../ops/MRC-OPS-081.md
    Frequency  : Weekly
    Baseline   : Windows Server + WEF/SIEM forwarders (per AGENTS.md rule 8)
    Requires   : WinRM reachability to each collector/forwarder. WEF cmdlets (Get-WEFSubscription)
                 run locally on each collector via Invoke-Command. SIEM arrival confirmation is a
                 MANUAL SIEM-side step; this script checks the local forwarding machinery only.
    Exit codes : 0 = all collectors/forwarders healthy. 1 = any stopped service, non-running
                 subscription, stale ForwardedEvents log, or query errors.

    SAFETY DISCLAIMER: Provided as a starting point for the stated baseline environment. Not
    validated against a live production system in this repository. A human must review this
    script's logic (in particular, confirm the forwarder service names match the SIEM agent actually
    deployed, and add any non-WEF/non-Splunk forwarder checks the environment uses) and test it in
    a non-production environment before operational use, per the organization's own change-control
    process. This script never changes service or subscription state.
#>

[CmdletBinding()]
param(
    [Parameter(Mandatory = $true)]
    [string[]] $CollectorHosts,

    [Parameter(Mandatory = $false)]
    [string[]] $ForwarderHosts = @(),

    [Parameter(Mandatory = $false)]
    [string] $OutputPath = ".\reports\MRC-OPS-081_$(Get-Date -Format 'yyyyMMdd-HHmmss').txt"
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

Write-ReportLine "MRC-OPS-081 -- Log-forwarding pipeline health check (automatable half)"
Write-ReportLine "Run timestamp : $ts"
Write-ReportLine "Run by        : $env:USERDOMAIN\$env:USERNAME on $env:COMPUTERNAME"
Write-ReportLine "Collectors    : $($CollectorHosts -join ', ')"
Write-ReportLine "Forwarders    : $(if ($ForwarderHosts) { $ForwarderHosts -join ', ' } else { '(none supplied)' })"
Write-ReportLine "NOTE          : SIEM-side arrival confirmation is a MANUAL step (card Section 5.1)."
Write-ReportLine ("=" * 78)
Write-ReportLine ""

# --- Collectors ----------------------------------------------------------------
foreach ($collector in $CollectorHosts) {
    Write-ReportLine "--- Collector: $collector ---"

    # Wecsvc state
    try {
        $svc = Get-CimInstance -ClassName Win32_Service -ComputerName $collector -Filter "Name='Wecsvc'" -ErrorAction Stop
        if ($svc.State -eq 'Running') {
            $results.Add([pscustomobject]@{ Timestamp = $ts; CheckName = 'Collector-Wecsvc'; Target = $collector; Result = 'Pass'; Detail = 'Windows Event Collector service Running' })
            Write-ReportLine "  Wecsvc: Running (Pass)"
        } else {
            $overallExitCode = 1
            $results.Add([pscustomobject]@{ Timestamp = $ts; CheckName = 'Collector-Wecsvc'; Target = $collector; Result = 'Fail'; Detail = "Windows Event Collector service is '$($svc.State)' -- event collection is down; restart via change control" })
            Write-ReportLine "  Wecsvc: '$($svc.State)' (Fail)"
        }
    } catch {
        $overallExitCode = 1
        $results.Add([pscustomobject]@{ Timestamp = $ts; CheckName = 'Collector-Wecsvc'; Target = $collector; Result = 'Fail'; Detail = "Could not read Wecsvc state: $($_.Exception.Message)" })
        Write-ReportLine "  Wecsvc: unreadable (Fail)"
    }

    # Subscriptions
    try {
        $subs = @(Invoke-Command -ComputerName $collector -ScriptBlock { Get-WEFSubscription -ErrorAction Stop } -ErrorAction Stop)
        if ($subs.Count -eq 0) {
            $overallExitCode = 1
            $results.Add([pscustomobject]@{ Timestamp = $ts; CheckName = 'Collector-Subscriptions'; Target = $collector; Result = 'Fail'; Detail = 'NO WEF subscriptions configured on this collector -- is it supposed to collect anything?' })
            Write-ReportLine "  Subscriptions: NONE (Fail)"
        } else {
            foreach ($sub in $subs) {
                $status = $sub.Status
                Write-ReportLine "  Subscription '$($sub.Name)': $status"
                if ($status -ne 'Running') {
                    $overallExitCode = 1
                    $results.Add([pscustomobject]@{ Timestamp = $ts; CheckName = 'Collector-Subscription'; Target = "$collector/$($sub.Name)"; Result = 'Fail'; Detail = "WEF subscription '$($sub.Name)' status '$status' (not Running) -- events not being collected; re-enable/investigate via change control" })
                    Write-ReportLine "    -> '$status' (Fail)"
                } else {
                    $results.Add([pscustomobject]@{ Timestamp = $ts; CheckName = 'Collector-Subscription'; Target = "$collector/$($sub.Name)"; Result = 'Pass'; Detail = "Subscription Running" })
                    Write-ReportLine "    -> Running (Pass)"
                }
            }
        }
    } catch {
        $overallExitCode = 1
        $results.Add([pscustomobject]@{ Timestamp = $ts; CheckName = 'Collector-Subscriptions'; Target = $collector; Result = 'Fail'; Detail = "Could not read WEF subscriptions: $($_.Exception.Message)" })
        Write-ReportLine "  Subscriptions: unreadable (Fail)"
    }

    # ForwardedEvents log freshness
    try {
        $log = Get-WinEvent -ListLog 'ForwardedEvents' -ComputerName $collector -ErrorAction Stop
        if ($log.IsEnabled -and $log.LastWriteTime) {
            $ageMins = [math]::Round(((Get-Date) - $log.LastWriteTime).TotalMinutes, 1)
            if ($ageMins -gt 1440) {
                $overallExitCode = 1
                $results.Add([pscustomobject]@{ Timestamp = $ts; CheckName = 'Collector-ForwardedEvents'; Target = $collector; Result = 'Fail'; Detail = "ForwardedEvents log last written $ageMins min ago (> 24h) -- no events arriving; check subscriptions/forwarders/network" })
                Write-ReportLine "  ForwardedEvents: stale ($ageMins min) (Fail)"
            } else {
                $results.Add([pscustomobject]@{ Timestamp = $ts; CheckName = 'Collector-ForwardedEvents'; Target = $collector; Result = 'Pass'; Detail = "ForwardedEvents log written $ageMins min ago" })
                Write-ReportLine "  ForwardedEvents: fresh ($ageMins min) (Pass)"
            }
        } else {
            $results.Add([pscustomobject]@{ Timestamp = $ts; CheckName = 'Collector-ForwardedEvents'; Target = $collector; Result = 'Warning'; Detail = 'ForwardedEvents log not enabled/empty -- verify this collector is meant to receive forwarded events' })
            Write-ReportLine "  ForwardedEvents: not enabled/empty (Warning)"
        }
    } catch {
        $results.Add([pscustomobject]@{ Timestamp = $ts; CheckName = 'Collector-ForwardedEvents'; Target = $collector; Result = 'Warning'; Detail = "Could not read ForwardedEvents log: $($_.Exception.Message)" })
        Write-ReportLine "  ForwardedEvents: unreadable (Warning)"
    }
}

# --- Forwarders ----------------------------------------------------------------
foreach ($forwarder in $ForwarderHosts) {
    Write-ReportLine "--- Forwarder: $forwarder ---"

    foreach ($svcName in @('WinRM', 'Wecsvc')) {
        try {
            $svc = Get-CimInstance -ClassName Win32_Service -ComputerName $forwarder -Filter "Name='$svcName'" -ErrorAction Stop
            if ($svc.State -eq 'Running') {
                $results.Add([pscustomobject]@{ Timestamp = $ts; CheckName = "Forwarder-$svcName"; Target = $forwarder; Result = 'Pass'; Detail = "$svcName service Running" })
                Write-ReportLine "  ${svcName}: Running (Pass)"
            } else {
                $overallExitCode = 1
                $results.Add([pscustomobject]@{ Timestamp = $ts; CheckName = "Forwarder-$svcName"; Target = $forwarder; Result = 'Fail'; Detail = "$svcName service is '$($svc.State)' on a forwarder -- forwarding may be down; restart via change control" })
                Write-ReportLine "  ${svcName}: '$($svc.State)' (Fail)"
            }
        } catch {
            $overallExitCode = 1
            $results.Add([pscustomobject]@{ Timestamp = $ts; CheckName = "Forwarder-$svcName"; Target = $forwarder; Result = 'Fail'; Detail = "Could not read $svcName state: $($_.Exception.Message)" })
            Write-ReportLine "  ${svcName}: unreadable (Fail)"
        }
    }

    # Known SIEM forwarder services (Splunk named explicitly; others not assumed)
    $siemFound = $false
    foreach ($siemSvc in @('SplunkForwarder', 'SplunkUniversalForwarder')) {
        try {
            $svc = Get-CimInstance -ClassName Win32_Service -ComputerName $forwarder -Filter "Name='$siemSvc'" -ErrorAction Stop
            if ($svc) {
                $siemFound = $true
                if ($svc.State -eq 'Running') {
                    $results.Add([pscustomobject]@{ Timestamp = $ts; CheckName = "Forwarder-SIEM-$siemSvc"; Target = $forwarder; Result = 'Pass'; Detail = "SIEM forwarder service $siemSvc Running" })
                    Write-ReportLine "  SIEM service ${siemSvc}: Running (Pass)"
                } else {
                    $overallExitCode = 1
                    $results.Add([pscustomobject]@{ Timestamp = $ts; CheckName = "Forwarder-SIEM-$siemSvc"; Target = $forwarder; Result = 'Fail'; Detail = "SIEM forwarder service $siemSvc is '$($svc.State)' -- SIEM ingestion from this host is down; restart via change control" })
                    Write-ReportLine "  SIEM service ${siemSvc}: '$($svc.State)' (Fail)"
                }
            }
        } catch { }
    }
    if (-not $siemFound) {
        $results.Add([pscustomobject]@{ Timestamp = $ts; CheckName = 'Forwarder-SIEM'; Target = $forwarder; Result = 'Warning'; Detail = 'No known SIEM forwarder service (Splunk) detected -- if this host uses a different SIEM agent, add its service name to the script; otherwise confirm the forwarder is installed' })
        Write-ReportLine "  SIEM service: none of the known names detected (Warning)"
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
Write-ReportLine "REMINDER (manual, card Section 5.1): confirm forwarded events actually arrive in the SIEM and review SIEM-side parse/index health."

Write-Host "Log-forwarding pipeline check complete. $($CollectorHosts.Count) collector(s) / $($ForwarderHosts.Count) forwarder(s) / $failCount failed/warning. Report: $OutputPath"

$results
exit $overallExitCode