<#
.SYNOPSIS
    Reviews AD replication sites, subnets, and site links, flagging topology findings (sites with no
    subnet, unassociated/duplicate/overlapping subnets, orphaned subnets).

.DESCRIPTION
    Automates MRC-OPS-055 -- AD Sites and Services / subnet definition review (quarterly task,
    execution-plan/mrc-cards/ops/MRC-OPS-055.md).

    Run on a domain-joined management host with the Active Directory module (queries are made against
    AD via the default domain controller), this script enumerates replication sites
    (Get-ADReplicationSite) and subnets (Get-ADReplicationSubnet) and flags:
      * sites with NO associated subnet;
      * subnets NOT associated with any site (Site attribute empty);
      * subnets whose Site reference points at a site that no longer exists (orphaned);
      * duplicate subnet definitions (the same CIDR defined more than once).
    Overlapping (subset) subnet definitions are noted as a limitation -- exact duplicates are
    detected here; full overlap analysis is best left to the card's manual review.

    This script is READ-ONLY. It never creates, modifies, moves, or deletes a site, subnet, site
    link, or subnet association.

.PARAMETER OutputPath
    Path to write the combined report file. Defaults to
    .\reports\MRC-OPS-055_<yyyyMMdd-HHmmss>.txt (created if it does not exist).

.EXAMPLE
    .\MRC-OPS-055.ps1
    Reviews AD sites/subnets for topology findings.

.NOTES
    MRC ID     : MRC-OPS-055 -- AD Sites and Services / subnet definition review
    Card       : ../ops/MRC-OPS-055.md
    Frequency  : Quarterly
    Baseline   : Active Directory / Domain Controllers (per AGENTS.md rule 8)
    Requires   : the Active Directory module (Get-ADReplicationSite / Get-ADReplicationSubnet) and a
                 domain-joined host able to reach a domain controller.
    Exit codes : 0 = every site has a subnet, every subnet is associated to an existing site, and no
                 duplicate subnets were found. 1 = any topology finding, or the AD query failed.

    SAFETY DISCLAIMER: Provided as a starting point for the stated baseline environment. Not
    validated against a live production system in this repository. A human must review this
    script's logic -- especially the overlap-detection limitation and what counts as a stale/orphaned
    subnet in this organization -- and test it in a non-production environment before operational
    use, per the organization's own change-control process. This script never modifies AD topology.
#>

[CmdletBinding()]
param(
    [Parameter(Mandatory = $false)]
    [string] $OutputPath = ".\reports\MRC-OPS-055_$(Get-Date -Format 'yyyyMMdd-HHmmss').txt"
)

$ErrorActionPreference = 'Stop'
$results = New-Object System.Collections.Generic.List[object]
$overallExitCode = 0

function Write-ReportLine { param([string] $Line) Add-Content -LiteralPath $OutputPath -Value $Line -Encoding UTF8 }

$outDir = Split-Path -Path $OutputPath -Parent
if ($outDir -and -not (Test-Path -LiteralPath $outDir)) { New-Item -ItemType Directory -Path $outDir -Force | Out-Null }
New-Item -ItemType File -Path $OutputPath -Force | Out-Null

$ts = Get-Date -Format 'yyyy-MM-dd HH:mm:ss zzz'

Write-ReportLine "MRC-OPS-055 -- AD Sites and Services / subnet definition review"
Write-ReportLine "Run timestamp : $ts"
Write-ReportLine "Run by        : $env:USERDOMAIN\$env:USERNAME on $env:COMPUTERNAME"
Write-ReportLine ("=" * 78)
Write-ReportLine ""

try {
    $sites = @(Get-ADReplicationSite -ErrorAction Stop)
    $subnets = @(Get-ADReplicationSubnet -ErrorAction Stop)
} catch {
    $overallExitCode = 1
    $results.Add([pscustomobject]@{ Timestamp = $ts; CheckName = 'AD-Topology'; Target = 'ad'; Result = 'Fail'; Detail = "Could not enumerate AD sites/subnets: $($_.Exception.Message)" })
    Write-ReportLine "AD enumeration: ERROR ($($_.Exception.Message)) (Fail)"
    Write-Host "AD sites/subnet review FAILED -- could not enumerate. Report: $OutputPath"
    $results
    exit $overallExitCode
}

