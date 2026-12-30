<#
.SYNOPSIS
    Checks built-in/administrator account hygiene across the domain and a server sample.

.DESCRIPTION
    Automates MRC-OPS-059 -- Built-in/administrator account hygiene check (monthly task,
    execution-plan/mrc-cards/ops/MRC-OPS-059.md).

    Domain-side checks (ActiveDirectory module):
      - The domain built-in 'Administrator' account: does it still exist under its default name,
        is it enabled, and how old is its password (PasswordLastSet)?
      - The domain 'Guest' account: should be disabled.
      - Enabled accounts with PasswordNeverExpires=$true (cross-referenced with the OPS-057
        dormant logic in the card; listed here so the never-expire population is visible).

    Per-host checks (each computer in -ComputerName, via Win32_UserAccount CIM queries):
      - The local built-in Administrator (SID ending -500): renamed? enabled?
      - The local Guest account (SID ending -501): disabled?
      - Any additional enabled local accounts beyond Administrator/Guest (potential unexpected
        accounts -- listed for investigation; the script cannot judge legitimacy).

    NOT SCRIPTED (human review required, per card Section 5.1 step 5): confirmation with system
    owners that no in-scope account uses a blank/null password, and that any retained break-glass
    Administrator credential is sealed per the organization's break-glass procedure. AD does not
    expose password state to read-level accounts, so this cannot be verified programmatically and
    is deliberately not faked here.

    This script is READ-ONLY. It never renames, disables, or resets any account.

.PARAMETER ComputerName
    One or more servers to check for local built-in account hygiene. Defaults to the local
    computer. Remote checks use WMI/CIM (DCOM/WinRM must be permitted).

.PARAMETER PasswordLastSetMaxAgeDays
    Maximum acceptable age, in days, for the domain built-in Administrator's password (when the
    account is still default-named and enabled). Default: 90. ODP judgment -- confirm with ISSO.

.PARAMETER Server
    Optional specific domain controller for the AD queries. Defaults to AD's normal DC locator.

.PARAMETER OutputPath
    Path to write the combined report file. Defaults to
    .\reports\MRC-OPS-059_<yyyyMMdd-HHmmss>.txt (created if it does not exist).

.EXAMPLE
    .\MRC-OPS-059.ps1 -ComputerName (Get-Content .\server-list.txt)
    Domain built-in/Guest/never-expire checks plus local built-in account checks across the fleet.

.NOTES
    MRC ID     : MRC-OPS-059 -- Built-in/administrator account hygiene check
    Card       : ../ops/MRC-OPS-059.md
    Frequency  : Monthly
    Baseline   : Active Directory / Windows Server (per AGENTS.md rule 8)
    Requires   : The ActiveDirectory PowerShell module (RSAT-AD-PowerShell) for domain checks;
                 WMI/CIM reachability (DCOM/WinRM) for remote local-account checks.
    Exit codes : 0 = all checks pass. 1 = any fail/warning, or a prerequisite/query error.

    SAFETY DISCLAIMER: Provided as a starting point for the stated baseline environment. Not
    validated against a live production system in this repository. A human must review this
    script's logic (in particular, confirm the domain Administrator handling matches this
    organization's break-glass policy) and test it in a non-production environment before
    operational use, per the organization's own change-control process. This script never modifies
    any account.
#>

