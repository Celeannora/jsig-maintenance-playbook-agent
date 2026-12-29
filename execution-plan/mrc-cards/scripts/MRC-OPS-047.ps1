<#
.SYNOPSIS
    Audits the DNS client (resolver) configuration on one or more Windows Server hosts against an
    approved DNS-server list, and flags domain controllers pointed at external resolvers.

.DESCRIPTION
    Automates MRC-OPS-047 -- Server DNS client configuration audit (monthly task,
    execution-plan/mrc-cards/ops/MRC-OPS-047.md).

    On each -ComputerName, this script reads the configured IPv4 DNS server addresses
    (Get-DnsClientServerAddress). If -ApprovedDns is supplied, any configured DNS server that is not
    on the approved list is flagged Warning ("pointing at unapproved DNS"). Independently, the
    script detects whether the host is a domain controller (Win32_ComputerSystem DomainRole >= 4);
    if it is, any configured resolver that is an EXTERNAL (non-RFC1918, non-loopback) address is
    flagged Fail ("DC pointing at external resolver"), because a DC must resolve AD names through
    internal DNS, not public resolvers.

    This script is READ-ONLY. It never reads, writes, or reorders a DNS client setting, never
    changes a network adapter's configuration, and never touches DNS server zones.

.PARAMETER ComputerName
    One or more computer names to check. Defaults to the local computer ($env:COMPUTERNAME).
    Remote targets are queried via Invoke-Command (requires WinRM/PSRemoting access).

.PARAMETER ApprovedDns
    Optional array of approved DNS server IP addresses (e.g. @('10.0.0.10','10.0.0.11')). Any
    configured resolver not on this list is flagged for review. If omitted, the unapproved-DNS check
    is skipped (only the DC-external-resolver check runs) and the script notes this.

.PARAMETER OutputPath
    Path to write the combined report file. Defaults to
    .\reports\MRC-OPS-047_<yyyyMMdd-HHmmss>.txt (created if it does not exist).

.EXAMPLE
    .\MRC-OPS-047.ps1 -ComputerName srv01.example.mil -ApprovedDns @('10.0.0.10','10.0.0.11')
    Audits srv01's DNS client configuration against the approved resolver list.

.NOTES
    MRC ID     : MRC-OPS-047 -- Server DNS client configuration audit
    Card       : ../ops/MRC-OPS-047.md
    Frequency  : Monthly
    Baseline   : Windows Server (General) / DNS client (per AGENTS.md rule 8)
    Requires   : Get-DnsClientServerAddress / Get-CimInstance (DnsClient + CIM) and, for remote
                 -ComputerName targets, WinRM/PSRemoting access.
    Exit codes : 0 = every configured resolver on every queried host is on the approved list (when
                 -ApprovedDns is supplied), no DC is pointed at an external resolver, and every host
                 was queried. 1 = any unapproved resolver, any DC-external-resolver finding, or a
                 host could not be queried.

    SAFETY DISCLAIMER: Provided as a starting point for the stated baseline environment. Not
    validated against a live production system in this repository. A human must review this
    script's logic -- especially the "external resolver" definition (non-RFC1918 / non-loopback) and
    the DC detection via DomainRole -- and test it in a non-production environment before operational
    use, per the organization's own change-control process. This script never modifies DNS client
    configuration.
#>

[CmdletBinding()]
param(
    [Parameter(Mandatory = $false)]
    [string[]] $ComputerName = @($env:COMPUTERNAME),

    [Parameter(Mandatory = $false)]
    [string[]] $ApprovedDns,

    [Parameter(Mandatory = $false)]
    [string] $OutputPath = ".\reports\MRC-OPS-047_$(Get-Date -Format 'yyyyMMdd-HHmmss').txt"
)

$ErrorActionPreference = 'Stop'
$results = New-Object System.Collections.Generic.List[object]
$overallExitCode = 0

function Write-ReportLine { param([string] $Line) Add-Content -LiteralPath $OutputPath -Value $Line }

# Returns $true if the IP is a private (RFC1918) or loopback address (i.e. NOT external).
function Test-InternalIp {
    param([string] $IP)
    if ($IP -match '^(\d{1,3})\.(\d{1,3})\.(\d{1,3})\.(\d{1,3})$') {
        $o = [int]$Matches[1]; $p = [int]$Matches[2]
        if ($o -eq 127) { return $true }                                  # loopback
        if ($o -eq 10) { return $true }                                    # 10.0.0.0/8
        if ($o -eq 172 -and $p -ge 16 -and $p -le 31) { return $true }     # 172.16.0.0/12
        if ($o -eq 192 -and $p -eq 168) { return $true }                   # 192.168.0.0/16
    }
    return $false
}

$outDir = Split-Path -Path $OutputPath -Parent
if ($outDir -and -not (Test-Path -LiteralPath $outDir)) { New-Item -ItemType Directory -Path $outDir -Force | Out-Null }
New-Item -ItemType File -Path $OutputPath -Force | Out-Null

$ts = Get-Date -Format 'yyyy-MM-dd HH:mm:ss zzz'

