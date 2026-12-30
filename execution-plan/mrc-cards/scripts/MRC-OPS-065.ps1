<#
.SYNOPSIS
    Checks time-synchronization health: PDCe source, member hierarchy, and offset against an external NTP source.

.DESCRIPTION
    Automates MRC-OPS-065 -- Time-synchronization health check (PDCe + members) (weekly task,
    execution-plan/mrc-cards/ops/MRC-OPS-065.md).

    Checks performed (all via w32tm on the targets):
      1. PDC emulator: reads 'w32tm /query /source'. The PDCe must sync to the organization's
         authoritative external time source (-ExternalTimeSource), NOT to a public pool, the CMOS
         clock, or an arbitrary upstream.
      2. External stripchart: runs 'w32tm /stripchart /computer:<ExternalTimeSource> /samples /
         dataonly' from this host and verifies it reaches the source with sane offsets. If the
         stripchart fails entirely, that is a Fail (the source itself is unreachable).
      3. Domain controllers and a sample of member servers: reads each one's 'w32tm /query /source'
         and the reported sync offset. Members must point INTO the domain hierarchy (the PDCe or an
         internal DC), not at public resolvers/pools; offsets above -OffsetThresholdMs are Fails.

    Triage guidance encoded in the Detail text: a PDCe synced to 'Local CMOS Clock' or a public pool
    is the classic root cause of domain-wide Kerberos/time skew problems; fix at the PDCe first.

    This script is READ-ONLY. It never reconfigures time service. (Restarting w32time or changing
    the PDCe source is a remediation action belonging to change control / the card's Procedure.)

.PARAMETER ExternalTimeSource
    REQUIRED. The organization-approved external NTP source hostname/IP for the PDCe. The card
    deliberately requires this to be supplied rather than guessed (AGENTS.md rule 7 -- no
    environment-specific defaults baked in).

.PARAMETER OffsetThresholdMs
    Maximum acceptable sync offset, in milliseconds, before a host is flagged. Default: 1000.

.PARAMETER MemberSampleCount
    How many member servers (non-DCs) to sample for the hierarchy check. Default: 10.

.PARAMETER Server
    Optional specific domain controller for the AD queries. Defaults to AD's normal DC locator.

.PARAMETER OutputPath
    Path to write the combined report file. Defaults to
    .\reports\MRC-OPS-065_<yyyyMMdd-HHmmss>.txt (created if it does not exist).

.EXAMPLE
    .\MRC-OPS-065.ps1 -ExternalTimeSource time.example.internal
    Weekly check of the PDCe source, external stripchart, DC/member hierarchy, and offsets.

.NOTES
    MRC ID     : MRC-OPS-065 -- Time-synchronization health check (PDCe + members)
    Card       : ../ops/MRC-OPS-065.md
    Frequency  : Weekly
    Baseline   : Active Directory / Windows Server w32time (per AGENTS.md rule 8)
    Requires   : The ActiveDirectory PowerShell module (RSAT-AD-PowerShell); w32tm.exe on each
                 target; WinRM reachability to domain controllers/members for remote w32tm queries.
    Exit codes : 0 = all checked targets pass. 1 = any Fail (bad PDCe source, unreachable external
                 source, public-resolver members, excessive offset, or query errors).

    SAFETY DISCLAIMER: Provided as a starting point for the stated baseline environment. Not
    validated against a live production system in this repository. A human must review this
    script's logic (in particular, confirm -ExternalTimeSource is the organization's approved
    source and that -OffsetThresholdMs matches any Kerberos/time-skew requirements) and test it in
    a non-production environment before operational use, per the organization's own change-control
    process. This script never reconfigures time service.
#>

