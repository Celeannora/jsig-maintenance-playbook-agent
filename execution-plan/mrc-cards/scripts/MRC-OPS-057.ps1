<#
.SYNOPSIS
    Detects enabled Active Directory accounts that have not logged on within a configurable window.

.DESCRIPTION
    Automates MRC-OPS-057 -- Dormant-account detection sweep (monthly task,
    execution-plan/mrc-cards/ops/MRC-OPS-057.md).

    Queries Active Directory (via the ActiveDirectory PowerShell module) using
    Search-ADAccount -AccountInactive for enabled user accounts and enabled computer accounts whose
    LastLogonDate is older than -InactiveDays. For every hit, the script records LastLogonDate,
    whenCreated, and whether PasswordNeverExpires is set. Accounts that are BOTH dormant AND
    PasswordNeverExpires=$true are flagged high-risk in the Detail field (a dormant credential that
    never expires is a prime target for credential attacks) and are called out separately in the
    console summary.

    This script is READ-ONLY. It never disables, deletes, or modifies any account. Disabling or
    deleting dormant accounts is a separate, documented action per the card's Procedure (typically
    via the MRC-OPS-008 cleanup process or the account owner's approval).

.PARAMETER InactiveDays
    Number of days without a logon after which an enabled account is considered dormant.
    Default: 90. This window is an ODP judgment (no specific cadence documented in the repo's
    sources) -- confirm with the ISSO and set per organization policy.

.PARAMETER ExcludeAccountsPath
    Optional path to a CSV file with a single column 'Account' listing SamAccountNames to exclude
    from findings (e.g., documented service accounts tracked by MRC-OPS-027). Excluded accounts are
    still listed in the report but marked Result=Pass with an 'excluded' note.

.PARAMETER Server
    Optional specific domain controller to query. Defaults to AD's normal DC locator.

.PARAMETER OutputPath
    Path to write the combined report file. Defaults to
    .\reports\MRC-OPS-057_<yyyyMMdd-HHmmss>.txt (created if it does not exist).

.EXAMPLE
    .\MRC-OPS-057.ps1 -InactiveDays 90
    Sweeps the domain for enabled accounts (users and computers) with no logon in 90 days.

.EXAMPLE
    .\MRC-OPS-057.ps1 -InactiveDays 60 -ExcludeAccountsPath .\svc-accounts.csv
    Same sweep with a 60-day window and a documented exclusion list.

.NOTES
    MRC ID     : MRC-OPS-057 -- Dormant-account detection sweep
    Card       : ../ops/MRC-OPS-057.md
    Frequency  : Monthly
    Baseline   : Active Directory / Windows Server (per AGENTS.md rule 8)
    Requires   : The ActiveDirectory PowerShell module (RSAT-AD-PowerShell) and read access to
                 domain user/computer objects.
    Exit codes : 0 = no enabled dormant accounts found (beyond exclusions). 1 = at least one enabled
                 dormant account found, or the domain could not be queried.

    SAFETY DISCLAIMER: Provided as a starting point for the stated baseline environment. Not
    validated against a live production system in this repository. A human must review this
    script's logic (in particular, confirm -InactiveDays and the exclusion list match this
    organization's account-management policy) and test it in a non-production environment before
    operational use, per the organization's own change-control process. This script never modifies
    any account.
#>

