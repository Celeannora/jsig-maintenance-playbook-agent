<#
.SYNOPSIS
    Sweeps SMB and RDP host-hardening configuration (SMBv1 presence, RDP NLA, SMB signing
    requirement) on one or more Windows Server hosts.

.DESCRIPTION
    Automates MRC-OPS-050 -- SMB/RDP host-hardening configuration sweep (quarterly task,
    execution-plan/mrc-cards/ops/MRC-OPS-050.md).

    On each -ComputerName, this script reads the SMB server configuration
    (Get-SmbServerConfiguration) and the RDP security registry key, and reports:
      * whether the SMBv1 protocol is enabled (EnableSMB1Protocol) -- SMBv1 is obsolete/insecure;
        an enabled SMBv1 is flagged Fail;
      * whether Remote Desktop requires Network Level Authentication (RDP-Tcp UserAuthentication=1)
        -- RDP without NLA is flagged Fail;
      * whether the server requires SMB security signatures (RequireSecuritySignature) -- a disabled
        requirement is flagged Warning as a hardening deviation for review.

    This script is READ-ONLY. It never enables/disables SMBv1 or SMBv2, never changes the RDP
    security layer or NLA setting, never toggles SMB signing, and never modifies any registry value
    or SMB/RDP configuration.

.PARAMETER ComputerName
    One or more computer names to check. Defaults to the local computer ($env:COMPUTERNAME).
    Remote targets are queried via Invoke-Command (requires WinRM/PSRemoting access; reading the
    RDP-Tcp registry key and Get-SmbServerConfiguration typically require elevation).

.PARAMETER OutputPath
    Path to write the combined report file. Defaults to
    .\reports\MRC-OPS-050_<yyyyMMdd-HHmmss>.txt (created if it does not exist).

.EXAMPLE
    .\MRC-OPS-050.ps1 -ComputerName srv01.example.mil,srv02.example.mil
    Sweeps SMB/RDP hardening on the listed hosts.

.NOTES
    MRC ID     : MRC-OPS-050 -- SMB/RDP host-hardening configuration sweep
    Card       : ../ops/MRC-OPS-050.md
    Frequency  : Quarterly
    Baseline   : Windows Server (General) / SMB + RDP hardening (per AGENTS.md rule 8)
    Requires   : Get-SmbServerConfiguration (SmbShare) and read access to
                 HKLM:\SYSTEM\CurrentControlSet\Control\Terminal Server\WinStations\RDP-Tcp; for
                 remote -ComputerName targets, WinRM/PSRemoting access.
    Exit codes : 0 = no host has SMBv1 enabled, every reachable host requires RDP NLA, no host has
                 an SMB-signing deviation, and every host was queried. 1 = any SMBv1-enabled host,
                 any RDP-without-NLA host, any signing deviation, or a host could not be queried.

    SAFETY DISCLAIMER: Provided as a starting point for the stated baseline environment. Not
    validated against a live production system in this repository. A human must review this
    script's logic -- especially the NLA detection (RDP-Tcp UserAuthentication) and whether
    RequireSecuritySignature=false is acceptable in this environment -- and test it in a
    non-production environment before operational use, per the organization's own change-control
    process. This script never modifies SMB/RDP configuration.
#>

[CmdletBinding()]
param(
    [Parameter(Mandatory = $false)]
    [string[]] $ComputerName = @($env:COMPUTERNAME),

    [Parameter(Mandatory = $false)]
    [string] $OutputPath = ".\reports\MRC-OPS-050_$(Get-Date -Format 'yyyyMMdd-HHmmss').txt"
)

$ErrorActionPreference = 'Stop'
$results = New-Object System.Collections.Generic.List[object]
$overallExitCode = 0

function Write-ReportLine { param([string] $Line) Add-Content -LiteralPath $OutputPath -Value $Line -Encoding UTF8 }

$outDir = Split-Path -Path $OutputPath -Parent
if ($outDir -and -not (Test-Path -LiteralPath $outDir)) { New-Item -ItemType Directory -Path $outDir -Force | Out-Null }
New-Item -ItemType File -Path $OutputPath -Force | Out-Null

$ts = Get-Date -Format 'yyyy-MM-dd HH:mm:ss zzz'

Write-ReportLine "MRC-OPS-050 -- SMB/RDP host-hardening configuration sweep"
Write-ReportLine "Run timestamp : $ts"
Write-ReportLine "Run by        : $env:USERDOMAIN\$env:USERNAME on $env:COMPUTERNAME"
Write-ReportLine ("=" * 78)
Write-ReportLine ""

$checkScript = {
    $out = [pscustomobject]@{ Smb1 = $null; Smb2 = $null; RequireSig = $null; Nla = $null; SmbError = $null; RdpError = $null }
    try {
        $smb = Get-SmbServerConfiguration -ErrorAction Stop
        $out.Smb1 = [bool]$smb.EnableSMB1Protocol
        $out.Smb2 = [bool]$smb.EnableSMB2Protocol
        $out.RequireSig = [bool]$smb.RequireSecuritySignature
    } catch {
        $out.SmbError = $_.Exception.Message
    }
    try {
        $rdp = Get-ItemProperty -Path 'HKLM:\SYSTEM\CurrentControlSet\Control\Terminal Server\WinStations\RDP-Tcp' -ErrorAction Stop
        $out.Nla = ($rdp.UserAuthentication -eq 1)
    } catch {
        $out.RdpError = $_.Exception.Message
    }
    $out
}

