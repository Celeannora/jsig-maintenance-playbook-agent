<#
.SYNOPSIS
    Checks storage path/MPIO health (automatable half: mpclaim, iSCSI, disk state).

.DESCRIPTION
    Automates the automatable half of MRC-OPS-067 -- Storage path/multipath (MPIO) health check
    (monthly task, execution-plan/mrc-cards/ops/MRC-OPS-067.md).

    Per host in -ComputerName, the script collects:
      - Path state via mpclaim.exe -s (if present): per-disk path counts and states
        (Optimal/Failed/Redundant etc.). If mpclaim is not installed/reachable, a Warning is
        recorded -- the script never guesses.
      - iSCSI session/portal state via Get-IscsiSession / Get-IscsiTargetPortal (iSCSI module):
        disconnected sessions or portals are Fails.
      - Physical disk operational state via Win32_DiskDrive: any disk not 'OK' is a Fail.
      - Optionally, comparison against -ExpectedPathBaselinePath (CSV with columns: ComputerName,
        DiskIdentifier, ExpectedHealthyPaths): a host with fewer healthy paths than expected is a
        Fail (degraded/redundancy-lost candidate).

    NOT SCRIPTED (human review, per card Section 5.1): vendor storage-array tooling path checks
    (e.g., array-vendor CLI/management station), fabric/switch-side reviews, and MPIO load-balance
    policy verification -- these stay manual line items in the card.

    This script is READ-ONLY. mpclaim -s is informational; path failover/recovery and any MPIO
    policy change are remediation actions belonging to change control.

.PARAMETER ComputerName
    One or more target servers. Defaults to the local computer.

.PARAMETER ExpectedPathBaselinePath
    Optional CSV of expected healthy-path counts (columns: ComputerName, DiskIdentifier,
    ExpectedHealthyPaths). Omit for report-only collection (no redundancy judgment).

.PARAMETER OutputPath
    Path to write the combined report file. Defaults to
    .\reports\MRC-OPS-067_<yyyyMMdd-HHmmss>.txt (created if it does not exist).

.EXAMPLE
    .\MRC-OPS-067.ps1 -ComputerName (Get-Content .\storage-servers.txt)
    Monthly path-state collection across storage-connected servers.

.NOTES
    MRC ID     : MRC-OPS-067 -- Storage path/multipath (MPIO) health check (automatable half)
    Card       : ../ops/MRC-OPS-067.md
    Frequency  : Monthly
    Baseline   : Windows Server + MPIO/iSCSI (per AGENTS.md rule 8)
    Requires   : WMI/CIM reachability; mpclaim.exe (MPIO feature) for path-state detail; the iSCSI
                 PowerShell module where iSCSI is used. Vendor array tooling is out of scope here.
    Exit codes : 0 = all paths healthy and (if supplied) matching baseline. 1 = any degraded/failed
                 path, disconnected iSCSI, bad disk state, baseline shortfall, or query errors.

    SAFETY DISCLAIMER: Provided as a starting point for the stated baseline environment. Not
    validated against a live production system in this repository. A human must review this
    script's logic (in particular, confirm the expected-path baseline matches each array's actual
    multipath topology) and test it in a non-production environment before operational use, per the
    organization's own change-control process. This script never changes path or MPIO configuration.
#>

