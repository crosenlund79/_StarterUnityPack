# FrogBox Unity Pack - shared helpers (pack-managed; local edits are reported as conflicts on upgrade).
# Dot-source this file; do not run it directly. Compatible with Windows PowerShell 5.1 and PowerShell 7+.

Set-StrictMode -Version 2.0

$script:FBIsWindows = ([Environment]::OSVersion.Platform -eq 'Win32NT')
$script:FBIsMac = (-not $script:FBIsWindows) -and ($PSVersionTable.ContainsKey('OS')) -and ([string]$PSVersionTable.OS -match 'Darwin')

function Get-FrogBoxProjectRoot {
    # Scripts live in <project>/.frogbox/scripts
    return (Split-Path -Parent (Split-Path -Parent $PSScriptRoot))
}

function Get-FrogBoxPackVersion([string]$ProjectRoot) {
    $state = Join-Path $ProjectRoot '.frogbox/install.json'
    if (-not (Test-Path -LiteralPath $state)) { return $null }
    try { return [string]((Get-Content -LiteralPath $state -Raw | ConvertFrom-Json).packVersion) } catch { return $null }
}

function Read-UnityYamlValue([string]$Path, [string]$Key) {
    if (-not (Test-Path -LiteralPath $Path)) { return $null }
    $pattern = '^\s*' + [regex]::Escape($Key) + ':\s*(.*)$'
    $m = Select-String -LiteralPath $Path -Pattern $pattern -ErrorAction SilentlyContinue | Select-Object -First 1
    if (-not $m) { return $null }
    $v = $m.Matches[0].Groups[1].Value.Trim()
    if ($v.Length -ge 2 -and (($v.StartsWith("'") -and $v.EndsWith("'")) -or ($v.StartsWith('"') -and $v.EndsWith('"')))) {
        $v = $v.Substring(1, $v.Length - 2)
    }
    return $v
}

function Get-RenderPipelineInfo([string]$ProjectRoot) {
    $evidence = New-Object System.Collections.Generic.List[string]
    $packages = @{}
    $manifest = Join-Path $ProjectRoot 'Packages/manifest.json'
    if (Test-Path -LiteralPath $manifest) {
        try {
            $json = Get-Content -LiteralPath $manifest -Raw | ConvertFrom-Json
            if ($json.PSObject.Properties['dependencies']) {
                foreach ($p in $json.dependencies.PSObject.Properties) { $packages[$p.Name] = [string]$p.Value }
            }
        } catch { $evidence.Add('Packages/manifest.json could not be parsed') }
    }
    $urpPkg = 'com.unity.render-pipelines.universal'
    $hdrpPkg = 'com.unity.render-pipelines.high-definition'
    $hasUrp = $packages.ContainsKey($urpPkg)
    $hasHdrp = $packages.ContainsKey($hdrpPkg)
    if ($hasUrp) { $evidence.Add("package $urpPkg $($packages[$urpPkg])") }
    if ($hasHdrp) { $evidence.Add("package $hdrpPkg $($packages[$hdrpPkg])") }

    # Pipeline asset assigned in Graphics settings and/or per Quality level.
    $guids = New-Object System.Collections.Generic.List[string]
    $refPattern = '(m_CustomRenderPipeline|customRenderPipeline):\s*\{fileID:\s*(-?\d+)(?:,\s*guid:\s*([0-9a-fA-F]{32}))?'
    foreach ($rel in @('ProjectSettings/GraphicsSettings.asset', 'ProjectSettings/QualitySettings.asset')) {
        $file = Join-Path $ProjectRoot $rel
        if (-not (Test-Path -LiteralPath $file)) { continue }
        foreach ($m in (Select-String -LiteralPath $file -Pattern $refPattern -AllMatches -ErrorAction SilentlyContinue)) {
            foreach ($mm in $m.Matches) {
                if ($mm.Groups[2].Value -ne '0' -and $mm.Groups[3].Success) {
                    $g = $mm.Groups[3].Value.ToLowerInvariant()
                    if (-not $guids.Contains($g)) { $guids.Add($g); $evidence.Add("$rel assigns pipeline asset $g") }
                }
            }
        }
    }

    $name = 'Unknown'
    if ($guids.Count -eq 0) {
        $gs = Join-Path $ProjectRoot 'ProjectSettings/GraphicsSettings.asset'
        if (Test-Path -LiteralPath $gs) {
            $name = 'Built-in'
            if ($hasUrp -or $hasHdrp) { $evidence.Add('SRP package present but no pipeline asset assigned') }
        }
    } else {
        $kinds = New-Object System.Collections.Generic.List[string]
        $assets = Join-Path $ProjectRoot 'Assets'
        foreach ($g in $guids) {
            $kind = $null
            if (Test-Path -LiteralPath $assets) {
                $meta = Get-ChildItem -LiteralPath $assets -Recurse -File -Filter '*.asset.meta' -ErrorAction SilentlyContinue |
                    Select-String -Pattern ('guid: ' + $g) -SimpleMatch -List -ErrorAction SilentlyContinue | Select-Object -First 1
                if ($meta) {
                    $assetPath = $meta.Path.Substring(0, $meta.Path.Length - 5)
                    $head = (Get-Content -LiteralPath $assetPath -TotalCount 40 -ErrorAction SilentlyContinue) -join "`n"
                    if ($head -match 'UniversalRenderPipelineAsset|bf2edee5c58d82540a51f03df9d42094') { $kind = 'URP' }
                    elseif ($head -match 'HDRenderPipelineAsset|0cf1dab834d4ec34195b920ea7bbf9ec') { $kind = 'HDRP' }
                    else { $kind = 'Custom' }
                }
            }
            if (-not $kind) {
                if ($hasUrp -and -not $hasHdrp) { $kind = 'URP' }
                elseif ($hasHdrp -and -not $hasUrp) { $kind = 'HDRP' }
                else { $kind = 'Custom' }
                $evidence.Add("asset $g not resolved in Assets; inferred $kind from packages")
            }
            if (-not $kinds.Contains($kind)) { $kinds.Add($kind) }
        }
        $name = ($kinds -join '+')
    }
    return [pscustomobject]@{ Name = $name; Evidence = @($evidence) }
}

