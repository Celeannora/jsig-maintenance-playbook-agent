<#
.SYNOPSIS
    Sweeps BitLocker / encryption-at-rest protection status across one or more Windows Server hosts.

.DESCRIPTION
    Automates MRC-OPS-040 -- BitLocker / encryption-at-rest fleet sweep (monthly task,
    execution-plan/mrc-cards/ops/MRC-OPS-040.md).

    On each -ComputerName, this script runs Get-BitLockerVolume and reports, per volume, the
    MountPoint, ProtectionStatus (On / Off / Unknown), EncryptionMethod, and the key-protector
    types in use (whether a TPM protector is present, with or without PIN). A volume whose
    ProtectionStatus is not On is flagged (Fail for Off, Warning for Unknown). Hosts with no
    BitLocker volumes are reported as Warning (confirm that is expected -- scope -ComputerName to
    the hosts that should be encrypted). As a best-effort contextual signal the script also checks
    whether the host has an enabled TPM (Get-Tpm); a host whose TPM is present-but-disabled or
    absent is counted as no-TPM. TPM detection is best-effort: if Get-Tpm is unavailable the TPM
    state is reported as Unknown and the host is NOT counted as no-TPM (to avoid a false claim).

    This script is READ-ONLY. It never enables, disables, suspends, resumes, or reconfigures
    BitLocker, and never adds or removes key protectors.

.PARAMETER ComputerName
    One or more computer names to check. Defaults to the local computer ($env:COMPUTERNAME).
    Remote targets are queried via Invoke-Command (requires WinRM/PSRemoting access).

.PARAMETER OutputPath
    Path to write the combined report file. Defaults to
    .\reports\MRC-OPS-040_<yyyyMMdd-HHmmss>.txt (created if it does not exist).

.EXAMPLE
    .\MRC-OPS-040.ps1 -ComputerName srv01.example.mil,srv02.example.mil
    Sweeps BitLocker protection status on the listed hosts.

.NOTES
    MRC ID     : MRC-OPS-040 -- BitLocker / encryption-at-rest fleet sweep
    Card       : ../ops/MRC-OPS-040.md
    Frequency  : Monthly
    Baseline   : Windows Server (General) / BitLocker (per AGENTS.md rule 8)
    Requires   : Get-BitLockerVolume (BitLocker module) and optionally Get-Tpm (TrustedPlatform
                 module) for the TPM signal; for remote -ComputerName targets, WinRM/PSRemoting.
    Exit codes : 0 = every volume on every queried host is ProtectionStatus On and every host was
                 queried. 1 = any volume is Off/Unknown, any host has no BitLocker volumes, or a
                 host could not be queried.

    SAFETY DISCLAIMER: Provided as a starting point for the stated baseline environment. Not
    validated against a live production system in this repository. A human must review this
    script's logic -- especially the best-effort TPM detection and the no-volumes Warning, which
    must be tailored to this organization's server-encryption policy -- and test it in a
    non-production environment before operational use, per the organization's own change-control
    process. This script never modifies BitLocker configuration.
#>

[CmdletBinding()]
param(
    [Parameter(Mandatory = $false)]
    [string[]] $ComputerName = @($env:COMPUTERNAME),

    [Parameter(Mandatory = $false)]
    [string] $OutputPath = ".\reports\MRC-OPS-040_$(Get-Date -Format 'yyyyMMdd-HHmmss').txt"
)

$ErrorActionPreference = 'Stop'
$results = New-Object System.Collections.Generic.List[object]
$overallExitCode = 0

function Write-ReportLine { param([string] $Line) Add-Content -LiteralPath $OutputPath -Value $Line -Encoding UTF8 }

$outDir = Split-Path -Path $OutputPath -Parent
if ($outDir -and -not (Test-Path -LiteralPath $outDir)) { New-Item -ItemType Directory -Path $outDir -Force | Out-Null }
New-Item -ItemType File -Path $OutputPath -Force | Out-Null

$ts = Get-Date -Format 'yyyy-MM-dd HH:mm:ss zzz'

Write-ReportLine "MRC-OPS-040 -- BitLocker / encryption-at-rest fleet sweep"
Write-ReportLine "Run timestamp : $ts"
Write-ReportLine "Run by        : $env:USERDOMAIN\$env:USERNAME on $env:COMPUTERNAME"
Write-ReportLine ("=" * 78)
Write-ReportLine ""

$checkScript = {
    $out = [pscustomobject]@{ Volumes = @(); VolumeError = $null; TpmKnown = $false; TpmPresent = $null; TpmEnabled = $null }
    try {
        $out.Volumes = @(Get-BitLockerVolume -ErrorAction Stop | ForEach-Object {
            [pscustomobject]@{
                MountPoint       = $_.MountPoint
                ProtectionStatus = $_.ProtectionStatus.ToString()
                EncryptionMethod = $_.EncryptionMethod.ToString()
                KeyProtectors    = (($_.KeyProtector | ForEach-Object { $_.KeyProtectorType.ToString() }) -join ',')
            }
        })
    } catch {
        $out.VolumeError = $_.Exception.Message
    }
    try {
        $tpm = Get-Tpm -ErrorAction Stop
        $out.TpmKnown = $true
        $out.TpmPresent = [bool]$tpm.TpmPresent
        $out.TpmEnabled = [bool]$tpm.TpmEnabled
    } catch {
        $out.TpmKnown = $false
    }
    $out
}

