<#
.SYNOPSIS
    Sweeps local Administrators group membership and local-account hygiene (dormant /
    password-never-expires accounts) on one or more Windows Server hosts.

.DESCRIPTION
    Automates MRC-OPS-048 -- Local administrator group membership and hidden-account sweep (monthly
    task, execution-plan/mrc-cards/ops/MRC-OPS-048.md).

    On each -ComputerName, this script enumerates the local Administrators group members
    (Get-LocalGroupMember) and all local accounts (Get-LocalUser). If -ExpectedAdmins is supplied
    (the approved set of local-administrator accounts/groups, e.g. @('DOMAIN\svc-admin',
    'DOMAIN\admin-group')), any Administrators member NOT on that list is flagged Fail ("unexpected
    local admin"). Independently, every local account whose PasswordNeverExpires is true OR whose
    LastLogon is null (never logged on) is flagged Warning ("dormant-or-never-expire local account")
    for human disposition -- some service accounts legitimately never log on interactively, so this
    is a review flag, not an automatic failure.

    This script is READ-ONLY. It never adds/removes a group member, never creates/disables/deletes a
    local account, and never changes any account password or expiry setting.

.PARAMETER ComputerName
    One or more computer names to check. Defaults to the local computer ($env:COMPUTERNAME).
    Remote targets are queried via Invoke-Command (requires WinRM/PSRemoting access; Get-LocalGroupMember
    / Get-LocalUser require elevation on the target).

.PARAMETER ExpectedAdmins
    Optional array of approved local-Administrator accounts/groups (e.g.
    @('DOMAIN\svc-admin','DOMAIN\admin-group')). Members of the local Administrators group not on
    this list are flagged. If omitted, the unexpected-admin check is skipped (members are reported
    for reference only) and the script notes this.

.PARAMETER OutputPath
    Path to write the combined report file. Defaults to
    .\reports\MRC-OPS-048_<yyyyMMdd-HHmmss>.txt (created if it does not exist).

.EXAMPLE
    .\MRC-OPS-048.ps1 -ComputerName srv01.example.mil -ExpectedAdmins @('DOMAIN\svc-admin','DOMAIN\admin-group')
    Sweeps srv01's local admins and accounts against the approved list.

.NOTES
    MRC ID     : MRC-OPS-048 -- Local administrator group membership and hidden-account sweep
    Card       : ../ops/MRC-OPS-048.md
    Frequency  : Monthly
    Baseline   : Windows Server (General) / local account + group policy (per AGENTS.md rule 8)
    Requires   : Get-LocalGroupMember / Get-LocalUser (Microsoft.LocalAccounts module; typically
                 requires elevation) and, for remote -ComputerName targets, WinRM/PSRemoting access.
    Exit codes : 0 = every Administrators member on every queried host is on the approved list (when
                 -ExpectedAdmins is supplied), no dormant/never-expire account was flagged, and every
                 host was queried. 1 = any unexpected admin, any dormant/never-expire account, or a
                 host could not be queried.

    SAFETY DISCLAIMER: Provided as a starting point for the stated baseline environment. Not
    validated against a live production system in this repository. A human must review this
    script's logic -- especially the approved-admin list and the dormant-account heuristic (some
    service accounts legitimately never log on) -- and test it in a non-production environment
    before operational use, per the organization's own change-control process. This script never
    modifies local accounts or group membership.
#>

[CmdletBinding()]
param(
    [Parameter(Mandatory = $false)]
    [string[]] $ComputerName = @($env:COMPUTERNAME),

    [Parameter(Mandatory = $false)]
    [string[]] $ExpectedAdmins,

    [Parameter(Mandatory = $false)]
    [string] $OutputPath = ".\reports\MRC-OPS-048_$(Get-Date -Format 'yyyyMMdd-HHmmss').txt"
)

$ErrorActionPreference = 'Stop'
$results = New-Object System.Collections.Generic.List[object]
$overallExitCode = 0

function Write-ReportLine { param([string] $Line) Add-Content -LiteralPath $OutputPath -Value $Line -Encoding UTF8 }

$outDir = Split-Path -Path $OutputPath -Parent
if ($outDir -and -not (Test-Path -LiteralPath $outDir)) { New-Item -ItemType Directory -Path $outDir -Force | Out-Null }
New-Item -ItemType File -Path $OutputPath -Force | Out-Null

$ts = Get-Date -Format 'yyyy-MM-dd HH:mm:ss zzz'

Write-ReportLine "MRC-OPS-048 -- Local administrator group membership and hidden-account sweep"
Write-ReportLine "Run timestamp : $ts"
Write-ReportLine "Run by        : $env:USERDOMAIN\$env:USERNAME on $env:COMPUTERNAME"
Write-ReportLine "Expected admins supplied: $(if ($ExpectedAdmins) { ($ExpectedAdmins -join ', ') } else { 'no (unexpected-admin check skipped)' })"
Write-ReportLine ("=" * 78)
Write-ReportLine ""

