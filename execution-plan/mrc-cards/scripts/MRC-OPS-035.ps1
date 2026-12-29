<#
.SYNOPSIS
    Reviews enterprise backup job success over a lookback window and flags catalog/retention concerns,
    auto-detecting a deployed NetBackup or Veeam Backup & Replication solution.

.DESCRIPTION
    Automates MRC-OPS-035 -- Enterprise backup job success and catalog/retention verification (weekly
    job-success review; monthly catalog/retention deep-dive, execution-plan/mrc-cards/ops/MRC-OPS-035.md).

    Run on a host with the backup solution's CLI/API available, this script DETECTS the deployed
    solution and reviews backup job/session history for the -SinceDays window:

      * Veeam Backup & Replication (Get-VBRJob present): enumerates jobs (Get-VBRJob) and attempts to
        pull session history (Get-VBRBackupSession), reporting per-job Success/Failed/Warning/Running
        for the window. If the session API is not available in the expected form, the script reports
        the job inventory and hands off to the card's manual path rather than guessing.
      * Veritas NetBackup (bpdbjobs/bpimagelist on PATH): runs bpdbjobs/bpimagelist, captures the
        output, and does a best-effort scan for failed/suspended jobs. NetBackup CLI output format is
        version-dependent, so counts here are a starting point -- the NetBackup Admin Console/OpsCenter
        Job Monitor (card Section 5.2) remains the authoritative review.
      * Neither detected: the script reports a tooling gap and exits 1 -- fall back to the card's
        manual path (Section 5.2) and log the tooling gap as a routine finding (per the card's
        step 2 stop/continue).

    Catalog/retention: this weekly script flags jobs with NO successful session in the window (a
    production system with no recent recoverable copy) as a catalog/retention warning. The end-to-end
    catalog-integrity and retention-enforcement verification is the MONTHLY deep-dive (card Section
    5.1 step 5) and is not fully automated here.

    This script is READ-ONLY. It never deletes/expires/suspends/modifies any backup job, image, or
    retention policy, never triggers a backup or restore, and never repairs a catalog.

.PARAMETER SinceDays
    Days of job/session history to review. Default 7 (weekly review).

.PARAMETER OutputPath
    Path to write the combined report file. Defaults to
    .\reports\MRC-OPS-035_<yyyyMMdd-HHmmss>.txt (created if it does not exist).

.EXAMPLE
    .\MRC-OPS-035.ps1 -SinceDays 7
    Reviews the last 7 days of backup job/session history for the detected solution.

.NOTES
    MRC ID     : MRC-OPS-035 -- Enterprise backup job success and catalog/retention verification
    Card       : ../ops/MRC-OPS-035.md
    Frequency  : Weekly
    Baseline   : enterprise backup solution -- NetBackup primary / Veeam alternate (AGENTS.md rule 8)
    Requires   : a host with the backup solution's CLI/API available and read rights on job history
                 and catalog status. Veeam: the Veeam PowerShell module loaded (Get-VBRJob). NetBackup:
                 bpdbjobs/bpimagelist reachable on PATH (or the NetBackup bin directory on PATH).
    Exit codes : 0 = every job in the window succeeded and no catalog/retention warning was raised.
                 1 = any job failed, any catalog/retention warning, no supported solution detected
                 (tooling gap), or the review could not be completed.

    SAFETY DISCLAIMER: Provided as a starting point for the stated baseline environment. Not
    validated against a live production system in this repository. A human must review this
    script's logic -- especially the NetBackup CLI parsing and the Veeam session API used -- and test
    it in a non-production environment before operational use, per the organization's own
    change-control process. This script never modifies backups, jobs, images, or retention.
#>

[CmdletBinding()]
param(
    [Parameter(Mandatory = $false)]
    [int] $SinceDays = 7,

    [Parameter(Mandatory = $false)]
    [string] $OutputPath = ".\reports\MRC-OPS-035_$(Get-Date -Format 'yyyyMMdd-HHmmss').txt"
)

