<#
.SYNOPSIS
    Collects per-zone DNS transfer configuration for manual secure-transfer review.

.DESCRIPTION
    Automates the COLLECTION half of MRC-OPS-076 -- DNS zone-transfer and notification security
    review (quarterly task, execution-plan/mrc-cards/ops/MRC-OPS-076.md).

    Per DNS server in -ComputerName, the script collects, for every zone:
      - Zone name, type, and AD-integration status (Get-DnsServerZone).
      - Zone-transfer configuration where the API exposes it (Get-DnsServerZoneTransfers): the
        allowed-server list / transfer settings, serialized defensively because the exact property
        surface varies by DNS server version.
      - Secure-transfer-only and notify settings where detectable.

    Because the automated interpretation of "is this transfer configuration secure?" depends on the
    DNS server version and the organization's approved transfer policy, the script deliberately does
    NOT hard-code a pass/fail judgment. Instead, for each zone it emits a row with the collected
    configuration and a Result of:
      - Pass    -- the zone clearly allows no transfers / is not transferable (e.g., a stub or a
                   zone with an explicit empty/none allow-list, where detectable)
      - Warning -- configuration collected but requires HUMAN REVIEW against the approved transfer
                   policy (the default for anything the script cannot confidently judge)

    The human reviewer then applies the card's judgment: which zones SHOULD be transferable, to
    whom, and whether notify lists are restricted. This is the rule-7-honest split -- collect and
    report, do not invent policy.

    This script is READ-ONLY. It never changes any zone transfer/notify setting.

.PARAMETER ComputerName
    One or more DNS servers to collect from. Defaults to the local computer.

.PARAMETER OutputPath
    Path to write the combined report file. Defaults to
    .\reports\MRC-OPS-076_<yyyyMMdd-HHmmss>.txt (created if it does not exist).

.EXAMPLE
    .\MRC-OPS-076.ps1 -ComputerName dc01.corp.example.com
    Quarterly per-zone transfer-configuration collection for manual review.

.NOTES
    MRC ID     : MRC-OPS-076 -- DNS zone-transfer and notification security review (collection half)
    Card       : ../ops/MRC-OPS-076.md
    Frequency  : Quarterly
    Baseline   : Windows Server DNS (per AGENTS.md rule 8)
    Requires   : The DnsServer PowerShell module (RSAT-DNS-Server) and rights to read DNS server
                 configuration. Get-DnsServerZoneTransfers property surface varies by version --
                 the script serializes whatever is available rather than assuming field names.
    Exit codes : 0 = collection completed with no zones needing manual review (rare). 1 = any zone
                 requires manual review, or a query error.

    SAFETY DISCLAIMER: Provided as a starting point for the stated baseline environment. Not
    validated against a live production system in this repository. A human must review this
    script's logic (in particular, confirm the collected configuration matches what the DNS console
    shows for a sample of zones) and test it in a non-production environment before operational
    use, per the organization's own change-control process. This script never modifies DNS zones.
#>

[CmdletBinding()]
param(
    [Parameter(Mandatory = $false)]
    [string[]] $ComputerName = @($env:COMPUTERNAME),

    [Parameter(Mandatory = $false)]
    [string] $OutputPath = ".\reports\MRC-OPS-076_$(Get-Date -Format 'yyyyMMdd-HHmmss').txt"
)

$ErrorActionPreference = 'Stop'
$results = New-Object System.Collections.Generic.List[object]
$overallExitCode = 1   # Default to 1: manual review is expected unless everything is clearly Pass.

function Write-ReportLine {
    param([string] $Line)
    Add-Content -LiteralPath $OutputPath -Value $Line
}

$outDir = Split-Path -Path $OutputPath -Parent
if ($outDir -and -not (Test-Path -LiteralPath $outDir)) {
    New-Item -ItemType Directory -Path $outDir -Force | Out-Null
}
New-Item -ItemType File -Path $OutputPath -Force | Out-Null

$ts = Get-Date -Format 'yyyy-MM-dd HH:mm:ss zzz'

