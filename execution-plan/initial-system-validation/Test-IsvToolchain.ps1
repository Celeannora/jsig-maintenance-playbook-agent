#Requires -Version 5.1
<#
.SYNOPSIS
    Offline regression harness for the ISV PowerShell toolchain.

.DESCRIPTION
    Parse-checks all four scripts, runs a -SampleMode collection into a
    temporary directory, verifies the evidence digest independently, checks
    that meta.definitions_sha256 matches the current IsvDefinitions.ps1,
    and confirms that editing evidence after collection trips the renderer's
    digest warning. No live system checks are executed and no files outside
    the temp directory are written.

    Run with: .\Test-IsvToolchain.ps1  (exit code 0 = all checks passed)
#>

[CmdletBinding()]
param([switch]$KeepTemp)

$ErrorActionPreference = 'Stop'
$failures = @()

function Assert-True {
    param([bool]$Condition, [string]$Name)
    if ($Condition) {
        Write-Host "PASS: $Name" -ForegroundColor Green
    } else {
        Write-Host "FAIL: $Name" -ForegroundColor Red
        $script:failures += $Name
    }
}

# 1. Every script must parse cleanly.
foreach ($name in @('IsvDefinitions.ps1', 'Invoke-ISVCollection.ps1',
                    'New-ISVReport.ps1', 'New-BiosReferenceGuides.ps1')) {
    $tokens = $null; $parseErrors = $null
    [System.Management.Automation.Language.Parser]::ParseFile(
        (Join-Path $PSScriptRoot $name), [ref]$tokens, [ref]$parseErrors) | Out-Null
    Assert-True ($parseErrors.Count -eq 0) "Parse: $name"
}

# 2. -SampleMode collection into a temp directory, then independent checks.
$temp = Join-Path ([System.IO.Path]::GetTempPath()) ("isv-toolchain-test-" + [guid]::NewGuid().ToString('N'))
New-Item -ItemType Directory -Path $temp -Force | Out-Null
try {
    $evidencePath = Join-Path $temp 'evidence-SAMPLE.json'
    & (Join-Path $PSScriptRoot 'Invoke-ISVCollection.ps1') -SampleMode -OutputPath $evidencePath
    Assert-True (Test-Path $evidencePath) 'SampleMode writes evidence bundle'

    $reportPath = Join-Path $temp 'Initial-System-Validation-Report-SAMPLE.html'
    Assert-True (Test-Path $reportPath) 'SampleMode auto-renders SAMPLE report'

    $bundle = Get-Content -Path $evidencePath -Raw | ConvertFrom-Json
    Assert-True ([bool]$bundle.meta.is_sample_mode) 'meta.is_sample_mode is true'

    $expectedHash = (Get-FileHash -Path (Join-Path $PSScriptRoot 'IsvDefinitions.ps1') -Algorithm SHA256).Hash
    Assert-True ($bundle.meta.definitions_sha256 -eq $expectedHash) 'meta.definitions_sha256 matches IsvDefinitions.ps1'

    # Independent digest recomputation using the shared implementation.
    . (Join-Path $PSScriptRoot 'IsvDefinitions.ps1')
    $recomputed = Get-Sha256Hex -Text (ConvertTo-CanonicalJson -InputObject @($bundle.items))
    Assert-True ($recomputed -eq $bundle.sha256_digest) 'Recomputed digest matches stored digest'

    $html = Get-Content -Path $reportPath -Raw
    Assert-True ($html -notmatch '<div class="digest-warning">') 'Clean render has no digest warning'
    # Renderer displays the definitions hash lowercased in a .digest span;
    # meta keeps the raw uppercase Get-FileHash output.
    Assert-True ($html.Contains($expectedHash.ToLowerInvariant())) 'Report displays definitions SHA-256'
    Assert-True ($html -match '<div class="sample-banner">SAMPLE DATA') 'Sample report displays the SAMPLE banner'
    Assert-True ($html -match '\.item-card, table \{ break-inside: avoid; \}' -and $html -match 'h2 \{ break-after: avoid; \}') 'Print rules keep cards/tables together and headings with following content'

    # 3. Tamper detection: editing one item must trip the digest warning.
    $tamperDir = Join-Path $temp 'tampered'
    New-Item -ItemType Directory -Path $tamperDir -Force | Out-Null
    $tampered = Get-Content -Path $evidencePath -Raw | ConvertFrom-Json
    $tampered.items[0].result = 'PASS'
    $tamperedPath = Join-Path $tamperDir 'evidence-SAMPLE.json'
    $tampered | ConvertTo-Json -Depth 10 | Set-Content -Path $tamperedPath -Encoding UTF8
    & (Join-Path $PSScriptRoot 'New-ISVReport.ps1') -EvidencePath $tamperedPath -OutputDir $tamperDir
    $tamperedHtml = Get-Content -Path (Join-Path $tamperDir 'Initial-System-Validation-Report-SAMPLE.html') -Raw
    Assert-True ($tamperedHtml -match '<div class="digest-warning">') 'Tampered evidence triggers digest warning'
} finally {
    if (-not $KeepTemp -and (Test-Path $temp)) {
        Remove-Item -Path $temp -Recurse -Force
    }
}

if ($failures.Count -gt 0) {
    Write-Host "$($failures.Count) check(s) failed." -ForegroundColor Red
    exit 1
}
Write-Host 'All ISV toolchain checks passed.' -ForegroundColor Green