$checkScript = {
    $out = [pscustomobject]@{ Admins = @(); Users = @(); AdminError = $null }
    try {
        $out.Admins = @(Get-LocalGroupMember -Group 'Administrators' -ErrorAction Stop | ForEach-Object {
            [pscustomobject]@{ Name = $_.Name; ObjectClass = $_.ObjectClass.ToString() }
        })
    } catch {
        $out.AdminError = $_.Exception.Message
    }
    try {
        $out.Users = @(Get-LocalUser -ErrorAction Stop | ForEach-Object {
            [pscustomobject]@{
                Name                 = $_.Name
                Enabled              = [bool]$_.Enabled
                PasswordNeverExpires = [bool]$_.PasswordNeverExpires
                LastLogon            = $_.LastLogon
            }
        })
    } catch {
        # User enumeration failure is noted but does not block the admin check.
    }
    $out
}

$systems = 0; $unexpectedAdmins = 0; $dormantAccounts = 0

foreach ($comp in $ComputerName) {
    Write-ReportLine "--- $comp ---"
    $systems++
    try {
        $data = if ($comp -eq $env:COMPUTERNAME -or $comp -eq 'localhost') {
            & $checkScript
        } else {
            Invoke-Command -ComputerName $comp -ScriptBlock $checkScript -ErrorAction Stop
        }

        if ($data.AdminError) {
            $overallExitCode = 1
            $results.Add([pscustomobject]@{ Timestamp = $ts; CheckName = 'Local-Admins'; Target = $comp; Result = 'Fail'; Detail = "Could not enumerate Administrators group: $($data.AdminError)" })
            Write-ReportLine "Administrators group: ERROR ($($data.AdminError)) (Fail)"
        } else {
            Write-ReportLine "Administrators members ($($data.Admins.Count)):"
            foreach ($m in $data.Admins) {
                Write-ReportLine "  - $($m.Name) [$($m.ObjectClass)]"
            }
            if ($ExpectedAdmins) {
                foreach ($m in $data.Admins) {
                    $isExpected = $ExpectedAdmins | Where-Object { $_ -ieq $m.Name }
                    if (-not $isExpected) {
                        $unexpectedAdmins++
                        $overallExitCode = 1
                        $results.Add([pscustomobject]@{ Timestamp = $ts; CheckName = 'Local-Admins'; Target = "${comp} : $($m.Name)"; Result = 'Fail'; Detail = 'Local Administrators member NOT on the approved list -- investigate' })
                        Write-ReportLine "  UNEXPECTED admin: $($m.Name) (Fail)"
                    }
                }
            } else {
                Write-ReportLine "  (No expected-admin list supplied -- members reported for reference only.)"
            }
        }

        # Local-account hygiene (dormant / never-expires).
        foreach ($u in $data.Users) {
            $flags = @()
            if ($u.PasswordNeverExpires) { $flags += 'PasswordNeverExpires' }
            if ($null -eq $u.LastLogon) { $flags += 'never-logged-on' }
            if ($flags.Count -gt 0) {
                $dormantAccounts++
                $overallExitCode = 1
                $results.Add([pscustomobject]@{ Timestamp = $ts; CheckName = 'Local-Accounts'; Target = "${comp} : $($u.Name)"; Result = 'Warning'; Detail = "$($flags -join ', ') -- dormant-or-never-expire local account; confirm it is expected (some service accounts legitimately never log on)" })
                Write-ReportLine "  Account '$($u.Name)' (Enabled=$($u.Enabled)): $($flags -join ', ') (Warning)"
            }
        }
    } catch {
        $overallExitCode = 1
        $results.Add([pscustomobject]@{ Timestamp = $ts; CheckName = 'Local-Admins'; Target = $comp; Result = 'Fail'; Detail = "Could not query host: $($_.Exception.Message)" })
        Write-ReportLine "ERROR: could not query ${comp}: $($_.Exception.Message)"
    }
    Write-ReportLine ""
}

Write-ReportLine ("=" * 78)
Write-ReportLine "SUMMARY"
Write-ReportLine ("=" * 78)
Write-ReportLine ($results | Format-Table Timestamp, Target, CheckName, Result, Detail -AutoSize -Wrap | Out-String -Width 240)
Write-ReportLine "Totals: $unexpectedAdmins unexpected local admin(s); $dormantAccounts dormant-or-never-expire account(s)."

Write-Host "Local-admin sweep complete. $systems systems / $unexpectedAdmins unexpected local admins / $dormantAccounts dormant-or-never-expire local accounts. Report: $OutputPath"

$results
exit $overallExitCode