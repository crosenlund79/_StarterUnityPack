<#
.SYNOPSIS
  Pack self-test (no Unity needed): parses every script and exercises install/upgrade against throwaway fake
  Unity projects. Run from anywhere: pwsh -NoProfile -File tools/Test-Pack.ps1
#>
[CmdletBinding()]
param([switch]$Keep)
$ErrorActionPreference = 'Stop'
Set-StrictMode -Version 2.0

$pack = Split-Path -Parent $PSScriptRoot
$install = Join-Path $pack 'install.ps1'
$upgrade = Join-Path $pack 'upgrade.ps1'
$failures = New-Object System.Collections.Generic.List[string]
$work = Join-Path ([IO.Path]::GetTempPath()) ("frogbox-pack-test-" + [guid]::NewGuid().ToString('N').Substring(0, 8))
New-Item -ItemType Directory -Path $work | Out-Null

function Check([bool]$Condition, [string]$Message) {
    if ($Condition) { Write-Host "  ok   $Message" } else { Write-Host "  FAIL $Message"; $failures.Add($Message) }
}
function Run([string]$Script, [hashtable]$Params) {
    $out = & $Script @Params 6>&1 *>&1 | Out-String
    return @{ Code = $LASTEXITCODE; Out = $out }
}
function New-FakeProject([string]$Name, [switch]$Urp) {
    $p = Join-Path $work $Name
    New-Item -ItemType Directory -Path (Join-Path $p 'Assets'), (Join-Path $p 'ProjectSettings'), (Join-Path $p 'Packages') -Force | Out-Null
    Set-Content -LiteralPath (Join-Path $p 'ProjectSettings/ProjectVersion.txt') -Value "m_EditorVersion: 6000.0.23f1`nm_EditorVersionWithRevision: 6000.0.23f1 (1c4764c07fb4)"
    Set-Content -LiteralPath (Join-Path $p 'ProjectSettings/ProjectSettings.asset') -Value "PlayerSettings:`n  companyName: FrogBox`n  productName: Test Game`n  bundleVersion: 0.3.1`n  activeInputHandler: 2"
    if ($Urp) {
        Set-Content -LiteralPath (Join-Path $p 'Packages/manifest.json') -Value '{ "dependencies": { "com.unity.render-pipelines.universal": "17.0.3" } }'
        Set-Content -LiteralPath (Join-Path $p 'ProjectSettings/GraphicsSettings.asset') -Value "GraphicsSettings:`n  m_CustomRenderPipeline: {fileID: 11400000, guid: 4b83569d67af61e458304325a23e5dfd, type: 2}"
        New-Item -ItemType Directory -Path (Join-Path $p 'Assets/Settings') -Force | Out-Null
        Set-Content -LiteralPath (Join-Path $p 'Assets/Settings/PC_RPAsset.asset.meta') -Value "fileFormatVersion: 2`nguid: 4b83569d67af61e458304325a23e5dfd"
        Set-Content -LiteralPath (Join-Path $p 'Assets/Settings/PC_RPAsset.asset') -Value "MonoBehaviour:`n  m_Script: {fileID: 11500000, guid: bf2edee5c58d82540a51f03df9d42094, type: 3}`n  m_EditorClassIdentifier: Unity.RenderPipelines.Universal.Runtime::UnityEngine.Rendering.Universal.UniversalRenderPipelineAsset"
    } else {
        Set-Content -LiteralPath (Join-Path $p 'Packages/manifest.json') -Value '{ "dependencies": { "com.unity.ugui": "2.0.0" } }'
        Set-Content -LiteralPath (Join-Path $p 'ProjectSettings/GraphicsSettings.asset') -Value "GraphicsSettings:`n  m_CustomRenderPipeline: {fileID: 0}"
    }
    return $p
}
function Get-TreeSnapshot([string]$Root) {
    return (Get-ChildItem -LiteralPath $Root -Recurse -File -Force | Sort-Object FullName | ForEach-Object {
            $_.FullName.Substring($Root.Length) + ':' + (Get-FileHash -LiteralPath $_.FullName -Algorithm SHA256).Hash
        }) -join "`n"
}