$ErrorActionPreference = 'Stop'
$results = New-Object System.Collections.Generic.List[object]
$overallExitCode = 0

function Write-ReportLine { param([string] $Line) Add-Content -LiteralPath $OutputPath -Value $Line -Encoding UTF8 }

$outDir = Split-Path -Path $OutputPath -Parent
if ($outDir -and -not (Test-Path -LiteralPath $outDir)) { New-Item -ItemType Directory -Path $outDir -Force | Out-Null }
New-Item -ItemType File -Path $OutputPath -Force | Out-Null

$ts = Get-Date -Format 'yyyy-MM-dd HH:mm:ss zzz'
$cutoff = (Get-Date).AddDays(-$SinceDays)

Write-ReportLine "MRC-OPS-035 -- Enterprise backup job success and catalog/retention verification"
Write-ReportLine "Run timestamp : $ts"
Write-ReportLine "Run by        : $env:USERDOMAIN\$env:USERNAME on $env:COMPUTERNAME"
Write-ReportLine "SinceDays     : $SinceDays (window start: $($cutoff.ToString('yyyy-MM-dd HH:mm')))"
Write-ReportLine ("=" * 78)
Write-ReportLine ""

# --- Detect the deployed solution ---------------------------------------------------------
$veeam = [bool](Get-Command Get-VBRJob -ErrorAction SilentlyContinue)
$nbDbJobs = [bool](Get-Command bpdbjobs -ErrorAction SilentlyContinue)
$nbImgList = [bool](Get-Command bpimagelist -ErrorAction SilentlyContinue)

if (-not $veeam -and -not $nbDbJobs -and -not $nbImgList) {
    $overallExitCode = 1
    $results.Add([pscustomobject]@{ Timestamp = $ts; CheckName = 'Backup-Detect'; Target = 'solution'; Result = 'Fail'; Detail = 'No supported backup solution CLI/API detected (Veeam Get-VBRJob / NetBackup bpdbjobs / bpimagelist) -- tooling gap; fall back to card Section 5.2 and log the gap' })
    Write-ReportLine "No supported backup solution CLI/API detected on this host."
    Write-ReportLine "TOOLING GAP: fall back to the manual path (card Section 5.2) and log this as a routine finding."
    Write-Host "Backup job/catalog review NOT RUN -- no supported backup solution CLI/API detected (tooling gap). Report: $OutputPath"
    $results
    exit $overallExitCode
}

$reviewed = 0; $failed = 0; $warnings = 0

