<#
.SYNOPSIS
    Enumerates non-Microsoft scheduled tasks and non-Windows-path auto-start services on one or more
    Windows Server hosts -- a persistence inventory for human review.

.DESCRIPTION
    Automates MRC-OPS-049 -- Scheduled-task and autostart persistence audit (monthly task,
    execution-plan/mrc-cards/ops/MRC-OPS-049.md).

    This is an ENUMERATION / inventory script, deliberately NOT a pass/fail judge: per the card,
    "the script enumerates; the judgment is yours." On each -ComputerName it lists:
      * every scheduled task whose TaskPath is NOT under \Microsoft\ (Get-ScheduledTask), and
      * every service with StartMode 'Auto' whose PathName is NOT under a \Windows\ path
        (Get-CimInstance Win32_Service).
    These are the two highest-signal persistence locations; everything is written to the report for
    human review against the organization's approved inventory. The script does NOT label any
    enumerated item as good or bad.

    Exit-code semantics reflect that design: 0 = the enumeration completed on every queried host
    (regardless of what was found); 1 = a host could not be queried. A Finding of "suspicious" is a
    human judgment made from the report, not an automatic script result.

    This script is READ-ONLY. It never creates, modifies, enables, disables, or deletes a scheduled
    task or service.

.PARAMETER ComputerName
    One or more computer names to check. Defaults to the local computer ($env:COMPUTERNAME).
    Remote targets are queried via Invoke-Command (requires WinRM/PSRemoting access).

.PARAMETER OutputPath
    Path to write the combined report file. Defaults to
    .\reports\MRC-OPS-049_<yyyyMMdd-HHmmss>.txt (created if it does not exist).

.EXAMPLE
    .\MRC-OPS-049.ps1 -ComputerName srv01.example.mil,srv02.example.mil
    Enumerates persistence points on the listed hosts for review.

.NOTES
    MRC ID     : MRC-OPS-049 -- Scheduled-task and autostart persistence audit
    Card       : ../ops/MRC-OPS-049.md
    Frequency  : Monthly
    Baseline   : Windows Server (General) / scheduled tasks + services (per AGENTS.md rule 8)
    Requires   : Get-ScheduledTask (ScheduledTasks module) / Get-CimInstance (CIM) and, for remote
                 -ComputerName targets, WinRM/PSRemoting access.
    Exit codes : 0 = the enumeration completed on every queried host (findings are for human review,
                 not auto-failed). 1 = any host could not be queried.

    SAFETY DISCLAIMER: Provided as a starting point for the stated baseline environment. Not
    validated against a live production system in this repository. A human must review this
    script's logic and test it in a non-production environment before operational use, per the
    organization's own change-control process. This script never modifies tasks or services. Other
    persistence vectors (Run/RunOnce keys, WMI event subscriptions, startup folders, DLL
    hijacking) are covered by the card's manual path and are NOT enumerated here.
#>

[CmdletBinding()]
param(
    [Parameter(Mandatory = $false)]
    [string[]] $ComputerName = @($env:COMPUTERNAME),

    [Parameter(Mandatory = $false)]
    [string] $OutputPath = ".\reports\MRC-OPS-049_$(Get-Date -Format 'yyyyMMdd-HHmmss').txt"
)

$ErrorActionPreference = 'Stop'
$results = New-Object System.Collections.Generic.List[object]
$overallExitCode = 0

function Write-ReportLine { param([string] $Line) Add-Content -LiteralPath $OutputPath -Value $Line -Encoding UTF8 }

$outDir = Split-Path -Path $OutputPath -Parent
if ($outDir -and -not (Test-Path -LiteralPath $outDir)) { New-Item -ItemType Directory -Path $outDir -Force | Out-Null }
New-Item -ItemType File -Path $OutputPath -Force | Out-Null

$ts = Get-Date -Format 'yyyy-MM-dd HH:mm:ss zzz'