try {
    Write-Host '== Static checks'
    $scripts = @(Get-ChildItem -LiteralPath $pack -Recurse -File -Filter '*.ps1' -Force | Where-Object { $_.FullName -notmatch '[\\/]\.git[\\/]' })
    foreach ($s in $scripts) {
        $tokens = $null; $errs = $null
        [void][System.Management.Automation.Language.Parser]::ParseFile($s.FullName, [ref]$tokens, [ref]$errs)
        Check (@($errs).Count -eq 0) "parses: $($s.Name) $(@($errs | ForEach-Object { $_.Message }) -join '; ')"
        $nonAscii = [regex]::IsMatch([IO.File]::ReadAllText($s.FullName), '[^\x00-\x7F]')
        Check (-not $nonAscii) "ASCII only (Windows PowerShell 5.1 safe): $($s.Name)"
    }
    foreach ($j in @(Get-ChildItem -LiteralPath $pack -Recurse -File -Force -Include '*.json', '*.asmdef' | Where-Object { $_.FullName -notmatch '[\\/]\.git[\\/]' })) {
        $okJson = $true; try { [void](Get-Content -LiteralPath $j.FullName -Raw | ConvertFrom-Json) } catch { $okJson = $false }
        Check $okJson "valid JSON: $($j.FullName.Substring($pack.Length + 1))"
    }

    Write-Host '== Refuses non-Unity folders'
    $empty = Join-Path $work 'not-unity'; New-Item -ItemType Directory -Path $empty | Out-Null
    $r = Run $install @{ Target = $empty }
    Check ($r.Code -eq 1) 'non-Unity target rejected (exit 1)'
    Check (@(Get-ChildItem -LiteralPath $empty -Force).Count -eq 0) 'nothing written to non-Unity target'

    Write-Host '== Fresh project: dry run writes nothing'
    $p = New-FakeProject 'fresh' -Urp
    $before = Get-TreeSnapshot $p
    $r = Run $install @{ Target = $p; DryRun = $true }
    Check ($r.Code -eq 0) "dry run exit 0 (got $($r.Code))"
    Check ($before -eq (Get-TreeSnapshot $p)) 'dry run left the project untouched'
    Check ($r.Out -match 'DRY RUN') 'dry run is labelled'

    Write-Host '== Fresh project: install'
    $r = Run $install @{ Target = $p }
    Check ($r.Code -eq 0) "install exit 0 (got $($r.Code))"
    foreach ($f in @('.frogbox/install.json', '.frogbox/CLAUDE.shared.md', '.frogbox/scripts/build.ps1', '.claude/skills/frogbox-build/SKILL.md',
            'Assets/FrogBox/Editor/FrogBoxBuildRunner.cs', 'CLAUDE.md', 'docs/MILESTONES.md', '.gitignore', '.claude/settings.json')) {
        Check (Test-Path -LiteralPath (Join-Path $p $f)) "installed $f"
    }
    Check (-not (Test-Path -LiteralPath (Join-Path $p 'Assets/FrogBox/PerfOverlay'))) 'no optional module installed by default'
    Check ($r.Out -match 'render pipeline URP') 'reports detected URP pipeline'
    Check ((Get-Content -LiteralPath (Join-Path $p 'CLAUDE.md') -Raw) -match '@\.frogbox/CLAUDE\.shared\.md') 'CLAUDE.md imports shared guidelines'

    Write-Host '== Re-run is idempotent'
    $snap = Get-TreeSnapshot $p
    $r = Run $install @{ Target = $p }
    Check ($r.Code -eq 0) 'second install exit 0'
    Check ($snap -eq (Get-TreeSnapshot $p)) 'second install changed nothing'

    Write-Host '== detect.ps1 / build.ps1 dry run in installed project'
    $d = & (Join-Path $p '.frogbox/scripts/detect.ps1') -Json 6>&1 | Out-String
    $dj = $d | ConvertFrom-Json
    Check ($dj.UnityVersion -eq '6000.0.23f1') "detect: Unity version ($($dj.UnityVersion))"
    Check ($dj.RenderPipeline -eq 'URP') "detect: pipeline ($($dj.RenderPipeline))"
    Check ($dj.InputHandling -eq 'Both') "detect: input handling ($($dj.InputHandling))"
    Check ($dj.BundleVersion -eq '0.3.1') 'detect: bundle version'
    $b = & (Join-Path $p '.frogbox/scripts/build.ps1') -DryRun *>&1 | Out-String
    Check ($b -match 'FrogBoxBuildRunner\.Build' -and $b -match '_v0\.3\.1_') 'build dry run uses runner and versioned folder name'
    $c = & (Join-Path $p '.frogbox/scripts/check.ps1') -DryRun *>&1 | Out-String
    Check ($c -match '-batchmode' -and $c -match '-quit') 'check dry run builds batch command'

    Write-Host '== Existing project with its own files'
    $e = New-FakeProject 'existing'
    Set-Content -LiteralPath (Join-Path $e 'CLAUDE.md') -Value "# My game rules`n- Use tabs."
    Set-Content -LiteralPath (Join-Path $e '.gitignore') -Value "/MyStuff/`n"
    New-Item -ItemType Directory -Path (Join-Path $e '.claude') | Out-Null
    Set-Content -LiteralPath (Join-Path $e '.claude/settings.json') -Value '{ "model": "opus", "permissions": { "allow": ["Bash(git status)"], "deny": ["Read(./.env)"] } }'
    New-Item -ItemType Directory -Path (Join-Path $e 'docs') | Out-Null
    Set-Content -LiteralPath (Join-Path $e 'docs/MILESTONES.md') -Value '# Our milestones'
    New-Item -ItemType Directory -Path (Join-Path $e '.frogbox/scripts') -Force | Out-Null
    Set-Content -LiteralPath (Join-Path $e '.frogbox/scripts/build.ps1') -Value '# someone else''s build script'
    $r = Run $install @{ Target = $e }
    Check ($r.Code -eq 2) "pre-existing differing file reported as conflict (exit $($r.Code))"
    Check ((Get-Content -LiteralPath (Join-Path $e '.frogbox/scripts/build.ps1') -Raw) -match 'someone else') 'pre-existing file kept'
    Check (Test-Path -LiteralPath (Join-Path $e '.frogbox/conflicts/.frogbox/scripts/build.ps1')) 'pack version saved under .frogbox/conflicts'
    $cl = Get-Content -LiteralPath (Join-Path $e 'CLAUDE.md') -Raw
    Check ($cl -match 'Use tabs' -and $cl -match '@\.frogbox/CLAUDE\.shared\.md') 'CLAUDE.md kept + import block inserted'
    $gi = Get-Content -LiteralPath (Join-Path $e '.gitignore') -Raw
    Check ($gi -match '/MyStuff/' -and $gi -match '\[Ll\]ibrary') '.gitignore kept + Unity block appended'
    $sj = Get-Content -LiteralPath (Join-Path $e '.claude/settings.json') -Raw | ConvertFrom-Json
    Check ($sj.model -eq 'opus' -and @($sj.permissions.allow) -contains 'Bash(git status)') 'settings.json existing keys kept'
    Check (@($sj.permissions.deny) -contains 'Read(./**/*.keystore)' -and @(@($sj.permissions.deny) | Where-Object { $_ -eq 'Read(./.env)' }).Count -eq 1) 'settings.json deny rules merged without duplicates'
    Check ((Get-Content -LiteralPath (Join-Path $e 'docs/MILESTONES.md') -Raw) -match 'Our milestones') 'project docs never overwritten'
    $r = Run $install @{ Target = $e; Force = $true }
    Check ($r.Code -eq 0) "-Force resolves the conflict (exit $($r.Code))"
    Check (@(Get-ChildItem -LiteralPath (Join-Path $e '.frogbox/backup') -Recurse -File -Force -Filter 'build.ps1').Count -eq 1) '-Force backed up the replaced file'
    Check (-not (Test-Path -LiteralPath (Join-Path $e '.frogbox/conflicts/.frogbox/scripts/build.ps1'))) 'stale conflict copy cleaned up'
    $snap = Get-TreeSnapshot $e
    $r = Run $install @{ Target = $e }
    Check ($r.Code -eq 0 -and $snap -eq (Get-TreeSnapshot $e)) 'existing project: re-run changes nothing'

    Write-Host '== Upgrade: local edits are protected, unmodified files update'
    $shared = Join-Path $p '.frogbox/CLAUDE.shared.md'
    Add-Content -LiteralPath $shared -Value 'local tweak'
    $state = Get-Content -LiteralPath (Join-Path $p '.frogbox/install.json') -Raw | ConvertFrom-Json
    ($state.files | Where-Object { $_.path -eq '.frogbox/docs/BUILD.md' }).hash = 'simulated-older-pack-hash'
    $docPath = Join-Path $p '.frogbox/docs/BUILD.md'
    Set-Content -LiteralPath $docPath -Value 'old pack text'
    # make the recorded hash match the "old pack" content so it counts as unmodified
    $sha = [System.Security.Cryptography.SHA256]::Create()
    $oldHash = ([BitConverter]::ToString($sha.ComputeHash([Text.Encoding]::UTF8.GetBytes(([IO.File]::ReadAllText($docPath)).Replace("`r`n", "`n")))) -replace '-', '').ToLowerInvariant()
    ($state.files | Where-Object { $_.path -eq '.frogbox/docs/BUILD.md' }).hash = $oldHash
    $state | ConvertTo-Json -Depth 6 | Set-Content -LiteralPath (Join-Path $p '.frogbox/install.json')
    $r = Run $upgrade @{ Target = $p }
    Check ($r.Code -eq 2) "locally edited managed file -> conflict exit 2 (got $($r.Code))"
    Check ((Get-Content -LiteralPath $shared -Raw) -match 'local tweak') 'local edit kept'
    Check ((Get-Content -LiteralPath $docPath -Raw) -match 'Build automation') 'unmodified managed file updated'
    $r2 = Run $upgrade @{ Target = $p }
    Check ($r2.Code -eq 2) 'conflict is reported again on re-run (not silently adopted)'

    Write-Host '== Upgrade requires existing install'
    $n = New-FakeProject 'never-installed'
    $r = Run $upgrade @{ Target = $n }
    Check ($r.Code -eq 1) 'upgrade.ps1 refuses a project without the pack'

    Write-Host '== Modules: add, idempotent, remove'
    $m = New-FakeProject 'modules'
    [void](Run $install @{ Target = $m })
    $r = Run $install @{ Target = $m; Module = @('perf-overlay,settings') }
    Check ($r.Code -eq 0) "modules installed (exit $($r.Code))"
    Check (Test-Path -LiteralPath (Join-Path $m 'Assets/FrogBox/PerfOverlay/FrogBoxPerfOverlay.cs')) 'perf-overlay files present'
    Check (Test-Path -LiteralPath (Join-Path $m 'Assets/FrogBox/Settings/FrogBoxSettings.cs')) 'settings files present'
    $r = Run $upgrade @{ Target = $m }
    Check ($r.Code -eq 0 -and (Test-Path -LiteralPath (Join-Path $m 'Assets/FrogBox/Settings/FrogBoxSettings.cs'))) 'upgrade keeps installed modules'
    Set-Content -LiteralPath (Join-Path $m 'Assets/FrogBox/PerfOverlay.meta') -Value 'guid: x'   # simulate Unity folder meta
    Set-Content -LiteralPath (Join-Path $m 'Assets/FrogBox/PerfOverlay/FrogBoxPerfOverlay.cs.meta') -Value 'guid: y'
    $r = Run $install @{ Target = $m; RemoveModule = @('perf-overlay') }
    Check ($r.Code -eq 0) "module removed (exit $($r.Code))"
    Check (-not (Test-Path -LiteralPath (Join-Path $m 'Assets/FrogBox/PerfOverlay'))) 'module folder removed'
    Check (-not (Test-Path -LiteralPath (Join-Path $m 'Assets/FrogBox/PerfOverlay.meta'))) 'module folder .meta removed'
    Check (Test-Path -LiteralPath (Join-Path $m 'Assets/FrogBox/Settings/FrogBoxSettings.cs')) 'other module untouched'
    $r = Run $install @{ Target = $m; Module = @('no-such-module') }
    Check ($r.Code -eq 1) 'unknown module rejected'

    Write-Host '== Built-in pipeline detection'
    $bi = New-FakeProject 'builtin'
    [void](Run $install @{ Target = $bi })
    $dj = (& (Join-Path $bi '.frogbox/scripts/detect.ps1') -Json 6>&1 | Out-String) | ConvertFrom-Json
    Check ($dj.RenderPipeline -eq 'Built-in') "detect: Built-in ($($dj.RenderPipeline))"

    Write-Host '== Status reporting: check/build report themselves only in a tracked Claude session'
    $g = New-FakeProject 'tracked'
    [void](Run $install @{ Target = $g })
    $gdtDir = Join-Path $g '.claude/gdt'
    New-Item -ItemType Directory -Path $gdtDir -Force | Out-Null
    Set-Content -LiteralPath (Join-Path $gdtDir 'config.json') -Value '{ "project_id": "pack-test" }'
    # Fake reporter: logs its arguments, runs the command after --, returns that command's exit code.
    [IO.File]::WriteAllText((Join-Path $gdtDir 'gdt.sh'), "#!/usr/bin/env bash`nprintf '%s\n' `"`$*`" >> `"`$FAKE_GDT_LOG`"`nwhile [ `$# -gt 0 ] && [ `"`$1`" != -- ]; do shift; done`nshift`n`"`$@`"`n")
    [IO.File]::WriteAllText((Join-Path $gdtDir 'gdt.ps1'), "Add-Content -LiteralPath `$env:FAKE_GDT_LOG -Value (`$args -join ' ')`n`$i = [array]::IndexOf(`$args, '--')`n`$rest = @(`$args | Select-Object -Skip (`$i + 2))`n& `$args[`$i + 1] @rest`nexit `$LASTEXITCODE`n")
    $log = Join-Path $work 'gdt-calls.txt'
    $env:FAKE_GDT_LOG = $log
    $savedSid = $env:GDT_SESSION_ID
    function Get-Calls { if (Test-Path -LiteralPath $log) { return @(Get-Content -LiteralPath $log) } else { return @() } }
    try {
        Remove-Item -LiteralPath Env:GDT_SESSION_ID -ErrorAction SilentlyContinue
        $r = Run (Join-Path $g '.frogbox/scripts/check.ps1') @{}
        Check ($r.Code -eq 3 -and @(Get-Calls).Count -eq 0) "outside a Claude session: nothing reported, exit 3 kept (got $($r.Code))"
        $env:GDT_SESSION_ID = '20261215000000-0123456789abcdef'
        $r = Run (Join-Path $g '.frogbox/scripts/check.ps1') @{}
        $calls = @(Get-Calls)
        Check ($r.Code -eq 3) "tracked check: exit code of the real run kept (got $($r.Code))"
        Check ($calls.Count -eq 1 -and $calls[0] -match '^run --kind check -- .*check\.ps1') "tracked check: one 'run --kind check' through the reporter ($($calls -join ' | '))"
        Check ($r.Out -match 'NOT RUN') 'tracked check: the script itself ran inside the reporter'
        Check (-not $env:FROGBOX_GDT_WRAPPED) 'tracked check: recursion guard cleared afterwards'
        $r = Run (Join-Path $g '.frogbox/scripts/check.ps1') @{ Tests = 'EditMode' }
        $calls = @(Get-Calls)
        Check ($calls.Count -eq 2 -and $calls[1] -match '^run --kind test -- .*check\.ps1 -Tests EditMode') "check -Tests reports as test ($($calls[-1]))"
        $r = Run (Join-Path $g '.frogbox/scripts/build.ps1') @{ Development = $true; Label = 'smoke' }
        $calls = @(Get-Calls)
        Check ($calls.Count -eq 3 -and $calls[2] -match '^run --kind build -- .*build\.ps1' -and $calls[2] -match '-Development' -and $calls[2] -match '-Label smoke') "build reports as build with its arguments ($($calls[-1]))"
        Check ($r.Code -eq 3) "tracked build: exit code kept (got $($r.Code))"
        $r = Run (Join-Path $g '.frogbox/scripts/build.ps1') @{ DryRun = $true }
        Check ($r.Code -eq 0 -and @(Get-Calls).Count -eq 3) 'dry run is never reported'
        Remove-Item -LiteralPath (Join-Path $gdtDir 'config.json')
        $r = Run (Join-Path $g '.frogbox/scripts/check.ps1') @{}
        Check ($r.Code -eq 3 -and @(Get-Calls).Count -eq 3) 'no reporting without .claude/gdt/config.json'
    } finally {
        if ($savedSid) { $env:GDT_SESSION_ID = $savedSid } else { Remove-Item -LiteralPath Env:GDT_SESSION_ID -ErrorAction SilentlyContinue }
        Remove-Item -LiteralPath Env:FAKE_GDT_LOG -ErrorAction SilentlyContinue
    }

    Write-Host '== Status reporting: tracker install at the pinned release'
    $pin = Get-Content -LiteralPath (Join-Path $pack 'pack/core/.frogbox/integrations/gamedevtracker.json') -Raw | ConvertFrom-Json
    Check ([string]$pin.ref -match '^gdt-v\d+\.\d+\.\d+$') "tracker pin is a release tag ($($pin.ref))"
    $gdtSrc = $env:FROGBOX_TEST_GDT_SOURCE
    if (-not $gdtSrc) {
        Write-Host '  skip install test (set FROGBOX_TEST_GDT_SOURCE to a GameDevTracker clone or URL that has the pinned tag)'
    } else {
        $t = New-FakeProject 'tracker'
        & git -C $t init -q 2>&1 | Out-Null
        Set-Content -LiteralPath (Join-Path $t 'CLAUDE.md') -Value "# Game rules`n- Keep it fun."
        New-Item -ItemType Directory -Path (Join-Path $t '.claude') | Out-Null
        Set-Content -LiteralPath (Join-Path $t '.claude/settings.json') -Value '{ "enabledPlugins": { "unity@example": true }, "hooks": { "Stop": [ { "hooks": [ { "type": "command", "command": "echo mine" } ] } ] } }'
        $before = Get-TreeSnapshot $t
        $r = Run $install @{ Target = $t; TrackerName = 'Test Game'; TrackerSource = $gdtSrc; DryRun = $true }
        Check ($r.Code -eq 0 -and $before -eq (Get-TreeSnapshot $t)) "tracker dry run writes nothing (exit $($r.Code))"
        $r = Run $install @{ Target = $t; TrackerName = 'Test Game'; TrackerSource = $gdtSrc }
        Check ($r.Code -eq 0) "pack + tracker install exit 0 (got $($r.Code))"
        foreach ($f in @('.claude/gdt/gdt.sh', '.claude/gdt/gdt.ps1', '.claude/gdt/config.json', '.claude/gdt/install.json')) {
            Check (Test-Path -LiteralPath (Join-Path $t $f)) "tracker installed $f"
        }
        $cfg = Get-Content -LiteralPath (Join-Path $t '.claude/gdt/config.json') -Raw | ConvertFrom-Json
        Check ($cfg.public_name -eq 'Test Game' -and -not ($cfg.PSObject.Properties['test'] -and $cfg.test)) 'tracker config: public alias, real (non-test) project'
        $gi = Get-Content -LiteralPath (Join-Path $t '.claude/gdt/install.json') -Raw | ConvertFrom-Json
        Check (("gdt-v" + $gi.gdt_version) -eq [string]$pin.ref -and $gi.source_ref -eq [string]$pin.ref) "tracker is the pinned release ($($gi.source_ref))"
        $sj = Get-Content -LiteralPath (Join-Path $t '.claude/settings.json') -Raw
        Check ($sj -match 'unity@example' -and $sj -match 'echo mine' -and $sj -match 'gdt\.sh' -and $sj -match 'keystore') 'settings.json: plugins and own hooks kept, pack rules and tracker hooks added'
        $cl = Get-Content -LiteralPath (Join-Path $t 'CLAUDE.md') -Raw
        Check ($cl -match 'Keep it fun' -and $cl -match '@\.frogbox/CLAUDE\.shared\.md' -and $cl -match 'FrogBox GDT') 'CLAUDE.md: own rules kept, pack import and tracker block added'
        $snap = Get-TreeSnapshot $t
        $r = Run $upgrade @{ Target = $t }
        Check ($r.Code -eq 0 -and $r.Out -match 'pinned release; unchanged' -and $snap -eq (Get-TreeSnapshot $t)) 'upgrade at the same pin: tracker untouched, nothing changed'
        $r = Run (Join-Path $t '.frogbox/scripts/tracker.ps1') @{ Source = $gdtSrc }
        Check ($r.Code -eq 0 -and $snap -eq (Get-TreeSnapshot $t)) "tracker.ps1 re-run is idempotent (exit $($r.Code))"
    }
} finally {
    if (-not $Keep) { Remove-Item -LiteralPath $work -Recurse -Force -ErrorAction SilentlyContinue } else { Write-Host "Kept: $work" }
}

if ($failures.Count -gt 0) { Write-Host "FAILED: $($failures.Count) check(s)"; exit 1 }
Write-Host 'ALL CHECKS PASSED'
exit 0