[CmdletBinding()]
param(
    [Parameter(Mandatory = $true)]
    [string] $ExternalTimeSource,

    [Parameter(Mandatory = $false)]
    [int] $OffsetThresholdMs = 1000,

    [Parameter(Mandatory = $false)]
    [int] $MemberSampleCount = 10,

    [Parameter(Mandatory = $false)]
    [string] $Server,

    [Parameter(Mandatory = $false)]
    [string] $OutputPath = ".\reports\MRC-OPS-065_$(Get-Date -Format 'yyyyMMdd-HHmmss').txt"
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

if (-not (Get-Command Get-ADDomainController -ErrorAction SilentlyContinue)) {
    $detail = 'Get-ADDomainController is not available. Install/import the ActiveDirectory PowerShell module (RSAT-AD-PowerShell) before running this script.'
    $ts = Get-Date -Format 'yyyy-MM-dd HH:mm:ss zzz'
    $results.Add([pscustomobject]@{ Timestamp = $ts; CheckName = 'AD-Prerequisite'; Target = $env:COMPUTERNAME; Result = 'Fail'; Detail = $detail })
    Write-Warning $detail
    Write-ReportLine "ERROR: $detail"
    $results
    exit 1
}

$ts = Get-Date -Format 'yyyy-MM-dd HH:mm:ss zzz'

Write-ReportLine "MRC-OPS-065 -- Time-synchronization health check (PDCe + members)"
Write-ReportLine "Run timestamp : $ts"
Write-ReportLine "Run by        : $env:USERDOMAIN\$env:USERNAME on $env:COMPUTERNAME"
Write-ReportLine "External source: $ExternalTimeSource"
Write-ReportLine "Offset threshold: $OffsetThresholdMs ms"
Write-ReportLine ("=" * 78)
Write-ReportLine ""

# --- Helper: run w32tm remotely and parse source + offset ----------------------
function Get-W32TimeState {
    param([string] $Target)
    $sb = {
        $src = (w32tm /query /source) 2>$null
        $status = (w32tm /query /status) 2>$null
        [pscustomobject]@{ Source = ($src -join ' '); Status = ($status -join "`n") }
    }
    try {
        if ($Target -eq $env:COMPUTERNAME -or $Target -eq '.') {
            $r = & $sb
        } else {
            $r = Invoke-Command -ComputerName $Target -ScriptBlock $sb -ErrorAction Stop
        }
        $offset = $null
        if ($r.Status -match 'Offset:\s*([-+0-9.]+)\s*s') { $offset = [double]$Matches[1] * 1000 }  # to ms
        return [pscustomobject]@{ Source = $r.Source; OffsetMs = $offset; Error = $null }
    } catch {
        return [pscustomobject]@{ Source = $null; OffsetMs = $null; Error = $_.Exception.Message }
    }
}

# --- 1. PDC emulator source ----------------------------------------------------
$adParams = @{}
if ($Server) { $adParams['Server'] = $Server }
try {
    $domain = Get-ADDomain @adParams
    $pdc = $domain.PDCEmulator
} catch {
    $overallExitCode = 1
    $results.Add([pscustomobject]@{ Timestamp = $ts; CheckName = 'PDC-Lookup'; Target = 'Domain'; Result = 'Fail'; Detail = "Could not locate PDC emulator: $($_.Exception.Message)" })
    Write-ReportLine "ERROR locating PDCe: $($_.Exception.Message)"
    $results
    exit 1
}

Write-ReportLine "--- PDC emulator ($pdc) source ---"
$pdcState = Get-W32TimeState -Target $pdc
if ($pdcState.Error) {
    $overallExitCode = 1
    $results.Add([pscustomobject]@{ Timestamp = $ts; CheckName = 'PDCe-Source'; Target = $pdc; Result = 'Fail'; Detail = "Could not query w32tm on PDCe: $($pdcState.Error)" })
    Write-ReportLine "PDCe w32tm query FAILED: $($pdcState.Error) (Fail)"
} else {
    $src = $pdcState.Source
    $badSource = ($src -match 'Local CMOS Clock') -or
                 ($src -notmatch [regex]::Escape($ExternalTimeSource) -and $src -match '(pool\.ntp|time\.(google|windows|apple|nist)|0\.\w+\.pool)')
    if ($src -match 'Local CMOS Clock' -or $src -match 'Free Running') {
        $overallExitCode = 1
        $results.Add([pscustomobject]@{ Timestamp = $ts; CheckName = 'PDCe-Source'; Target = $pdc; Result = 'Fail'; Detail = "PDCe is syncing to '$src' instead of $ExternalTimeSource -- root cause of domain-wide time skew; fix PDCe source first (change control), then members re-sync automatically" })
        Write-ReportLine "PDCe source = '$src' (Fail -- must be $ExternalTimeSource)"
    } elseif ($badSource) {
        $overallExitCode = 1
        $results.Add([pscustomobject]@{ Timestamp = $ts; CheckName = 'PDCe-Source'; Target = $pdc; Result = 'Fail'; Detail = "PDCe source '$src' is not the approved external source '$ExternalTimeSource' -- verify the PDCe points at the authoritative internal/external time source" })
        Write-ReportLine "PDCe source = '$src' (Fail -- not approved source '$ExternalTimeSource')"
    } else {
        $results.Add([pscustomobject]@{ Timestamp = $ts; CheckName = 'PDCe-Source'; Target = $pdc; Result = 'Pass'; Detail = "PDCe syncing from '$src'" })
        Write-ReportLine "PDCe source = '$src' (Pass)"
    }
}

# --- 2. External stripchart ----------------------------------------------------
Write-ReportLine ""
Write-ReportLine "--- External stripchart ($ExternalTimeSource) ---"
$strip = & w32tm /stripchart /computer:$ExternalTimeSource /samples:5 /dataonly 2>&1
$stripText = ($strip -join "`n")
Write-ReportLine $stripText
if ($stripText -match 'error|failed|unreachable|timed out' -or -not ($stripText -match 'offset')) {
    $overallExitCode = 1
    $results.Add([pscustomobject]@{ Timestamp = $ts; CheckName = 'External-Stripchart'; Target = $ExternalTimeSource; Result = 'Fail'; Detail = "Stripchart to the external time source failed or returned no offsets -- the source itself may be unreachable/misconfigured; fix before judging downstream hosts" })
    Write-ReportLine "External stripchart FAILED (Fail)"
} else {
    $offsets = @()
    foreach ($m in [regex]::Matches($stripText, 'offset[:\s]+([-+0-9.]+)')) { $offsets += [double]$m.Groups[1].Value }
    $maxOffset = if ($offsets.Count -gt 0) { ($offsets | Measure-Object -Maximum).Maximum } else { $null }
    if ($maxOffset -ne $null -and $maxOffset -gt ($OffsetThresholdMs / 1000)) {
        $overallExitCode = 1
        $results.Add([pscustomobject]@{ Timestamp = $ts; CheckName = 'External-Stripchart'; Target = $ExternalTimeSource; Result = 'Fail'; Detail = "Max stripchart offset $maxOffset s exceeds $OffsetThresholdMs ms threshold -- external path quality is poor; investigate routing/latency" })
        Write-ReportLine "External stripchart max offset $maxOffset s (Fail -- exceeds threshold)"
    } else {
        $results.Add([pscustomobject]@{ Timestamp = $ts; CheckName = 'External-Stripchart'; Target = $ExternalTimeSource; Result = 'Pass'; Detail = "Stripchart reachable; max offset $maxOffset s" })
        Write-ReportLine "External stripchart OK (max offset $maxOffset s) (Pass)"
    }
}

# --- 3. DCs and member sample --------------------------------------------------
Write-ReportLine ""
Write-ReportLine "--- Domain controllers + member sample hierarchy/offset ---"

function Test-TargetTime {
    param([string] $Target, [string] $Role)
    $state = Get-W32TimeState -Target $Target
    if ($state.Error) {
        $overallExitCode = 1
        $script:results.Add([pscustomobject]@{ Timestamp = $ts; CheckName = "Time-$Role"; Target = $Target; Result = 'Fail'; Detail = "Could not query w32tm: $($state.Error)" })
        Write-ReportLine "${Target} [$Role]: w32tm query FAILED (Fail)"
        return
    }
    $src = $state.Source
    $pointsPublic = ($src -match '(pool\.ntp|time\.(google|windows|apple|nist)|0\.\w+\.pool)')
    $offsetMs = $state.OffsetMs
    if ($pointsPublic) {
        $overallExitCode = 1
        $script:results.Add([pscustomobject]@{ Timestamp = $ts; CheckName = "Time-$Role"; Target = $Target; Result = 'Fail'; Detail = "Syncing from public source '$src' -- members/DCs must sync INTO the domain hierarchy (PDCe then external), not directly at public resolvers" })
        Write-ReportLine "${Target} [$Role]: public source '$src' (Fail)"
    } elseif ($offsetMs -ne $null -and [math]::Abs($offsetMs) -gt $OffsetThresholdMs) {
        $overallExitCode = 1
        $script:results.Add([pscustomobject]@{ Timestamp = $ts; CheckName = "Time-$Role"; Target = $Target; Result = 'Fail'; Detail = "Sync offset $([math]::Round($offsetMs,1)) ms exceeds $OffsetThresholdMs ms threshold (source: '$src') -- check upstream and network path" })
        Write-ReportLine "${Target} [$Role]: offset $([math]::Round($offsetMs,1)) ms > threshold (Fail)"
    } else {
        $script:results.Add([pscustomobject]@{ Timestamp = $ts; CheckName = "Time-$Role"; Target = $Target; Result = 'Pass'; Detail = "Source '$src', offset $(if ($offsetMs -ne $null) { "$([math]::Round($offsetMs,1)) ms" } else { 'n/a' })" })
        Write-ReportLine "${Target} [$Role]: OK (Pass)"
    }
}

try {
    $dcs = @(Get-ADDomainController -Filter * @adParams | Select-Object -ExpandProperty HostName)
    foreach ($dc in $dcs) { Test-TargetTime -Target $dc -Role 'DC' }
} catch {
    $overallExitCode = 1
    $results.Add([pscustomobject]@{ Timestamp = $ts; CheckName = 'DC-List'; Target = 'Domain'; Result = 'Fail'; Detail = "Could not enumerate domain controllers: $($_.Exception.Message)" })
    Write-ReportLine "ERROR enumerating DCs: $($_.Exception.Message)"
}

try {
    $memberParams = @{ Filter = 'Enabled -eq $true'; Properties = @('OperatingSystem') }
    if ($Server) { $memberParams['Server'] = $Server }
    $members = @(Get-ADComputer @memberParams | Where-Object { $_.OperatingSystem -notmatch 'Server|Domain Controller' } | Select-Object -First $MemberSampleCount -ExpandProperty Name)
    foreach ($m in $members) { Test-TargetTime -Target $m -Role 'Member' }
} catch {
    $results.Add([pscustomobject]@{ Timestamp = $ts; CheckName = 'Member-Sample'; Target = 'Domain'; Result = 'Warning'; Detail = "Could not enumerate member sample: $($_.Exception.Message)" })
    Write-ReportLine "WARNING enumerating members: $($_.Exception.Message)"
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

Write-Host "Time-sync health complete. $($results.Count) target(s) checked / $failCount failed/warning. Report: $OutputPath"

$results
exit $overallExitCode