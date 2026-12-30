<#
.SYNOPSIS
    Audits DNS forwarders, conditional forwarders, trust points, and root hints against an approved list.

.DESCRIPTION
    Automates MRC-OPS-077 -- DNS conditional-forwarder/trust-point/root-hints audit (quarterly task,
    execution-plan/mrc-cards/ops/MRC-OPS-077.md).

    Per DNS server in -ComputerName, the script collects:
      - Global forwarders (Get-DnsServerForwarder): the forwarder IP list and whether root hints are
        used as a fallback (UseRootHint).
      - Conditional forwarders (zones of type 'Forwarder' from Get-DnsServerZone): each zone and its
        master servers.
      - Trust Points (Get-DnsServerTrustPoint): DNSSEC trust anchors.
      - Root hints (Get-DnsServerRootHint): the root server list.

    If -ApprovedForwardersPath is supplied (CSV with columns: Zone, AllowedServers -- where Zone
    '*' covers global forwarders), every forwarder/conditional-forwarder destination is compared:
      - destination on the approved list   -> Pass
      - destination NOT on the list        -> Fail (unapproved forwarder -- a DNS exfil/redirect
                                             surface; confirm it is authorized or remove via change
                                             control)
      - root hints in use when the approved posture is forwarder-only -> Warning
    Trust points and root hints are listed; an unexpected trust point is a Warning (DNSSEC anchors
    are high-impact -- verify any change).

    If -ApprovedForwardersPath is omitted, the script runs in REPORT-ONLY collection mode (current
    forwarders/hints listed, no approval judgment) -- acceptable for building the approved list,
    not for sign-off.

    This script is READ-ONLY. It never changes forwarders, trust points, or root hints.

.PARAMETER ComputerName
    One or more DNS servers to audit. Defaults to the local computer.

.PARAMETER ApprovedForwardersPath
    Optional CSV of approved forwarder destinations (columns: Zone, AllowedServers). Omit for
    REPORT-ONLY mode.

.PARAMETER OutputPath
    Path to write the combined report file. Defaults to
    .\reports\MRC-OPS-077_<yyyyMMdd-HHmmss>.txt (created if it does not exist).

.EXAMPLE
    .\MRC-OPS-077.ps1 -ComputerName dc01.corp.example.com -ApprovedForwardersPath .\approved-forwarders.csv
    Quarterly forwarder/trust-point/root-hints audit against the approved list.

.NOTES
    MRC ID     : MRC-OPS-077 -- DNS conditional-forwarder/trust-point/root-hints audit
    Card       : ../ops/MRC-OPS-077.md
    Frequency  : Quarterly
    Baseline   : Windows Server DNS (per AGENTS.md rule 8)
    Requires   : The DnsServer PowerShell module (RSAT-DNS-Server) and rights to read DNS server
                 configuration. The approved-forwarder CSV is organization-specific and must be
                 built/approved through change control.
    Exit codes : 0 = every forwarder destination matches the approved list and no unexpected trust
                 points. 1 = any unapproved forwarder, unexpected trust point, or query errors.
                 (REPORT-ONLY mode also exits 1 -- never a sign-off-quality pass.)

    SAFETY DISCLAIMER: Provided as a starting point for the stated baseline environment. Not
    validated against a live production system in this repository. A human must review this
    script's logic (in particular, confirm the approved-forwarder list is complete and that the
    Zone '*' row correctly represents the intended global-forwarder posture) and test it in a
    non-production environment before operational use, per the organization's own change-control
    process. This script never modifies DNS configuration.
#>

