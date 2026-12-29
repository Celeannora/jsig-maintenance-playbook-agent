<#
.SYNOPSIS
    Discovers and reports certificate expiry (and weak-key) status across the local certificate
    stores on one or more Windows Server hosts.

.DESCRIPTION
    Automates MRC-OPS-045 -- Enterprise certificate inventory and expiry discovery (monthly task,
    execution-plan/mrc-cards/ops/MRC-OPS-045.md).

    On each -ComputerName, this script enumerates the certificates in the configured stores
    (default: Cert:\LocalMachine\My, Cert:\LocalMachine\WebHosting, Cert:\LocalMachine\Root) and
    reports, per certificate, its Subject, Issuer, Thumbprint, NotAfter date, and key size. It flags:
      * expired -- NotAfter is in the past (Fail);
      * expiring -- NotAfter is within -ExpiryWarnDays of now (Warning);
      * weak key -- a readable RSA key size below 2048 bits (Warning). Key size is best-effort: if it
        cannot be read for a certificate, that certificate is NOT counted as weak (to avoid a false
        claim).
    NOTE on the Root store: Cert:\LocalMachine\Root holds trusted root CA certificates; some are
    legitimately nearing expiry as CAs rotate, so Root-store findings should be reviewed with that in
    mind (use -CertStores to narrow the scope if desired).

    This script is READ-ONLY. It never imports, exports, creates, deletes, or modifies a certificate,
    and never changes any store.

.PARAMETER ComputerName
    One or more computer names to check. Defaults to the local computer ($env:COMPUTERNAME).
    Remote targets are queried via Invoke-Command (requires WinRM/PSRemoting access).