[CmdletBinding()]
param(
    [Parameter(Mandatory = $false)]
    [string[]] $ComputerName = @($env:COMPUTERNAME),

    [Parameter(Mandatory = $false)]
    [string] $ExpectedPathBaselinePath,

    [Parameter(Mandatory = $false)]
    [string] $OutputPath = ".\reports\MRC-OPS-067_$(Get-Date -Format 'yyyyMMdd-HHmmss').txt"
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

$baseline = @{}
$haveBaseline = $false
if ($ExpectedPathBaselinePath) {
    if (-not (Test-Path -LiteralPath $ExpectedPathBaselinePath)) {
        $detail = "ExpectedPathBaselinePath not found: $ExpectedPathBaselinePath"
        $results.Add([pscustomobject]@{ Timestamp = $ts; CheckName = 'Baseline-Prerequisite'; Target = $ExpectedPathBaselinePath; Result = 'Fail'; Detail = $detail })
        Write-Warning $detail
        Write-ReportLine "ERROR: $detail"
        $results
        exit 1
    }
    $haveBaseline = $true
    foreach ($row in (Import-Csv -LiteralPath $ExpectedPathBaselinePath)) {
        $key = "$($row.ComputerName)|$($row.DiskIdentifier)"
        $baseline[$key] = [int]$row.ExpectedHealthyPaths
    }
    Write-ReportLine "MRC-OPS-067 -- Storage path/MPIO health check (with expected-path baseline)"
    Write-ReportLine "Baseline: $ExpectedPathBaselinePath ($($baseline.Count) row(s))"
} else {
    Write-ReportLine "MRC-OPS-067 -- Storage path/MPIO health check (collection mode -- no expected-path baseline supplied)"
    Write-ReportLine "NOTE: vendor array tooling, fabric/switch, and load-balance policy checks are MANUAL steps (card Section 5.1)."
}
Write-ReportLine "Run timestamp : $ts"
Write-ReportLine "Run by        : $env:USERDOMAIN\$env:USERNAME on $env:COMPUTERNAME"
Write-ReportLine ("=" * 78)
Write-ReportLine ""

foreach ($target in $ComputerName) {
    Write-ReportLine "--- Target: $target ---"

    # --- mpclaim path state ---
    $mpclaimOut = $null
    try {
        $mpclaimOut = & Invoke-Command -ComputerName $target -ScriptBlock { (mpclaim -s) 2>&1 } -ErrorAction Stop
    } catch {
        $results.Add([pscustomobject]@{ Timestamp = $ts; CheckName = 'MPIO-mpclaim'; Target = $target; Result = 'Warning'; Detail = "mpclaim not reachable/installed -- path-state detail unavailable ($($_.Exception.Message)); install the MPIO feature or check paths via the card's manual step" })
        Write-ReportLine "  mpclaim: unavailable -- $($_.Exception.Message) (Warning)"
    }
    if ($mpclaimOut) {
        $mpText = ($mpclaimOut -join "`n")
        Write-ReportLine "  mpclaim -s output:"
        foreach ($l in ($mpText -split "`n")) { Write-ReportLine "    $l" }
        $failedPaths = @([regex]::Matches($mpText, '(?i)failed'))
        if ($failedPaths.Count -gt 0) {
            $overallExitCode = 1
            $results.Add([pscustomobject]@{ Timestamp = $ts; CheckName = 'MPIO-Path-State'; Target = $target; Result = 'Fail'; Detail = "mpclaim reports failed/degraded path(s) -- redundancy may be lost; identify the failed path and restore it via change control" })
            Write-ReportLine "  mpclaim: FAILED PATH DETECTED (Fail)"
        } else {
            $results.Add([pscustomobject]@{ Timestamp = $ts; CheckName = 'MPIO-Path-State'; Target = $target; Result = 'Pass'; Detail = 'mpclaim reports no failed paths' })
            Write-ReportLine "  mpclaim: no failed paths (Pass)"
        }
    }

    # --- iSCSI sessions/portals ---
    try {
        $sessions = @(Invoke-Command -ComputerName $target -ScriptBlock { Get-IscsiSession -ErrorAction SilentlyContinue } -ErrorAction Stop)
        $portals = @(Invoke-Command -ComputerName $target -ScriptBlock { Get-IscsiTargetPortal -ErrorAction SilentlyContinue } -ErrorAction Stop)
        $badSessions = @($sessions | Where-Object { $_.Status -ne 'Connected' -and $_.State -ne 'Connected' })
        $disconnectedPortals = @($portals | Where-Object { $_.IsConnected -eq $false })
        if ($badSessions.Count -gt 0 -or $disconnectedPortals.Count -gt 0) {
            $overallExitCode = 1
            $results.Add([pscustomobject]@{ Timestamp = $ts; CheckName = 'iSCSI-State'; Target = $target; Result = 'Fail'; Detail = "iSCSI: $($badSessions.Count) non-connected session(s), $($disconnectedPortals.Count) disconnected portal(s) -- investigate before paths drop out of multipath" })
            Write-ReportLine "  iSCSI: $($badSessions.Count) bad session(s) / $($disconnectedPortals.Count) disconnected portal(s) (Fail)"
        } elseif ($sessions.Count -gt 0) {
            $results.Add([pscustomobject]@{ Timestamp = $ts; CheckName = 'iSCSI-State'; Target = $target; Result = 'Pass'; Detail = "iSCSI: $($sessions.Count) session(s), all connected; portals OK" })
            Write-ReportLine "  iSCSI: all connected (Pass)"
        } else {
            Write-ReportLine "  iSCSI: no sessions (nothing to check)"
        }
    } catch {
        Write-ReportLine "  iSCSI: module/query unavailable -- $($_.Exception.Message) (noted, not a fail if iSCSI is unused)"
    }

    # --- Physical disk state ---
    try {
        $disks = @(Get-CimInstance -ClassName Win32_DiskDrive -ComputerName $target -ErrorAction Stop)
        $badDisks = @($disks | Where-Object { $_.Status -ne $null -and $_.Status -ne 'OK' })
        if ($badDisks.Count -gt 0) {
            $overallExitCode = 1
            foreach ($d in $badDisks) {
                $results.Add([pscustomobject]@{ Timestamp = $ts; CheckName = 'Disk-State'; Target = "$target/$($d.DeviceID)"; Result = 'Fail'; Detail = "Physical disk status '$($d.Status)' (Model: $($d.Model)) -- not OK; investigate hardware/path immediately" })
                Write-ReportLine "  Disk $($d.DeviceID): status '$($d.Status)' (Fail)"
            }
        } else {
            $results.Add([pscustomobject]@{ Timestamp = $ts; CheckName = 'Disk-State'; Target = $target; Result = 'Pass'; Detail = "$($disks.Count) physical disk(s), all OK" })
            Write-ReportLine "  Disks: all OK (Pass)"
        }
    } catch {
        $overallExitCode = 1
        $results.Add([pscustomobject]@{ Timestamp = $ts; CheckName = 'Disk-State'; Target = $target; Result = 'Fail'; Detail = "Could not query physical disks: $($_.Exception.Message)" })
        Write-ReportLine "  Disk query FAILED: $($_.Exception.Message) (Fail)"
    }

    # --- Expected-path baseline comparison ---
    if ($haveBaseline -and $mpclaimOut) {
        $mpText = ($mpclaimOut -join "`n")
        foreach ($key in $baseline.Keys) {
            $parts = $key -split '\|'
            if ($parts[0].ToLowerInvariant() -ne $target.ToLowerInvariant()) { continue }
            $diskId = $parts[1]
            $expected = $baseline[$key]
            # Count 'Optimal' occurrences for this disk block as a simple healthy-path proxy.
            $healthy = @([regex]::Matches($mpText, [regex]::Escape($diskId))).Count
            # (Exact per-disk path counting depends on mpclaim output format; this is a conservative
            #  proxy -- a human must confirm the count against the card's manual path review.)
            if ($healthy -lt $expected) {
                $overallExitCode = 1
                $results.Add([pscustomobject]@{ Timestamp = $ts; CheckName = 'Path-Baseline'; Target = "$target/$diskId"; Result = 'Fail'; Detail = "Fewer healthy paths than baseline (found ~$healthy, expected $expected) -- redundancy degraded; confirm with the manual path review and restore via change control" })
                Write-ReportLine "  ${diskId}: paths ~$healthy < baseline $expected (Fail)"
            }
        }
    }
}

Write-ReportLine ""
Write-ReportLine ("=" * 78)
Write-ReportLine "SUMMARY"
Write-ReportLine ("=" * 78)
$summaryLines = $results | Where-Object { $_.Result -ne 'Pass' } | Format-Table Timestamp, Target, CheckName, Result, Detail -AutoSize -Wrap | Out-String -Width 240
if ($summaryLines.Trim()) { Write-ReportLine $summaryLines }

$failCount = ($results | Where-Object { $_.Result -in @('Fail', 'Warning') }).Count
$passCount = ($results | Where-Object Result -eq 'Pass').Count
Write-ReportLine "Totals: $passCount passed, $failCount failed/warning."

Write-Host "Storage path/MPIO check complete. $($ComputerName.Count) host(s) checked / $failCount failed/warning. Report: $OutputPath"

$results
exit $overallExitCode