#Requires -Version 5.1
# Entry point for JSIG-Playbook-Autonomous-Check or a manual -DryRun.
param([switch]$DryRun)
$ErrorActionPreference = 'Stop'
$runner = Join-Path $PSScriptRoot 'orchestrator.py'
$options = @()
if ($DryRun) { $options += '--dry-run' }
& py.exe -3 -B -X utf8 $runner @options
exit $LASTEXITCODE