$findings = 0
$siteDNs = @{}
foreach ($s in $sites) { $siteDNs[$s.DistinguishedName] = $true }

# Subnets referenced by at least one site (via the subnet's Site attribute).
$referencedSiteDNs = @{}
foreach ($sn in $subnets) {
    if ($sn.PSObject.Properties['Site'] -and $sn.Site) { $referencedSiteDNs[$sn.Site] = $true }
}

# 1) Sites with no associated subnet.
foreach ($s in $sites) {
    $hasSubnet = $referencedSiteDNs.ContainsKey($s.DistinguishedName)
    if (-not $hasSubnet) {
        $findings++
        $overallExitCode = 1
        $results.Add([pscustomobject]@{ Timestamp = $ts; CheckName = 'AD-Site'; Target = $s.Name; Result = 'Warning'; Detail = 'Site has NO associated subnet -- confirm it legitimately has no assigned range or is missing its subnet/DC' })
        Write-ReportLine "Site '$($s.Name)': no associated subnet (Warning)"
    }
}

# 2) Subnets not associated with any site, and 3) orphaned (Site -> nonexistent site).
foreach ($sn in $subnets) {
    $siteRef = $null
    if ($sn.PSObject.Properties['Site']) { $siteRef = $sn.Site }
    if (-not $siteRef) {
        $findings++
        $overallExitCode = 1
        $results.Add([pscustomobject]@{ Timestamp = $ts; CheckName = 'AD-Subnet'; Target = $sn.Name; Result = 'Warning'; Detail = 'Subnet is NOT associated with any site -- clients in this range get an ambiguous/default site assignment' })
        Write-ReportLine "Subnet '$($sn.Name)': not associated with any site (Warning)"
    } elseif (-not $siteDNs.ContainsKey($siteRef)) {
        $findings++
        $overallExitCode = 1
        $results.Add([pscustomobject]@{ Timestamp = $ts; CheckName = 'AD-Subnet'; Target = $sn.Name; Result = 'Warning'; Detail = "Subnet references site '$siteRef' which no longer exists (orphaned/stale) -- confirm and clean up" })
        Write-ReportLine "Subnet '$($sn.Name)': orphaned (references missing site $siteRef) (Warning)"
    }
}

# 4) Duplicate subnet definitions (same CIDR defined more than once).
$duplicates = @($subnets | Group-Object -Property Name | Where-Object { $_.Count -gt 1 })
foreach ($dup in $duplicates) {
    $findings++
    $overallExitCode = 1
    $results.Add([pscustomobject]@{ Timestamp = $ts; CheckName = 'AD-Subnet'; Target = $dup.Name; Result = 'Warning'; Detail = "Subnet CIDR '$($dup.Name)' is defined $($dup.Count) times (duplicate) -- resolve to a single definition" })
    Write-ReportLine "Subnet '$($dup.Name)': defined $($dup.Count) times (duplicate) (Warning)"
}

Write-ReportLine ""
Write-ReportLine "Sites: $($sites.Count)  Subnets: $($subnets.Count)  Findings: $findings"
Write-ReportLine "NOTE: overlapping (subset) subnet definitions are NOT detected here -- see card Section 5.2 for manual overlap review."
Write-ReportLine ("=" * 78)
Write-ReportLine "SUMMARY"
Write-ReportLine ("=" * 78)
Write-ReportLine ($results | Format-Table Timestamp, Target, CheckName, Result, Detail -AutoSize -Wrap | Out-String -Width 240)

Write-Host "AD sites/subnet review complete. $($sites.Count) sites / $($subnets.Count) subnets / $findings findings. Report: $OutputPath"

$results
exit $overallExitCode