Write-ReportLine "MRC-OPS-047 -- Server DNS client configuration audit"
Write-ReportLine "Run timestamp : $ts"
Write-ReportLine "Run by        : $env:USERDOMAIN\$env:USERNAME on $env:COMPUTERNAME"
Write-ReportLine "Approved DNS supplied: $(if ($ApprovedDns) { ($ApprovedDns -join ', ') } else { 'no (unapproved-DNS check skipped)' })"
Write-ReportLine ("=" * 78)
Write-ReportLine ""

$checkScript = {
    $out = [pscustomobject]@{ DnsServers = @(); IsDc = $false; Error = $null }
    try {
        $out.DnsServers = @(Get-DnsClientServerAddress -AddressFamily IPv4 -ErrorAction Stop |
            Where-Object { $_.ServerAddresses } |
            ForEach-Object { $_.ServerAddresses } |
            Sort-Object -Unique)
    } catch {
        $out.Error = $_.Exception.Message
    }
    try {
        $cs = Get-CimInstance -ClassName Win32_ComputerSystem -ErrorAction Stop
        $out.IsDc = ($cs.DomainRole -ge 4)
    } catch {
        $out.IsDc = $false
    }
    $out
}

$systems = 0; $unapprovedHosts = 0; $dcExternal = 0

foreach ($comp in $ComputerName) {
    Write-ReportLine "--- $comp ---"
    $systems++
    $hostHasUnapproved = $false
    $hostIsDcExternal = $false
    try {
        $data = if ($comp -eq $env:COMPUTERNAME -or $comp -eq 'localhost') {
            & $checkScript
        } else {
            Invoke-Command -ComputerName $comp -ScriptBlock $checkScript -ErrorAction Stop
        }

        if ($data.Error) {
            $overallExitCode = 1
            $results.Add([pscustomobject]@{ Timestamp = $ts; CheckName = 'DNS-Client'; Target = $comp; Result = 'Fail'; Detail = "Could not read DNS client configuration: $($data.Error)" })
            Write-ReportLine "DNS client: ERROR ($($data.Error)) (Fail)"
        } elseif ($data.DnsServers.Count -eq 0) {
            $overallExitCode = 1
            $results.Add([pscustomobject]@{ Timestamp = $ts; CheckName = 'DNS-Client'; Target = $comp; Result = 'Warning'; Detail = 'No IPv4 DNS server addresses configured -- confirm this is expected' })
            Write-ReportLine "DNS client: no servers configured (Warning -- confirm expected)"
        } else {
            Write-ReportLine "Configured DNS server(s): $($data.DnsServers -join ', ')  (DomainRole DC = $($data.IsDc))"
            foreach ($srv in $data.DnsServers) {
                # Approved-list check.
                if ($ApprovedDns) {
                    $isApproved = $ApprovedDns | Where-Object { $_ -ieq $srv }
                    if (-not $isApproved) {
                        $hostHasUnapproved = $true
                        $overallExitCode = 1
                        $results.Add([pscustomobject]@{ Timestamp = $ts; CheckName = 'DNS-Client'; Target = "${comp} : $srv"; Result = 'Warning'; Detail = 'Configured resolver is not on the approved DNS list -- confirm it is expected' })
                        Write-ReportLine "Resolver ${srv}: NOT on approved list (Warning)"
                    } else {
                        $results.Add([pscustomobject]@{ Timestamp = $ts; CheckName = 'DNS-Client'; Target = "${comp} : $srv"; Result = 'Pass'; Detail = 'On approved DNS list' })
                        Write-ReportLine "Resolver ${srv}: approved (Pass)"
                    }
                }
                # DC-external-resolver check.
                if ($data.IsDc -and -not (Test-InternalIp -IP $srv)) {
                    $hostIsDcExternal = $true
                    $overallExitCode = 1
                    $results.Add([pscustomobject]@{ Timestamp = $ts; CheckName = 'DNS-Client-DC'; Target = "${comp} : $srv"; Result = 'Fail'; Detail = 'Domain controller is pointed at an EXTERNAL resolver -- AD name resolution must use internal DNS' })
                    Write-ReportLine "DC external resolver ${srv}: (Fail)"
                }
            }
        }
    } catch {
        $overallExitCode = 1
        $results.Add([pscustomobject]@{ Timestamp = $ts; CheckName = 'DNS-Client'; Target = $comp; Result = 'Fail'; Detail = "Could not query host: $($_.Exception.Message)" })
        Write-ReportLine "ERROR: could not query ${comp}: $($_.Exception.Message)"
    }

    if ($hostHasUnapproved) { $unapprovedHosts++ }
    if ($hostIsDcExternal) { $dcExternal++ }
    Write-ReportLine ""
}

Write-ReportLine ("=" * 78)
Write-ReportLine "SUMMARY"
Write-ReportLine ("=" * 78)
Write-ReportLine ($results | Format-Table Timestamp, Target, CheckName, Result, Detail -AutoSize -Wrap | Out-String -Width 240)
Write-ReportLine "Totals: $unapprovedHosts host(s) with unapproved DNS; $dcExternal DC(s) pointed at external resolvers."

Write-Host "DNS client check complete. $systems systems / $unapprovedHosts pointing at unapproved DNS / $dcExternal DCs pointing at external resolvers. Report: $OutputPath"

$results
exit $overallExitCode