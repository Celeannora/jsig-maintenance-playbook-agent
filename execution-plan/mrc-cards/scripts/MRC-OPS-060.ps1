<#
.SYNOPSIS
    Audits the AD-side state of accounts on a termination/transfer sample (JML SLA check).

.DESCRIPTION
    Automates the AD-side detection half of MRC-OPS-060 -- Joiner/mover/leaver SLA audit (monthly
    task, execution-plan/mrc-cards/ops/MRC-OPS-060.md).

    For each account listed in -TerminatedUserListPath (a CSV with, at minimum, a 'SamAccountName'
    or 'UserPrincipalName' column and a 'TerminationDate' column in a parseable date format), the
    script checks the account's current AD state:
      - Account still ENABLED after its termination/transfer date        -> Fail (revocation did
        not happen; suspected SLA violation -- disable via the MRC-019 process this cycle)
      - Account disabled but whenChanged is more than -GraceHours after the
        termination date                                                  -> Warning (revocation was
        late -- MRC-019 24-hour-window SLA miss, if the feed provides the exact event date)
      - Account disabled on/before the expected date                       -> Pass
      - Account not found in AD                                            -> Warning (verify the
        list; the account may have been deleted, which should also be confirmed intentional)

    NOT SCRIPTED (human review required, per card Section 5.2): obtaining the cycle's termination/
    transfer sample from the HR feed, pulling revocation-ticket timestamps, computing the
    notification (MRC-018) and revocation/reassessment (MRC-019/020) SLA compliance rates, and
    PII handling of the sample list. This script covers only the AD-state detection; the HR-feed
    and ticketing sides stay manual line items in the card.

    This script is READ-ONLY. It never disables or modifies any account.

.PARAMETER TerminatedUserListPath
    Path to the cycle's termination/transfer sample CSV. Required columns: SamAccountName (or
    UserPrincipalName) and TerminationDate. Any additional columns (e.g., TicketID) are ignored by
    this script but may be carried in the report for the manual audit table.

.PARAMETER GraceHours
    Hours after the termination date within which disabling still counts as on-time. Default: 24
    (matching the MRC-019 <=24 hr requirement).

.PARAMETER Server
    Optional specific domain controller to query. Defaults to AD's normal DC locator.

.PARAMETER OutputPath
    Path to write the combined report file. Defaults to
    .\reports\MRC-OPS-060_<yyyyMMdd-HHmmss>.txt (created if it does not exist).

.EXAMPLE
    .\MRC-OPS-060.ps1 -TerminatedUserListPath .\cycle-terminations.csv
    Checks every listed account's AD state against its recorded termination date.

.NOTES
    MRC ID     : MRC-OPS-060 -- Joiner/mover/leaver SLA audit (AD-side half)
    Card       : ../ops/MRC-OPS-060.md
    Frequency  : Monthly
    Baseline   : Active Directory / Windows Server + HR/termination feed (per AGENTS.md rule 8)
    Requires   : The ActiveDirectory PowerShell module (RSAT-AD-PowerShell) and read access to
                 domain user objects.
    Exit codes : 0 = every listed account is disabled on time. 1 = any still-enabled account,
                 late disable, missing account, or a prerequisite/query error.

    SAFETY DISCLAIMER: Provided as a starting point for the stated baseline environment. Not
    validated against a live production system in this repository. A human must review this
    script's logic (in particular, confirm the TerminationDate semantics match the HR feed's actual
    event dates) and test it in a non-production environment before operational use, per the
    organization's own change-control process. The input CSV contains employment-sensitive data --
    handle it per the organization's PII rules. This script never modifies any account.
#>

