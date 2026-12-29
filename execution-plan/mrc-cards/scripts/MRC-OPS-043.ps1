<#
.SYNOPSIS
    Checks NPS (RADIUS) network-access health on an NPS server: IAS service state, authentication
    accepts/rejects from the security event log, and EAP/RADIUS certificate expiry.

.DESCRIPTION
    Automates MRC-OPS-043 -- NPS/RADIUS network-access health check (monthly task,
    execution-plan/mrc-cards/ops/MRC-OPS-043.md).

    Run on the NPS server (or a host that can read its logs), this script:
      * checks the NPS service state (Get-Service IAS) -- a stopped service means network-access
        authentication is fully down (Fail, escalate per the card);
      * summarizes authentication outcomes over -LookbackHours from the security event log
        (Event ID 6272 = request granted/accepted, 6273 = request denied/rejected) and flags a
        "reject spike" if rejects exceed -RejectWarnCount;
      * flags EAP/RADIUS machine certificates nearing expiry (Cert:\LocalMachine\My; -ExpiryWarnDays);
      * makes a best-effort note about NPS logging (the presence of recent 6272/6273 events indicates
        event logging is working; file/SQL accounting logging is verified via the card's manual path).

    This script is READ-ONLY. It never starts/stops the IAS service, never changes NPS
    configuration/policies/network policies, never modifies certificates, and never writes to event
    logs.

.PARAMETER OutputPath
    Path to write the combined report file. Defaults to
    .\reports\MRC-OPS-043_<yyyyMMdd-HHmmss>.txt (created if it does not exist).

.PARAMETER LookbackHours
    Hours of event-log history to summarize for accepts/rejects. Default 24.

.PARAMETER RejectWarnCount
    Number of rejects in the lookback window above which a "reject spike" is flagged. Default 100 --
    tune to this environment's normal reject volume (a heuristic, not a precise baseline).

.PARAMETER ExpiryWarnDays
    Days before expiry within which an EAP/RADIUS certificate is flagged. Default 60.

.EXAMPLE
    .\MRC-OPS-043.ps1
    Runs the NPS health check with default thresholds.

.NOTES
    MRC ID     : MRC-OPS-043 -- NPS/RADIUS network-access health check
    Card       : ../ops/MRC-OPS-043.md
    Frequency  : Monthly
    Baseline   : Windows Server (General) / NPS (RADIUS) (per AGENTS.md rule 8)
    Requires   : the IAS service and read access to the security event log (reading the Security log
                 typically requires elevation / the Event Log Readers group); certificate provider.
    Exit codes : 0 = the IAS service is Running, no reject spike, no certificate warning, and the
                 query completed. 1 = the service is stopped, a reject spike is flagged, any
                 certificate is expired/expiring, or the query failed.

    SAFETY DISCLAIMER: Provided as a starting point for the stated baseline environment. Not
    validated against a live production system in this repository. A human must review this
    script's logic -- especially the reject-spike threshold and which certificates are the
    EAP/RADIUS certificates in this deployment -- and test it in a non-production environment before
    operational use, per the organization's own change-control process. This script never modifies
    NPS or certificates.
#>

[CmdletBinding()]
param(
    [Parameter(Mandatory = $false)]
    [string] $OutputPath = ".\reports\MRC-OPS-043_$(Get-Date -Format 'yyyyMMdd-HHmmss').txt",

    [Parameter(Mandatory = $false)]
    [int] $LookbackHours = 24,

    [Parameter(Mandatory = $false)]
    [int] $RejectWarnCount = 100,

    [Parameter(Mandatory = $false)]
    [int] $ExpiryWarnDays = 60
)

$ErrorActionPreference = 'Stop'
$results = New-Object System.Collections.Generic.List[object]
$overallExitCode = 0

function Write-ReportLine { param([string] $Line) Add-Content -LiteralPath $OutputPath -Value $Line -Encoding UTF8 }

$outDir = Split-Path -Path $OutputPath -Parent
if ($outDir -and -not (Test-Path -LiteralPath $outDir)) { New-Item -ItemType Directory -Path $outDir -Force | Out-Null }
New-Item -ItemType File -Path $OutputPath -Force | Out-Null

$ts = Get-Date -Format 'yyyy-MM-dd HH:mm:ss zzz'

Write-ReportLine "MRC-OPS-043 -- NPS/RADIUS network-access health check"
Write-ReportLine "Run timestamp : $ts"
Write-ReportLine "Run by        : $env:USERDOMAIN\$env:USERNAME on $env:COMPUTERNAME"
Write-ReportLine "LookbackHours : $LookbackHours  RejectWarnCount: $RejectWarnCount  ExpiryWarnDays: $ExpiryWarnDays"
Write-ReportLine ("=" * 78)
Write-ReportLine ""

# --- 1) NPS (IAS) service state -----------------------------------------------------------
$serviceState = 'Unknown'
$svc = Get-Service -Name 'IAS' -ErrorAction SilentlyContinue
if ($svc) {
    $serviceState = $svc.Status.ToString()
    if ($svc.Status -eq 'Running') {
        $results.Add([pscustomobject]@{ Timestamp = $ts; CheckName = 'NPS-Service'; Target = 'IAS'; Result = 'Pass'; Detail = 'NPS (IAS) service is Running' })
        Write-ReportLine "NPS service (IAS): Running (Pass)"
    } else {
        $overallExitCode = 1
        $results.Add([pscustomobject]@{ Timestamp = $ts; CheckName = 'NPS-Service'; Target = 'IAS'; Result = 'Fail'; Detail = "NPS (IAS) service is $($svc.Status) -- network-access authentication is down; escalate per the card" })
        Write-ReportLine "NPS service (IAS): $($svc.Status) (Fail -- network-access authentication down)"
    }
} else {
    $overallExitCode = 1
    $results.Add([pscustomobject]@{ Timestamp = $ts; CheckName = 'NPS-Service'; Target = 'IAS'; Result = 'Fail'; Detail = 'NPS (IAS) service not found on this host -- run on the NPS server or confirm the role' })
    Write-ReportLine "NPS service (IAS): not found (Fail -- wrong host?)"
}

# --- 2) Authentication accepts/rejects from the security event log ------------------------
$since = (Get-Date).AddHours(-$LookbackHours)
$accepts = 0; $rejects = 0
try {
    $events = @(Get-WinEvent -FilterHashtable @{ LogName = 'Security'; Id = 6272, 6273; StartTime = $since } -ErrorAction Stop)
    $accepts = @($events | Where-Object { $_.Id -eq 6272 }).Count
    $rejects = @($events | Where-Object { $_.Id -eq 6273 }).Count
    $results.Add([pscustomobject]@{ Timestamp = $ts; CheckName = 'NPS-Auth'; Target = 'Security'; Result = 'Pass'; Detail = "$accepts accept(s) (6272) / $rejects reject(s) (6273) in the last $LookbackHours hour(s)" })
    Write-ReportLine "Authentication (last ${LookbackHours}h): $accepts accepted (6272) / $rejects rejected (6273)."
    if ($rejects -gt $RejectWarnCount) {
        $overallExitCode = 1
        $results.Add([pscustomobject]@{ Timestamp = $ts; CheckName = 'NPS-Auth'; Target = 'Security'; Result = 'Warning'; Detail = "Reject spike: $rejects rejects exceed threshold $RejectWarnCount -- review which clients/policies are being denied and whether it is legitimate" })
        Write-ReportLine "Reject spike: $rejects > threshold $RejectWarnCount (Warning)."
    }
    if ($events.Count -eq 0) {
        Write-ReportLine "NOTE: no 6272/6273 events in the window -- either no authentication activity, or event logging is not working (verify per the card)."
    }
} catch {
    $overallExitCode = 1
    $results.Add([pscustomobject]@{ Timestamp = $ts; CheckName = 'NPS-Auth'; Target = 'Security'; Result = 'Fail'; Detail = "Could not read security event log: $($_.Exception.Message) -- verify NPS logging / log-read access" })
    Write-ReportLine "Security event log: ERROR reading 6272/6273 ($($_.Exception.Message)) (Fail)."
}

# --- 3) EAP/RADIUS certificate expiry (best-effort, local machine My store) ---------------
$certWarn = 0
try {
    $certs = @(Get-ChildItem -Path 'Cert:\LocalMachine\My' -ErrorAction Stop)
    foreach ($c in $certs) {
        $notAfter = $c.NotAfter
        if ($notAfter -and ($notAfter -lt (Get-Date))) {
            $certWarn++
            $overallExitCode = 1
            $results.Add([pscustomobject]@{ Timestamp = $ts; CheckName = 'NPS-Cert'; Target = $c.Subject; Result = 'Fail'; Detail = "Certificate expired on $($notAfter.ToString('yyyy-MM-dd')) -- reissue before it breaks EAP/PEAP authentication" })
            Write-ReportLine "Cert EXPIRED: $($c.Subject) (expired $($notAfter.ToString('yyyy-MM-dd'))) (Fail)"
        } elseif ($notAfter -and ($notAfter -lt (Get-Date).AddDays($ExpiryWarnDays))) {
            $certWarn++
            $overallExitCode = 1
            $results.Add([pscustomobject]@{ Timestamp = $ts; CheckName = 'NPS-Cert'; Target = $c.Subject; Result = 'Warning'; Detail = "Certificate expires on $($notAfter.ToString('yyyy-MM-dd')) (within $ExpiryWarnDays days) -- renew/replace" })
            Write-ReportLine "Cert expiring: $($c.Subject) (within ${ExpiryWarnDays}d) (Warning)"
        }
    }
    Write-ReportLine "Checked $($certs.Count) certificate(s) in Cert:\LocalMachine\My for expiry."
} catch {
    Write-ReportLine "Certificate review: could not enumerate Cert:\LocalMachine\My ($($_.Exception.Message)) -- verify EAP/RADIUS certs manually."
}

Write-ReportLine ""
Write-ReportLine ("=" * 78)
Write-ReportLine "SUMMARY"
Write-ReportLine ("=" * 78)
Write-ReportLine ($results | Format-Table Timestamp, Target, CheckName, Result, Detail -AutoSize -Wrap | Out-String -Width 240)

Write-Host "NPS health check complete. Service: $serviceState. Auth: $accepts accepts / $rejects rejects / $certWarn cert warnings. Report: $OutputPath"

$results
exit $overallExitCode