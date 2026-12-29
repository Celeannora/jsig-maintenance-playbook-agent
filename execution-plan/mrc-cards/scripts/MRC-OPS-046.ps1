<#
.SYNOPSIS
    Checks Volume Shadow Copy Service (VSS) writer stability on one or more Windows Server hosts --
    a backup prerequisite.

.DESCRIPTION
    Automates MRC-OPS-046 -- VSS writer and backup-prerequisite stability sweep (weekly task,
    execution-plan/mrc-cards/ops/MRC-OPS-046.md).

    On each -ComputerName, this script runs "vssadmin list writers" and parses each writer's name
    and state. A writer whose state is "Stable" is healthy (Pass); a writer in any other state
    (e.g. Failed / Retry / Wait for recovery) is flagged Fail, because an unstable VSS writer is a
    common cause of backup and System-State-backup failure. Hosts where no writers are listed, or
    where vssadmin cannot run (e.g. insufficient privilege), are reported as Warning/Fail for review.

    This script is READ-ONLY. It never creates, deletes, or reschedules a shadow copy, never
    restarts the VSS service or a writer, and never runs "vssadmin resize" or any delete/repair
    operation.

.PARAMETER ComputerName
    One or more computer names to check. Defaults to the local computer ($env:COMPUTERNAME).
    Remote targets are queried via Invoke-Command (requires WinRM/PSRemoting access; vssadmin
    generally requires elevation on the target).

.PARAMETER OutputPath
    Path to write the combined report file. Defaults to
    .\reports\MRC-OPS-046_<yyyyMMdd-HHmmss>.txt (created if it does not exist).

.EXAMPLE
    .\MRC-OPS-046.ps1 -ComputerName srv01.example.mil,srv02.example.mil
    Checks VSS writer stability on the listed hosts.

.NOTES
    MRC ID     : MRC-OPS-046 -- VSS writer and backup-prerequisite stability sweep
    Card       : ../ops/MRC-OPS-046.md
    Frequency  : Weekly
    Baseline   : Windows Server (General) / VSS (per AGENTS.md rule 8)
    Requires   : vssadmin.exe (present on Windows Server; typically requires elevation) and, for
                 remote -ComputerName targets, WinRM/PSRemoting access.
    Exit codes : 0 = every writer on every queried host is in the Stable state and every host was
                 queried. 1 = any writer is not Stable, any host lists no writers, or a host could
                 not be queried.

    SAFETY DISCLAIMER: Provided as a starting point for the stated baseline environment. Not
    validated against a live production system in this repository. A human must review this
    script's logic -- especially the vssadmin output parsing, which is locale- and version-sensitive
    -- and test it in a non-production environment before operational use, per the organization's
    own change-control process. This script never modifies VSS state.
#>

[CmdletBinding()]
param(
    [Parameter(Mandatory = $false)]
    [string[]] $ComputerName = @($env:COMPUTERNAME),

    [Parameter(Mandatory = $false)]
    [string] $OutputPath = ".\reports\MRC-OPS-046_$(Get-Date -Format 'yyyyMMdd-HHmmss').txt"
)

$ErrorActionPreference = 'Stop'
$results = New-Object System.Collections.Generic.List[object]
$overallExitCode = 0

function Write-ReportLine { param([string] $Line) Add-Content -LiteralPath $OutputPath -Value $Line }

$outDir = Split-Path -Path $OutputPath -Parent
if ($outDir -and -not (Test-Path -LiteralPath $outDir)) { New-Item -ItemType Directory -Path $outDir -Force | Out-Null }
New-Item -ItemType File -Path $OutputPath -Force | Out-Null

$ts = Get-Date -Format 'yyyy-MM-dd HH:mm:ss zzz'

Write-ReportLine "MRC-OPS-046 -- VSS writer and backup-prerequisite stability sweep"
Write-ReportLine "Run timestamp : $ts"
Write-ReportLine "Run by        : $env:USERDOMAIN\$env:USERNAME on $env:COMPUTERNAME"
Write-ReportLine ("=" * 78)
Write-ReportLine ""

