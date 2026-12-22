#Requires -Version 5.1
<#
.SYNOPSIS
  JSIG Maintenance Playbook - scheduled autonomous improvement check.
.DESCRIPTION
  Registered as Windows task "JSIG-Playbook-Autonomous-Check" (every 2 hours).
  Pulls the workspace branch (fast-forward only), runs pi in print mode against
  AUTONOMY-BRIEF.md, and captures console output to C:\Projects\jsig-agent-logs
  (outside the repo - logs are never committed).

  Scope guard: the agent worker may edit only within this repository clone.
  See AUTONOMY-BRIEF.md for the full never-list and escalation rules.
#>
$ErrorActionPreference = 'Continue'

$repo    = Split-Path -Parent $PSScriptRoot
$logDir  = 'C:\Projects\jsig-agent-logs'
$piCmd   = 'C:\Users\Administrator\AppData\Roaming\npm\pi.cmd'
$stamp   = Get-Date -Format 'yyyyMMdd-HHmm'
$logFile = Join-Path $logDir "run-$stamp.log"

New-Item -ItemType Directory -Force -Path $logDir | Out-Null
Set-Location -LiteralPath $repo

function Write-Log([string]$Text) {
    Add-Content -LiteralPath $logFile -Value $Text -Encoding utf8
}

"=== autonomous check run $stamp (pid $PID) ===" | Out-File -LiteralPath $logFile -Encoding utf8
$headBefore = (& git rev-parse --short HEAD 2>&1 | Out-String).Trim()
Write-Log "HEAD before: $headBefore"

# 1. Sync with the remote work branch (fast-forward only; abort on divergence)
$pull = & git pull --ff-only 2>&1 | Out-String
Write-Log "--- git pull --ff-only ---`n$pull"
if ($LASTEXITCODE -ne 0) {
    Write-Log 'RESULT: ABORT - git pull failed; branch diverged or offline. Manual review needed.'
    exit 1
}

# 2. Run one autonomous cycle via pi print mode (ephemeral session)
if (-not (Test-Path -LiteralPath $piCmd)) {
    Write-Log "RESULT: ABORT - pi not found at $piCmd"
    exit 1
}
$prompt = 'Scheduled autonomous cycle. Read AUTONOMY-BRIEF.md at the repository root and execute exactly one cycle as specified there. Work only inside this repository. Do not ask interactive questions; apply the brief''s escalation rules and record the outcome in AUTONOMY-RUNLOG.md.'
Write-Log '--- pi --print --no-session ---'
& $piCmd --print --no-session $prompt 2>&1 | ForEach-Object { Write-Log ($_.ToString()) }
$piExit = $LASTEXITCODE

# File-level evidence of the worker's changes (pi print mode only emits its
# final message above; this shows what actually changed on disk).
$changed = @(& git status --porcelain 2>&1)
Write-Log "--- post-run git status: $($changed.Count) path(s) changed/untracked ---"
$changed | Select-Object -First 25 | ForEach-Object { Write-Log ("  " + $_) }

$headAfter = (& git rev-parse --short HEAD 2>&1 | Out-String).Trim()
Write-Log "HEAD after: $headAfter"
Write-Log "=== run $stamp complete (pi exit $piExit) ==="
exit $piExit