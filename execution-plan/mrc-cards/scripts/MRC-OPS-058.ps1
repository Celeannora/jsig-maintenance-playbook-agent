<#
.SYNOPSIS
    Sweeps domain privileged-group membership against an approved roster (or bootstraps the roster).

.DESCRIPTION
    Automates MRC-OPS-058 -- Domain privileged-group membership sweep (quarterly task,
    execution-plan/mrc-cards/ops/MRC-OPS-058.md).

    Enumerates the members of each privileged group in -Groups (default: Domain Admins,
    Enterprise Admins, Schema Admins, Group Policy Creator Owners, Account Operators, DNS Admins,
    Server Operators, Backup Operators) using Get-ADGroupMember -Recursive (nested membership
    included -- a common review blind spot).

    Two modes:
      1. BOOTSTRAP (first run): supply -ExportRosterPath and the script writes the CURRENT
         membership of every group to a CSV (columns: Group, Member, MemberSamAccountName,
         ObjectClass) for ISSO review/approval. No pass/fail is produced in this mode.
      2. COMPARE (subsequent runs): supply -ApprovedRosterPath and the script compares current
         membership against the approved roster, reporting:
           - members present now but NOT on the roster  -> Fail (unauthorized privileged change
             candidate -- verify against change tickets; escalate if none exists)
           - roster members NO LONGER present           -> Fail (unmatched removal -- verify against
             change tickets)
           - a group that is missing entirely or unexpectedly empty -> Fail

    Roster CSV format: at minimum a 'Group' column and a 'Member' column (SamAccountName or name,
    as exported by this script's bootstrap mode).

    This script is READ-ONLY. It never adds or removes any group member. Adding/removing privileged
    members is a privileged, change-controlled action requiring ISSO/ISSM approval.

.PARAMETER Groups
    Optional list of group identities (SamAccountName or DN) to sweep. Defaults to the eight
    well-known privileged groups listed in .DESCRIPTION.

.PARAMETER ApprovedRosterPath
    Path to the approved roster CSV (COMPARE mode). Omit for BOOTSTRAP mode (then -ExportRosterPath
    is required).

.PARAMETER ExportRosterPath
    Path to write the bootstrapped roster CSV (BOOTSTRAP mode).

.PARAMETER Server
    Optional specific domain controller to query. Defaults to AD's normal DC locator.

.PARAMETER OutputPath
    Path to write the combined report file. Defaults to
    .\reports\MRC-OPS-058_<yyyyMMdd-HHmmss>.txt (created if it does not exist).

.EXAMPLE
    .\MRC-OPS-058.ps1 -ExportRosterPath .\reports\privileged-group-roster-2026-12-20.csv
    First run: capture current membership of all default privileged groups for ISSO approval.

.EXAMPLE
    .\MRC-OPS-058.ps1 -ApprovedRosterPath .\privileged-group-roster-approved.csv
    Subsequent run: compare current membership against the approved roster.

.NOTES
    MRC ID     : MRC-OPS-058 -- Domain privileged-group membership sweep
    Card       : ../ops/MRC-OPS-058.md
    Frequency  : Quarterly
    Baseline   : Active Directory / Windows Server (per AGENTS.md rule 8)
    Requires   : The ActiveDirectory PowerShell module (RSAT-AD-PowerShell) and read access to the
                 groups listed in -Groups.
    Exit codes : 0 = no discrepancies (COMPARE mode) or roster exported cleanly (BOOTSTRAP mode).
                 1 = any unrostered member, unmatched removal, missing/empty group, or the query
                 failed.

    SAFETY DISCLAIMER: Provided as a starting point for the stated baseline environment. Not
    validated against a live production system in this repository. A human must review this
    script's logic (in particular, confirm -Groups covers every privileged group this organization
    recognizes, including any custom groups) and test it in a non-production environment before
    operational use, per the organization's own change-control process. This script never modifies
    group membership.
#>

