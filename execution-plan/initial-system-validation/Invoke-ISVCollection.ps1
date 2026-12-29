#Requires -Version 5.1
<#
.SYNOPSIS
    Runs the 41-item Initial System Validation (ISV) checklist against the
    local Windows system and writes a tamper-evident evidence.json bundle.

.DESCRIPTION
    This is the real collector: for each item defined in IsvDefinitions.ps1
    it executes that item's native PowerShell/CIM/reg/icacls Command live on
    this machine, captures the raw output, and -- where an Evaluate
    scriptblock is defined -- automatically derives PASS / FAIL / N/A.
    Items with no Evaluate scriptblock are always recorded as MANUAL: either
    they are pure inventory capture with no pass/fail criterion (Section 0),
    or the requirement is a judgment call this script deliberately does not
    attempt to automate (BIOS settings review, ACL-vs-baseline comparison,
    approved-account-list membership, physical port inspection).

    A single failing check never aborts the run: every command is wrapped in
    try/catch, and a failure/exception is captured as Result = 'N/A' with the
    error text recorded as evidence, exactly like the original mockup's
    intent, so the operator always gets a complete 41-row report.

    -SampleMode preserves the prior demo/mockup behavior: instead of running
    live commands, it re-emits the existing MANUAL/SAMPLE-placeholder
    evidence rows unchanged, which is useful for demonstrating the reporting
    pipeline on a non-Windows or non-target machine (this repo's Linux
    sandbox, for instance, cannot execute Win32_* CIM classes or icacls).

    Per repo policy (AGENTS.md Rule 9 pattern, applied here to the ISV
    checklist itself): this script is READ/CHECK/REPORT ONLY. It never
    modifies system state, sets a password, changes a registry value, or
    disables a service -- it only inspects and records.

.PARAMETER Inspector
    CSU Inspector name for the System Identification block. Site-specific;
    no OS query can supply this.

.PARAMETER AreaLocation
    Area / Location for the System Identification block. Site-specific.

.PARAMETER Program
    Program name for the System Identification block. Site-specific.

