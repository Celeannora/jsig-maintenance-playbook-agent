<#
.SYNOPSIS
    Sweeps Windows Firewall profile enforcement (and broadly-permissive inbound rules) across
    one or more Windows Server hosts.

.DESCRIPTION
    Automates MRC-OPS-041 -- Host firewall profile enforcement sweep (quarterly task,
    execution-plan/mrc-cards/ops/MRC-OPS-041.md).

    On each -ComputerName, this script uses Get-NetFirewallProfile to report, per profile
    (Domain / Private / Public), whether the profile is Enabled and its default inbound/outbound
    actions. A profile that is disabled is flagged Fail (the host is not enforcing the firewall on
    that network). As a best-effort secondary signal, the script also lists enabled inbound Allow
    rules that apply to ANY profile (Profile = Any), which are the classic "broadly-permissive"
    rules worth review; these are flagged Warning for human disposition (the card's manual path
    determines whether each is *expected* against the organization's approved rule baseline).

    This script is READ-ONLY. It never enables, disables, or reconfigures a firewall profile, and
    never adds, modifies, or removes a firewall rule.

.PARAMETER ComputerName
    One or more computer names to check. Defaults to the local computer ($env:COMPUTERNAME).
    Remote targets are queried via Invoke-Command (requires WinRM/PSRemoting access).

.PARAMETER OutputPath
    Path to write the combined report file. Defaults to
    .\reports\MRC-OPS-041_<yyyyMMdd-HHmmss>.txt (created if it does not exist).

.EXAMPLE
    .\MRC-OPS-041.ps1 -ComputerName srv01.example.mil,srv02.example.mil
    Sweeps firewall profile enforcement on the listed hosts.

.NOTES
    MRC ID     : MRC-OPS-041 -- Host firewall profile enforcement sweep
    Card       : ../ops/MRC-OPS-041.md
    Frequency  : Quarterly
    Baseline   : Windows Server (General) / Windows Defender Firewall (per AGENTS.md rule 8)
    Requires   : Get-NetFirewallProfile / Get-NetFirewallRule (NetSecurity module) and, for remote
                 -ComputerName targets, WinRM/PSRemoting access.
    Exit codes : 0 = every profile on every queried host is Enabled, no broadly-permissive inbound
                 Allow rules were found, and every host was queried. 1 = any profile is disabled,
                 any broadly-permissive inbound rule is found, or a host could not be queried.

    SAFETY DISCLAIMER: Provided as a starting point for the stated baseline environment. Not
    validated against a live production system in this repository. A human must review this
    script's logic -- especially the "broadly-permissive" definition (enabled inbound Allow rules
    whose profile is Any), which must be tailored to this organization's approved rule baseline --
    and test it in a non-production environment before operational use, per the organization's own
    change-control process. This script never modifies firewall configuration.
#>

[CmdletBinding()]
param(
    [Parameter(Mandatory = $false)]
    [string[]] $ComputerName = @($env:COMPUTERNAME),

    [Parameter(Mandatory = $false)]
    [string] $OutputPath = ".\reports\MRC-OPS-041_$(Get-Date -Format 'yyyyMMdd-HHmmss').txt"
)

$ErrorActionPreference = 'Stop'
$results = New-Object System.Collections.Generic.List[object]
$overallExitCode = 0

function Write-ReportLine { param([string] $Line) Add-Content -LiteralPath $OutputPath -Value $Line -Encoding UTF8 }

$outDir = Split-Path -Path $OutputPath -Parent
if ($outDir -and -not (Test-Path -LiteralPath $outDir)) { New-Item -ItemType Directory -Path $outDir -Force | Out-Null }
New-Item -ItemType File -Path $OutputPath -Force | Out-Null

$ts = Get-Date -Format 'yyyy-MM-dd HH:mm:ss zzz'

Write-ReportLine "MRC-OPS-041 -- Host firewall profile enforcement sweep"
Write-ReportLine "Run timestamp : $ts"
Write-ReportLine "Run by        : $env:USERDOMAIN\$env:USERNAME on $env:COMPUTERNAME"
Write-ReportLine ("=" * 78)
Write-ReportLine ""