function Get-UnityProjectInfo([string]$ProjectRoot) {
    $pvFile = Join-Path $ProjectRoot 'ProjectSettings/ProjectVersion.txt'
    $psFile = Join-Path $ProjectRoot 'ProjectSettings/ProjectSettings.asset'
    $isUnity = (Test-Path -LiteralPath $pvFile) -and (Test-Path -LiteralPath (Join-Path $ProjectRoot 'Assets'))
    $inputHandler = Read-UnityYamlValue $psFile 'activeInputHandler'
    $inputName = switch ($inputHandler) { '0' { 'Input Manager (legacy)' } '1' { 'Input System' } '2' { 'Both' } default { 'Unknown' } }
    $rp = if ($isUnity) { Get-RenderPipelineInfo $ProjectRoot } else { [pscustomobject]@{ Name = 'Unknown'; Evidence = @() } }
    return [pscustomobject]@{
        ProjectRoot     = $ProjectRoot
        IsUnityProject  = $isUnity
        UnityVersion    = Read-UnityYamlValue $pvFile 'm_EditorVersion'
        UnityRevision   = Read-UnityYamlValue $pvFile 'm_EditorVersionWithRevision'
        ProductName     = Read-UnityYamlValue $psFile 'productName'
        CompanyName     = Read-UnityYamlValue $psFile 'companyName'
        BundleVersion   = Read-UnityYamlValue $psFile 'bundleVersion'
        InputHandling   = $inputName
        RenderPipeline  = $rp.Name
        PipelineEvidence = $rp.Evidence
        PackVersion     = Get-FrogBoxPackVersion $ProjectRoot
    }
}

function Get-UnityHubEditorRoots {
    $roots = New-Object System.Collections.Generic.List[string]
    if ($env:FROGBOX_UNITY_EDITORS_DIR) { $roots.Add($env:FROGBOX_UNITY_EDITORS_DIR) }
    if ($script:FBIsWindows) {
        if ($env:ProgramFiles) { $roots.Add((Join-Path $env:ProgramFiles 'Unity\Hub\Editor')) }
        if ($env:APPDATA) {
            $secondary = Join-Path $env:APPDATA 'UnityHub\secondaryInstallPath.json'
            if (Test-Path -LiteralPath $secondary) {
                try {
                    $p = (Get-Content -LiteralPath $secondary -Raw | ConvertFrom-Json)
                    if ($p -is [string] -and $p.Trim()) { $roots.Add($p.Trim()) }
                } catch { }
            }
        }
    } elseif ($script:FBIsMac) {
        $roots.Add('/Applications/Unity/Hub/Editor')
    } else {
        if ($env:HOME) { $roots.Add((Join-Path $env:HOME 'Unity/Hub/Editor')) }
    }
    return @($roots)
}

