<#
.SYNOPSIS
  Headless player build using the project's own Unity version. Previous successful builds are preserved.
.DESCRIPTION
  Builds into Builds/<Target>/_staging, and only on success moves the result to
  Builds/<Target>/<yyyyMMdd-HHmmss>_v<version>_<commit>[_dev][_label] with build-info.json and build.log.
  Failed builds never replace or delete earlier builds. The newest -Keep successful builds are kept
  (pinned builds and the one marked latest are never pruned). Uses the scenes enabled in Build Settings.
.EXAMPLE
  pwsh .frogbox/scripts/build.ps1                     # Windows 64-bit release build
  pwsh .frogbox/scripts/build.ps1 -Development -Label smoke
  pwsh .frogbox/scripts/build.ps1 -Target Linux64 -DryRun
#>
[CmdletBinding()]
param(
    [ValidateSet('Win64', 'Win32', 'Linux64', 'OSX', 'WebGL', 'Android', 'iOS')]
    [string]$Target = 'Win64',
    [switch]$Development,
    [string]$Label = '',
    [string]$OutputRoot = 'Builds',
    [int]$Keep = 5,
    [string]$UnityPath,
    [switch]$WithGraphics,
    [int]$TimeoutMinutes = 120,
    [switch]$DryRun
)
$ErrorActionPreference = 'Stop'
. (Join-Path $PSScriptRoot 'FrogBox.Common.ps1')
$tracked = Invoke-FrogBoxTracked 'build' $PSCommandPath $PSBoundParameters
if ($null -ne $tracked) { exit $tracked }

$targets = @{
    Win64   = @{ Cli = 'Win64';        Enum = 'StandaloneWindows64'; Ext = '.exe';    Legacy = '-buildWindows64Player' }
    Win32   = @{ Cli = 'Win';          Enum = 'StandaloneWindows';   Ext = '.exe';    Legacy = '-buildWindowsPlayer' }
    Linux64 = @{ Cli = 'Linux64';      Enum = 'StandaloneLinux64';   Ext = '.x86_64'; Legacy = '-buildLinux64Player' }
    OSX     = @{ Cli = 'OSXUniversal'; Enum = 'StandaloneOSX';       Ext = '.app';    Legacy = '-buildOSXUniversalPlayer' }
    WebGL   = @{ Cli = 'WebGL';        Enum = 'WebGL';               Ext = '';        Legacy = $null }
    Android = @{ Cli = 'Android';      Enum = 'Android';             Ext = '.apk';    Legacy = $null }
    iOS     = @{ Cli = 'iOS';          Enum = 'iOS';                 Ext = '';        Legacy = $null }
}
$t = $targets[$Target]

$root = Get-FrogBoxProjectRoot
$info = Get-UnityProjectInfo $root
if (-not $info.IsUnityProject) { Write-Host "FAILED: $root is not a Unity project."; exit 1 }

$version = if ($info.BundleVersion) { $info.BundleVersion } else { '0.0.0' }
$commit = Get-GitValue $root @('rev-parse', '--short', 'HEAD')
$dirty = [bool](Get-GitValue $root @('status', '--porcelain', '--untracked-files=no'))
$stamp = Get-Timestamp
$safeVersion = ($version -replace '[^0-9A-Za-z.\-]', '_')
$safeLabel = ($Label -replace '[^0-9A-Za-z.\-]', '_')
$name = "{0}_v{1}_{2}" -f $stamp, $safeVersion, $(if ($commit) { $commit } else { 'nogit' })
if ($Development) { $name += '_dev' }
if ($safeLabel) { $name += "_$safeLabel" }

$product = if ($info.ProductName) { $info.ProductName } else { 'Game' }
$exeName = (($product.ToCharArray() | Where-Object { [IO.Path]::GetInvalidFileNameChars() -notcontains $_ }) -join '').Trim()
if (-not $exeName) { $exeName = 'Game' }

$outRoot = if ([IO.Path]::IsPathRooted($OutputRoot)) { $OutputRoot } else { Join-Path $root $OutputRoot }
$targetDir = Join-Path $outRoot $Target
$staging = Join-Path (Join-Path $targetDir '_staging') $name
$final = Join-Path $targetDir $name
$location = Join-Path $staging ($exeName + $t.Ext)
$logDir = Join-Path $root 'Logs/frogbox'
$log = Join-Path $logDir "build-$Target-$stamp.log"

$runner = Join-Path $root 'Assets/FrogBox/Editor/FrogBoxBuildRunner.cs'
$unityArgs = @('-batchmode')
if (-not $WithGraphics) { $unityArgs += '-nographics' }
$unityArgs += @('-quit', '-projectPath', $root, '-logFile', $log, '-buildTarget', $t.Cli)
if (Test-Path -LiteralPath $runner) {
    $unityArgs += @('-executeMethod', 'FrogBox.EditorTools.FrogBoxBuildRunner.Build', '-frogboxTarget', $t.Enum, '-frogboxLocation', $location)
    if ($Development) { $unityArgs += '-frogboxDevelopment' }
} elseif ($t.Legacy -and -not $Development) {
    Write-Host 'Note: build runner script missing; using Unity built-in build flag (less reporting).'
    $unityArgs += @($t.Legacy, $location)
} else {
    Write-Host "FAILED: Assets/FrogBox/Editor/FrogBoxBuildRunner.cs is missing (required for $Target or -Development). Re-run the pack installer."
    exit 1
}