[CmdletBinding()]
param(
    [Parameter(Mandatory = $true)]
    [string] $TerminatedUserListPath,

    [Parameter(Mandatory = $false)]
    [int] $GraceHours = 24,

    [Parameter(Mandatory = $false)]
    [string] $Server,

    [Parameter(Mandatory = $false)]
    [string] $OutputPath = ".\reports\MRC-OPS-060_$(Get-Date -Format 'yyyyMMdd-HHmmss').txt"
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

if (-not (Get-Command Get-ADUser -ErrorAction SilentlyContinue)) {
    $detail = 'Get-ADUser is not available. Install/import the ActiveDirectory PowerShell module (RSAT-AD-PowerShell) before running this script.'
    $ts = Get-Date -Format 'yyyy-MM-dd HH:mm:ss zzz'
    $results.Add([pscustomobject]@{ Timestamp = $ts; CheckName = 'AD-Prerequisite'; Target = $env:COMPUTERNAME; Result = 'Fail'; Detail = $detail })
    Write-Warning $detail
    Write-ReportLine "ERROR: $detail"
    $results
    exit 1
}

if (-not (Test-Path -LiteralPath $TerminatedUserListPath)) {
    $detail = "TerminatedUserListPath not found: $TerminatedUserListPath"
    $ts = Get-Date -Format 'yyyy-MM-dd HH:mm:ss zzz'
    $results.Add([pscustomobject]@{ Timestamp = $ts; CheckName = 'Input-Prerequisite'; Target = $TerminatedUserListPath; Result = 'Fail'; Detail = $detail })
    Write-Warning $detail
    Write-ReportLine "ERROR: $detail"
    $results
    exit 1
}

$ts = Get-Date -Format 'yyyy-MM-dd HH:mm:ss zzz'
Write-ReportLine "MRC-OPS-060 -- Joiner/mover/leaver SLA audit (AD-side detection half)"
Write-ReportLine "Run timestamp : $ts"
Write-ReportLine "Run by        : $env:USERDOMAIN\$env:USERNAME on $env:COMPUTERNAME"
Write-ReportLine "Sample list   : $TerminatedUserListPath"
Write-ReportLine "Grace window  : $GraceHours hour(s) after termination date"
Write-ReportLine "NOTE          : HR-feed sampling and ticket-timestamp SLA computation are MANUAL steps (card Section 5.2) -- this report covers AD state only."
Write-ReportLine ("=" * 78)
Write-ReportLine ""

$rows = @(Import-Csv -LiteralPath $TerminatedUserListPath)
if ($rows.Count -eq 0) {
    Write-ReportLine "The sample list is empty -- nothing to audit. Verify the HR-feed export produced rows."
}

$adParams = @{ Properties = @('Enabled', 'whenChanged', 'LastLogonDate'); ErrorAction = 'Stop' }
if ($Server) { $adParams['Server'] = $Server }

$stillEnabled = 0; $lateDisable = 0; $missing = 0; $onTime = 0

Write-ReportLine "--- Per-account AD state ---"
foreach ($row in $rows) {
    $identity = $null
    if ($row.PSObject.Properties['SamAccountName'] -and $row.SamAccountName) { $identity = $row.SamAccountName.Trim() }
    elseif ($row.PSObject.Properties['UserPrincipalName'] -and $row.UserPrincipalName) { $identity = $row.UserPrincipalName.Trim() }
    else {
        $results.Add([pscustomobject]@{ Timestamp = $ts; CheckName = 'JML-Input'; Target = '(row)'; Result = 'Warning'; Detail = 'Row has neither SamAccountName nor UserPrincipalName -- skipped; fix the feed export' })
        Write-ReportLine "ROW SKIPPED: no SamAccountName/UserPrincipalName column value"
        continue
    }

    $termDate = $null
    if ($row.PSObject.Properties['TerminationDate'] -and $row.TerminationDate) {
        try { $termDate = [datetime]::Parse($row.TerminationDate) } catch { $termDate = $null }
    }
    if (-not $termDate) {
        $results.Add([pscustomobject]@{ Timestamp = $ts; CheckName = 'JML-Input'; Target = $identity; Result = 'Warning'; Detail = 'TerminationDate missing/unparseable -- SLA timing cannot be judged; AD state still checked where possible' })
    }

    try {
        $user = Get-ADUser -Identity $identity @adParams
    } catch {
        $missing++
        $overallExitCode = 1
        $results.Add([pscustomobject]@{ Timestamp = $ts; CheckName = 'JML-Account-State'; Target = $identity; Result = 'Warning'; Detail = "Account not found in AD (deleted, or identity mismatch) -- confirm deletion was intentional per the MRC-019 process" })
        Write-ReportLine "${identity}: NOT FOUND in AD (Warning -- confirm intentional deletion)"
        continue
    }

    if ($user.Enabled) {
        $stillEnabled++
        $overallExitCode = 1
        $results.Add([pscustomobject]@{ Timestamp = $ts; CheckName = 'JML-Account-State'; Target = $identity; Result = 'Fail'; Detail = "Account STILL ENABLED after termination/transfer date $(if ($termDate) { $termDate.ToString('yyyy-MM-dd') } else { '(unknown)' }) (LastLogonDate=$($user.LastLogonDate)) -- disable via MRC-019 process this cycle; if logons occurred after the date, treat as potential incident" })
        Write-ReportLine "${identity}: STILL ENABLED (Fail -- disable this cycle; check post-date logons)"
    } elseif ($termDate) {
        $disableTime = $user.whenChanged
        $deadline = $termDate.AddHours($GraceHours)
        if ($disableTime -gt $deadline) {
            $lateDisable++
            $overallExitCode = 1
            $results.Add([pscustomobject]@{ Timestamp = $ts; CheckName = 'JML-Account-State'; Target = $identity; Result = 'Warning'; Detail = "Disabled, but whenChanged ($disableTime) is after the $GraceHours hr grace deadline ($deadline) -- MRC-019 SLA miss; check for logons in the gap" })
            Write-ReportLine "${identity}: disabled LATE (whenChanged=$disableTime > deadline $deadline) (Warning)"
        } else {
            $onTime++
            $results.Add([pscustomobject]@{ Timestamp = $ts; CheckName = 'JML-Account-State'; Target = $identity; Result = 'Pass'; Detail = "Disabled on time (whenChanged=$disableTime <= deadline $deadline)" })
            Write-ReportLine "${identity}: disabled on time (Pass)"
        }
    } else {
        $results.Add([pscustomobject]@{ Timestamp = $ts; CheckName = 'JML-Account-State'; Target = $identity; Result = 'Pass'; Detail = 'Disabled (termination date unknown -- timing not judged)' })
        Write-ReportLine "${identity}: disabled, timing not judged (Pass)"
    }
}

Write-ReportLine ""
Write-ReportLine ("=" * 78)
Write-ReportLine "SUMMARY"
Write-ReportLine ("=" * 78)
$summaryLines = $results | Format-Table Timestamp, Target, CheckName, Result, Detail -AutoSize -Wrap | Out-String -Width 240
Write-ReportLine $summaryLines
Write-ReportLine "Totals: $onTime on-time, $stillEnabled still-enabled, $lateDisable late, $missing missing, plus input warnings above."
Write-ReportLine "REMINDER (manual, card Section 5.2): compute MRC-018/019/020 SLA compliance rates from ticket timestamps and handle the sample list per PII rules."

Write-Host "JML AD-side audit complete. $($rows.Count) accounts checked / $stillEnabled still-enabled / $lateDisable late / $missing missing. Report: $OutputPath"

$results
exit $overallExitCode