$checkScript = {
    $out = [pscustomobject]@{ Profiles = @(); BroadRules = @(); Error = $null }
    try {
        $out.Profiles = @(Get-NetFirewallProfile -ErrorAction Stop | ForEach-Object {
            [pscustomobject]@{
                Name             = $_.Name
                Enabled          = [bool]$_.Enabled
                DefaultInbound   = $_.DefaultInboundAction.ToString()
                DefaultOutbound  = $_.DefaultOutboundAction.ToString()
            }
        })
    } catch {
        $out.Error = $_.Exception.Message
    }
    try {
        $out.BroadRules = @(Get-NetFirewallRule -Direction Inbound -Action Allow -Enabled True -ErrorAction SilentlyContinue |
            Where-Object { (($_.Profile | Out-String).Trim()) -eq 'Any' } |
            ForEach-Object { [pscustomobject]@{ Name = $_.DisplayName } })
    } catch {
        # Broad-rule enumeration is best-effort; a failure here does not fail the whole check.
    }
    $out
}

$systems = 0; $disabledHosts = 0; $broadRuleCount = 0

foreach ($comp in $ComputerName) {
    Write-ReportLine "--- $comp ---"
    $systems++
    $hostHasDisabled = $false
    try {
        $data = if ($comp -eq $env:COMPUTERNAME -or $comp -eq 'localhost') {
            & $checkScript
        } else {
            Invoke-Command -ComputerName $comp -ScriptBlock $checkScript -ErrorAction Stop
        }

        if ($data.Error) {
            $overallExitCode = 1
            $hostHasDisabled = $true
            $results.Add([pscustomobject]@{ Timestamp = $ts; CheckName = 'Firewall-Profile'; Target = $comp; Result = 'Fail'; Detail = "Could not read firewall profiles: $($data.Error)" })
            Write-ReportLine "Firewall profiles: ERROR ($($data.Error)) (Fail)"
        } else {
            foreach ($p in $data.Profiles) {
                $detail = "Profile=$($p.Name) Enabled=$($p.Enabled) DefaultInbound=$($p.DefaultInbound) DefaultOutbound=$($p.DefaultOutbound)"
                if ($p.Enabled) {
                    $results.Add([pscustomobject]@{ Timestamp = $ts; CheckName = 'Firewall-Profile'; Target = "${comp} : $($p.Name)"; Result = 'Pass'; Detail = $detail })
                    Write-ReportLine "Profile $($p.Name): Enabled (Pass)"
                } else {
                    $overallExitCode = 1
                    $hostHasDisabled = $true
                    $results.Add([pscustomobject]@{ Timestamp = $ts; CheckName = 'Firewall-Profile'; Target = "${comp} : $($p.Name)"; Result = 'Fail'; Detail = "$detail -- profile DISABLED" })
                    Write-ReportLine "Profile $($p.Name): DISABLED (Fail)"
                }
            }
            foreach ($r in $data.BroadRules) {
                $broadRuleCount++
                $overallExitCode = 1
                $results.Add([pscustomobject]@{ Timestamp = $ts; CheckName = 'Firewall-BroadRule'; Target = "${comp} : $($r.Name)"; Result = 'Warning'; Detail = 'Enabled inbound Allow rule applying to ANY profile -- confirm it is expected' })
                Write-ReportLine "Broad inbound Allow rule: $($r.Name) (Warning -- review)"
            }
        }
    } catch {
        $overallExitCode = 1
        $hostHasDisabled = $true
        $results.Add([pscustomobject]@{ Timestamp = $ts; CheckName = 'Firewall-Profile'; Target = $comp; Result = 'Fail'; Detail = "Could not query host: $($_.Exception.Message)" })
        Write-ReportLine "ERROR: could not query ${comp}: $($_.Exception.Message)"
    }

    if ($hostHasDisabled) { $disabledHosts++ }
    Write-ReportLine ""
}

Write-ReportLine ("=" * 78)
Write-ReportLine "SUMMARY"
Write-ReportLine ("=" * 78)
Write-ReportLine ($results | Format-Table Timestamp, Target, CheckName, Result, Detail -AutoSize -Wrap | Out-String -Width 240)
Write-ReportLine "Totals: $disabledHosts host(s) with a disabled profile; $broadRuleCount broadly-permissive inbound rule(s)."

Write-Host "Firewall sweep complete. $systems systems / $disabledHosts with a disabled profile / $broadRuleCount unexpected permissive rules. Report: $OutputPath"

$results
exit $overallExitCode