$systems = 0; $smb1Enabled = 0; $rdpNoNla = 0; $signingDeviation = 0

foreach ($comp in $ComputerName) {
    Write-ReportLine "--- $comp ---"
    $systems++
    try {
        $data = if ($comp -eq $env:COMPUTERNAME -or $comp -eq 'localhost') {
            & $checkScript
        } else {
            Invoke-Command -ComputerName $comp -ScriptBlock $checkScript -ErrorAction Stop
        }

        # SMBv1 check.
        if ($data.SmbError) {
            $overallExitCode = 1
            $results.Add([pscustomobject]@{ Timestamp = $ts; CheckName = 'SMB-Config'; Target = $comp; Result = 'Fail'; Detail = "Could not read SMB server configuration: $($data.SmbError)" })
            Write-ReportLine "SMB configuration: ERROR ($($data.SmbError)) (Fail)"
        } elseif ($data.Smb1) {
            $smb1Enabled++
            $overallExitCode = 1
            $results.Add([pscustomobject]@{ Timestamp = $ts; CheckName = 'SMB-Config'; Target = $comp; Result = 'Fail'; Detail = 'SMBv1 protocol is ENABLED -- obsolete/insecure; disable per hardening baseline' })
            Write-ReportLine "SMBv1: ENABLED (Fail)"
        } else {
            $results.Add([pscustomobject]@{ Timestamp = $ts; CheckName = 'SMB-Config'; Target = $comp; Result = 'Pass'; Detail = "SMBv1 disabled (SMBv2=$($data.Smb2))" })
            Write-ReportLine "SMBv1: disabled (Pass)  [SMBv2=$($data.Smb2)]"
        }

        # SMB signing requirement (hardening deviation).
        if ($null -ne $data.RequireSig) {
            if ($data.RequireSig) {
                $results.Add([pscustomobject]@{ Timestamp = $ts; CheckName = 'SMB-Signing'; Target = $comp; Result = 'Pass'; Detail = 'Server requires SMB security signatures' })
                Write-ReportLine "SMB signing required: yes (Pass)"
            } else {
                $signingDeviation++
                $overallExitCode = 1
                $results.Add([pscustomobject]@{ Timestamp = $ts; CheckName = 'SMB-Signing'; Target = $comp; Result = 'Warning'; Detail = 'Server does NOT require SMB security signatures -- hardening deviation; confirm it is acceptable in this environment' })
                Write-ReportLine "SMB signing required: no (Warning -- deviation)"
            }
        }

        # RDP NLA check.
        if ($data.RdpError) {
            Write-ReportLine "RDP NLA: could not read RDP-Tcp key ($($data.RdpError)) -- verify RDP is installed/configured (see card Section 5.2)."
        } elseif ($null -eq $data.Nla) {
            Write-ReportLine "RDP NLA: state unknown (UserAuthentication not set) -- verify manually."
        } elseif ($data.Nla) {
            $results.Add([pscustomobject]@{ Timestamp = $ts; CheckName = 'RDP-NLA'; Target = $comp; Result = 'Pass'; Detail = 'Remote Desktop requires Network Level Authentication' })
            Write-ReportLine "RDP NLA: required (Pass)"
        } else {
            $rdpNoNla++
            $overallExitCode = 1
            $results.Add([pscustomobject]@{ Timestamp = $ts; CheckName = 'RDP-NLA'; Target = $comp; Result = 'Fail'; Detail = 'Remote Desktop does NOT require NLA -- enable NLA per hardening baseline' })
            Write-ReportLine "RDP NLA: NOT required (Fail)"
        }
    } catch {
        $overallExitCode = 1
        $results.Add([pscustomobject]@{ Timestamp = $ts; CheckName = 'SMB-Config'; Target = $comp; Result = 'Fail'; Detail = "Could not query host: $($_.Exception.Message)" })
        Write-ReportLine "ERROR: could not query ${comp}: $($_.Exception.Message)"
    }
    Write-ReportLine ""
}

Write-ReportLine ("=" * 78)
Write-ReportLine "SUMMARY"
Write-ReportLine ("=" * 78)
Write-ReportLine ($results | Format-Table Timestamp, Target, CheckName, Result, Detail -AutoSize -Wrap | Out-String -Width 240)
Write-ReportLine "Totals: $smb1Enabled SMBv1-enabled; $rdpNoNla RDP-without-NLA; $signingDeviation signing deviation(s)."

Write-Host "SMB/RDP hardening check complete. $systems systems / $smb1Enabled SMBv1-enabled / $rdpNoNla RDP-without-NLA / $signingDeviation baseline deviations. Report: $OutputPath"

$results
exit $overallExitCode