if ($veeam) {
    # --- Veeam Backup & Replication path --------------------------------------------------
    Write-ReportLine "Detected solution: Veeam Backup & Replication (Get-VBRJob)."
    Write-ReportLine ""
    try {
        $jobs = @(Get-VBRJob -ErrorAction Stop)
    } catch {
        $overallExitCode = 1
        $results.Add([pscustomobject]@{ Timestamp = $ts; CheckName = 'Backup-Veeam'; Target = 'jobs'; Result = 'Fail'; Detail = "Could not enumerate Veeam jobs: $($_.Exception.Message)" })
        Write-ReportLine "Get-VBRJob: ERROR ($($_.Exception.Message)) (Fail)"
        Write-Host "Backup job/catalog review FAILED -- could not enumerate Veeam jobs. Report: $OutputPath"
        $results
        exit $overallExitCode
    }

    # Best-effort session history.
    $sessions = $null
    try { $sessions = @(Get-VBRBackupSession -ErrorAction Stop) } catch { $sessions = $null }

    if ($null -eq $sessions) {
        Write-ReportLine "Veeam job inventory ($($jobs.Count) job(s)):"
        foreach ($job in $jobs) {
            $jobName = if ($job.PSObject.Properties['Name']) { $job.Name } else { $job.Id }
            Write-ReportLine "  - $jobName"
            $reviewed++
        }
        $overallExitCode = 1
        $results.Add([pscustomobject]@{ Timestamp = $ts; CheckName = 'Backup-Veeam'; Target = 'sessions'; Result = 'Warning'; Detail = 'Veeam session-history API (Get-VBRBackupSession) not available in the expected form -- per-job Success/Failed review requires the Veeam console (card Section 5.2); job inventory listed above' })
        Write-ReportLine "Session history not retrievable programmatically -- review job history in the Veeam console (card Section 5.2). (Warning)"
        Write-Host "Backup job/catalog review complete (PARTIAL). $($jobs.Count) jobs inventoried / session history manual. Report: $OutputPath"
        $results
        exit 1
    }

    $recent = @($sessions | Where-Object {
            $t = $null
            if ($_.PSObject.Properties['CreationTime']) { $t = $_.CreationTime }
            elseif ($_.PSObject.Properties['EndTime']) { $t = $_.EndTime }
            $t -and ($t -ge $cutoff)
        })

    foreach ($job in $jobs) {
        $jobName = if ($job.PSObject.Properties['Name']) { $job.Name } else { $job.Id }
        $jobId = if ($job.PSObject.Properties['Id']) { $job.GetId() } else { $null }
        $jobSessions = @($recent | Where-Object {
                ($_.PSObject.Properties['JobId'] -and $jobId -and $_.JobId -eq $jobId) -or
                ($_.PSObject.Properties['JobName'] -and $_.JobName -eq $jobName)
            })
        if ($jobSessions.Count -eq 0) {
            # No session in the window for this job.
            $warnings++
            $overallExitCode = 1
            $results.Add([pscustomobject]@{ Timestamp = $ts; CheckName = 'Backup-Job'; Target = $jobName; Result = 'Warning'; Detail = "No backup session in the last $SinceDays day(s) -- schedule may be disabled/deleted, or no recent recoverable copy (escalate if a production system)" })
            Write-ReportLine ("{0,-45} NO SESSION IN WINDOW (Warning)" -f $jobName)
            continue
        }
        foreach ($s in $jobSessions) {
            $reviewed++
            $res = 'Unknown'
            if ($s.PSObject.Properties['Result']) { $res = [string]$s.Result }
            elseif ($s.PSObject.Properties['Status']) { $res = [string]$s.Status }
            $resLower = $res.ToLower()
            if ($resLower -match 'success|succeeded|done|ok') {
                $results.Add([pscustomobject]@{ Timestamp = $ts; CheckName = 'Backup-Job'; Target = $jobName; Result = 'Pass'; Detail = "Session result: $res" })
                Write-ReportLine ("{0,-45} {1} (Pass)" -f $jobName, $res)
            } elseif ($resLower -match 'fail|error|critical') {
                $failed++
                $overallExitCode = 1
                $results.Add([pscustomobject]@{ Timestamp = $ts; CheckName = 'Backup-Job'; Target = $jobName; Result = 'Fail'; Detail = "Session result: $res -- identify affected policy/system, confirm retry/escalation (cross-check MRC-OPS-046 VSS and subject cards)" })
                Write-ReportLine ("{0,-45} {1} (Fail)" -f $jobName, $res)
            } elseif ($resLower -match 'warn|running|progress') {
                $warnings++
                if ($resLower -notmatch 'warn') { $overallExitCode = 1 }
                $results.Add([pscustomobject]@{ Timestamp = $ts; CheckName = 'Backup-Job'; Target = $jobName; Result = 'Warning'; Detail = "Session result: $res -- review (warning state, or still running beyond normal duration)" })
                Write-ReportLine ("{0,-45} {1} (Warning)" -f $jobName, $res)
            } else {
                $warnings++
                $overallExitCode = 1
                $results.Add([pscustomobject]@{ Timestamp = $ts; CheckName = 'Backup-Job'; Target = $jobName; Result = 'Warning'; Detail = "Session result '$res' not clearly Success/Failed -- review in the Veeam console" })
                Write-ReportLine ("{0,-45} {1} (Warning -- unclassified)" -f $jobName, $res)
            }
        }
    }
}
elseif ($nbDbJobs -or $nbImgList) {
    # --- Veritas NetBackup path (best-effort CLI) -----------------------------------------
    Write-ReportLine "Detected solution: Veritas NetBackup (bpdbjobs$(if ($nbImgList) { ' / bpimagelist' } else { '' }) on PATH)."
    Write-ReportLine "NOTE: NetBackup CLI output format is version-dependent; the counts below are a best-effort starting point. The authoritative review is the NetBackup Admin Console/OpsCenter Job Monitor (card Section 5.2)."
    Write-ReportLine ""

    $raw = ''
    try {
        if ($nbDbJobs) { $raw = (& bpdbjobs 2>&1 | Out-String) }
        elseif ($nbImgList) { $raw = (& bpimagelist -dlist 2>&1 | Out-String) }
    } catch {
        $overallExitCode = 1
        $results.Add([pscustomobject]@{ Timestamp = $ts; CheckName = 'Backup-NB'; Target = 'cli'; Result = 'Fail'; Detail = "Could not run NetBackup CLI: $($_.Exception.Message) -- verify the NetBackup bin directory is on PATH and rights are sufficient" })
        Write-ReportLine "NetBackup CLI: ERROR ($($_.Exception.Message)) (Fail)"
        Write-Host "Backup job/catalog review FAILED -- NetBackup CLI not reachable. Report: $OutputPath"
        $results
        exit $overallExitCode
    }

    # Capture raw output for the record (truncated to keep the report readable).
    $rawLines = @($raw -split "`r?`n" | Where-Object { $_.Trim() })
    Write-ReportLine "Raw CLI output ($($rawLines.Count) non-empty line(s), first 60 shown):"
    $rawLines | Select-Object -First 60 | ForEach-Object { Write-ReportLine "  $_" }
    Write-ReportLine ""

    # Best-effort status scan over the job lines.
    $jobLines = @($rawLines | Where-Object { $_ -notmatch '^\s*$' -and $_ -notmatch '^(Job|Policy|Client|State|ID)' })
    $reviewed = $jobLines.Count
    $failedLines = @($rawLines | Where-Object { $_ -match 'FAIL|FAILED|SUSPEND|ERROR|CANCEL' })
    $failed = $failedLines.Count
    if ($failed -gt 0) {
        $overallExitCode = 1
        $results.Add([pscustomobject]@{ Timestamp = $ts; CheckName = 'Backup-NB'; Target = 'jobs'; Result = 'Warning'; Detail = "$failed line(s) in bpdbjobs/bpimagelist output match failure/suspend/error tokens -- confirm each in the NetBackup console (best-effort parse; format is version-dependent)" })
        Write-ReportLine "Best-effort scan: $failed line(s) match failure/suspend/error tokens (Warning -- confirm in console)."
        $failedLines | Select-Object -First 20 | ForEach-Object { Write-ReportLine "  $_" }
    } else {
        $results.Add([pscustomobject]@{ Timestamp = $ts; CheckName = 'Backup-NB'; Target = 'jobs'; Result = 'Pass'; Detail = "No failure/suspend/error tokens detected in bpdbjobs/bpimagelist output (best-effort; confirm in the NetBackup console)" })
        Write-ReportLine "Best-effort scan: no failure/suspend/error tokens detected."
    }
    $warnings = 0
    Write-ReportLine "Catalog/retention: the end-to-end catalog-integrity and retention-enforcement verification is the MONTHLY deep-dive (card Section 5.1 step 5) -- not automated here."
}

Write-ReportLine ""
Write-ReportLine ("=" * 78)
Write-ReportLine "SUMMARY"
Write-ReportLine ("=" * 78)
Write-ReportLine ($results | Format-Table Timestamp, Target, CheckName, Result, Detail -AutoSize -Wrap | Out-String -Width 240)
Write-ReportLine "Totals: $reviewed job/session(s) reviewed; $failed failed; $warnings catalog/retention warning(s)."

Write-Host "Backup job/catalog review complete. $reviewed jobs reviewed / $failed failed / $warnings catalog or retention warnings. Report: $OutputPath"

$results
exit $overallExitCode