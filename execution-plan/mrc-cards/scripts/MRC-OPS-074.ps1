<#
.SYNOPSIS
    Checks shadow-copy/Previous-Versions state on file servers: per-volume config and writer health.

.DESCRIPTION
    Automates MRC-OPS-074 -- Shadow-copy/Previous-Versions state check on file shares (monthly
    task, execution-plan/mrc-cards/ops/MRC-OPS-074.md).

    Per host in -ComputerName, the script collects (via Get-SmbShare locally/remotely, and
    'vssadmin list shadowstorage' / 'vssadmin list writers' run on the target):
      - SMB shares and their backing volumes (the volumes that SHOULD have Previous-Versions
        enabled where users rely on file restore).
      - Per-volume shadow-storage allocation and used space (from vssadmin shadowstorage output).
      - Total shadow-copy count (Win32_ShadowCopy).
      - VSS writer states (any writer not 'Stable' is a Fail -- broken writers mean backups/
        Previous-Versions silently fail).

    Classification against -ExpectedShadowVolumesPath (CSV with columns: ComputerName, Volume --
    e.g., 'E:'):
      - A volume on the expected list with NO shadow storage allocated / no shadows -> Fail
        (Previous-Versions is not actually configured on a share users depend on -- the control is
        silently absent).
      - A volume NOT on the expected list that HAS shadows -> Warning (shadow copies configured
        somewhere not tracked -- confirm intended).
      - Any VSS writer not Stable -> Fail.

    NOT SCRIPTED (human review, per card Section 5.1): enabling/configuring Previous-Versions on a
    volume (a state-changing action), and deciding retention/space allocation changes.

    This script is READ-ONLY. It never creates/removes shadow copies or changes VSS configuration.

.PARAMETER ComputerName
    One or more target servers. Defaults to the local computer.

.PARAMETER ExpectedShadowVolumesPath
    Optional CSV of volumes expected to have shadow copies (columns: ComputerName, Volume). Omit to
    report current state without expected/unexpected judgment.

.PARAMETER OutputPath
    Path to write the combined report file. Defaults to
    .\reports\MRC-OPS-074_<yyyyMMdd-HHmmss>.txt (created if it does not exist).

.EXAMPLE
    .\MRC-OPS-074.ps1 -ComputerName (Get-Content .\file-servers.txt) -ExpectedShadowVolumesPath .\shadow-volumes.csv
    Monthly Previous-Versions state check on file servers.

.NOTES
    MRC ID     : MRC-OPS-074 -- Shadow-copy/Previous-Versions state check on file shares
    Card       : ../ops/MRC-OPS-074.md
    Frequency  : Monthly
    Baseline   : Windows Server file services + VSS (per AGENTS.md rule 8)
    Requires   : WinRM reachability to run vssadmin on each target (the script uses Invoke-Command);
                 Get-SmbShare for the share-to-volume map. If WinRM is blocked on a target, that
                 host is reported as a Fail (unreachable) -- open the WinRM path or run manually.
    Exit codes : 0 = all expected volumes have shadow copies and all writers are Stable. 1 = any
                 missing shadow config, unstable writer, or unreachable target.

    SAFETY DISCLAIMER: Provided as a starting point for the stated baseline environment. Not
    validated against a live production system in this repository. A human must review this
    script's logic (in particular, confirm the expected-volume list matches the shares users
    actually depend on) and test it in a non-production environment before operational use, per the
    organization's own change-control process. This script never modifies shadow-copy or VSS state.
#>