[CmdletBinding()]
param(
    [Parameter(Mandatory = $false)]
    [string[]] $Groups = @(
        'Domain Admins', 'Enterprise Admins', 'Schema Admins', 'Group Policy Creator Owners',
        'Account Operators', 'DNS Admins', 'Server Operators', 'Backup Operators'
    ),

    [Parameter(Mandatory = $false)]
    [string] $ApprovedRosterPath,

    [Parameter(Mandatory = $false)]
    [string] $ExportRosterPath,

    [Parameter(Mandatory = $false)]
    [string] $Server,

    [Parameter(Mandatory = $false)]
    [string] $OutputPath = ".\reports\MRC-OPS-058_$(Get-Date -Format 'yyyyMMdd-HHmmss').txt"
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

if (-not (Get-Command Get-ADGroupMember -ErrorAction SilentlyContinue)) {
    $detail = 'Get-ADGroupMember is not available. Install/import the ActiveDirectory PowerShell module (RSAT-AD-PowerShell) before running this script.'
    $ts = Get-Date -Format 'yyyy-MM-dd HH:mm:ss zzz'
    $results.Add([pscustomobject]@{ Timestamp = $ts; CheckName = 'AD-Prerequisite'; Target = $env:COMPUTERNAME; Result = 'Fail'; Detail = $detail })
    Write-Warning $detail
    Write-ReportLine "ERROR: $detail"
    $results
    exit 1
}

if (-not $ApprovedRosterPath -and -not $ExportRosterPath) {
    $detail = 'Neither -ApprovedRosterPath (COMPARE mode) nor -ExportRosterPath (BOOTSTRAP mode) was supplied. Run once with -ExportRosterPath to bootstrap the roster, have it approved, then run with -ApprovedRosterPath.'
    $ts = Get-Date -Format 'yyyy-MM-dd HH:mm:ss zzz'
    $results.Add([pscustomobject]@{ Timestamp = $ts; CheckName = 'Mode-Selection'; Target = $env:COMPUTERNAME; Result = 'Fail'; Detail = $detail })
    Write-Warning $detail
    Write-ReportLine "ERROR: $detail"
    $results
    exit 1
}

$ts = Get-Date -Format 'yyyy-MM-dd HH:mm:ss zzz'
$mode = if ($ApprovedRosterPath) { 'COMPARE' } else { 'BOOTSTRAP' }
Write-ReportLine "MRC-OPS-058 -- Domain privileged-group membership sweep ($mode mode)"
Write-ReportLine "Run timestamp : $ts"
Write-ReportLine "Run by        : $env:USERDOMAIN\$env:USERNAME on $env:COMPUTERNAME"
Write-ReportLine "Groups swept  : $($Groups -join ', ')"
Write-ReportLine ("=" * 78)
Write-ReportLine ""

# --- Bootstrap mode -------------------------------------------------------------
if ($ExportRosterPath) {
    $exportRows = New-Object System.Collections.Generic.List[object]
    foreach ($grp in $Groups) {
        try {
            $group = Get-ADGroup -Identity $grp -ErrorAction Stop
            $members = @(Get-ADGroupMember -Identity $group.DistinguishedName -Recursive -ErrorAction Stop)
            Write-ReportLine "--- Group: $($group.SamAccountName) ($($members.Count) member(s), recursive) ---"
            if ($members.Count -eq 0) {
                Write-ReportLine "  (group is EMPTY -- verify this is intended)"
            }
            foreach ($m in $members) {
                $exportRows.Add([pscustomobject]@{
                    Group               = $group.SamAccountName
                    Member              = $m.Name
                    MemberSamAccountName = $m.SamAccountName
                    ObjectClass         = $m.objectClass
                })
                Write-ReportLine "  $($m.Name) [$($m.objectClass)]"
            }
        } catch {
            $overallExitCode = 1
            $results.Add([pscustomobject]@{ Timestamp = $ts; CheckName = 'Group-Enumerate'; Target = $grp; Result = 'Fail'; Detail = "Could not enumerate group: $($_.Exception.Message)" })
            Write-ReportLine "ERROR enumerating ${grp}: $($_.Exception.Message)"
        }
    }
    $exportDir = Split-Path -Path $ExportRosterPath -Parent
    if ($exportDir -and -not (Test-Path -LiteralPath $exportDir)) { New-Item -ItemType Directory -Path $exportDir -Force | Out-Null }
    $exportRows | Export-Csv -LiteralPath $ExportRosterPath -NoTypeInformation
    Write-ReportLine ""
    Write-ReportLine "Roster exported to: $ExportRosterPath ($($exportRows.Count) member row(s))."
    Write-ReportLine "NEXT STEP: submit the roster for ISSO review/approval before the next cycle's COMPARE run."
    Write-Host "Privileged-group roster bootstrap complete. $($exportRows.Count) member row(s) exported to $ExportRosterPath. Report: $OutputPath"
    $results
    exit $overallExitCode
}

# --- Compare mode ---------------------------------------------------------------
if (-not (Test-Path -LiteralPath $ApprovedRosterPath)) {
    $detail = "ApprovedRosterPath not found: $ApprovedRosterPath"
    $results.Add([pscustomobject]@{ Timestamp = $ts; CheckName = 'Roster-Prerequisite'; Target = $ApprovedRosterPath; Result = 'Fail'; Detail = $detail })
    Write-Warning $detail
    Write-ReportLine "ERROR: $detail"
    $results
    exit 1
}

$roster = Import-Csv -LiteralPath $ApprovedRosterPath
$rosterByGroup = @{}
foreach ($row in $roster) {
    $g = $row.Group.Trim()
    if (-not $rosterByGroup.ContainsKey($g)) { $rosterByGroup[$g] = New-Object System.Collections.Generic.HashSet[string] }
    [void]$rosterByGroup[$g].Add($row.Member.Trim().ToLowerInvariant())
}

$unrosteredCount = 0
$removalCount = 0

foreach ($grp in $Groups) {
    $grpKey = $grp.Trim()
    try {
        $group = Get-ADGroup -Identity $grp -ErrorAction Stop
    } catch {
        $overallExitCode = 1
        $results.Add([pscustomobject]@{ Timestamp = $ts; CheckName = 'Group-Missing'; Target = $grpKey; Result = 'Fail'; Detail = "Privileged group not found or not enumerable: $($_.Exception.Message)" })
        Write-ReportLine "--- Group: $grpKey --- NOT FOUND / NOT ENUMERABLE (Fail)"
        continue
    }

    $currentMembers = @{}
    try {
        foreach ($m in (Get-ADGroupMember -Identity $group.DistinguishedName -Recursive -ErrorAction Stop)) {
            $currentMembers[$m.Name.Trim().ToLowerInvariant()] = $m
        }
    } catch {
        $overallExitCode = 1
        $results.Add([pscustomobject]@{ Timestamp = $ts; CheckName = 'Group-Enumerate'; Target = $grpKey; Result = 'Fail'; Detail = "Could not enumerate members: $($_.Exception.Message)" })
        Write-ReportLine "--- Group: $($group.SamAccountName) --- ENUMERATION ERROR (Fail): $($_.Exception.Message)"
        continue
    }

    Write-ReportLine "--- Group: $($group.SamAccountName) ($($currentMembers.Count) current member(s), recursive) ---"

    if ($currentMembers.Count -eq 0) {
        $overallExitCode = 1
        $results.Add([pscustomobject]@{ Timestamp = $ts; CheckName = 'Group-Empty'; Target = $grpKey; Result = 'Fail'; Detail = 'Privileged group is EMPTY or unexpectedly missing members -- verify against approved baseline; unexpected absence is a finding' })
        Write-ReportLine "  Group is EMPTY (Fail -- verify against approved baseline)"
        continue
    }

    $approvedSet = if ($rosterByGroup.ContainsKey($grpKey)) { $rosterByGroup[$grpKey] } else { New-Object System.Collections.Generic.HashSet[string] }
    if (-not $rosterByGroup.ContainsKey($grpKey)) {
        Write-ReportLine "  (group not present in approved roster -- every current member is unrostered)"
    }

    # Unrostered members (present now, not on roster)
    foreach ($key in $currentMembers.Keys) {
        if (-not $approvedSet.Contains($key)) {
            $unrosteredCount++
            $overallExitCode = 1
            $m = $currentMembers[$key]
            $results.Add([pscustomobject]@{ Timestamp = $ts; CheckName = 'Unrostered-Member'; Target = "$grpKey/$($m.Name)"; Result = 'Fail'; Detail = "Member NOT on approved roster [$($m.objectClass)] -- confirm the authorizing change ticket; if none exists, treat as unauthorized privileged change and escalate per card Section 6" })
            Write-ReportLine "  UNROSTED: $($m.Name) [$($m.objectClass)] (Fail -- verify change ticket; escalate if none)"
        }
    }

    # Roster members no longer present (removals)
    foreach ($key in $approvedSet) {
        if (-not $currentMembers.ContainsKey($key)) {
            $removalCount++
            $overallExitCode = 1
            $results.Add([pscustomobject]@{ Timestamp = $ts; CheckName = 'Roster-Removal'; Target = "$grpKey/$key"; Result = 'Fail'; Detail = 'Roster member no longer present in group -- verify against change tickets; unmatched removals are findings' })
            Write-ReportLine "  REMOVED-SINCE-APPROVAL: $key (Fail -- verify removal was authorized)"
        }
    }

    if ($unrosteredCount -eq 0 -and $removalCount -eq 0) {
        Write-ReportLine "  Membership matches approved roster."
    }
}

Write-ReportLine ""
Write-ReportLine ("=" * 78)
Write-ReportLine "SUMMARY"
Write-ReportLine ("=" * 78)
$summaryLines = $results | Format-Table Timestamp, Target, CheckName, Result, Detail -AutoSize -Wrap | Out-String -Width 240
Write-ReportLine $summaryLines
Write-ReportLine "Unrostered members: $unrosteredCount; removals since approval: $removalCount."

Write-Host "Privileged-group sweep complete. $($Groups.Count) groups checked / $unrosteredCount unrostered members / $removalCount removals detected. Report: $OutputPath"

$results
exit $overallExitCode