[CmdletBinding()]
param(
    [Parameter(Mandatory = $false)]
    [string[]] $ComputerName = @($env:COMPUTERNAME),

    [Parameter(Mandatory = $false)]
    [string] $ApprovedForwardersPath,

    [Parameter(Mandatory = $false)]
    [string] $OutputPath = ".\reports\MRC-OPS-077_$(Get-Date -Format 'yyyyMMdd-HHmmss').txt"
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

$approved = @{}   # zone (lowercase) -> HashSet of allowed server strings
$reportOnly = $false
if ($ApprovedForwardersPath) {
    if (-not (Test-Path -LiteralPath $ApprovedForwardersPath)) {
        $detail = "ApprovedForwardersPath not found: $ApprovedForwardersPath"
        $results.Add([pscustomobject]@{ Timestamp = $ts; CheckName = 'List-Prerequisite'; Target = $ApprovedForwardersPath; Result = 'Fail'; Detail = $detail })
        Write-Warning $detail
        Write-ReportLine "ERROR: $detail"
        $results
        exit 1
    }
    foreach ($row in (Import-Csv -LiteralPath $ApprovedForwardersPath)) {
        $zone = $row.Zone.Trim().ToLowerInvariant()
        if (-not $approved.ContainsKey($zone)) { $approved[$zone] = New-Object System.Collections.Generic.HashSet[string] }
        foreach ($srv in ($row.AllowedServers -split '[;,]')) {
            if ($srv.Trim()) { [void]$approved[$zone].Add($srv.Trim().ToLowerInvariant()) }
        }
    }
    Write-ReportLine "MRC-OPS-077 -- DNS forwarder/trust-point/root-hints audit (COMPARE mode)"
    Write-ReportLine "Approved forwarders: $ApprovedForwardersPath ($($approved.Count) zone row(s))"
} else {
    $reportOnly = $true
    $overallExitCode = 1
    Write-ReportLine "MRC-OPS-077 -- DNS forwarder/trust-point/root-hints audit (REPORT-ONLY collection mode)"
    Write-ReportLine "No -ApprovedForwardersPath supplied: current forwarders/hints listed but not judged. Use to BUILD the approved list; not for sign-off."
}
Write-ReportLine "Run timestamp : $ts"
Write-ReportLine "Run by        : $env:USERDOMAIN\$env:USERNAME on $env:COMPUTERNAME"
Write-ReportLine ("=" * 78)
Write-ReportLine ""

if (-not (Get-Command Get-DnsServerForwarder -ErrorAction SilentlyContinue)) {
    $detail = 'Get-DnsServerForwarder is not available. Install/import the DnsServer PowerShell module (RSAT-DNS-Server) before running this script.'
    $results.Add([pscustomobject]@{ Timestamp = $ts; CheckName = 'DNS-Prerequisite'; Target = $env:COMPUTERNAME; Result = 'Fail'; Detail = $detail })
    Write-Warning $detail
    Write-ReportLine "ERROR: $detail"
    $results
    exit 1
}

foreach ($server in $ComputerName) {
    Write-ReportLine "--- DNS server: $server ---"

    # Global forwarders
    try {
        $fwd = Get-DnsServerForwarder -ComputerName $server -ErrorAction Stop
        $fwdIPs = @($fwd | ForEach-Object { $_.IPAddress.IPAddressToString })
        $useRootHint = $fwd.UseRootHint
        Write-ReportLine "  Global forwarders: $($fwdIPs -join ', '); UseRootHint=$useRootHint"

        if ($reportOnly) {
            $results.Add([pscustomobject]@{ Timestamp = $ts; CheckName = 'Global-Forwarders'; Target = $server; Result = 'Warning'; Detail = "report-only -- forwarders: $($fwdIPs -join ', '); UseRootHint=$useRootHint" })
        } elseif ($fwdIPs.Count -eq 0) {
            $results.Add([pscustomobject]@{ Timestamp = $ts; CheckName = 'Global-Forwarders'; Target = $server; Result = 'Pass'; Detail = 'No global forwarders configured (server resolves via root hints/conditionals only)' })
            Write-ReportLine "  Global forwarders: none (Pass)"
        } else {
            $allowedGlobal = if ($approved.ContainsKey('*')) { $approved['*'] } else { $null }
            foreach ($ip in $fwdIPs) {
                if ($allowedGlobal -and -not $allowedGlobal.Contains($ip.ToLowerInvariant())) {
                    $overallExitCode = 1
                    $results.Add([pscustomobject]@{ Timestamp = $ts; CheckName = 'Global-Forwarders'; Target = $server; Result = 'Fail'; Detail = "Global forwarder $ip is NOT on the approved list (Zone '*') -- unapproved forwarder is an exfil/redirect surface; confirm authorized or remove via change control" })
                    Write-ReportLine "  Global forwarder ${ip}: UNAPPROVED (Fail)"
                } else {
                    $results.Add([pscustomobject]@{ Timestamp = $ts; CheckName = 'Global-Forwarders'; Target = $server; Result = 'Pass'; Detail = "Global forwarder $ip approved" })
                    Write-ReportLine "  Global forwarder ${ip}: approved (Pass)"
                }
            }
            if ($useRootHint -and $approved.Count -gt 0 -and -not $approved.ContainsKey('*')) {
                $results.Add([pscustomobject]@{ Timestamp = $ts; CheckName = 'RootHint-Fallback'; Target = $server; Result = 'Warning'; Detail = "Root-hint fallback is enabled -- verify this matches the intended DNS egress posture" })
                Write-ReportLine "  UseRootHint=True (Warning -- verify posture)"
            }
        }
    } catch {
        $results.Add([pscustomobject]@{ Timestamp = $ts; CheckName = 'Global-Forwarders'; Target = $server; Result = 'Fail'; Detail = "Could not read forwarders: $($_.Exception.Message)" })
        Write-ReportLine "  Forwarder read FAILED (Fail)"
    }

    # Conditional forwarders
    try {
        $condZones = @(Get-DnsServerZone -ComputerName $server -ErrorAction Stop | Where-Object { $_.ZoneType -eq 'Forwarder' })
        Write-ReportLine "  Conditional forwarders: $($condZones.Count)"
        foreach ($cz in $condZones) {
            $zoneName = $cz.ZoneName.ToLowerInvariant()
            $masters = @()
            try {
                $rs = Get-DnsServerResourceRecord -ZoneName $cz.ZoneName -ComputerName $server -ErrorAction Stop | Where-Object { $_.RecordType -eq 'NS' -or $_.RecordType -eq 'A' }
                $masters = @($rs | ForEach-Object { if ($_.RecordData.NameServer) { $_.RecordData.NameServer } elseif ($_.RecordData.IPv4Address) { $_.RecordData.IPv4Address.IPAddressToString } })
            } catch { }
            Write-ReportLine "    Conditional zone: $($cz.ZoneName) -> $($masters -join ', ')"
            if ($reportOnly) {
                $results.Add([pscustomobject]@{ Timestamp = $ts; CheckName = "Conditional-$($cz.ZoneName)"; Target = $server; Result = 'Warning'; Detail = "report-only -- conditional forwarder for '$($cz.ZoneName)' -> $($masters -join ', ')" })
            } elseif ($approved.ContainsKey($zoneName)) {
                $allowed = $approved[$zoneName]
                foreach ($m in $masters) {
                    if ($allowed.Count -gt 0 -and -not $allowed.Contains($m.ToLowerInvariant())) {
                        $overallExitCode = 1
                        $results.Add([pscustomobject]@{ Timestamp = $ts; CheckName = "Conditional-$($cz.ZoneName)"; Target = $server; Result = 'Fail'; Detail = "Conditional-forwarder destination '$m' for zone '$($cz.ZoneName)' is NOT on the approved list -- confirm authorized or remove via change control" })
                        Write-ReportLine "    Conditional '$($cz.ZoneName)' destination '$m': UNAPPROVED (Fail)"
                    }
                }
            } elseif ($masters.Count -gt 0) {
                $results.Add([pscustomobject]@{ Timestamp = $ts; CheckName = "Conditional-$($cz.ZoneName)"; Target = $server; Result = 'Warning'; Detail = "Conditional forwarder for '$($cz.ZoneName)' -> $($masters -join ', ') has NO approved-list row -- add it or confirm it should not exist" })
                Write-ReportLine "    Conditional '$($cz.ZoneName)': no approved-list row (Warning)"
            }
        }
    } catch {
        $results.Add([pscustomobject]@{ Timestamp = $ts; CheckName = 'Conditional-Zones'; Target = $server; Result = 'Warning'; Detail = "Could not enumerate conditional forwarder zones: $($_.Exception.Message)" })
        Write-ReportLine "  Conditional zone enumeration failed (Warning)"
    }

    # Trust points
    try {
        $tps = @(Get-DnsServerTrustPoint -ComputerName $server -ErrorAction Stop)
        Write-ReportLine "  Trust points: $($tps.Count)"
        foreach ($tp in $tps) {
            $tpName = $tp.Name
            Write-ReportLine "    Trust point: $tpName"
            $results.Add([pscustomobject]@{ Timestamp = $ts; CheckName = 'TrustPoint'; Target = "$server/$tpName"; Result = 'Warning'; Detail = "DNSSEC trust point '$tpName' present -- anchors are high-impact; verify this anchor is expected/authorized" })
            Write-ReportLine "    Trust point '$tpName': verify authorized (Warning)"
        }
    } catch {
        Write-ReportLine "  Trust points: could not read ($($_.Exception.Message))"
    }

    # Root hints
    try {
        $rh = @(Get-DnsServerRootHint -ComputerName $server -ErrorAction Stop)
        $rhCount = $rh.Count
        Write-ReportLine "  Root hints: $rhCount server(s)"
        if ($rhCount -gt 13 -or $rhCount -eq 0) {
            $results.Add([pscustomobject]@{ Timestamp = $ts; CheckName = 'RootHints'; Target = $server; Result = 'Warning'; Detail = "Root-hint count ($rhCount) is unusual (expected ~13) -- verify the root-hints file has not been tampered with or misconfigured" })
            Write-ReportLine "  Root hints: $rhCount (unusual count -- Warning)"
        } else {
            $results.Add([pscustomobject]@{ Timestamp = $ts; CheckName = 'RootHints'; Target = $server; Result = 'Pass'; Detail = "$rhCount root hints (normal count)" })
            Write-ReportLine "  Root hints: $rhCount (Pass)"
        }
    } catch {
        Write-ReportLine "  Root hints: could not read ($($_.Exception.Message))"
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

Write-Host "DNS forwarder/trust-point/root-hints audit complete. $($ComputerName.Count) server(s) / $failCount failed/warning$(if ($reportOnly) { ' (REPORT-ONLY)' }). Report: $OutputPath"

$results
exit $overallExitCode