function Get-UnityExeRelativePath {
    if ($script:FBIsWindows) { return 'Editor\Unity.exe' }
    if ($script:FBIsMac) { return 'Unity.app/Contents/MacOS/Unity' }
    return 'Editor/Unity'
}

# Returns @{ Path = <exe or $null>; Searched = <list> }. Never installs anything.
function Find-UnityEditor([string]$Version, [string]$Override) {
    $searched = New-Object System.Collections.Generic.List[string]
    $candidates = New-Object System.Collections.Generic.List[string]
    if ($Override) { $candidates.Add($Override) }
    if ($env:FROGBOX_UNITY_EDITOR) { $candidates.Add($env:FROGBOX_UNITY_EDITOR) }
    if ($Version) {
        $rel = Get-UnityExeRelativePath
        foreach ($root in (Get-UnityHubEditorRoots)) { $candidates.Add((Join-Path (Join-Path $root $Version) $rel)) }
        if ($script:FBIsWindows -and $env:ProgramFiles) {
            $candidates.Add((Join-Path $env:ProgramFiles "Unity $Version\Editor\Unity.exe"))
        }
        if ($script:FBIsWindows -and $env:APPDATA) {
            # Editors located manually in Unity Hub ("Locate").
            foreach ($f in @('UnityHub\editors-v2.json', 'UnityHub\editors.json')) {
                $file = Join-Path $env:APPDATA $f
                if (-not (Test-Path -LiteralPath $file)) { continue }
                $raw = Get-Content -LiteralPath $file -Raw -ErrorAction SilentlyContinue
                if (-not $raw) { continue }
                foreach ($m in [regex]::Matches($raw, '"([^"]*?Unity\.exe)"')) {
                    $path = $m.Groups[1].Value -replace '\\\\', '\'
                    if ($path -like "*$Version*") { $candidates.Add($path) }
                }
            }
        }
    }
    foreach ($c in $candidates) {
        $searched.Add($c)
        if ($c -and (Test-Path -LiteralPath $c)) { return @{ Path = $c; Searched = @($searched) } }
    }
    return @{ Path = $null; Searched = @($searched) }
}

# True when an interactive Unity Editor currently has the project open (batch mode would fail).
function Test-UnityProjectOpen([string]$ProjectRoot) {
    $lock = Join-Path $ProjectRoot 'Temp/UnityLockfile'
    if (-not (Test-Path -LiteralPath $lock)) { return $false }
    if (-not $script:FBIsWindows) { return $false }  # lock semantics differ; Unity itself will report it
    try {
        $fs = [IO.File]::Open($lock, [IO.FileMode]::Open, [IO.FileAccess]::ReadWrite, [IO.FileShare]::None)
        $fs.Close()
        return $false
    } catch { return $true }
}

function ConvertTo-ProcessArgument([string]$Value) {
    if ($Value -eq '') { return '""' }
    if ($Value -notmatch '[\s"]') { return $Value }
    $escaped = $Value -replace '(\\*)"', '$1$1\"'
    $escaped = $escaped -replace '(\\+)$', '$1$1'
    return '"' + $escaped + '"'
}

function Format-UnityCommand([string]$Exe, [string[]]$Arguments) {
    return ((@($Exe) + $Arguments) | ForEach-Object { ConvertTo-ProcessArgument $_ }) -join ' '
}

# Runs Unity and waits for the Unity process only (not helper processes such as the licensing client).
function Invoke-UnityBatch([string]$Exe, [string[]]$Arguments, [int]$TimeoutMinutes = 120) {
    $psi = New-Object System.Diagnostics.ProcessStartInfo
    $psi.FileName = $Exe
    $psi.Arguments = (($Arguments | ForEach-Object { ConvertTo-ProcessArgument $_ }) -join ' ')
    $psi.UseShellExecute = $false
    $p = [System.Diagnostics.Process]::Start($psi)
    $sw = [System.Diagnostics.Stopwatch]::StartNew()
    $next = 60
    while (-not $p.WaitForExit(2000)) {
        if ($TimeoutMinutes -gt 0 -and $sw.Elapsed.TotalMinutes -ge $TimeoutMinutes) {
            Write-Warning "Unity exceeded $TimeoutMinutes min; stopping it."
            try { $p.Kill() } catch { }
            return -1
        }
        if ($sw.Elapsed.TotalSeconds -ge $next) {
            Write-Host ("  ... Unity still running ({0:N0} min)" -f $sw.Elapsed.TotalMinutes)
            $next += 60
        }
    }
    $p.WaitForExit()
    return $p.ExitCode
}