.PARAMETER AssetTag
    Asset Tag Number (TAG#) for the System Identification block. Site-specific.

.PARAMETER ScapScore
    SCAP score for the System Identification block. Site-specific; typically
    populated from a separate SCAP scan tool's output, not this script.

.PARAMETER Dcn
    DCN value(s) for the Hard Drives table -- one per physical drive, in the
    same order as the drives detected by this script (Index 0, 1, 2, ...).
    DCN is a site-assigned control number tracked PER DRIVE (confirmed by
    the operator), not a single system-wide value: a system with 2 drives
    needs 2 DCNs. Detection always runs BEFORE any DCN is requested (via
    -Dcn or via prompt) so the drive count is already known. Supply fewer
    values than detected drives to have this script prompt only for the
    remainder; omit entirely to be prompted for every drive.

.PARAMETER ExaminerInitials
    Overall examiner initials for this run. Prompted once at launch (like
    Inspector, Area/Location, etc.) and used to pre-fill the per-item
    "Examiner Initials" field on all 41 checklist items in the rendered
    report -- each field remains individually editable/overwritable by hand.
    Leave blank (press Enter at the prompt) to leave every per-item field
    blank for wet-signature/initials instead.

.PARAMETER SampleMode
    Skip live command execution and re-emit MANUAL/SAMPLE placeholder rows
    instead. Use for demonstrating the pipeline off-target. Also emits 2
    canned sample drives (rather than running live disk detection) so the
    multi-drive Hard Drives table renders realistically in the demo output.

.PARAMETER OutputPath
    Where to write the evidence bundle. Defaults to evidence.json inside a
    per-run output folder created alongside this script, named after the
    machine's hostname for a live run, or "SAMPLE" for a -SampleMode run
    (e.g. .\WIN-PROD-0451\evidence.json). Bundling each host's evidence and
    HTML report together like this means re-running this script against a
    different machine never overwrites a previous machine's output. Pass an
    explicit path to opt out of the per-host folder and write exactly where
    you specify instead.

.PARAMETER SkipReport
    By default this script automatically renders the host-specific HTML
    report immediately after writing evidence.json, by calling
    New-ISVReport.ps1 in the same run -- one command, nothing extra to
    remember. (The Dell/HP BIOS reference guides are a separate standalone
    deliverable -- run New-BiosReferenceGuides.ps1 on its own whenever
    needed; they are not part of this auto-chain.) Pass -SkipReport to opt
    out of the report and only write evidence.json (e.g. if you plan to
    hand-edit it before rendering, or render it separately/offline later).

.EXAMPLE
    .\Invoke-ISVCollection.ps1
    Full live run, one command: detects hardware (including every physical
    drive) FIRST, then prompts for Inspector, Area/Location, Program, Asset
    Tag, SCAP Score, and Prior Win10 Upgrade, then prompts for one DCN PER
    detected drive (now that the drive count is known), then executes all
    41 checks, writes evidence.json into a new folder named after this
    machine's hostname, and automatically renders the HTML report into that
    same folder -- no second command required. (The Dell/HP BIOS reference
    guides are a separate standalone deliverable -- see
    New-BiosReferenceGuides.ps1 -- and are not part of this auto-chain.)

.EXAMPLE
    .\Invoke-ISVCollection.ps1 -Inspector "J. Smith" -AreaLocation "Bldg 4" `
        -Program "JSIG-DEMO" -AssetTag "TAG-00042" -Dcn "DCN-001","DCN-002" `
        -ExaminerInitials "JS"
    Non-interactive live run on a 2-drive machine: any field supplied as a
    parameter is used as-is and skipped in the prompt sequence; the two -Dcn
    values are assigned to detected drives 0 and 1 in order. Any field NOT
    supplied (including extra drives beyond how many -Dcn values you gave)
    is still prompted for interactively (mix and match freely).

.EXAMPLE
    .\Invoke-ISVCollection.ps1 -SampleMode
    Demo/mockup run: no prompts, no live checks -- re-emits placeholder rows
    (including 2 sample drives), writes evidence.json into a new .\SAMPLE\
    folder, and still auto-renders the HTML report into that same folder.
#>

[CmdletBinding()]
param(
    [string]$Inspector,
    [string]$AreaLocation,
    [string]$Program,
    [string]$AssetTag,
    [string]$ScapScore,
    [string[]]$Dcn,
    [string]$ExaminerInitials,
    [switch]$SampleMode,
    # No literal default here -- see the "Per-host output folder" block below,
    # which resolves the real default (a hostname/SAMPLE subfolder) once the
    # hostname and -SampleMode are known, but only if this wasn't explicitly
    # supplied by the caller.
    [string]$OutputPath,
    [switch]$SkipReport
)

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

. (Join-Path $PSScriptRoot 'IsvDefinitions.ps1')

# ---------------------------------------------------------------------------
# Per-host output folder.
#
# Resolved as early as possible -- before any prompts run -- so both the
# evidence bundle and its auto-rendered report always land together in one
# place: a folder named after this machine's hostname for a live run, or
# "SAMPLE" for a -SampleMode demo run (matching the existing -SAMPLE.html
# naming convention), created alongside this script. This keeps output from
# multiple machines from colliding / overwriting each other in one shared
# folder when this tool is run against many hosts in turn. An explicit
# -OutputPath always wins and is used exactly as given, with no folder
# auto-nesting applied.
# ---------------------------------------------------------------------------
$hostname = try { $env:COMPUTERNAME } catch { 'UNKNOWN-HOST' }
if ([string]::IsNullOrWhiteSpace($hostname)) { $hostname = 'UNKNOWN-HOST' }
# Same sanitization New-ISVReport.ps1 applies when naming the report file,
# kept in sync so the folder name and the report filename's host segment
# always match, and so an unusual COMPUTERNAME never produces an invalid
# Windows/NTFS folder name.
$safeHostname = ($hostname -replace '[<>:"/\\|?*]', '_')
$outputFolderName = if ($SampleMode) { 'SAMPLE' } else { $safeHostname }

if (-not $PSBoundParameters.ContainsKey('OutputPath')) {
    # Filename mirrors the report's own hostname/-SAMPLE naming convention
    # (see New-ISVReport.ps1) instead of a fixed generic 'evidence.json', so
    # a listing of a shared drop folder identifies each bundle by host at a
    # glance without having to open it.
    $OutputPath = Join-Path $PSScriptRoot (Join-Path $outputFolderName "evidence-$outputFolderName.json")
}
$outputFolder = Split-Path -Path $OutputPath -Parent
if ($outputFolder -and -not (Test-Path $outputFolder)) {
    New-Item -ItemType Directory -Path $outputFolder -Force | Out-Null
}

# ---------------------------------------------------------------------------
# Interactive prompting helper for site-specific identification fields.
#
# Design: these fields cannot be derived from the OS, so the script always
# needs a value for each of them. Rather than force the operator to memorize
# command-line switches, any field left unsupplied on the command line is
# prompted for interactively via Read-Host. Passing a switch still works
# exactly as before (useful for unattended/scripted runs) and skips the
# prompt for that specific field only -- interactive and switch-based input
# can be freely mixed.
#
# -SampleMode never prompts: it re-emits the historical SAMPLE placeholder
# text for any field not explicitly overridden, matching the previous
# demo/mockup behavior exactly.
#
# IMPORTANT (drive-count-dependent prompts): this function is called for the
# DCN field ONLY after hardware auto-detection has already run (see the Main
# section below), specifically so the number of DCN prompts shown can match
# the number of physical drives actually detected on this machine, instead
# of guessing a single value up front.
# ---------------------------------------------------------------------------
function Read-IsvField {
    param(
        [string]$CurrentValue,
        [string]$PromptText,
        [string]$SampleDefault
    )
    if (-not [string]::IsNullOrWhiteSpace($CurrentValue)) { return $CurrentValue }
    if ($SampleMode) { return $SampleDefault }
    try {
        $entered = Read-Host $PromptText
    } catch {
        # No interactive console available (e.g. run from a non-interactive
        # scheduler) -- degrade gracefully instead of crashing the run.
        Write-Warning "Could not prompt for '$PromptText' (no interactive console available); recording as not provided."
        $entered = ''
    }
    if ([string]::IsNullOrWhiteSpace($entered)) { return 'N/A -- not provided by operator' }
    return $entered
}

# ---------------------------------------------------------------------------
# Examiner Initials -- deliberately separate from Read-IsvField above: an
# unanswered prompt here must produce a truly EMPTY string (not the
# 'N/A -- not provided by operator' placeholder text), because a blank
# value is used to leave the per-item initials field blank for a wet
# signature/initials, matching the existing per-item HTML input behavior.
# -SampleMode never prompts and always returns empty, matching that this
# field simply did not exist before this fix (SAMPLE output stays blank).
# ---------------------------------------------------------------------------
function Read-IsvExaminerInitials {
    param([string]$CurrentValue)
    if (-not [string]::IsNullOrWhiteSpace($CurrentValue)) { return $CurrentValue }
    if ($SampleMode) { return '' }
    try {
        $entered = Read-Host 'Examiner Initials (optional -- pre-fills every item''s initials field, still individually editable; press Enter to leave all blank for wet signature)'
    } catch {
        Write-Warning "Could not prompt for Examiner Initials (no interactive console available); leaving blank."
        $entered = ''
    }
    return $entered
}

# ---------------------------------------------------------------------------
# Disk inventory -- runs BEFORE any DCN prompting so the drive count is known
# up front. Returns an array of ordered hashtables (one per physical drive,
# Index/Make/Model/CapacityGb/Serial populated, Dcn left $null for the Main
# section to fill in per-drive), or an empty array if detection fails (e.g.
# non-Windows host, CIM unavailable, insufficient permissions). -SampleMode
# returns 2 canned sample drives instead of querying CIM, so the multi-drive
# table renders realistically without needing a real multi-drive machine.
# ---------------------------------------------------------------------------
# ---------------------------------------------------------------------------
# Win32_DiskDrive.Manufacturer is well-documented to return the useless
# generic literal "(Standard disk drives)" for most drives (the property
# reflects the PnP device CLASS description, not the actual vendor) --
# see https://stackoverflow.com/questions/61290249/how-can-i-query-the-manufacturer-of-a-drive-in-the-windows-api,
# https://learn.microsoft.com/en-us/answers/questions/4317219/why-manufacturer-return-standard-disk-driver-in-wm,
# and https://forum.bigfix.com/t/hard-drive-information/33629. The vendor
# name is far more reliably embedded as a prefix of the Model string
# instead, so this helper best-effort-parses it from there. This is
# INFERENCE, not an authoritative vendor field -- callers should present it
# as such (the report explicitly labels this column as inferred from Model).
# ---------------------------------------------------------------------------
function Resolve-DiskMake {
    param([string]$Manufacturer, [string]$Model)
    $knownPrefixes = @(
        'Samsung', 'WDC', 'Western Digital', 'Seagate', 'ST', 'Crucial', 'CT',
        'SanDisk', 'Kingston', 'Toshiba', 'Hitachi', 'HGST', 'Intel',
        'SK hynix', 'SKhynix', 'Micron', 'ADATA', 'Corsair', 'PNY',
        'Transcend', 'Lexar', 'Fujitsu', 'LITEON', 'Liteon', 'KIOXIA'
    )
    if (-not [string]::IsNullOrWhiteSpace($Model)) {
        foreach ($prefix in $knownPrefixes) {
            if ($Model -match "^\s*$([regex]::Escape($prefix))") {
                return "$prefix (inferred from Model)"
            }
        }
    }
    if (-not [string]::IsNullOrWhiteSpace($Manufacturer) -and $Manufacturer -ne '(Standard disk drives)') {
        return $Manufacturer
    }
    return 'Unknown (see Model) -- Win32_DiskDrive.Manufacturer returned the generic "(Standard disk drives)" class description rather than a real vendor name, and no known vendor prefix was recognized in the Model string'
}

function Get-DiskInventory {
    if ($SampleMode) {
        return @(
            [ordered]@{ Index = 0; Make = 'SAMPLE placeholder -- not a real vendor'; Model = 'SAMPLE-MODEL-0'; CapacityGb = 512; Serial = 'SAMPLE-SERIAL-0'; Dcn = $null }
            [ordered]@{ Index = 1; Make = 'SAMPLE placeholder -- not a real vendor'; Model = 'SAMPLE-MODEL-1'; CapacityGb = 1024; Serial = 'SAMPLE-SERIAL-1'; Dcn = $null }
        )
    }
    try {
        $disks = @(Get-CimInstance -ClassName Win32_DiskDrive -ErrorAction Stop | Sort-Object Index)
    } catch {
        Write-Warning "Disk inventory auto-detection failed (expected on non-Windows hosts): $($_.Exception.Message)"
        return @()
    }
    $result = @()
    foreach ($d in $disks) {
        $result += [ordered]@{
            Index      = $d.Index
            Make       = Resolve-DiskMake -Manufacturer $d.Manufacturer -Model $d.Model
            Model      = $d.Model
            CapacityGb = if ($d.Size) { [math]::Round($d.Size / 1GB, 0) } else { $null }
            Serial     = $d.SerialNumber
            Dcn        = $null
        }
    }
    return $result
}

# ---------------------------------------------------------------------------
# System Identification collection (excludes per-drive fields -- those live
# in the separate `drives` array built by Get-DiskInventory / the Main
# section below, since a system can have more than one drive).
# ---------------------------------------------------------------------------
function Get-SystemIdentificationValues {
    param([int]$DriveCount)

    $manualMap = @{
        AreaLocation       = $AreaLocation
        Program            = $Program
        Inspector          = $Inspector
        AssetTag           = $AssetTag
        ScapScore          = $ScapScore
    }

    $auto = [ordered]@{}
    # -SampleMode must not touch the live host at all: skip the CIM queries
    # so SAMPLE output stays host-independent placeholder data.
    if (-not $SampleMode) {
    try {
        $cs  = Get-CimInstance -ClassName Win32_ComputerSystem -ErrorAction Stop
        $cpu = Get-CimInstance -ClassName Win32_Processor -ErrorAction Stop | Select-Object -First 1
        $mem = Get-CimInstance -ClassName Win32_PhysicalMemory -ErrorAction Stop

        $auto.MakeModel = "$($cs.Manufacturer) $($cs.Model)".Trim()
        $auto.CpuSerial = $cpu.ProcessorId
        $ramBytes       = ($mem | Measure-Object -Property Capacity -Sum).Sum
        $auto.RamGb     = if ($ramBytes) { [math]::Round($ramBytes / 1GB, 0) } else { $null }
    } catch {
        Write-Warning "System Identification auto-collection failed (expected on non-Windows hosts): $($_.Exception.Message)"
    }
    }
    $auto.MultipleHd = if ($DriveCount -gt 1) { 'Y' } elseif ($DriveCount -eq 1) { 'N' } else { 'N/A -- not collected on this host' }

    $result = [ordered]@{}
    foreach ($label in $SystemIdentificationFields.Keys) {
        $spec = $SystemIdentificationFields[$label]
        if ($spec -like 'auto:*') {
            $key = $spec.Substring(5)
            $result[$label] = if ($auto.Contains($key) -and $null -ne $auto[$key]) { [string]$auto[$key] } else { 'N/A -- not collected on this host' }
        } elseif ($spec -like 'manual:*') {
            $key = $spec.Substring(7)
            $result[$label] = $manualMap[$key]
        }
    }
    return $result
}

# ---------------------------------------------------------------------------
# Per-item execution
# ---------------------------------------------------------------------------
# Multi-line strings (command text, evidence) inherit the line endings of
# whatever file or OS produced them (CRLF on a Windows checkout, LF on a
# Linux one). The evidence digest is computed over these strings, so
# normalize to LF at item construction -- otherwise the same definitions
# produce a different digest depending on checkout line endings.
function Normalize-IsvText {
    param([AllowNull()][string]$Value)
    if ($null -eq $Value) { return $null }
    return ($Value -replace "`r`n", "`n" -replace "`r", "`n")
}

function Invoke-IsvItem {
    param($Section, $Item)

    $timestamp = (Get-Date).ToUniversalTime().ToString('yyyy-MM-dd HH:mm:ss') + ' UTC'

    if ($SampleMode) {
        return [ordered]@{
            section       = $Section.Title
            item_id       = $Item.Id
            requirement   = (Normalize-IsvText $Item.Req)
            result        = 'MANUAL'
            timestamp_utc = $null
            method        = (Normalize-IsvText $Item.Method)
            command       = (Normalize-IsvText $Item.Command)
            evidence      = 'SAMPLE placeholder -- run without -SampleMode on the target Windows system to collect live evidence.'
        }
    }

    $resultValue   = 'MANUAL'
    $evidenceText  = ''
    try {
        $scriptBlock  = [scriptblock]::Create($Item.Command)
        # '2>&1' merges the error stream into the output stream for this
        # invocation. This matters for native executables (reg.exe,
        # icacls.exe): on a non-existent key/path they write their message
        # to STDERR and exit non-zero WITHOUT throwing a catchable
        # PowerShell exception, so without this redirect that text prints
        # directly to the console (bypassing the try/catch entirely) and
        # is lost from the evidence record. With the redirect it becomes
        # part of $rawObjects/$evidenceText instead -- captured as evidence
        # exactly like any other command output, and nothing leaks to the
        # console. PowerShell cmdlets under $ErrorActionPreference = 'Stop'
        # are unaffected: their errors still throw and are still caught
        # below.
        $rawObjects   = & $scriptBlock 2>&1
        $evidenceText = ($rawObjects | Out-String).TrimEnd()
        if ([string]::IsNullOrWhiteSpace($evidenceText)) {
            $evidenceText = '(no output returned)'
        }
        if ($Item.ContainsKey('Evaluate') -and $Item.Evaluate) {
            $resultValue = & $Item.Evaluate $rawObjects $evidenceText
        }
    } catch {
        $resultValue  = 'N/A'
        $evidenceText = "Automated check unavailable -- $($_.Exception.Message)"
    }

    [ordered]@{
        section       = $Section.Title
        item_id       = $Item.Id
        requirement   = (Normalize-IsvText $Item.Req)
        result        = $resultValue
        timestamp_utc = $timestamp
        method        = (Normalize-IsvText $Item.Method)
        command       = (Normalize-IsvText $Item.Command)
        evidence      = (Normalize-IsvText $evidenceText)
    }
}

# ---------------------------------------------------------------------------
# Main -- ordered so ALL automated collection (hardware inventory incl. every
# physical drive, plus the 41 checklist items) runs FIRST, with zero prompts
# in this phase, and every manual/site-specific field -- including DCN, now
# asked ONCE PER DETECTED DRIVE -- is only requested AFTER the run completes.
# This is deliberate: it means the drive count used to decide how many DCN
# prompts to show is always the real, just-detected count, never a guess
# made before anything has run.
# ---------------------------------------------------------------------------
Write-Host "Initial System Validation collection starting ($ToolName $ToolVersion)..." -ForegroundColor Cyan
if ($SampleMode) { Write-Host 'Running in -SampleMode: no live checks will be executed.' -ForegroundColor Yellow }

Write-Host 'Detecting hardware inventory (including all physical drives)...' -ForegroundColor Cyan
# Force re-wrapping in an array: a bare `return @()`/`return $emptyArray` from
# a PowerShell function unrolls to $null at the call site (a well-known
# pipeline-output gotcha), which would otherwise make $disks.Count throw
# under Set-StrictMode when zero drives are detected.
$disks = @(Get-DiskInventory)
Write-Host "Detected $($disks.Count) physical drive(s)." -ForegroundColor Cyan

Write-Host "Running all $((@($Sections | ForEach-Object { $_.Items.Count } | Measure-Object -Sum).Sum)) checklist items..." -ForegroundColor Cyan
$items = New-Object System.Collections.Generic.List[object]
foreach ($section in $Sections) {
    foreach ($item in $section.Items) {
        Write-Verbose "Running item $($item.Id): $($item.Req)"
        $items.Add((Invoke-IsvItem -Section $section -Item $item))
    }
}
Write-Host 'Automated collection complete.' -ForegroundColor Green

# ---------------------------------------------------------------------------
# Manual / site-specific fields -- prompted here, AFTER every automated step
# above has already run, so (a) the operator never has to wait through 41
# checks before typing anything is avoided by *not* blocking on prompts
# up front, and (b) the DCN prompt sequence below is built from the ACTUAL
# detected drive count, never a guess.
# ---------------------------------------------------------------------------
if (-not $SampleMode) {
    Write-Host ''
    Write-Host 'System Identification -- enter the following site-specific details.' -ForegroundColor Cyan
    Write-Host '(Press Enter to leave a field as "N/A -- not provided by operator".)' -ForegroundColor DarkGray
}
$Inspector         = Read-IsvField -CurrentValue $Inspector         -PromptText 'CSU Inspector name'                                -SampleDefault 'SAMPLE DATA -- not a real examiner'
$AreaLocation      = Read-IsvField -CurrentValue $AreaLocation      -PromptText 'Area / Location'                                    -SampleDefault 'SAMPLE placeholder -- site-specific, not OS-derivable'
$Program           = Read-IsvField -CurrentValue $Program           -PromptText 'Program name'                                       -SampleDefault 'SAMPLE placeholder -- site-specific, not OS-derivable'
$AssetTag          = Read-IsvField -CurrentValue $AssetTag          -PromptText 'Asset Tag Number (TAG#)'                           -SampleDefault 'SAMPLE placeholder -- site-specific, not OS-derivable'
$ScapScore         = Read-IsvField -CurrentValue $ScapScore         -PromptText 'SCAP score (from separate SCAP scan tool, or N/A)' -SampleDefault 'SAMPLE placeholder -- populate from SCAP scan tool output'
$ExaminerInitials  = Read-IsvExaminerInitials -CurrentValue $ExaminerInitials

# DCN is a per-drive control number (confirmed by the operator): prompt once
# for EACH detected drive, pre-filled positionally from -Dcn if supplied.
# If no drives were detected at all (non-Windows host, CIM unavailable), fall
# back to exactly one generic DCN prompt so the value is still captured.
$detectedDriveCount = $disks.Count
if ($disks.Count -gt 0) {
    for ($i = 0; $i -lt $disks.Count; $i++) {
        $preset = if ($Dcn -and $i -lt $Dcn.Count) { $Dcn[$i] } else { $null }
        $label  = "DCN for Hard Drive #$($disks[$i].Index) ($($disks[$i].Model), SN $($disks[$i].Serial))"
        $disks[$i].Dcn = Read-IsvField -CurrentValue $preset -PromptText $label -SampleDefault "SAMPLE placeholder -- DCN for drive $($disks[$i].Index)"
        # Explicit confirmation echo -- makes it immediately obvious in the
        # console transcript that the prompt above actually ran and what
        # value was captured for this drive, instead of silently moving on
        # (useful for diagnosing a prompt that appears not to have worked).
        if (-not $SampleMode) { Write-Host "  -> Recorded DCN for drive $($disks[$i].Index): $($disks[$i].Dcn)" -ForegroundColor DarkGray }
    }
} else {
    $preset = if ($Dcn -and $Dcn.Count -gt 0) { $Dcn[0] } else { $null }
    $genericDcn = Read-IsvField -CurrentValue $preset -PromptText 'DCN (drive auto-detection unavailable on this host)' -SampleDefault 'SAMPLE placeholder -- DCN, drive detection unavailable'
    $disks = @([ordered]@{ Index = 'N/A'; Make = 'N/A -- not collected on this host'; Model = 'N/A -- not collected on this host'; CapacityGb = $null; Serial = 'N/A -- not collected on this host'; Dcn = $genericDcn })
    if (-not $SampleMode) { Write-Host "  -> Recorded DCN: $genericDcn" -ForegroundColor DarkGray }
}
if (-not $SampleMode) { Write-Host '' }

$sysId = Get-SystemIdentificationValues -DriveCount $detectedDriveCount

# $hostname was already resolved up front (see "Per-host output folder"
# above) so the folder name and this recorded value are guaranteed identical.

$meta = [ordered]@{
    report_title     = $ReportTitle
    report_id        = "ISV-$hostname-$((Get-Date).ToUniversalTime().ToString('yyyyMMddHHmmss'))"
    generated_at_utc = (Get-Date).ToUniversalTime().ToString('yyyy-MM-dd HH:mm') + ' UTC'
    tool_name        = $ToolName
    tool_version     = $ToolVersion
    examiner         = $Inspector
    hostname         = $hostname
    # Recorded explicitly so New-ISVReport.ps1 never has to guess whether this
    # bundle is real or placeholder data -- this is what lets the renderer
    # name the output file correctly (a live-host report must never be named
    # "...-SAMPLE.html", which previously happened unconditionally regardless
    # of the data's actual source and was mistaken for a tool malfunction).
    is_sample_mode   = [bool]$SampleMode
    examiner_initials = $ExaminerInitials
    # Binds this bundle to the exact checklist/BIOS content it was collected
    # under. Lives in meta, so it does NOT affect the items-only digest.
    definitions_sha256 = (Get-FileHash -Path (Join-Path $PSScriptRoot 'IsvDefinitions.ps1') -Algorithm SHA256).Hash
    system_identification = $sysId
    drives           = $disks
}

$itemsArray = $items.ToArray()
# Digest matches the original Python collector's algorithm exactly: it is
# computed over the items list ONLY (json.dumps(items, sort_keys=True,
# separators=(",", ":"))), not the meta block -- verified against the
# existing sample evidence.json's stored digest. Because `drives` and the
# trimmed `system_identification` live under meta, restructuring them here
# never touches this digest.
$canonicalJson = ConvertTo-CanonicalJson -InputObject $itemsArray
$digest = Get-Sha256Hex -Text $canonicalJson

$bundle = [ordered]@{
    meta          = $meta
    sha256_digest = $digest
    items         = $itemsArray
}

$json = $bundle | ConvertTo-Json -Depth 10
Set-Content -Path $OutputPath -Value $json -Encoding UTF8

Write-Host "Collection complete. $($itemsArray.Count) items recorded across $($disks.Count) drive(s)." -ForegroundColor Green
Write-Host "Evidence bundle written to: $OutputPath" -ForegroundColor Green
Write-Host "SHA-256 digest: $digest" -ForegroundColor Green

# ---------------------------------------------------------------------------
# Auto-chain the renderer -- by default this script produces the finished
# host-specific HTML report in the SAME run, so there is no second command
# to forget. (The Dell/HP BIOS reference guides are a separate, standalone
# deliverable -- see New-BiosReferenceGuides.ps1 -- since they are generic
# vendor documentation that does not depend on this host's evidence.)
# Pass -SkipReport to opt out.
# ---------------------------------------------------------------------------
if (-not $SkipReport) {
    $reportScript = Join-Path $PSScriptRoot 'New-ISVReport.ps1'
    $outputDir = Split-Path -Path $OutputPath -Parent
    if ([string]::IsNullOrWhiteSpace($outputDir)) { $outputDir = $PSScriptRoot }
    Write-Host ''
    Write-Host "Rendering HTML report via $reportScript ..." -ForegroundColor Cyan
    try {
        & $reportScript -EvidencePath $OutputPath -OutputDir $outputDir
    } catch {
        Write-Warning "Automatic report rendering failed: $($_.Exception.Message)"
        Write-Warning "evidence.json was still written successfully. Render it manually with: .\New-ISVReport.ps1 -EvidencePath `"$OutputPath`" -OutputDir `"$outputDir`""
    }
} else {
    Write-Host ''
    Write-Host '-SkipReport was set: no HTML report was generated. Render it later with:' -ForegroundColor Yellow
    Write-Host "  .\New-ISVReport.ps1 -EvidencePath `"$OutputPath`" -OutputDir `"<folder>`"" -ForegroundColor Yellow
}