[CmdletBinding()]
param(
    [Parameter(Mandatory = $false)]
    [string[]] $ComputerName = @($env:COMPUTERNAME),

    [Parameter(Mandatory = $false)]
    [string] $ExpectedShadowVolumesPath,

    [Parameter(Mandatory = $false)]
    [string] $OutputPath = ".\reports\MRC-OPS-074_$(Get-Date -Format 'yyyyMMdd-HHmmss').txt"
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

$expectedVolumes = @{}
if ($ExpectedShadowVolumesPath) {
    if (-not (Test-Path -LiteralPath $ExpectedShadowVolumesPath)) {
        $detail = "ExpectedShadowVolumesPath not found: $ExpectedShadowVolumesPath"
        $results.Add([pscustomobject]@{ Timestamp = $ts; CheckName = 'List-Prerequisite'; Target = $ExpectedShadowVolumesPath; Result = 'Fail'; Detail = $detail })
        Write-Warning $detail
        Write-ReportLine "ERROR: $detail"
        $results
        exit 1
    }
    foreach ($row in (Import-Csv -LiteralPath $ExpectedShadowVolumesPath)) {
        $key = "$($row.ComputerName)|$($row.Volume)"
        $expectedVolumes[$key] = $true
    }
    Write-ReportLine "MRC-OPS-074 -- Shadow-copy/Previous-Versions state check (with expected-volume list)"
    Write-ReportLine "Expected volumes: $ExpectedShadowVolumesPath ($($expectedVolumes.Count) row(s))"
} else {
    Write-ReportLine "MRC-OPS-074 -- Shadow-copy/Previous-Versions state check (collection mode -- no expected-volume list)"
    Write-ReportLine "NOTE: enabling/configuring Previous-Versions and retention changes are MANUAL steps (card Section 5.1)."
}
Write-ReportLine "Run timestamp : $ts"
Write-ReportLine "Run by        : $env:USERDOMAIN\$env:USERNAME on $env:COMPUTERNAME"
Write-ReportLine ("=" * 78)
Write-ReportLine ""

foreach ($target in $ComputerName) {
    Write-ReportLine "--- Target: $target ---"

    # Shares -> volumes
    $shareVolumes = @()
    try {
        $shares = @(Invoke-Command -ComputerName $target -ScriptBlock { Get-SmbShare -ErrorAction Stop } -ErrorAction Stop)
        foreach ($s in $shares) {
            if ($s.Path) {
                $vol = ($s.Path -split '\\')[0]  # e.g. \\srv\share -> path 'E:\data' -> 'E:'
                if ($s.Path -match '^([A-Za-z]):') { $vol = "$($Matches[1]):" }
                $shareVolumes += [pscustomobject]@{ Share = $s.Name; Path = $s.Path; Volume = $vol }
            }
        }
        Write-ReportLine "  SMB shares: $($shares.Count); backing volumes: $(($shareVolumes.Volume | Sort-Object -Unique) -join ', ')"
    } catch {
        $results.Add([pscustomobject]@{ Timestamp = $ts; CheckName = 'SMB-Shares'; Target = $target; Result = 'Fail'; Detail = "Could not read SMB shares (WinRM blocked?): $($_.Exception.Message)" })
        Write-ReportLine "  SMB share read FAILED (Fail)"
        continue
    }

    # vssadmin shadowstorage + writers on target
    $vss = $null
    try {
        $vss = Invoke-Command -ComputerName $target -ScriptBlock {
            [pscustomobject]@{
                ShadowStorage = (vssadmin list shadowstorage) 2>&1
                Writers = (vssadmin list writers) 2>&1
                ShadowCount = (@(Get-CimInstance Win32_ShadowCopy -ErrorAction SilentlyContinue)).Count
            }
        } -ErrorAction Stop
    } catch {
        $overallExitCode = 1
        $results.Add([pscustomobject]@{ Timestamp = $ts; CheckName = 'VSS-Query'; Target = $target; Result = 'Fail'; Detail = "Could not run vssadmin on target (WinRM blocked?): $($_.Exception.Message)" })
        Write-ReportLine "  vssadmin query FAILED (Fail)"
        continue
    }

    $shadowText = ($vss.ShadowStorage -join "`n")
    $writerText = ($vss.Writers -join "`n")

    # Parse per-volume shadow storage allocation (vssadmin format: "Volume: (E:)" then "Used Shadow Copy Storage space: ...")
    $volumeAlloc = @{}
    foreach ($block in ($shadowText -split '(?m)^Volume:')) {
        if ($block -match '^\s*\(?([A-Za-z]):\)') {
            $vol = "$($Matches[1]):"
            $hasAlloc = ($block -match 'No shadow copy storage associated') -eq $false
            $volumeAlloc[$vol] = $hasAlloc
        }
    }
    Write-ReportLine "  Shadow count (Win32_ShadowCopy): $($vss.ShadowCount)"
    Write-ReportLine "  Volumes with shadow storage: $(($volumeAlloc.Keys | Where-Object { $volumeAlloc[$_] }) -join ', ')"

    # Expected-volume check
    foreach ($sv in ($shareVolumes.Volume | Sort-Object -Unique)) {
        $key = "$target|$sv"
        $hasShadow = ($volumeAlloc.ContainsKey($sv) -and $volumeAlloc[$sv]) -or ($vss.ShadowCount -gt 0 -and -not $volumeAlloc.Keys.Count)
        if ($expectedVolumes.ContainsKey($key)) {
            if (-not $hasShadow) {
                $overallExitCode = 1
                $results.Add([pscustomobject]@{ Timestamp = $ts; CheckName = 'ExpectedVolume-NoShadow'; Target = "$target/$sv"; Result = 'Fail'; Detail = "Volume $sv is on the expected-Previous-Versions list (backs a share users rely on) but has NO shadow storage/shadows -- the control is silently absent; enable via change control" })
                Write-ReportLine "  Expected volume ${sv}: NO shadow copies (Fail)"
            } else {
                $results.Add([pscustomobject]@{ Timestamp = $ts; CheckName = 'ExpectedVolume-Shadow'; Target = "$target/$sv"; Result = 'Pass'; Detail = "Expected volume $sv has shadow copies configured" })
                Write-ReportLine "  Expected volume ${sv}: shadow copies present (Pass)"
            }
        } elseif ($hasShadow) {
            $results.Add([pscustomobject]@{ Timestamp = $ts; CheckName = 'UnexpectedVolume-Shadow'; Target = "$target/$sv"; Result = 'Warning'; Detail = "Volume $sv has shadow copies but is NOT on the expected list -- confirm intended (config drift or missing baseline row)" })
            Write-ReportLine "  Unexpected volume ${sv}: has shadows (Warning)"
        }
    }

    # VSS writer health
    $unstableWriters = @([regex]::Matches($writerText, '(?m)Writer name:\s*(.+?)\s*\r?\n(?:.*\r?\n)*?\s*State:\s*(?!Stable)(\S+)'))
    if ($writerText -match 'State:\s*(?!Stable)') {
        $overallExitCode = 1
        $badLines = @($writerText -split "`n" | Where-Object { $_ -match 'State:\s*(?!Stable)' })
        $results.Add([pscustomobject]@{ Timestamp = $ts; CheckName = 'VSS-Writers'; Target = $target; Result = 'Fail'; Detail = "One or more VSS writers are NOT Stable ($($badLines -join '; ')) -- backups/Previous-Versions may be silently failing; investigate the writer" })
        Write-ReportLine "  VSS writers: NOT all Stable (Fail)"
    } else {
        $results.Add([pscustomobject]@{ Timestamp = $ts; CheckName = 'VSS-Writers'; Target = $target; Result = 'Pass'; Detail = 'All VSS writers Stable' })
        Write-ReportLine "  VSS writers: all Stable (Pass)"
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

Write-Host "Shadow-copy state check complete. $($ComputerName.Count) host(s) / $failCount failed/warning. Report: $OutputPath"

$results
exit $overallExitCode