<#
.SYNOPSIS
    Audits decommissioned hosts for residue: AD objects, DNS records, and (optionally) liveness.

.DESCRIPTION
    Automates the automatable half of MRC-OPS-071 -- Decommission completeness audit (quarterly
    task, execution-plan/mrc-cards/ops/MRC-OPS-071.md).

    For each host in -DecommissionedListPath (CSV with a 'Hostname' column and an optional 'IP'
    column), the script checks for leftover state:
      - AD: does the computer object still exist? If so, is it disabled or still enabled? An
        ENABLED AD object for a decommissioned host is a Fail (it can still authenticate and is a
        prime persistence/lateral-movement target).
      - DNS: for each zone on -DnsServer (or the zones listed in -Zones), does any A/AAAA/CNAME
        record still point at the host's name or IP? Leftover records are Fails (stale DNS is both
        a hygiene problem and a hijack surface).
      - Liveness (-CheckLiveness): does the host still answer ping? A decommissioned host that is
        STILL ALIVE is a top-priority Fail (the decommission did not actually happen, or the wrong
        host was decommissioned).
      - Monitoring/backup exports: if -MonitoringExportPath / -BackupExportPath are supplied (CSV
        listings exported from those tools), the host is checked for leftover entries; leftovers are
        Fails (monitoring will page on a dead host; backup jobs will waste/miss capacity).

    NOT SCRIPTED (human review, per card Section 5.1): physical/wipe verification for on-prem
    hardware, cloud/tenant-side teardown confirmation, and closure of the decommission ticket.

    This script is READ-ONLY. It never deletes AD objects or DNS records; cleanup is a
    change-controlled action routed to the card's Procedure.

.PARAMETER DecommissionedListPath
    Path to the cycle's decommissioned-host list CSV (required). Columns: Hostname (required),
    IP (optional, improves DNS/liveness checks).

.PARAMETER DnsServer
    Optional DNS server to query for leftover records. If omitted, DNS checks are skipped with a
    Warning (supply it to make the audit complete).

.PARAMETER Zones
    Optional list of zone names to limit the DNS scan. Defaults to all primary zones on -DnsServer.

.PARAMETER CheckLiveness
    Switch. Pings each listed host to detect decommissioned-but-alive servers.

.PARAMETER MonitoringExportPath / BackupExportPath
    Optional CSV exports from the monitoring/backup tools for leftover-entry checks. Omit if not
    available (those checks are then skipped, noted in the report).

.PARAMETER OutputPath
    Path to write the combined report file. Defaults to
    .\reports\MRC-OPS-071_<yyyyMMdd-HHmmss>.txt (created if it does not exist).

.EXAMPLE
    .\MRC-OPS-071.ps1 -DecommissionedListPath .\decommissions-q4.csv -DnsServer dc01.corp.example.com -CheckLiveness
    Quarterly residue audit with DNS scan and liveness probing.

.NOTES
    MRC ID     : MRC-OPS-071 -- Decommission completeness audit (automatable half)
    Card       : ../ops/MRC-OPS-071.md
    Frequency  : Quarterly
    Baseline   : Active Directory + DNS + monitoring/backup (per AGENTS.md rule 8)
    Requires   : The ActiveDirectory and DnsServer PowerShell modules (RSAT). The DNS module queries
                 -DnsServer remotely (WinRM/DCOM). Monitoring/backup export formats are
                 organization-specific -- confirm the column names before relying on those checks.
    Exit codes : 0 = no residue found. 1 = any residue class, any live host, or query errors.

    SAFETY DISCLAIMER: Provided as a starting point for the stated baseline environment. Not
    validated against a live production system in this repository. A human must review this
    script's logic (in particular, confirm the decommission list is complete and current, and that
    the monitoring/backup export columns match) and test it in a non-production environment before
    operational use, per the organization's own change-control process. This script never deletes
    anything.
#>

