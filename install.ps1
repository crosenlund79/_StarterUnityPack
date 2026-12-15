<#
.SYNOPSIS
  Install or upgrade the FrogBox Unity Starter Pack in a Unity repository. Safe to run repeatedly.
.DESCRIPTION
  File classes:
    managed  pack/core/** and modules/<name>/files/**  - pack-owned; updated when unmodified locally,
             otherwise reported as a CONFLICT (local file kept, new version saved under .frogbox/conflicts/).
    seed     pack/seed/**  - project-owned starting docs; created only when missing, never overwritten.
    merge    .gitignore block, CLAUDE.md import block, .claude/settings.json permissions - merged in place.
  Status reporting (GameDevTracker): -TrackerName "<public alias>" installs it at the release pinned in
  .frogbox/integrations/gamedevtracker.json (via .frogbox/scripts/tracker.ps1). Where it is already installed,
  an upgrade moves it to the pinned release when that differs. Needs network only for that step.
  Never requires Unity, never builds, never touches ProjectSettings, Packages or the render pipeline.
  Exit codes: 0 = ok, 1 = error, 2 = completed with conflicts.
.EXAMPLE
  .\install.ps1 -Target C:\Dev\MyGame -DryRun
  .\install.ps1 -Target C:\Dev\MyGame
  .\install.ps1 -Target C:\Dev\MyGame -Module perf-overlay,audio-volume
  .\install.ps1 -ListModules
  .\install.ps1 -Target C:\Dev\MyGame -TrackerName "My Game"
#>
[CmdletBinding()]
param(
    [string]$Target = (Get-Location).Path,
    [string[]]$Module = @(),
    [string[]]$RemoveModule = @(),
    [switch]$DryRun,
    [switch]$Force,
    [switch]$ListModules,
    [switch]$AllowNonUnity,
    [switch]$RequireExisting,
    [string]$TrackerName,     # public alias for status reporting (GameDevTracker); installs it
    [string]$TrackerSource    # alternative GameDevTracker source (mirror or local clone, for testing)
)

Set-StrictMode -Version 2.0
$ErrorActionPreference = 'Stop'
# Windows PowerShell 5.1: prevent ConvertTo-Json from serializing some arrays as {"value":[...],"Count":n}.
if ($PSVersionTable.PSVersion.Major -lt 6) { Remove-TypeData -TypeName System.Array -ErrorAction SilentlyContinue }

$PackRoot = $PSScriptRoot
$PackVersion = (Get-Content -LiteralPath (Join-Path $PackRoot 'VERSION') -TotalCount 1).Trim()
$DefaultSource = 'https://github.com/crosenlund79/_StarterUnityPack'
$StateRel = '.frogbox/install.json'
$Utf8NoBom = New-Object System.Text.UTF8Encoding $false

# ---------------------------------------------------------------- helpers
function Split-Names([string[]]$Values) {
    # Accept "-Module a,b" from both PowerShell and "pwsh -File" (where it arrives as one string).
    return @($Values | ForEach-Object { $_ -split ',' } | ForEach-Object { $_.Trim().ToLowerInvariant() } | Where-Object { $_ })
}

function Get-TextHash([string]$Text) {
    $norm = $Text.Replace("`r`n", "`n")
    $sha = [System.Security.Cryptography.SHA256]::Create()
    try { $bytes = $sha.ComputeHash([System.Text.Encoding]::UTF8.GetBytes($norm)) } finally { $sha.Dispose() }
    return ([BitConverter]::ToString($bytes) -replace '-', '').ToLowerInvariant()
}

function Get-FileHashNorm([string]$Path) { return Get-TextHash ([IO.File]::ReadAllText($Path)) }

function Get-RelativeFiles([string]$Base) {
    if (-not (Test-Path -LiteralPath $Base)) { return @() }
    $full = (Resolve-Path -LiteralPath $Base).ProviderPath.TrimEnd('\', '/')
    return @(Get-ChildItem -LiteralPath $full -Recurse -File -Force |
        Where-Object { $_.Name -ne '.DS_Store' -and $_.Extension -ne '.meta' } |
        ForEach-Object { $_.FullName.Substring($full.Length).TrimStart('\', '/') -replace '\\', '/' } | Sort-Object)
}

function Get-TargetPath([string]$Rel) { return (Join-Path $TargetRoot ($Rel -replace '/', [IO.Path]::DirectorySeparatorChar)) }

function Ensure-Dir([string]$Path) {
    $dir = Split-Path -Parent $Path
    if ($dir -and -not (Test-Path -LiteralPath $dir)) { New-Item -ItemType Directory -Path $dir -Force | Out-Null }
}

function Copy-PackFile([string]$Src, [string]$Dest) {
    if ($DryRun) { return }
    Ensure-Dir $Dest
    Copy-Item -LiteralPath $Src -Destination $Dest -Force
}

function Write-Text([string]$Path, [string]$Text) {
    if ($DryRun) { return }
    Ensure-Dir $Path
    [IO.File]::WriteAllText($Path, $Text, $Utf8NoBom)
}

function Backup-File([string]$Rel) {
    if ($DryRun) { return }
    $dest = Join-Path (Join-Path $TargetRoot ".frogbox/backup/$RunStamp") $Rel
    Ensure-Dir $dest
    Copy-Item -LiteralPath (Get-TargetPath $Rel) -Destination $dest -Force
}

function Remove-TargetFile([string]$Rel) {
    if ($DryRun) { return }
    $p = Get-TargetPath $Rel
    Remove-Item -LiteralPath $p -Force
    if ($Rel -like 'Assets/*' -and (Test-Path -LiteralPath "$p.meta")) { Remove-Item -LiteralPath "$p.meta" -Force }
    # Remove now-empty folders (and their Unity .meta) up to, but not including, the project root.
    $dir = Split-Path -Parent $p
    while ($dir -and ($dir.Length -gt $TargetRoot.Length) -and (Test-Path -LiteralPath $dir) -and
        -not (Get-ChildItem -LiteralPath $dir -Force | Where-Object { $_.Name -ne '.DS_Store' })) {
        Remove-Item -LiteralPath $dir -Recurse -Force
        if (Test-Path -LiteralPath "$dir.meta") { Remove-Item -LiteralPath "$dir.meta" -Force }
        $dir = Split-Path -Parent $dir
    }
}

$Results = New-Object System.Collections.ArrayList
function Add-Result([string]$Action, [string]$Path, [string]$Detail = '') {
    [void]$Results.Add([pscustomobject]@{ Action = $Action; Path = $Path; Detail = $Detail })
}

function Get-ModuleInfo([string]$Name) {
    $file = Join-Path $PackRoot "modules/$Name/module.json"
    if (-not (Test-Path -LiteralPath $file)) { return $null }
    return (Get-Content -LiteralPath $file -Raw | ConvertFrom-Json)
}

function Get-AvailableModules {
    $dir = Join-Path $PackRoot 'modules'
    if (-not (Test-Path -LiteralPath $dir)) { return @() }
    return @(Get-ChildItem -LiteralPath $dir -Directory | Where-Object { Test-Path -LiteralPath (Join-Path $_.FullName 'module.json') } |
        ForEach-Object { $_.Name } | Sort-Object)
}

# ---------------------------------------------------------------- managed block merge (text files)
function Set-ManagedBlock([string]$Rel, [string]$Body, [string]$BeginLine, [string]$EndLine, [string]$MarkerRegex, [switch]$Prepend) {
    $path = Get-TargetPath $Rel
    $newBodyHash = Get-TextHash ($Body.TrimEnd() + "`n")
    $recorded = $null
    if ($OldBlocks.ContainsKey($Rel)) { $recorded = $OldBlocks[$Rel] }
    $nl = "`n"
    if (-not (Test-Path -LiteralPath $path)) {
        Write-Text $path ($BeginLine + $nl + $Body.TrimEnd() + $nl + $EndLine + $nl)
        $NewBlocks[$Rel] = $newBodyHash
        Add-Result 'added' $Rel 'created with FrogBox block'
        return
    }
    $text = [IO.File]::ReadAllText($path)
    if ($text.Contains("`r`n")) { $nl = "`r`n" }
    $lines = $text -split '\r?\n'
    $begin = -1; $end = -1
    for ($i = 0; $i -lt $lines.Count; $i++) {
        if ($begin -lt 0 -and $lines[$i] -match ('^\s*' + $MarkerRegex + '\s*>>> FrogBox')) { $begin = $i; continue }
        if ($begin -ge 0 -and $lines[$i] -match ('^\s*' + $MarkerRegex + '\s*<<< FrogBox')) { $end = $i; break }
    }
    $blockText = ($BeginLine + $nl + (($Body.TrimEnd() -split '\r?\n') -join $nl) + $nl + $EndLine)
    if ($begin -ge 0 -and $end -gt $begin) {
        $current = ''
        if ($end - $begin -gt 1) { $current = ($lines[($begin + 1)..($end - 1)] -join "`n") }
        $currentHash = Get-TextHash ($current.TrimEnd() + "`n")
        if ($currentHash -eq $newBodyHash) { $NewBlocks[$Rel] = $newBodyHash; Add-Result 'unchanged' $Rel; return }
        if ($recorded -and $currentHash -ne $recorded -and -not $Force) {
            $NewBlocks[$Rel] = $recorded
            Add-Result 'CONFLICT' $Rel 'FrogBox block edited locally; kept. Move edits outside the markers, then re-run with -Force'
            return
        }
        $before = if ($begin -gt 0) { ($lines[0..($begin - 1)] -join $nl) + $nl } else { '' }
        $after = if ($end -lt $lines.Count - 1) { $nl + ($lines[($end + 1)..($lines.Count - 1)] -join $nl) } else { '' }
        if ($recorded -and $currentHash -ne $recorded) { Backup-File $Rel }
        Write-Text $path ($before + $blockText + $after)
        $NewBlocks[$Rel] = $newBodyHash
        Add-Result 'merged' $Rel 'FrogBox block updated'
        return
    }
    if ($Prepend) { $merged = $blockText + $nl + $nl + $text }
    else {
        $sep = if ($text.Length -eq 0 -or $text.EndsWith("`n")) { '' } else { $nl }
        $merged = $text + $sep + $nl + $blockText + $nl
    }
    Write-Text $path $merged
    $NewBlocks[$Rel] = $newBodyHash
    Add-Result 'merged' $Rel ($(if ($Prepend) { 'FrogBox block inserted at top; existing content kept' } else { 'FrogBox block appended; existing content kept' }))
}

# ---------------------------------------------------------------- JSON permissions merge
function Merge-ClaudeSettings {
    $rel = '.claude/settings.json'
    $src = Join-Path $PackRoot 'pack/merge/claude-settings.json'
    $path = Get-TargetPath $rel
    if (-not (Test-Path -LiteralPath $path)) { Copy-PackFile $src $path; Add-Result 'added' $rel; return }
    try { $cur = Get-Content -LiteralPath $path -Raw | ConvertFrom-Json }
    catch { Add-Result 'CONFLICT' $rel 'not valid JSON; left untouched (merge pack/merge/claude-settings.json by hand)'; return }
    if ($null -eq $cur) { $cur = New-Object psobject }
    $pack = Get-Content -LiteralPath $src -Raw | ConvertFrom-Json
    $changed = $false
    if (-not $cur.PSObject.Properties['permissions']) { $cur | Add-Member -NotePropertyName permissions -NotePropertyValue (New-Object psobject); $changed = $true }
    foreach ($kind in @('allow', 'deny')) {
        if (-not $pack.permissions.PSObject.Properties[$kind]) { continue }
        $existing = @()
        if ($cur.permissions.PSObject.Properties[$kind]) { $existing = @($cur.permissions.$kind) }
        $merged = New-Object System.Collections.ArrayList
        foreach ($e in $existing) { [void]$merged.Add($e) }
        foreach ($rule in @($pack.permissions.$kind)) { if ($merged -notcontains $rule) { [void]$merged.Add($rule); $changed = $true } }
        if ($cur.permissions.PSObject.Properties[$kind]) { $cur.permissions.$kind = @($merged.ToArray()) }
        else { $cur.permissions | Add-Member -NotePropertyName $kind -NotePropertyValue @($merged.ToArray()) }
    }
    if (-not $changed) { Add-Result 'unchanged' $rel; return }
    Write-Text $path (($cur | ConvertTo-Json -Depth 20) + "`n")
    Add-Result 'merged' $rel 'missing FrogBox permission rules added; existing settings kept'
}

# ---------------------------------------------------------------- start
if ($ListModules) {
    $installed = @()
    $st = Join-Path $Target $StateRel
    if (Test-Path -LiteralPath $st) { $installed = @((Get-Content -LiteralPath $st -Raw | ConvertFrom-Json).modules) }
    Write-Host "FrogBox Unity Pack $PackVersion - optional modules (none are installed automatically):"
    foreach ($m in Get-AvailableModules) {
        $mi = Get-ModuleInfo $m
        $flag = if ($installed -contains $m) { '[installed]' } else { '' }
        Write-Host ("  {0,-18} {1} {2}" -f $m, $mi.description, $flag)
    }
    exit 0
}

if (-not (Test-Path -LiteralPath $Target)) { Write-Host "ERROR: target '$Target' does not exist."; exit 1 }
$TargetRoot = (Resolve-Path -LiteralPath $Target).ProviderPath.TrimEnd('\', '/')
if ($TargetRoot -eq (Resolve-Path -LiteralPath $PackRoot).ProviderPath.TrimEnd('\', '/')) {
    Write-Host 'ERROR: target is the pack repository itself. Pass -Target <your Unity repository>.'; exit 1
}
$RunStamp = (Get-Date).ToString('yyyyMMdd-HHmmss')

$isUnity = (Test-Path -LiteralPath (Join-Path $TargetRoot 'ProjectSettings/ProjectVersion.txt')) -and (Test-Path -LiteralPath (Join-Path $TargetRoot 'Assets'))
if (-not $isUnity -and -not $AllowNonUnity) {
    $found = Get-ChildItem -LiteralPath $TargetRoot -Directory -ErrorAction SilentlyContinue | ForEach-Object {
        Get-ChildItem -LiteralPath $_.FullName -Directory -ErrorAction SilentlyContinue | Where-Object { $_.Name -eq 'ProjectSettings' }
    } | Where-Object { Test-Path -LiteralPath (Join-Path $_.FullName 'ProjectVersion.txt') } | Select-Object -First 1
    Write-Host "ERROR: $TargetRoot is not a Unity project root (needs Assets/ and ProjectSettings/ProjectVersion.txt)."
    if ($found) { Write-Host "       A Unity project exists at $(Split-Path -Parent $found.FullName) - use that as -Target." }
    else { Write-Host '       Create the project with Unity Hub first, or pass -AllowNonUnity to install anyway.' }
    exit 1
}

# Previous state
$statePath = Get-TargetPath $StateRel
$OldFiles = @{}; $OldBlocks = @{}; $OldModules = @(); $OldVersion = $null
if (Test-Path -LiteralPath $statePath) {
    try {
        $old = Get-Content -LiteralPath $statePath -Raw | ConvertFrom-Json
        $OldVersion = [string]$old.packVersion
        $OldModules = @($old.modules | Where-Object { $_ })
        foreach ($f in @($old.files)) { if ($f) { $OldFiles[[string]$f.path] = $f } }
        foreach ($b in @($old.blocks)) { if ($b) { $OldBlocks[[string]$b.file] = [string]$b.hash } }
    } catch { Write-Host "ERROR: $StateRel is unreadable ($($_.Exception.Message)). Fix or delete it, then re-run."; exit 1 }
} elseif ($RequireExisting) {
    Write-Host "ERROR: FrogBox pack is not installed in $TargetRoot (no $StateRel). Use install.ps1 for a first install."; exit 1
}
if ($OldVersion) {
    try { $downgrade = ([version]$OldVersion -gt [version]$PackVersion) } catch { $downgrade = $false }
    if ($downgrade -and -not $Force) { Write-Host "ERROR: installed pack $OldVersion is newer than this pack $PackVersion. Use -Force to downgrade."; exit 1 }
}

# Modules to end up with
$available = Get-AvailableModules
$add = Split-Names $Module
$remove = Split-Names $RemoveModule
foreach ($m in ($add + $remove)) {
    if ($available -notcontains $m) { Write-Host "ERROR: unknown module '$m'. Available: $($available -join ', ')"; exit 1 }
}
$Modules = @(($OldModules + $add) | Where-Object { $remove -notcontains $_ } | Select-Object -Unique | Sort-Object)

# Desired managed files: rel -> @{ Src; Owner }
$desired = [ordered]@{}
foreach ($rel in Get-RelativeFiles (Join-Path $PackRoot 'pack/core')) { $desired[$rel] = @{ Src = Join-Path $PackRoot "pack/core/$rel"; Owner = 'core' } }
foreach ($m in $Modules) {
    foreach ($rel in Get-RelativeFiles (Join-Path $PackRoot "modules/$m/files")) {
        if ($desired.Contains($rel)) { Write-Host "ERROR: module '$m' file $rel collides with $($desired[$rel].Owner)."; exit 1 }
        $desired[$rel] = @{ Src = Join-Path $PackRoot "modules/$m/files/$rel"; Owner = "module:$m" }
    }
}

$NewFiles = New-Object System.Collections.ArrayList
$NewBlocks = @{}

# ---------------------------------------------------------------- managed files
foreach ($rel in $desired.Keys) {
    $src = $desired[$rel].Src; $owner = $desired[$rel].Owner
    $dest = Get-TargetPath $rel
    $newHash = Get-FileHashNorm $src
    $recorded = $null
    if ($OldFiles.ContainsKey($rel)) { $recorded = [string]$OldFiles[$rel].hash }
    $conflictCopy = Join-Path (Join-Path $TargetRoot '.frogbox/conflicts') $rel
    $recordHash = $newHash

    if (-not (Test-Path -LiteralPath $dest)) {
        Copy-PackFile $src $dest
        Add-Result 'added' $rel $(if ($recorded) { 'restored (was missing)' } else { '' })
    } else {
        $curHash = Get-FileHashNorm $dest
        if ($curHash -eq $newHash) {
            Add-Result 'unchanged' $rel
        } elseif ($recorded -and $curHash -eq $recorded) {
            Copy-PackFile $src $dest
            Add-Result 'updated' $rel
        } elseif ($Force) {
            Backup-File $rel
            Copy-PackFile $src $dest
            Add-Result 'updated' $rel "local version backed up to .frogbox/backup/$RunStamp/ (-Force)"
        } else {
            Copy-PackFile $src $conflictCopy
            $why = if ($recorded) { 'modified locally' } else { 'existing file differs from pack' }
            Add-Result 'CONFLICT' $rel "$why; kept yours, pack version at .frogbox/conflicts/$rel"
            $recordHash = $(if ($recorded) { $recorded } else { $null })
            if (-not $recordHash) { continue }   # never adopt a foreign file as pack-owned
        }
    }
    if ($Results[$Results.Count - 1].Action -ne 'CONFLICT' -and (Test-Path -LiteralPath $conflictCopy) -and -not $DryRun) {
        Remove-Item -LiteralPath $conflictCopy -Force
    }
    [void]$NewFiles.Add([ordered]@{ path = $rel; hash = $recordHash; owner = $owner })
}

# Files the pack previously installed but no longer ships (removed module or file dropped from pack)
foreach ($rel in @($OldFiles.Keys | Sort-Object)) {
    if ($desired.Contains($rel)) { continue }
    $dest = Get-TargetPath $rel
    if (-not (Test-Path -LiteralPath $dest)) { continue }
    $curHash = Get-FileHashNorm $dest
    if ($curHash -eq [string]$OldFiles[$rel].hash) {
        Remove-TargetFile $rel; Add-Result 'removed' $rel
    } elseif ($Force) {
        Backup-File $rel; Remove-TargetFile $rel; Add-Result 'removed' $rel "local version backed up to .frogbox/backup/$RunStamp/ (-Force)"
    } else {
        Add-Result 'CONFLICT' $rel 'no longer part of the pack but modified locally; kept (no longer tracked)'
    }
}

# ---------------------------------------------------------------- seed files (project-owned)
foreach ($rel in Get-RelativeFiles (Join-Path $PackRoot 'pack/seed')) {
    $dest = Get-TargetPath $rel
    if ($rel -eq 'CLAUDE.md' -and -not (Test-Path -LiteralPath $dest) -and (Test-Path -LiteralPath (Get-TargetPath '.claude/CLAUDE.md'))) {
        Add-Result 'kept' '.claude/CLAUDE.md' 'project instructions found there; root CLAUDE.md not created'
        continue
    }
    if (Test-Path -LiteralPath $dest) { Add-Result 'kept' $rel 'project-owned, not overwritten' }
    else { Copy-PackFile (Join-Path $PackRoot "pack/seed/$rel") $dest; Add-Result 'added' $rel 'starter copy (project-owned from now on)' }
}

# ---------------------------------------------------------------- merges
$gitignoreBody = [IO.File]::ReadAllText((Join-Path $PackRoot 'pack/merge/gitignore.block'))
Set-ManagedBlock '.gitignore' $gitignoreBody '# >>> FrogBox Unity Pack (managed block; edits inside are replaced on upgrade) >>>' '# <<< FrogBox Unity Pack <<<' '#'

$claudeRel = 'CLAUDE.md'
$importLine = '@.frogbox/CLAUDE.shared.md'
if (-not (Test-Path -LiteralPath (Get-TargetPath 'CLAUDE.md')) -and (Test-Path -LiteralPath (Get-TargetPath '.claude/CLAUDE.md'))) {
    $claudeRel = '.claude/CLAUDE.md'; $importLine = '@../.frogbox/CLAUDE.shared.md'
}
if ($DryRun -and -not (Test-Path -LiteralPath (Get-TargetPath $claudeRel))) {
    Add-Result 'merged' $claudeRel 'shared-guidelines import block (in new starter copy)'
} else {
    Set-ManagedBlock $claudeRel $importLine '<!-- >>> FrogBox shared guidelines (managed; keep project rules outside this block) >>> -->' '<!-- <<< FrogBox shared guidelines <<< -->' '<!--' -Prepend
}
Merge-ClaudeSettings

# ---------------------------------------------------------------- state
$sourceCommit = $null
try { $sourceCommit = (& git -C $PackRoot rev-parse --short HEAD 2>$null); if ($LASTEXITCODE -ne 0) { $sourceCommit = $null } } catch { }
$state = [ordered]@{
    pack          = 'FrogBox Unity Starter Pack'
    packVersion   = $PackVersion
    source        = $DefaultSource
    sourceCommit  = $(if ($sourceCommit) { [string]$sourceCommit } else { $null })
    updatedUtc    = (Get-Date).ToUniversalTime().ToString('yyyy-MM-ddTHH:mm:ssZ')
    modules       = @($Modules)
    files         = @($NewFiles.ToArray())
    blocks        = @($NewBlocks.Keys | Sort-Object | ForEach-Object { [ordered]@{ file = $_; hash = $NewBlocks[$_] } })
}
$stateJson = ($state | ConvertTo-Json -Depth 6) + "`n"
$stateChanged = $true
if (Test-Path -LiteralPath $statePath) {
    # Ignore the timestamp when deciding whether anything changed (keeps repeat runs diff-free).
    $strip = { param($s) ($s -replace '"updatedUtc":\s*"[^"]*"', '') -replace '\s', '' }
    $stateChanged = ((& $strip ([IO.File]::ReadAllText($statePath))) -ne (& $strip $stateJson))
}
if ($stateChanged) { Write-Text $statePath $stateJson }

# ---------------------------------------------------------------- report
$mode = if ($DryRun) { ' (DRY RUN - nothing written)' } else { '' }
$from = if ($OldVersion) { "upgrade $OldVersion -> $PackVersion" } else { "install $PackVersion" }
Write-Host "FrogBox Unity Pack: $from in $TargetRoot$mode"
$unchanged = @($Results | Where-Object { $_.Action -eq 'unchanged' }).Count
foreach ($r in ($Results | Where-Object { $_.Action -ne 'unchanged' })) {
    $line = "  {0,-9} {1}" -f $r.Action, $r.Path
    if ($r.Detail) { $line += "  - $($r.Detail)" }
    Write-Host $line
}
Write-Host "  unchanged $unchanged item(s)"
Write-Host "  modules   $(if ($Modules.Count) { $Modules -join ', ' } else { '(none)' })"

$common = Join-Path $PackRoot 'pack/core/.frogbox/scripts/FrogBox.Common.ps1'
if ($isUnity -and (Test-Path -LiteralPath $common)) {
    . $common
    $pi = Get-UnityProjectInfo $TargetRoot
    Write-Host "  project   Unity $($pi.UnityVersion), render pipeline $($pi.RenderPipeline), input $($pi.InputHandling) (detected; not changed)"
}
foreach ($m in $add) { $mi = Get-ModuleInfo $m; if ($mi.PSObject.Properties['notes'] -and $mi.notes) { Write-Host "  note      [$m] $($mi.notes)" } }

# ---------------------------------------------------------------- status reporting (GameDevTracker)
$trackerCode = 0
$gdtInstalled = Test-Path -LiteralPath (Get-TargetPath '.claude/gdt/config.json')
$pinFile = Join-Path $PackRoot 'pack/core/.frogbox/integrations/gamedevtracker.json'
if ($TrackerName -or $gdtInstalled) {
    $pinRef = [string]((Get-Content -LiteralPath $pinFile -Raw | ConvertFrom-Json).ref)
    $haveVersion = $null
    $gdtState = Get-TargetPath '.claude/gdt/install.json'
    if (Test-Path -LiteralPath $gdtState) { try { $haveVersion = [string]((Get-Content -LiteralPath $gdtState -Raw | ConvertFrom-Json).gdt_version) } catch { } }
    if (-not $TrackerName -and $haveVersion -and ("gdt-v$haveVersion" -eq $pinRef)) {
        Write-Host "  tracker   GameDevTracker $haveVersion (pinned release; unchanged)"
    } else {
        Write-Host "  tracker   GameDevTracker $pinRef$(if ($haveVersion) { " (installed: $haveVersion)" })"
        $tp = @{ Target = $TargetRoot }
        if ($TrackerName) { $tp.Name = $TrackerName }
        if ($TrackerSource) { $tp.Source = $TrackerSource }
        if ($DryRun) { $tp.DryRun = $true }
        & (Join-Path $PackRoot 'pack/core/.frogbox/scripts/tracker.ps1') @tp
        $trackerCode = $LASTEXITCODE
        if ($trackerCode -eq 1) {
            Write-Host 'WARNING: status reporting was not installed or upgraded (see above). The pack itself is installed;'
            Write-Host '         retry later with: pwsh -NoProfile -File .frogbox/scripts/tracker.ps1 -Name "<public alias>"'
        }
    }
}

$conflicts = @($Results | Where-Object { $_.Action -eq 'CONFLICT' }).Count
if ($trackerCode -eq 2) { $conflicts++ }
if ($conflicts -gt 0) {
    Write-Host "Completed with $conflicts conflict(s). Compare each file with its .frogbox/conflicts/ copy, move project-specific changes"
    Write-Host 'into project-owned files (e.g. CLAUDE.md), then re-run with -Force (your version is backed up to .frogbox/backup/).'
    exit 2
}
if ($trackerCode -eq 1) { exit 1 }
if (-not $DryRun) { Write-Host 'Done. Review with "git status" / "git diff" and commit.' }
exit 0