$editor = Find-UnityEditor $info.UnityVersion $UnityPath
Write-Host "FrogBox build: $product v$version -> $Target$(if ($Development) { ' (development)' }) | Unity $($info.UnityVersion) | pipeline $($info.RenderPipeline)"
if ($dirty) { Write-Host 'Note: working tree has uncommitted changes; build-info.json records gitDirty=true.' }
if ($DryRun) {
    $exe = if ($editor.Path) { $editor.Path } else { "<Unity $($info.UnityVersion) not found>" }
    Write-Host "[dry-run] output : $final"
    Write-Host "[dry-run] command: $(Format-UnityCommand $exe $unityArgs)"
    exit 0
}
if (-not $editor.Path) {
    Write-Host "NOT RUN: Unity $($info.UnityVersion) is not installed on this machine. Install it with Unity Hub (with $Target build support) or set FROGBOX_UNITY_EDITOR."
    exit 3
}
if (Test-UnityProjectOpen $root) { Write-Host 'NOT RUN: the project is open in the Unity Editor. Close it and retry.'; exit 3 }

New-Item -ItemType Directory -Path $staging -Force | Out-Null
New-Item -ItemType Directory -Path $logDir -Force | Out-Null
$started = (Get-Date).ToUniversalTime()
$sw = [System.Diagnostics.Stopwatch]::StartNew()
$code = Invoke-UnityBatch $editor.Path $unityArgs $TimeoutMinutes
$sw.Stop()
$errors = Get-CompileErrorCount $log
$produced = Test-Path -LiteralPath $location

Write-Host ("Unity exit code {0} after {1:N1} min; compile errors: {2}; output present: {3}" -f $code, $sw.Elapsed.TotalMinutes, $errors, $produced)
Get-UnityLogHighlights $log | ForEach-Object { Write-Host "  $_" }

if ($code -ne 0 -or $errors -gt 0 -or -not $produced) {
    $failedDir = Join-Path $targetDir '_failed'
    New-Item -ItemType Directory -Path $failedDir -Force | Out-Null
    if (Test-Path -LiteralPath $log) { Copy-Item -LiteralPath $log -Destination (Join-Path $failedDir "$name.log") -Force }
    Remove-Item -LiteralPath $staging -Recurse -Force -ErrorAction SilentlyContinue
    Get-ChildItem -LiteralPath $failedDir -Filter '*.log' | Sort-Object Name -Descending | Select-Object -Skip 5 |
        Remove-Item -Force -ErrorAction SilentlyContinue
    Write-Host "FAILED: build failed; previous builds untouched. Log: $(Join-Path $failedDir "$name.log")"
    exit 1
}

Move-Item -LiteralPath $staging -Destination $final
Copy-Item -LiteralPath $log -Destination (Join-Path $final 'build.log') -Force
$size = (Get-ChildItem -LiteralPath $final -Recurse -File | Measure-Object -Property Length -Sum).Sum
$buildInfo = [ordered]@{
    product         = $product
    version         = $version
    target          = $Target
    development     = [bool]$Development
    label           = $Label
    unityVersion    = $info.UnityVersion
    renderPipeline  = $info.RenderPipeline
    gitCommit       = $commit
    gitBranch       = Get-GitValue $root @('rev-parse', '--abbrev-ref', 'HEAD')
    gitDirty        = $dirty
    startedUtc      = $started.ToString('o')
    durationSeconds = [int]$sw.Elapsed.TotalSeconds
    result          = 'Succeeded'
    output          = ($exeName + $t.Ext)
    sizeBytes       = $size
    packVersion     = $info.PackVersion
}
$buildInfo | ConvertTo-Json | Set-Content -LiteralPath (Join-Path $final 'build-info.json') -Encoding UTF8
Set-Content -LiteralPath (Join-Path $targetDir 'latest.txt') -Value $name -Encoding ASCII
Remove-Item -LiteralPath (Join-Path $targetDir '_staging') -Recurse -Force -ErrorAction SilentlyContinue

# Prune old successful builds (never pinned ones or the latest).
if ($Keep -gt 0) {
    $all = @(Get-ChildItem -LiteralPath $targetDir -Directory | Where-Object {
            -not $_.Name.StartsWith('_') -and (Test-Path -LiteralPath (Join-Path $_.FullName 'build-info.json'))
        } | Sort-Object Name -Descending)
    foreach ($old in ($all | Select-Object -Skip $Keep)) {
        if ($old.Name -eq $name -or (Test-Path -LiteralPath (Join-Path $old.FullName '.pinned'))) { continue }
        Remove-Item -LiteralPath $old.FullName -Recurse -Force
        Write-Host "Pruned old build: $($old.Name)"
    }
}

Write-Host ("SUCCEEDED: {0} ({1:N1} MB)" -f $final, ($size / 1MB))
exit 0
