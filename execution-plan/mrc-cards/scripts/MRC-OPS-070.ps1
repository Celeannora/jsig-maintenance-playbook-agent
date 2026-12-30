<#
.SYNOPSIS
    Reconciles the server inventory against Active Directory: finds unmanaged and ghost servers.

.DESCRIPTION
    Automates MRC-OPS-070 -- Server inventory reconciliation sweep (monthly task,
    execution-plan/mrc-cards/ops/MRC-OPS-070.md).

    Compares two populations:
      - AD side: every enabled/disabled computer object in Active Directory (Get-ADComputer).
      - Inventory side: the rows of -InventoryPath (a CSV exported from the organization's inventory
        tool/CMDB; the hostname column name is given by -HostnameColumn, default 'Hostname').

    Findings:
      - UNMANAGED (in AD, not in inventory) -> Fail. A live AD computer object that the inventory
        does not know about is either a missed recording or an unauthorized/stale object; either way
        it must be dispositioned (record it, or clean it up via MRC-OPS-008/071).
      - GHOST (in inventory, not in AD) -> Warning by default. If -PingGhosts is supplied, each
        ghost is pinged: a ghost that ANSWERS is a Fail (a live server missing from AD is a serious
        inventory/identity gap), while a ghost that does not answer stays a Warning (likely already
        decommissioned -- confirm and remove from inventory).

    This script is READ-ONLY. It never creates/updates inventory records and never deletes AD
    objects; both are change-controlled actions routed to the card's Procedure (MRC-OPS-008/071 and
    the inventory owner).

.PARAMETER InventoryPath
    Path to the inventory export CSV. Required.

.PARAMETER HostnameColumn
    Name of the column in the inventory CSV holding the server hostname. Default: 'Hostname'.

.PARAMETER PingGhosts
    Switch. When set, ghost servers are pinged to distinguish live-but-missing-from-AD (Fail) from
    likely-decommissioned (Warning).

.PARAMETER Server
    Optional specific domain controller for the AD query. Defaults to AD's normal DC locator.

.PARAMETER OutputPath
    Path to write the combined report file. Defaults to
    .\reports\MRC-OPS-070_<yyyyMMdd-HHmmss>.txt (created if it does not exist).

.EXAMPLE
    .\MRC-OPS-070.ps1 -InventoryPath .\inventory-export.csv -HostnameColumn ServerName -PingGhosts
    Monthly reconciliation with ghost liveness probing.

.NOTES
    MRC ID     : MRC-OPS-070 -- Server inventory reconciliation sweep
    Card       : ../ops/MRC-OPS-070.md
    Frequency  : Monthly
    Baseline   : Active Directory + inventory tool/CMDB (per AGENTS.md rule 8)
    Requires   : The ActiveDirectory PowerShell module (RSAT-AD-PowerShell). The inventory export
                 must be current -- reconcile against a stale export and the ghosts are an artifact
                 of the export, not of reality; confirm the export timestamp before acting.
    Exit codes : 0 = inventory and AD match (modulo ghosts that do not answer). 1 = any unmanaged
                 server, any live ghost, or a prerequisite/query error.

    SAFETY DISCLAIMER: Provided as a starting point for the stated baseline environment. Not
    validated against a live production system in this repository. A human must review this
    script's logic (in particular, confirm the hostname column matches the export's actual format --
    FQDN vs NetBIOS mismatches produce false ghosts) and test it in a non-production environment
    before operational use, per the organization's own change-control process. This script never
    modifies AD or the inventory.
#>