[CmdletBinding()]
param(
    [Parameter(Mandatory = $false)]
    [int] $InactiveDays = 90,

    [Parameter(Mandatory = $false)]
    [string] $ExcludeAccountsPath,

    [Parameter(Mandatory = $false)]
    [string] $Server,

    [Parameter(Mandatory = $false)]
    [string] $OutputPath = ".\reports\MRC-OPS-057_$(Get-Date -Format 'yyyyMMdd-HHmmss').txt"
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

if (-not (Get-Command Search-ADAccount -ErrorAction SilentlyContinue)) {
    $detail = 'Search-ADAccount is not available. Install/import the ActiveDirectory PowerShell module (RSAT-AD-PowerShell) before running this script.'
    $ts = Get-Date -Format 'yyyy-MM-dd HH:mm:ss zzz'
    $results.Add([pscustomobject]@{ Timestamp = $ts; CheckName = 'AD-Prerequisite'; Target = $env:COMPUTERNAME; Result = 'Fail'; Detail = $detail })
    Write-Warning $detail
    Write-ReportLine "ERROR: $detail"
    $results
    exit 1
}

$excluded = @{}
if ($ExcludeAccountsPath) {
    if (-not (Test-Path -LiteralPath $ExcludeAccountsPath)) {
        $detail = "ExcludeAccountsPath not found: $ExcludeAccountsPath"
        $ts = Get-Date -Format 'yyyy-MM-dd HH:mm:ss zzz'
        $results.Add([pscustomobject]@{ Timestamp = $ts; CheckName = 'AD-Prerequisite'; Target = $ExcludeAccountsPath; Result = 'Fail'; Detail = $detail })
        Write-Warning $detail
        Write-ReportLine "ERROR: $detail"
        $results
        exit 1
    }
    foreach ($row in (Import-Csv -LiteralPath $ExcludeAccountsPath)) {
        if ($row.Account) { $excluded[$row.Account.Trim().ToLowerInvariant()] = $true }
    }
}

$ts = Get-Date -Format 'yyyy-MM-dd HH:mm:ss zzz'
Write-ReportLine "MRC-OPS-057 -- Dormant-account detection sweep"
Write-ReportLine "Run timestamp : $ts"
Write-ReportLine "Run by        : $env:USERDOMAIN\$env:USERNAME on $env:COMPUTERNAME"
Write-ReportLine "Inactivity window: $InactiveDays day(s)"
if ($ExcludeAccountsPath) { Write-ReportLine "Exclusion list  : $ExcludeAccountsPath ($($excluded.Count) account(s))" }
Write-ReportLine ("=" * 78)
Write-ReportLine ""

$adParams = @{ AccountInactive = $true; TimeSpan = (New-TimeSpan -Days $InactiveDays); AccountEnabled = $true }
if ($Server) { $adParams['Server'] = $Server }

function Get-DormantAccounts {
    param([string] $Scope)
    $p = $adParams.Clone()
    if ($Scope -eq 'Users') { $p['UsersOnly'] = $true } else { $p['ComputersOnly'] = $true }
    try {
        return @(Search-ADAccount @p -Properties LastLogonDate, PasswordNeverExpires, whenCreated -ErrorAction Stop)
    } catch {
        Write-ReportLine "ERROR: could not query dormant $Scope accounts`: $($_.Exception.Message)"
        return $null
    }
}

$dormantUsers = Get-DormantAccounts -Scope 'Users'
$dormantComputers = Get-DormantAccounts -Scope 'Computers'
if ($null -eq $dormantUsers -or $null -eq $dormantComputers) {
    $overallExitCode = 1
    $results.Add([pscustomobject]@{ Timestamp = $ts; CheckName = 'Dormant-Sweep'; Target = 'Domain'; Result = 'Fail'; Detail = 'Dormant-account query failed (see report)' })
    $results
    exit 1
}

$highRisk = 0

Write-ReportLine "--- Enabled dormant USER accounts (no logon in $InactiveDays day(s)) ---"
if ($dormantUsers.Count -eq 0) {
    Write-ReportLine "None found."
}
foreach ($u in $dormantUsers) {
    $isExcluded = $excluded.ContainsKey($u.SamAccountName.ToLowerInvariant())
    $neverExpires = $u.PasswordNeverExpires -eq $true
    if ($neverExpires) { $highRisk++ }
    if ($isExcluded) {
        $results.Add([pscustomobject]@{ Timestamp = $ts; CheckName = 'Dormant-User'; Target = $u.SamAccountName; Result = 'Pass'; Detail = "Dormant but on exclusion list (LastLogonDate=$($u.LastLogonDate))" })
        Write-ReportLine "$($u.SamAccountName): dormant but EXCLUDED (LastLogonDate=$($u.LastLogonDate))"
    } elseif ($neverExpires) {
        $overallExitCode = 1
        $results.Add([pscustomobject]@{ Timestamp = $ts; CheckName = 'Dormant-User'; Target = $u.SamAccountName; Result = 'Fail'; Detail = "HIGH-RISK: enabled, dormant since $($u.LastLogonDate), PasswordNeverExpires=True -- escalate per card Section 6" })
        Write-ReportLine "$($u.SamAccountName): enabled, dormant since $($u.LastLogonDate), PasswordNeverExpires=True -- HIGH RISK (Fail)"
    } else {
        $overallExitCode = 1
        $results.Add([pscustomobject]@{ Timestamp = $ts; CheckName = 'Dormant-User'; Target = $u.SamAccountName; Result = 'Fail'; Detail = "Enabled, no logon since $($u.LastLogonDate) (created $($u.whenCreated)) -- route to disable/delete per OPS-008 process" })
        Write-ReportLine "$($u.SamAccountName): enabled, no logon since $($u.LastLogonDate) (Fail)"
    }
}

Write-ReportLine ""
Write-ReportLine "--- Enabled dormant COMPUTER accounts (no logon in $InactiveDays day(s)) ---"
if ($dormantComputers.Count -eq 0) {
    Write-ReportLine "None found."
}
foreach ($c in $dormantComputers) {
    $isExcluded = $excluded.ContainsKey($c.SamAccountName.ToLowerInvariant())
    if ($isExcluded) {
        $results.Add([pscustomobject]@{ Timestamp = $ts; CheckName = 'Dormant-Computer'; Target = $c.SamAccountName; Result = 'Pass'; Detail = "Dormant but on exclusion list (LastLogonDate=$($c.LastLogonDate))" })
        Write-ReportLine "$($c.SamAccountName): dormant but EXCLUDED (LastLogonDate=$($c.LastLogonDate))"
    } else {
        $overallExitCode = 1
        $results.Add([pscustomobject]@{ Timestamp = $ts; CheckName = 'Dormant-Computer'; Target = $c.SamAccountName; Result = 'Fail'; Detail = "Enabled, no logon since $($c.LastLogonDate) (created $($c.whenCreated)) -- clean up via OPS-008; check DNS/monitoring residue per OPS-071" })
        Write-ReportLine "$($c.SamAccountName): enabled, no logon since $($c.LastLogonDate) (Fail)"
    }
}

Write-ReportLine ""
Write-ReportLine ("=" * 78)
Write-ReportLine "SUMMARY"
Write-ReportLine ("=" * 78)
$summaryLines = $results | Format-Table Timestamp, Target, CheckName, Result, Detail -AutoSize -Wrap | Out-String -Width 240
Write-ReportLine $summaryLines

$failCount = ($results | Where-Object { $_.Result -in @('Fail', 'Warning') }).Count
$passCount = ($results | Where-Object Result -eq 'Pass').Count
Write-ReportLine "Totals: $passCount passed/excluded, $failCount failed/warning. High-risk (dormant + PasswordNeverExpires): $highRisk"

Write-Host "Dormant-account sweep complete. $($dormantUsers.Count) enabled-dormant users / $($dormantComputers.Count) enabled-dormant computers / $highRisk flagged high-risk. Report: $OutputPath"

$results
exit $overallExitCode