$checkScript = {
    $out = [pscustomobject]@{ Writers = @(); NoWriters = $false; Error = $null }
    try {
        $raw = (vssadmin list writers 2>&1 | Out-String)
        if ($raw -match 'No items found to display') {
            $out.NoWriters = $true
            return
        }
        $blocks = $raw -split "(?=Writer name:)"
        foreach ($block in $blocks) {
            if ($block -match "Writer name:\s*'([^']+)'") {
                $name = $Matches[1]
                $state = 'unknown'
                if ($block -match 'State:\s*\d+\s*\[([^\]]+)\]') { $state = $Matches[1] }
                elseif ($block -match 'State:\s*(.+)') { $state = $Matches[1].Trim() }
                $out.Writers += [pscustomobject]@{ Name = $name; State = $state }
            }
        }
    } catch {
        $out.Error = $_.Exception.Message
    }
    $out
}

$systems = 0; $writersChecked = 0; $failedWriters = 0

foreach ($comp in $ComputerName) {
    Write-ReportLine "--- $comp ---"
    $systems++
    try {
        $data = if ($comp -eq $env:COMPUTERNAME -or $comp -eq 'localhost') {
            & $checkScript
        } else {
            Invoke-Command -ComputerName $comp -ScriptBlock $checkScript -ErrorAction Stop
        }

        if ($data.Error) {
            $overallExitCode = 1
            $results.Add([pscustomobject]@{ Timestamp = $ts; CheckName = 'VSS-Writers'; Target = $comp; Result = 'Fail'; Detail = "Could not run vssadmin list writers: $($data.Error)" })
            Write-ReportLine "vssadmin: ERROR ($($data.Error)) (Fail)"
        } elseif ($data.NoWriters -or $data.Writers.Count -eq 0) {
            $overallExitCode = 1
            $results.Add([pscustomobject]@{ Timestamp = $ts; CheckName = 'VSS-Writers'; Target = $comp; Result = 'Warning'; Detail = 'No VSS writers listed -- confirm the VSS service is running and this is expected' })
            Write-ReportLine "vssadmin: no writers listed (Warning -- confirm VSS service state)"
        } else {
            foreach ($w in $data.Writers) {
                $writersChecked++
                if ($w.State -ieq 'Stable') {
                    $results.Add([pscustomobject]@{ Timestamp = $ts; CheckName = 'VSS-Writers'; Target = "${comp} : $($w.Name)"; Result = 'Pass'; Detail = "State = $($w.State)" })
                    Write-ReportLine "Writer '$($w.Name)': $($w.State) (Pass)"
                } else {
                    $failedWriters++
                    $overallExitCode = 1
                    $results.Add([pscustomobject]@{ Timestamp = $ts; CheckName = 'VSS-Writers'; Target = "${comp} : $($w.Name)"; Result = 'Fail'; Detail = "State = $($w.State) -- NOT Stable; a likely backup/System-State blocker (see card Section 5.2)" })
                    Write-ReportLine "Writer '$($w.Name)': $($w.State) (Fail -- not Stable)"
                }
            }
        }
    } catch {
        $overallExitCode = 1
        $results.Add([pscustomobject]@{ Timestamp = $ts; CheckName = 'VSS-Writers'; Target = $comp; Result = 'Fail'; Detail = "Could not query host: $($_.Exception.Message)" })
        Write-ReportLine "ERROR: could not query ${comp}: $($_.Exception.Message)"
    }
    Write-ReportLine ""
}

Write-ReportLine ("=" * 78)
Write-ReportLine "SUMMARY"
Write-ReportLine ("=" * 78)
Write-ReportLine ($results | Format-Table Timestamp, Target, CheckName, Result, Detail -AutoSize -Wrap | Out-String -Width 240)
Write-ReportLine "Totals: $writersChecked writer(s) checked; $failedWriters not-Stable."

Write-Host "VSS writer check complete. $systems systems / $writersChecked writers checked / $failedWriters failed writers. Report: $OutputPath"

$results
exit $overallExitCode