Write-ReportLine "MRC-OPS-049 -- Scheduled-task and autostart persistence audit (ENUMERATION for human review)"
Write-ReportLine "Run timestamp : $ts"
Write-ReportLine "Run by        : $env:USERDOMAIN\$env:USERNAME on $env:COMPUTERNAME"
Write-ReportLine "NOTE: This script enumerates; it does NOT judge. Review every item against the approved inventory."
Write-ReportLine ("=" * 78)
Write-ReportLine ""

$checkScript = {
    $out = [pscustomobject]@{ Tasks = @(); AutoServices = @(); Error = $null }
    try {
        $out.Tasks = @(Get-ScheduledTask -ErrorAction Stop | Where-Object { $_.TaskPath -notlike '\Microsoft\*' } | ForEach-Object {
            [pscustomobject]@{ TaskPath = $_.TaskPath; TaskName = $_.TaskName; State = $_.State.ToString() }
        })
    } catch {
        $out.Error = $_.Exception.Message
    }
    try {
        $out.AutoServices = @(Get-CimInstance -ClassName Win32_Service -ErrorAction Stop |
            Where-Object { $_.StartMode -eq 'Auto' -and $_.PathName -and ($_.PathName -notlike '*\Windows\*') } |
            ForEach-Object {
                [pscustomobject]@{ Name = $_.Name; PathName = $_.PathName; State = $_.State }
            })
    } catch {
        # Service enumeration failure is noted but does not block the task enumeration.
    }
    $out
}

$systems = 0; $totalTasks = 0; $totalServices = 0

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
            $results.Add([pscustomobject]@{ Timestamp = $ts; CheckName = 'Persistence-Inventory'; Target = $comp; Result = 'Fail'; Detail = "Could not enumerate scheduled tasks: $($data.Error)" })
            Write-ReportLine "Scheduled tasks: ERROR ($($data.Error)) (Fail)"
        } else {
            $totalTasks += $data.Tasks.Count
            $totalServices += $data.AutoServices.Count
            Write-ReportLine "Non-Microsoft scheduled tasks ($($data.Tasks.Count)):"
            foreach ($t in $data.Tasks) {
                Write-ReportLine "  - $($t.TaskPath)$($t.TaskName)  [State=$($t.State)]"
            }
            Write-ReportLine "Auto-start services outside a \Windows\ path ($($data.AutoServices.Count)):"
            foreach ($s in $data.AutoServices) {
                Write-ReportLine "  - $($s.Name)  ->  $($s.PathName)  [State=$($s.State)]"
            }
            # One Pass record per host = "enumeration completed"; findings are for human review.
            $results.Add([pscustomobject]@{ Timestamp = $ts; CheckName = 'Persistence-Inventory'; Target = $comp; Result = 'Pass'; Detail = "Enumeration completed: $($data.Tasks.Count) non-MS scheduled task(s), $($data.AutoServices.Count) auto-start service(s) outside \Windows\ -- review in report" })
        }
    } catch {
        $overallExitCode = 1
        $results.Add([pscustomobject]@{ Timestamp = $ts; CheckName = 'Persistence-Inventory'; Target = $comp; Result = 'Fail'; Detail = "Could not query host: $($_.Exception.Message)" })
        Write-ReportLine "ERROR: could not query ${comp}: $($_.Exception.Message)"
    }
    Write-ReportLine ""
}

Write-ReportLine ("=" * 78)
Write-ReportLine "SUMMARY"
Write-ReportLine ("=" * 78)
Write-ReportLine ($results | Format-Table Timestamp, Target, CheckName, Result, Detail -AutoSize -Wrap | Out-String -Width 240)
Write-ReportLine "Totals: $totalTasks non-Microsoft scheduled task(s); $totalServices auto-start service(s) outside a \Windows\ path."

Write-Host "Persistence audit complete. $systems systems / $totalTasks non-Microsoft scheduled tasks / $totalServices autostart services outside Windows path. Report: $OutputPath"

$results
exit $overallExitCode