.PARAMETER CertStores
    Optional array of certificate-store paths to enumerate. Defaults to the three LocalMachine stores
    named above (matching the card's Section 5.1 command).

.PARAMETER ExpiryWarnDays
    Number of days before expiry within which a certificate is flagged "expiring". Default 60.

.PARAMETER OutputPath
    Path to write the combined report file. Defaults to
    .\reports\MRC-OPS-045_<yyyyMMdd-HHmmss>.txt (created if it does not exist).

.EXAMPLE
    .\MRC-OPS-045.ps1 -ComputerName srv01.example.mil -ExpiryWarnDays 60
    Discovers certificate expiry on srv01 with a 60-day warning window.

.NOTES
    MRC ID     : MRC-OPS-045 -- Enterprise certificate inventory and expiry discovery
    Card       : ../ops/MRC-OPS-045.md
    Frequency  : Monthly
    Baseline   : Windows Server (General) / certificate services (per AGENTS.md rule 8)
    Requires   : Get-ChildItem over Cert:\ drive (certificate provider) and, for remote
                 -ComputerName targets, WinRM/PSRemoting access.
    Exit codes : 0 = no expired certificate, no certificate expiring within -ExpiryWarnDays, no weak
                 key found, and every host was queried. 1 = any expired certificate, any expiring
                 certificate, any weak key, or a host could not be queried.

    SAFETY DISCLAIMER: Provided as a starting point for the stated baseline environment. Not
    validated against a live production system in this repository. A human must review this
    script's logic -- especially the best-effort key-size read and the Root-store caveat -- and test
    it in a non-production environment before operational use, per the organization's own
    change-control process. This script never modifies certificate stores.
#>

[CmdletBinding()]
param(
    [Parameter(Mandatory = $false)]
    [string[]] $ComputerName = @($env:COMPUTERNAME),

    [Parameter(Mandatory = $false)]
    [string[]] $CertStores = @(
        'Cert:\LocalMachine\My',
        'Cert:\LocalMachine\WebHosting',
        'Cert:\LocalMachine\Root'
    ),

    [Parameter(Mandatory = $false)]
    [int] $ExpiryWarnDays = 60,

    [Parameter(Mandatory = $false)]
    [string] $OutputPath = ".\reports\MRC-OPS-045_$(Get-Date -Format 'yyyyMMdd-HHmmss').txt"
)

$ErrorActionPreference = 'Stop'
$results = New-Object System.Collections.Generic.List[object]
$overallExitCode = 0

function Write-ReportLine { param([string] $Line) Add-Content -LiteralPath $OutputPath -Value $Line -Encoding UTF8 }

$outDir = Split-Path -Path $OutputPath -Parent
if ($outDir -and -not (Test-Path -LiteralPath $outDir)) { New-Item -ItemType Directory -Path $outDir -Force | Out-Null }
New-Item -ItemType File -Path $OutputPath -Force | Out-Null

$ts = Get-Date -Format 'yyyy-MM-dd HH:mm:ss zzz'

Write-ReportLine "MRC-OPS-045 -- Enterprise certificate inventory and expiry discovery"
Write-ReportLine "Run timestamp : $ts"
Write-ReportLine "Run by        : $env:USERDOMAIN\$env:USERNAME on $env:COMPUTERNAME"
Write-ReportLine "Stores: $($CertStores -join ', ')   ExpiryWarnDays=$ExpiryWarnDays"
Write-ReportLine ("=" * 78)
Write-ReportLine ""

$checkScript = {
    param($CertStores)
    $out = [pscustomobject]@{ Certs = @(); Error = $null }
    try {
        foreach ($store in $CertStores) {
            if (Test-Path -LiteralPath $store) {
                foreach ($c in (Get-ChildItem -LiteralPath $store -ErrorAction SilentlyContinue)) {
                    $keyBits = $null
                    try {
                        if ($c.PublicKey -and $c.PublicKey.Key -and $c.PublicKey.Key.KeySize) { $keyBits = [int]$c.PublicKey.Key.KeySize }
                    } catch { $keyBits = $null }
                    $out.Certs += [pscustomobject]@{
                        Store      = $store
                        Subject    = $c.Subject
                        Issuer     = $c.Issuer
                        Thumbprint = $c.Thumbprint
                        NotAfter   = $c.NotAfter
                        KeyBits    = $keyBits
                    }
                }
            }
        }
    } catch {
        $out.Error = $_.Exception.Message
    }
    $out
}

$systems = 0; $totalCerts = 0; $expired = 0; $expiring = 0; $weak = 0
$expiryCutoff = (Get-Date).AddDays($ExpiryWarnDays)

foreach ($comp in $ComputerName) {
    Write-ReportLine "--- $comp ---"
    $systems++
    try {
        $data = if ($comp -eq $env:COMPUTERNAME -or $comp -eq 'localhost') {
            & $checkScript -CertStores $CertStores
        } else {
            Invoke-Command -ComputerName $comp -ScriptBlock $checkScript -ArgumentList $CertStores -ErrorAction Stop
        }

        if ($data.Error) {
            $overallExitCode = 1
            $results.Add([pscustomobject]@{ Timestamp = $ts; CheckName = 'Certificates'; Target = $comp; Result = 'Fail'; Detail = "Could not enumerate certificate stores: $($data.Error)" })
            Write-ReportLine "Certificates: ERROR ($($data.Error)) (Fail)"
        } elseif ($data.Certs.Count -eq 0) {
            Write-ReportLine "Certificates: none found in the configured stores."
        } else {
            $totalCerts += $data.Certs.Count
            Write-ReportLine "Enumerated $($data.Certs.Count) certificate(s)."
            foreach ($c in $data.Certs) {
                $isExpired = ($c.NotAfter -lt (Get-Date))
                $isExpiring = (-not $isExpired) -and ($c.NotAfter -le $expiryCutoff)
                $isWeak = ($null -ne $c.KeyBits) -and ($c.KeyBits -lt 2048)
                $label = "$($c.Store) | $($c.Subject) | expires $($c.NotAfter)"
                if ($isExpired) {
                    $expired++
                    $overallExitCode = 1
                    $results.Add([pscustomobject]@{ Timestamp = $ts; CheckName = 'Certificates'; Target = "${comp} : $($c.Thumbprint)"; Result = 'Fail'; Detail = "$label -- EXPIRED" })
                    Write-ReportLine "  $label (Fail -- EXPIRED)"
                } elseif ($isExpiring) {
                    $expiring++
                    $overallExitCode = 1
                    $results.Add([pscustomobject]@{ Timestamp = $ts; CheckName = 'Certificates'; Target = "${comp} : $($c.Thumbprint)"; Result = 'Warning'; Detail = "$label -- expiring within $ExpiryWarnDays days" })
                    Write-ReportLine "  $label (Warning -- expiring within $ExpiryWarnDays days)"
                } elseif ($isWeak) {
                    $weak++
                    $overallExitCode = 1
                    $results.Add([pscustomobject]@{ Timestamp = $ts; CheckName = 'Certificates'; Target = "${comp} : $($c.Thumbprint)"; Result = 'Warning'; Detail = "$label -- weak key ($($c.KeyBits) bits < 2048)" })
                    Write-ReportLine "  $label (Warning -- weak key $($c.KeyBits) bits)"
                } else {
                    $results.Add([pscustomobject]@{ Timestamp = $ts; CheckName = 'Certificates'; Target = "${comp} : $($c.Thumbprint)"; Result = 'Pass'; Detail = $label })
                }
            }
        }
    } catch {
        $overallExitCode = 1
        $results.Add([pscustomobject]@{ Timestamp = $ts; CheckName = 'Certificates'; Target = $comp; Result = 'Fail'; Detail = "Could not query host: $($_.Exception.Message)" })
        Write-ReportLine "ERROR: could not query ${comp}: $($_.Exception.Message)"
    }
    Write-ReportLine ""
}

Write-ReportLine ("=" * 78)
Write-ReportLine "SUMMARY"
Write-ReportLine ("=" * 78)
Write-ReportLine ($results | Format-Table Timestamp, Target, CheckName, Result, Detail -AutoSize -Wrap | Out-String -Width 240)
Write-ReportLine "Totals: $expired expired; $expiring expiring within $ExpiryWarnDays days; $weak weak-key."

Write-Host "Certificate review complete. $totalCerts certificates / $expired expired / $expiring expiring within $ExpiryWarnDays days / $weak weak-or-unexpected. Report: $OutputPath"

$results
exit $overallExitCode