# Short, token-friendly extract of the interesting lines in a Unity log.
function Get-UnityLogHighlights([string]$LogFile, [int]$Max = 25) {
    if (-not (Test-Path -LiteralPath $LogFile)) { return @('(no log file written)') }
    $pattern = 'error CS\d+|Scripts have compiler errors|\[FrogBox\]|Error building Player|BuildFailedException|Build Finished|No valid Unity Editor license|another Unity instance is running|executeMethod.*(could not|not) be found|Aborting batchmode|Exiting batchmode'
    $lines = Select-String -LiteralPath $LogFile -Pattern $pattern -ErrorAction SilentlyContinue |
        ForEach-Object { $_.Line.Trim() } | Select-Object -Unique
    $lines = @($lines)
    if ($lines.Count -gt $Max) { $lines = @($lines[0..($Max - 1)]) + "(+$($lines.Count - $Max) more; see log)" }
    return $lines
}

function Get-CompileErrorCount([string]$LogFile) {
    if (-not (Test-Path -LiteralPath $LogFile)) { return 0 }
    return @(Select-String -LiteralPath $LogFile -Pattern 'error CS\d+' -ErrorAction SilentlyContinue |
        ForEach-Object { $_.Line.Trim() } | Select-Object -Unique).Count
}

function Get-GitValue([string]$ProjectRoot, [string[]]$GitArgs) {
    try {
        $out = & git -C $ProjectRoot @GitArgs 2>$null
        if ($LASTEXITCODE -eq 0 -and $out) { return ([string]($out | Select-Object -First 1)).Trim() }
    } catch { }
    return $null
}

function Get-Timestamp { return (Get-Date).ToString('yyyyMMdd-HHmmss') }

function Invoke-FrogBoxTracked([string]$Kind, [string]$ScriptPath, [System.Collections.IDictionary]$Bound) {
    # FrogBox status reporting (GameDevTracker). Only when the project has .claude/gdt/ and Claude runs the script
    # (GDT_SESSION_ID set by the session hooks): re-runs this script once through the reporter, which records the running
    # operation and its outcome (exit 0 succeeded, 3 not run, other failed). Dry runs are never reported.
    # Returns the exit code, or $null when not reporting; the caller then simply continues.
    if ($env:FROGBOX_GDT_WRAPPED -or -not $env:GDT_SESSION_ID) { return $null }
    if ($Bound.ContainsKey('DryRun') -and $Bound['DryRun']) { return $null }
    $gdtDir = Join-Path (Get-FrogBoxProjectRoot) '.claude/gdt'
    if (-not (Test-Path -LiteralPath (Join-Path $gdtDir 'config.json'))) { return $null }
    if ($script:FBIsWindows) {
        $gdt = Join-Path $gdtDir 'gdt.ps1'
        $runner = 'powershell.exe'; $pre = @('-NoProfile', '-ExecutionPolicy', 'Bypass', '-File', $gdt)
    } else {
        $gdt = Join-Path $gdtDir 'gdt.sh'
        $runner = 'bash'; $pre = @($gdt)
    }
    if (-not (Test-Path -LiteralPath $gdt)) { return $null }
    $argv = @('-NoProfile', '-ExecutionPolicy', 'Bypass', '-File', $ScriptPath)
    foreach ($k in @($Bound.Keys)) {
        $v = $Bound[$k]
        if ($v -is [System.Management.Automation.SwitchParameter]) { if ($v.IsPresent) { $argv += "-$k" } }
        else { $argv += @("-$k", [string]$v) }
    }
    $hostExe = (Get-Process -Id $PID).Path
    $code = $null
    $env:FROGBOX_GDT_WRAPPED = '1'
    try {
        & $runner @pre run --kind $Kind -- $hostExe @argv | ForEach-Object { Write-Host $_ }   # show output; return only the code
        $code = $LASTEXITCODE
    } catch {
        $code = $null   # reporter could not start: run unreported
    } finally {
        Remove-Item -LiteralPath Env:FROGBOX_GDT_WRAPPED -ErrorAction SilentlyContinue
    }
    return $code
}