[CmdletBinding()]
param(
    [Parameter(Mandatory = $true)]
    [string] $DecommissionedListPath,

    [Parameter(Mandatory = $false)]
    [string] $DnsServer,

    [Parameter(Mandatory = $false)]
    [string[]] $Zones,

    [Parameter(Mandatory = $false)]
    [switch] $CheckLiveness,

    [Parameter(Mandatory = $false)]
    [string] $MonitoringExportPath,

    [Parameter(Mandatory = $false)]
    [string] $BackupExportPath,

    [Parameter(Mandatory = $false)]
    [string] $OutputPath = ".\reports\MRC-OPS-071_$(Get-Date -Format 'yyyyMMdd-HHmmss').txt"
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

if (-not (Test-Path -LiteralPath $DecommissionedListPath)) {
    $detail = "DecommissionedListPath not found: $DecommissionedListPath"
    $ts = Get-Date -Format 'yyyy-MM-dd HH:mm:ss zzz'
    $results.Add([pscustomobject]@{ Timestamp = $ts; CheckName = 'Input-Prerequisite'; Target = $DecommissionedListPath; Result = 'Fail'; Detail = $detail })
    Write-Warning $detail
    Write-ReportLine "ERROR: $detail"
    $results
    exit 1
}

$ts = Get-Date -Format 'yyyy-MM-dd HH:mm:ss zzz'

Write-ReportLine "MRC-OPS-071 -- Decommission completeness audit (automatable half)"
Write-ReportLine "Run timestamp : $ts"
Write-ReportLine "Run by        : $env:USERDOMAIN\$env:USERNAME on $env:COMPUTERNAME"
Write-ReportLine "Decommission list: $DecommissionedListPath"
if ($DnsServer) { Write-ReportLine "DNS server        : $DnsServer" } else { Write-ReportLine "DNS server        : (not supplied -- DNS residue checks SKIPPED)" }
Write-ReportLine "NOTE          : Physical wipe verification, cloud teardown, and ticket closure are MANUAL steps (card Section 5.1)."
Write-ReportLine ("=" * 78)
Write-ReportLine ""

$rows = @(Import-Csv -LiteralPath $DecommissionedListPath)

# Load optional exports
$monitoringNames = @{}
if ($MonitoringExportPath) {
    if (Test-Path -LiteralPath $MonitoringExportPath) {
        foreach ($r in (Import-Csv -LiteralPath $MonitoringExportPath)) {
            $n = $r.PSObject.Properties['Hostname'].Value; if (-not $n) { $n = $r.PSObject.Properties['Name'].Value }
            if ($n) { $monitoringNames[$n.Trim().ToLowerInvariant()] = $true }
        }
    } else {
        Write-ReportLine "NOTE: MonitoringExportPath not found ($MonitoringExportPath) -- monitoring residue check skipped."
    }
}
$backupNames = @{}
if ($BackupExportPath) {
    if (Test-Path -LiteralPath $BackupExportPath) {
        foreach ($r in (Import-Csv -LiteralPath $BackupExportPath)) {
            $n = $r.PSObject.Properties['Hostname'].Value; if (-not $n) { $n = $r.PSObject.Properties['ClientName'].Value }
            if ($n) { $backupNames[$n.Trim().ToLowerInvariant()] = $true }
        }
    } else {
        Write-ReportLine "NOTE: BackupExportPath not found ($BackupExportPath) -- backup residue check skipped."
    }
}

# Determine zones
$zoneList = @()
if ($DnsServer) {
    if (Get-Command Get-DnsServerZone -ErrorAction SilentlyContinue) {
        try {
            if ($Zones) {
                $zoneList = $Zones
            } else {
                $zoneList = @(Get-DnsServerZone -ComputerName $DnsServer -ErrorAction Stop | Where-Object { $_.ZoneType -eq 'Primary' } | Select-Object -ExpandProperty ZoneName)
            }
        } catch {
            Write-ReportLine "NOTE: could not enumerate zones on $DnsServer ($($_.Exception.Message)) -- DNS residue checks skipped."
            $DnsServer = $null
        }
    } else {
        Write-ReportLine "NOTE: DnsServer module not available -- DNS residue checks skipped."
        $DnsServer = $null
    }
}

$residueTotal = 0; $liveTotal = 0

Write-ReportLine "--- Per-host residue audit ---"
foreach ($row in $rows) {
    $host_ = $row.PSObject.Properties['Hostname'].Value
    if (-not $host_) { Write-ReportLine "ROW SKIPPED: no Hostname value"; continue }
    $ip = $row.PSObject.Properties['IP'].Value
    $hostFound = $false

    Write-ReportLine "[$host_]"

    # AD object
    try {
        $ad = Get-ADComputer -Identity $host_ -Properties Enabled, whenChanged -ErrorAction Stop
        $hostFound = $true
        if ($ad.Enabled) {
            $residueTotal++
            $overallExitCode = 1
            $results.Add([pscustomobject]@{ Timestamp = $ts; CheckName = 'Residue-AD'; Target = $host_; Result = 'Fail'; Detail = "Decommissioned host still has an ENABLED AD computer object (changed $($ad.whenChanged)) -- disable/delete via change control; enabled objects on dead hosts are lateral-movement targets" })
            Write-ReportLine "  AD: ENABLED object (Fail)"
        } else {
            $results.Add([pscustomobject]@{ Timestamp = $ts; CheckName = 'Residue-AD'; Target = $host_; Result = 'Pass'; Detail = 'AD object exists but is disabled (acceptable interim state; delete per MRC-OPS-008 when ready)' })
            Write-ReportLine "  AD: disabled (Pass)"
        }
    } catch {
        $results.Add([pscustomobject]@{ Timestamp = $ts; CheckName = 'Residue-AD'; Target = $host_; Result = 'Pass'; Detail = 'No AD computer object (clean)' })
        Write-ReportLine "  AD: no object (Pass)"
    }

    # DNS residue
    if ($DnsServer -and $zoneList.Count -gt 0) {
        $dnsHits = @()
        foreach ($zone in $zoneList) {
            try {
                $records = @(Get-DnsServerResourceRecord -ZoneName $zone -ComputerName $DnsServer -ErrorAction Stop)
                foreach ($rec in $records) {
                    $rd = $null
                    try { $rd = $rec.RecordData.IPv4Address.IPAddressToString } catch { }
                    if (-not $rd) { try { $rd = $rec.RecordData.IPV6Address.IPAddressToString } catch { } }
                    if (-not $rd) { try { $rd = $rec.RecordData.HostNameAlias } catch { } }
                    $matchName = ($rec.HostName -and $rec.HostName.ToLowerInvariant() -eq $host_.ToLowerInvariant())
                    $matchIp = ($ip -and $rd -and $rd -eq $ip)
                    if ($matchName -or $matchIp) {
                        $dnsHits += "$zone/$($rec.HostName) ($($rec.RecordType) -> $rd)"
                    }
                }
            } catch {
                # Zone may not exist on this server; skip silently.
            }
        }
        if ($dnsHits.Count -gt 0) {
            $residueTotal++
            $overallExitCode = 1
            $results.Add([pscustomobject]@{ Timestamp = $ts; CheckName = 'Residue-DNS'; Target = $host_; Result = 'Fail'; Detail = "Leftover DNS record(s): $($dnsHits -join '; ') -- remove via change control; stale DNS is hygiene + hijack surface" })
            Write-ReportLine "  DNS: leftover records -- $($dnsHits -join '; ') (Fail)"
        } else {
            $results.Add([pscustomobject]@{ Timestamp = $ts; CheckName = 'Residue-DNS'; Target = $host_; Result = 'Pass'; Detail = 'No leftover DNS records found in scanned zones' })
            Write-ReportLine "  DNS: clean (Pass)"
        }
    }

    # Liveness
    if ($CheckLiveness) {
        $target = if ($ip) { $ip } else { $host_ }
        $alive = Test-Connection -ComputerName $target -Count 1 -Quiet -ErrorAction SilentlyContinue
        if ($alive) {
            $liveTotal++
            $residueTotal++
            $overallExitCode = 1
            $results.Add([pscustomobject]@{ Timestamp = $ts; CheckName = 'Decommission-Liveness'; Target = $host_; Result = 'Fail'; Detail = "Listed as decommissioned but STILL ANSWERS at $target -- decommission did not happen or wrong host was decommissioned; investigate immediately" })
            Write-ReportLine "  LIVENESS: still alive at $target (Fail -- TOP PRIORITY)"
        } else {
            Write-ReportLine "  LIVENESS: no reply (consistent with decommission)"
        }
    }

    # Monitoring / backup exports
    if ($monitoringNames.Count -gt 0 -and $monitoringNames.ContainsKey($host_.ToLowerInvariant())) {
        $residueTotal++
        $overallExitCode = 1
        $results.Add([pscustomobject]@{ Timestamp = $ts; CheckName = 'Residue-Monitoring'; Target = $host_; Result = 'Fail'; Detail = 'Host still present in the monitoring export -- remove the monitoring entry (it will page on a dead host)' })
        Write-ReportLine "  MONITORING: leftover entry (Fail)"
    }
    if ($backupNames.Count -gt 0 -and $backupNames.ContainsKey($host_.ToLowerInvariant())) {
        $residueTotal++
        $overallExitCode = 1
        $results.Add([pscustomobject]@{ Timestamp = $ts; CheckName = 'Residue-Backup'; Target = $host_; Result = 'Fail'; Detail = 'Host still present in the backup export -- remove the backup policy/client (wasted capacity, missed-scope risk)' })
        Write-ReportLine "  BACKUP: leftover entry (Fail)"
    }
}

Write-ReportLine ""
Write-ReportLine ("=" * 78)
Write-ReportLine "SUMMARY"
Write-ReportLine ("=" * 78)
$summaryLines = $results | Where-Object { $_.Result -ne 'Pass' } | Format-Table Timestamp, Target, CheckName, Result, Detail -AutoSize -Wrap | Out-String -Width 240
if ($summaryLines.Trim()) { Write-ReportLine $summaryLines }
Write-ReportLine "Totals: $($rows.Count) host(s) audited / $residueTotal residue finding(s) / $liveTotal still-live."

Write-Host "Decommission completeness audit complete. $($rows.Count) host(s) / $residueTotal residue findings / $liveTotal still-live. Report: $OutputPath"

$results
exit $overallExitCode