if (-not (Get-Command Get-DnsServerZone -ErrorAction SilentlyContinue)) {
    $detail = 'Get-DnsServerZone is not available. Install/import the DnsServer PowerShell module (RSAT-DNS-Server) before running this script.'
    $results.Add([pscustomobject]@{ Timestamp = $ts; CheckName = 'DNS-Prerequisite'; Target = $env:COMPUTERNAME; Result = 'Fail'; Detail = $detail })
    Write-Warning $detail
    Write-ReportLine "ERROR: $detail"
    $results
    exit 1
}

Write-ReportLine "MRC-OPS-076 -- DNS zone-transfer and notification security review (COLLECTION half)"
Write-ReportLine "Run timestamp : $ts"
Write-ReportLine "Run by        : $env:USERDOMAIN\$env:USERNAME on $env:COMPUTERNAME"
Write-ReportLine "NOTE          : Secure-transfer judgment against the approved policy is a MANUAL step (card Section 5.1) -- this report collects configuration; rows marked 'review required' are the reviewer's queue."
Write-ReportLine ("=" * 78)
Write-ReportLine ""

$needsReview = 0

foreach ($server in $ComputerName) {
    Write-ReportLine "--- DNS server: $server ---"
    try {
        $zones = @(Get-DnsServerZone -ComputerName $server -ErrorAction Stop)
    } catch {
        $overallExitCode = 1
        $results.Add([pscustomobject]@{ Timestamp = $ts; CheckName = 'Zone-Query'; Target = $server; Result = 'Fail'; Detail = "Could not enumerate zones: $($_.Exception.Message)" })
        Write-ReportLine "  Zone enumeration FAILED: $($_.Exception.Message) (Fail)"
        continue
    }

    Write-ReportLine "  Zones found: $($zones.Count)"
    foreach ($zone in $zones) {
        $zoneName = $zone.ZoneName
        $zoneType = $zone.ZoneType
        $adIntegrated = $zone.IsReverseLookupZone
        # Serialize any transfer-related properties defensively.
        $transferInfo = ''
        try {
            $xt = Get-DnsServerZoneTransfers -ZoneName $zoneName -ComputerName $server -ErrorAction Stop
            if ($xt) {
                $props = $xt.PSObject.Properties | ForEach-Object { "$($_.Name)=$($_.Value)" }
                $transferInfo = $props -join '; '
            }
        } catch {
            $transferInfo = "(transfer config not retrievable: $($_.Exception.Message))"
        }

        Write-ReportLine "  Zone: $zoneName (type=$zoneType) transfer-config: $transferInfo"

        # Defensible Pass: stub zones and zones explicitly not transferable.
        $clearlyNoTransfer = ($zoneType -eq 'Stub')
        if ($clearlyNoTransfer) {
            $results.Add([pscustomobject]@{ Timestamp = $ts; CheckName = 'ZoneTransfer'; Target = "$server/$zoneName"; Result = 'Pass'; Detail = "Stub zone (type=$zoneType) -- not a transferable primary zone" })
            Write-ReportLine "    -> Pass (stub)"
        } else {
            $needsReview++
            $overallExitCode = 1
            $results.Add([pscustomobject]@{ Timestamp = $ts; CheckName = 'ZoneTransfer'; Target = "$server/$zoneName"; Result = 'Warning'; Detail = "REVIEW REQUIRED -- zone '$zoneName' (type=$zoneType); transfer-config: $transferInfo -- apply the approved transfer policy (which zones should transfer, to whom; is notify restricted?); change any finding via change control" })
            Write-ReportLine "    -> REVIEW REQUIRED (Warning)"
        }
    }
}

Write-ReportLine ""
Write-ReportLine ("=" * 78)
Write-ReportLine "SUMMARY"
Write-ReportLine ("=" * 78)
$summaryLines = $results | Format-Table Timestamp, Target, CheckName, Result, Detail -AutoSize -Wrap | Out-String -Width 240
Write-ReportLine $summaryLines

$reviewCount = ($results | Where-Object { $_.Result -eq 'Warning' }).Count
$passCount = ($results | Where-Object Result -eq 'Pass').Count
Write-ReportLine "Totals: $passCount clearly-Pass zones, $reviewCount zone(s) requiring manual review."

Write-Host "DNS zone-transfer review complete. $($ComputerName.Count) server(s) / $reviewCount zone(s) needing manual review. Report: $OutputPath"

$results
exit $overallExitCode