[CmdletBinding()]
param(
    [Parameter(Mandatory = $false)]
    [string[]] $ComputerName = @($env:COMPUTERNAME),

    [Parameter(Mandatory = $false)]
    [int] $PasswordLastSetMaxAgeDays = 90,

    [Parameter(Mandatory = $false)]
    [string] $Server,

    [Parameter(Mandatory = $false)]
    [string] $OutputPath = ".\reports\MRC-OPS-059_$(Get-Date -Format 'yyyyMMdd-HHmmss').txt"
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
$now = Get-Date

Write-ReportLine "MRC-OPS-059 -- Built-in/administrator account hygiene check"
Write-ReportLine "Run timestamp : $ts"
Write-ReportLine "Run by        : $env:USERDOMAIN\$env:USERNAME on $env:COMPUTERNAME"
Write-ReportLine ("=" * 78)
Write-ReportLine ""

# --- Domain-side checks ---------------------------------------------------------
if (Get-Command Get-ADUser -ErrorAction SilentlyContinue) {
    $adParams = @{ Properties = @('Enabled', 'PasswordLastSet', 'PasswordNeverExpires', 'LastLogonDate'); ErrorAction = 'Stop' }
    if ($Server) { $adParams['Server'] = $Server }

    Write-ReportLine "--- Domain built-in accounts ---"
    try {
        $admin = Get-ADUser -Identity 'Administrator' @adParams
        if ($admin) {
            $pwAge = if ($admin.PasswordLastSet) { [math]::Round(($now - $admin.PasswordLastSet).TotalDays, 1) } else { $null }
            if ($admin.Enabled) {
                if ($pwAge -ne $null -and $pwAge -gt $PasswordLastSetMaxAgeDays) {
                    $overallExitCode = 1
                    $results.Add([pscustomobject]@{ Timestamp = $ts; CheckName = 'Domain-Administrator'; Target = 'Administrator'; Result = 'Fail'; Detail = "Default-named domain Administrator is ENABLED and its password is $pwAge day(s) old (> $PasswordLastSetMaxAgeDays) -- rename/disable per policy or document approved break-glass exception with sealed credential" })
                    Write-ReportLine "Administrator: ENABLED, default-named, password $pwAge day(s) old (Fail)"
                } else {
                    $overallExitCode = 1
                    $results.Add([pscustomobject]@{ Timestamp = $ts; CheckName = 'Domain-Administrator'; Target = 'Administrator'; Result = 'Fail'; Detail = "Default-named domain Administrator is ENABLED (password age: $(if ($pwAge -ne $null) { "$pwAge day(s)" } else { 'unknown' })) -- rename/disable per policy or document approved break-glass exception with sealed credential" })
                    Write-ReportLine "Administrator: ENABLED, default-named (Fail -- rename/disable or documented break-glass exception)"
                }
            } else {
                $results.Add([pscustomobject]@{ Timestamp = $ts; CheckName = 'Domain-Administrator'; Target = 'Administrator'; Result = 'Pass'; Detail = 'Default-named Administrator exists but is DISABLED (verify this matches policy; a renamed admin may still exist separately)' })
                Write-ReportLine "Administrator: exists but DISABLED (Pass -- verify policy)"
            }
        }
    } catch {
        $results.Add([pscustomobject]@{ Timestamp = $ts; CheckName = 'Domain-Administrator'; Target = 'Administrator'; Result = 'Warning'; Detail = "Could not query Administrator: $($_.Exception.Message)" })
        Write-ReportLine "Administrator: query error -- $($_.Exception.Message) (Warning)"
    }

    try {
        $guest = Get-ADUser -Identity 'Guest' @adParams
        if ($guest -and $guest.Enabled) {
            $overallExitCode = 1
            $results.Add([pscustomobject]@{ Timestamp = $ts; CheckName = 'Domain-Guest'; Target = 'Guest'; Result = 'Fail'; Detail = 'Domain Guest account is ENABLED -- disable via change control this cycle' })
            Write-ReportLine "Guest: ENABLED (Fail -- disable via change control)"
        } else {
            $results.Add([pscustomobject]@{ Timestamp = $ts; CheckName = 'Domain-Guest'; Target = 'Guest'; Result = 'Pass'; Detail = 'Domain Guest account is disabled' })
            Write-ReportLine "Guest: disabled (Pass)"
        }
    } catch {
        $results.Add([pscustomobject]@{ Timestamp = $ts; CheckName = 'Domain-Guest'; Target = 'Guest'; Result = 'Warning'; Detail = "Could not query Guest: $($_.Exception.Message)" })
        Write-ReportLine "Guest: query error -- $($_.Exception.Message) (Warning)"
    }

    Write-ReportLine ""
    Write-ReportLine "--- Enabled accounts with PasswordNeverExpires=true (domain-wide) ---"
    try {
        $neverExpire = @(Get-ADUser -Filter { Enabled -eq $true -and PasswordNeverExpires -eq $true } -Properties LastLogonDate -ErrorAction Stop)
        if ($neverExpire.Count -eq 0) {
            Write-ReportLine "None found."
        } else {
            foreach ($u in $neverExpire) {
                $results.Add([pscustomobject]@{ Timestamp = $ts; CheckName = 'NeverExpire-Account'; Target = $u.SamAccountName; Result = 'Warning'; Detail = "Enabled + PasswordNeverExpires=true (LastLogonDate=$($u.LastLogonDate)) -- verify it is a documented service/break-glass account; route undocumented ones to OPS-057/027 disposition" })
                Write-ReportLine "$($u.SamAccountName): never-expire (LastLogonDate=$($u.LastLogonDate)) -- verify documentation (Warning)"
            }
        }
    } catch {
        $results.Add([pscustomobject]@{ Timestamp = $ts; CheckName = 'NeverExpire-Account'; Target = 'Domain'; Result = 'Warning'; Detail = "Never-expire sweep failed: $($_.Exception.Message)" })
        Write-ReportLine "Never-expire sweep error: $($_.Exception.Message) (Warning)"
    }
} else {
    $overallExitCode = 1
    $results.Add([pscustomobject]@{ Timestamp = $ts; CheckName = 'AD-Prerequisite'; Target = $env:COMPUTERNAME; Result = 'Fail'; Detail = 'ActiveDirectory module not available -- domain-side checks skipped' })
    Write-ReportLine "ERROR: ActiveDirectory module not available -- domain-side checks skipped."
}

# --- Per-host local account checks ----------------------------------------------
Write-ReportLine ""
Write-ReportLine "--- Local built-in account checks (per host) ---"
foreach ($host_ in $ComputerName) {
    try {
        $localUsers = @(Get-CimInstance -ClassName Win32_UserAccount -ComputerName $host_ -Filter "LocalAccount=True" -ErrorAction Stop)
        $adminAcct = $localUsers | Where-Object { $_.SID -like '*-500' }
        $guestAcct = $localUsers | Where-Object { $_.SID -like '*-501' }
        $others = @($localUsers | Where-Object { $_.SID -notlike '*-500' -and $_.SID -notlike '*-501' -and $_.Disabled -eq $false })

        $adminName = if ($adminAcct) { $adminAcct.Name } else { '(none)' }
        $adminEnabled = if ($adminAcct) { $adminAcct.Disabled -eq $false } else { $false }
        $guestEnabled = if ($guestAcct) { $guestAcct.Disabled -eq $false } else { $false }

        if ($adminName -eq 'Administrator' -and $adminEnabled) {
            $overallExitCode = 1
            $results.Add([pscustomobject]@{ Timestamp = $ts; CheckName = 'Local-Administrator'; Target = $host_; Result = 'Fail'; Detail = "Local built-in Administrator is default-named AND enabled -- rename/disable per policy; matters more where LAPS (OPS-064) is absent" })
            Write-ReportLine "${host_}: local Administrator default-named + ENABLED (Fail)"
        } elseif ($adminEnabled) {
            $results.Add([pscustomobject]@{ Timestamp = $ts; CheckName = 'Local-Administrator'; Target = $host_; Result = 'Warning'; Detail = "Local built-in Administrator (renamed '$adminName') is enabled -- verify this matches policy" })
            Write-ReportLine "${host_}: local Administrator renamed ('$adminName') but enabled (Warning -- verify policy)"
        } else {
            $results.Add([pscustomobject]@{ Timestamp = $ts; CheckName = 'Local-Administrator'; Target = $host_; Result = 'Pass'; Detail = "Local built-in Administrator disabled or renamed-and-disabled (name: $adminName)" })
            Write-ReportLine "${host_}: local Administrator OK (name: $adminName) (Pass)"
        }

        if ($guestEnabled) {
            $overallExitCode = 1
            $results.Add([pscustomobject]@{ Timestamp = $ts; CheckName = 'Local-Guest'; Target = $host_; Result = 'Fail'; Detail = 'Local Guest account is ENABLED -- disable via change control' })
            Write-ReportLine "${host_}: local Guest ENABLED (Fail)"
        } else {
            $results.Add([pscustomobject]@{ Timestamp = $ts; CheckName = 'Local-Guest'; Target = $host_; Result = 'Pass'; Detail = 'Local Guest account disabled' })
            Write-ReportLine "${host_}: local Guest disabled (Pass)"
        }

        foreach ($o in $others) {
            $results.Add([pscustomobject]@{ Timestamp = $ts; CheckName = 'Local-Unexpected-Account'; Target = "$host_/$($o.Name)"; Result = 'Warning'; Detail = "Additional enabled local account -- possible unauthorized account (persistence); investigate before removal; escalate per card Section 6 if unexpected" })
            Write-ReportLine "${host_}: additional enabled local account '$($o.Name)' (Warning -- investigate)"
        }
        if ($others.Count -eq 0) {
            Write-ReportLine "${host_}: no additional enabled local accounts."
        }
    } catch {
        $overallExitCode = 1
        $results.Add([pscustomobject]@{ Timestamp = $ts; CheckName = 'Local-Accounts'; Target = $host_; Result = 'Fail'; Detail = "Could not query local accounts (unreachable or WMI/DCOM blocked): $($_.Exception.Message)" })
        Write-ReportLine "${host_}: local account query FAILED -- $($_.Exception.Message) (Fail)"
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
Write-ReportLine "Totals: $passCount passed, $failCount failed/warning."
Write-ReportLine "REMINDER (not scripted -- human review required): owner confirmation that no in-scope account uses a blank password, and that any break-glass Administrator credential is sealed per procedure."

Write-Host "Built-in account hygiene check complete. $($ComputerName.Count) host(s) checked / $failCount failed/warning. Report: $OutputPath"

$results
exit $overallExitCode