[CmdletBinding()]
param(
    [Parameter(Mandatory = $true)]
    [string] $InventoryPath,

    [Parameter(Mandatory = $false)]
    [string] $HostnameColumn = 'Hostname',

    [Parameter(Mandatory = $false)]
    [switch] $PingGhosts,

    [Parameter(Mandatory = $false)]
    [string] $Server,

    [Parameter(Mandatory = $false)]
    [string] $OutputPath = ".\reports\MRC-OPS-070_$(Get-Date -Format 'yyyyMMdd-HHmmss').txt"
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

if (-not (Test-Path -LiteralPath $InventoryPath)) {
    $detail = "InventoryPath not found: $InventoryPath"
    $ts = Get-Date -Format 'yyyy-MM-dd HH:mm:ss zzz'
    $results.Add([pscustomobject]@{ Timestamp = $ts; CheckName = 'Input-Prerequisite'; Target = $InventoryPath; Result = 'Fail'; Detail = $detail })
    Write-Warning $detail
    Write-ReportLine "ERROR: $detail"
    $results
    exit 1
}

$ts = Get-Date -Format 'yyyy-MM-dd HH:mm:ss zzz'

Write-ReportLine "MRC-OPS-070 -- Server inventory reconciliation sweep"
Write-ReportLine "Run timestamp : $ts"
Write-ReportLine "Run by        : $env:USERDOMAIN\$env:USERNAME on $env:COMPUTERNAME"
Write-ReportLine "Inventory     : $InventoryPath (hostname column: $HostnameColumn)"
Write-ReportLine ("=" * 78)
Write-ReportLine ""

$adParams = @{ Properties = @('OperatingSystem', 'LastLogonDate', 'whenCreated'); ErrorAction = 'Stop' }
if ($Server) { $adParams['Server'] = $Server }

try {
    $adComputers = @(Get-ADComputer -Filter * @adParams)
} catch {
    $overallExitCode = 1
    $results.Add([pscustomobject]@{ Timestamp = $ts; CheckName = 'AD-Query'; Target = 'Domain'; Result = 'Fail'; Detail = "Could not query AD computers: $($_.Exception.Message)" })
    Write-ReportLine "ERROR: $($_.Exception.Message)"
    $results
    exit 1
}

$adNames = @{}
foreach ($c in $adComputers) {
    $adNames[$c.Name.ToLowerInvariant()] = $c
    if ($c.DistinguishedName -and $c.Name) {
        # Also index the short name from the DN in case inventory uses FQDN.
        $adNames[$c.Name.ToLowerInvariant().Split('.')[0]] = $c
    }
}

$invRows = @(Import-Csv -LiteralPath $InventoryPath)
if ($invRows.Count -eq 0) {
    $overallExitCode = 1
    $results.Add([pscustomobject]@{ Timestamp = $ts; CheckName = 'Input-Content'; Target = $InventoryPath; Result = 'Fail'; Detail = 'Inventory export is EMPTY -- confirm the export produced rows before trusting any findings' })
    Write-ReportLine "ERROR: inventory export is empty."
    $results
    exit 1
}

if (-not ($invRows[0].PSObject.Properties.Name -contains $HostnameColumn)) {
    $overallExitCode = 1
    $results.Add([pscustomobject]@{ Timestamp = $ts; CheckName = 'Input-Column'; Target = $InventoryPath; Result = 'Fail'; Detail = "Column '$HostnameColumn' not found in the inventory CSV. Available columns: $($invRows[0].PSObject.Properties.Name -join ', '). Pass the correct name via -HostnameColumn." })
    Write-ReportLine "ERROR: column '$HostnameColumn' not in inventory. Available: $($invRows[0].PSObject.Properties.Name -join ', ')"
    $results
    exit 1
}

$invNames = @{}
foreach ($row in $invRows) {
    $name = $row.$HostnameColumn
    if ($name) {
        $invNames[$name.Trim().ToLowerInvariant()] = $row
        $invNames[$name.Trim().ToLowerInvariant().Split('.')[0]] = $row
    }
}

$unmanaged = 0; $ghosts = 0; $liveGhosts = 0

Write-ReportLine "--- Unmanaged servers (in AD, NOT in inventory) ---"
foreach ($c in $adComputers) {
    $short = $c.Name.ToLowerInvariant().Split('.')[0]
    if (-not $invNames.ContainsKey($c.Name.ToLowerInvariant()) -and -not $invNames.ContainsKey($short)) {
        $unmanaged++
        $overallExitCode = 1
        $results.Add([pscustomobject]@{ Timestamp = $ts; CheckName = 'Unmanaged-Server'; Target = $c.Name; Result = 'Fail'; Detail = "Computer object exists in AD (OS: $($c.OperatingSystem), LastLogon=$($c.LastLogonDate)) but NOT in the inventory -- record it in the inventory, or if stale/unauthorized, disposition via MRC-OPS-008/071" })
        Write-ReportLine "UNMANAGED: $($c.Name) (OS: $($c.OperatingSystem)) (Fail)"
    }
}
if ($unmanaged -eq 0) { Write-ReportLine "None." }

Write-ReportLine ""
Write-ReportLine "--- Ghost servers (in inventory, NOT in AD) ---"
foreach ($key in $invNames.Keys) {
    if (-not $adNames.ContainsKey($key)) {
        # Only report the canonical (non-short) key once to avoid double-listing.
        if ($key -ne $key.Split('.')[0]) { continue }
        $ghosts++
        $alive = $null
        if ($PingGhosts) {
            $alive = Test-Connection -ComputerName $key -Count 1 -Quiet -ErrorAction SilentlyContinue
        }
        if ($alive) {
            $liveGhosts++
            $overallExitCode = 1
            $results.Add([pscustomobject]@{ Timestamp = $ts; CheckName = 'Live-Ghost'; Target = $key; Result = 'Fail'; Detail = "In inventory and ANSWERS PING but has NO AD computer object -- live server missing from AD is a serious identity/inventory gap; investigate immediately (rogue host, failed decommission, or AD cleanup gone wrong)" })
            Write-ReportLine "LIVE GHOST: $key (answers ping, no AD object) (Fail)"
        } else {
            $results.Add([pscustomobject]@{ Timestamp = $ts; CheckName = 'Ghost-Server'; Target = $key; Result = 'Warning'; Detail = "In inventory but no AD computer object$(if ($PingGhosts) { ' and does not answer ping' }) -- likely decommissioned; confirm and remove from inventory" })
            Write-ReportLine "GHOST: $key$(if ($PingGhosts) { ' (no ping reply)' }) (Warning)"
        }
    }
}
if ($ghosts -eq 0) { Write-ReportLine "None." }

Write-ReportLine ""
Write-ReportLine ("=" * 78)
Write-ReportLine "SUMMARY"
Write-ReportLine ("=" * 78)
$summaryLines = $results | Where-Object { $_.Result -ne 'Pass' } | Format-Table Timestamp, Target, CheckName, Result, Detail -AutoSize -Wrap | Out-String -Width 240
if ($summaryLines.Trim()) { Write-ReportLine $summaryLines }
Write-ReportLine "Totals: $($adComputers.Count) AD computer objects / $($invNames.Count) inventory entries / $unmanaged unmanaged / $ghosts ghosts ($liveGhosts live)."

Write-Host "Inventory reconciliation complete. $($adComputers.Count) servers in AD / $($invRows.Count) in inventory / $unmanaged unmanaged / $ghosts ghosts ($liveGhosts alive). Report: $OutputPath"

$results
exit $overallExitCode