$systems = 0; $protected = 0; $unprotected = 0; $noTpm = 0

foreach ($comp in $ComputerName) {
    Write-ReportLine "--- $comp ---"
    $systems++
    $hostHasError = $false
    $hostHasBadVolume = $false
    $volumeCount = 0
    try {
        $data = if ($comp -eq $env:COMPUTERNAME -or $comp -eq 'localhost') {
            & $checkScript
        } else {
            Invoke-Command -ComputerName $comp -ScriptBlock $checkScript -ErrorAction Stop
        }

        if ($data.VolumeError) {
            $hostHasError = $true
            $overallExitCode = 1
            $results.Add([pscustomobject]@{ Timestamp = $ts; CheckName = 'BitLocker'; Target = $comp; Result = 'Fail'; Detail = "Could not read BitLocker volumes: $($data.VolumeError)" })
            Write-ReportLine "BitLocker volumes: ERROR ($($data.VolumeError)) (Fail)"
        } elseif ($data.Volumes.Count -eq 0) {
            $overallExitCode = 1
            $results.Add([pscustomobject]@{ Timestamp = $ts; CheckName = 'BitLocker'; Target = $comp; Result = 'Warning'; Detail = 'No BitLocker volumes found -- confirm this is expected for this host' })
            Write-ReportLine "BitLocker volumes: none found (Warning -- confirm expected)"
        } else {
            $volumeCount = $data.Volumes.Count
            foreach ($v in $data.Volumes) {
                $detail = "Mount=$($v.MountPoint) Protection=$($v.ProtectionStatus) Encryption=$($v.EncryptionMethod) Protectors=$($v.KeyProtectors)"
                if ($v.ProtectionStatus -eq 'On') {
                    $results.Add([pscustomobject]@{ Timestamp = $ts; CheckName = 'BitLocker'; Target = "${comp} : $($v.MountPoint)"; Result = 'Pass'; Detail = $detail })
                    Write-ReportLine "Volume $($v.MountPoint): ProtectionStatus=On (Pass)"
                } elseif ($v.ProtectionStatus -eq 'Off') {
                    $overallExitCode = 1
                    $hostHasBadVolume = $true
                    $results.Add([pscustomobject]@{ Timestamp = $ts; CheckName = 'BitLocker'; Target = "${comp} : $($v.MountPoint)"; Result = 'Fail'; Detail = "$detail -- volume is NOT protected" })
                    Write-ReportLine "Volume $($v.MountPoint): ProtectionStatus=Off (Fail)"
                } else {
                    $overallExitCode = 1
                    $hostHasBadVolume = $true
                    $results.Add([pscustomobject]@{ Timestamp = $ts; CheckName = 'BitLocker'; Target = "${comp} : $($v.MountPoint)"; Result = 'Warning'; Detail = "$detail -- ProtectionStatus Unknown/suspended" })
                    Write-ReportLine "Volume $($v.MountPoint): ProtectionStatus=$($v.ProtectionStatus) (Warning)"
                }
            }
        }

        if ($data.TpmKnown) {
            if ($data.TpmPresent -and $data.TpmEnabled) {
                Write-ReportLine "TPM: present and enabled (informational)"
            } else {
                $noTpm++
                $results.Add([pscustomobject]@{ Timestamp = $ts; CheckName = 'BitLocker-TPM'; Target = $comp; Result = 'Warning'; Detail = "TPM present=$($data.TpmPresent) enabled=$($data.TpmEnabled) -- BitLocker may be software-protected or absent" })
                Write-ReportLine "TPM: present=$($data.TpmPresent) enabled=$($data.TpmEnabled) (Warning -- no usable TPM)"
            }
        } else {
            Write-ReportLine "TPM: status unknown (Get-Tpm unavailable) -- not counted"
        }
    } catch {
        $overallExitCode = 1
        $hostHasError = $true
        $results.Add([pscustomobject]@{ Timestamp = $ts; CheckName = 'BitLocker'; Target = $comp; Result = 'Fail'; Detail = "Could not query host: $($_.Exception.Message)" })
        Write-ReportLine "ERROR: could not query ${comp}: $($_.Exception.Message)"
    }

    if ($hostHasError) { $unprotected++ }
    elseif ($volumeCount -eq 0) { } # no volumes: Warning only -- not counted protected/unprotected
    elseif ($hostHasBadVolume) { $unprotected++ }
    else { $protected++ }

    Write-ReportLine ""
}

Write-ReportLine ("=" * 78)
Write-ReportLine "SUMMARY"
Write-ReportLine ("=" * 78)
Write-ReportLine ($results | Format-Table Timestamp, Target, CheckName, Result, Detail -AutoSize -Wrap | Out-String -Width 240)
Write-ReportLine "Totals: $protected protected / $unprotected unprotected-or-unqueryable / $noTpm no-TPM (of $systems systems)."

Write-Host "BitLocker sweep complete. $systems systems / $protected protected / $unprotected unprotected-or-suspended / $noTpm no-TPM. Report: $OutputPath"

$results
exit $overallExitCode