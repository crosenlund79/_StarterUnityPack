<#
.SYNOPSIS
  Headless compile check (optionally EditMode/PlayMode tests) using the project's own Unity version.
.DESCRIPTION
  Opens the project in batch mode, lets Unity import/compile, then quits. Exit code 0 = compiled cleanly.
  Never builds a player, never installs or upgrades Unity or packages.
.EXAMPLE
  pwsh .frogbox/scripts/check.ps1
  pwsh .frogbox/scripts/check.ps1 -Tests EditMode
#>
[CmdletBinding()]
param(
    [ValidateSet('EditMode', 'PlayMode')]
    [string]$Tests = '',
    [string]$BuildTarget = '',   # optional Unity -buildTarget value (e.g. Win64) to compile with that platform's defines
    [string]$UnityPath,
    [int]$TimeoutMinutes = 60,
    [switch]$DryRun
)
$ErrorActionPreference = 'Stop'
. (Join-Path $PSScriptRoot 'FrogBox.Common.ps1')
$tracked = Invoke-FrogBoxTracked $(if ($Tests) { 'test' } else { 'check' }) $PSCommandPath $PSBoundParameters
if ($null -ne $tracked) { exit $tracked }

$root = Get-FrogBoxProjectRoot
$info = Get-UnityProjectInfo $root
if (-not $info.IsUnityProject) { Write-Host "FAILED: $root is not a Unity project (ProjectSettings/ProjectVersion.txt missing)."; exit 1 }

$stamp = Get-Timestamp
$logDir = Join-Path $root 'Logs/frogbox'
$log = Join-Path $logDir "check-$stamp.log"
$unityArgs = @('-batchmode', '-nographics', '-projectPath', $root, '-logFile', $log)
if ($BuildTarget) { $unityArgs += @('-buildTarget', $BuildTarget) }
$resultsXml = $null
if ($Tests) {
    $resultsXml = Join-Path $logDir "tests-$Tests-$stamp.xml"
    $unityArgs += @('-runTests', '-testPlatform', $Tests, '-testResults', $resultsXml)   # -runTests must not be combined with -quit
} else {
    $unityArgs += '-quit'
}

$editor = Find-UnityEditor $info.UnityVersion $UnityPath
Write-Host "FrogBox check: Unity $($info.UnityVersion), pipeline $($info.RenderPipeline)"
if ($DryRun) {
    $exe = if ($editor.Path) { $editor.Path } else { "<Unity $($info.UnityVersion) not found>" }
    Write-Host "[dry-run] $(Format-UnityCommand $exe $unityArgs)"
    exit 0
}
if (-not $editor.Path) {
    Write-Host "NOT RUN: Unity $($info.UnityVersion) is not installed on this machine. Install it with Unity Hub or set FROGBOX_UNITY_EDITOR."
    exit 3
}
if (Test-UnityProjectOpen $root) { Write-Host 'NOT RUN: the project is open in the Unity Editor. Close it and retry.'; exit 3 }

New-Item -ItemType Directory -Path $logDir -Force | Out-Null
$sw = [System.Diagnostics.Stopwatch]::StartNew()
$code = Invoke-UnityBatch $editor.Path $unityArgs $TimeoutMinutes
$errors = Get-CompileErrorCount $log

Write-Host ("Unity exit code {0} after {1:N1} min; compile errors: {2}" -f $code, $sw.Elapsed.TotalMinutes, $errors)
Get-UnityLogHighlights $log | ForEach-Object { Write-Host "  $_" }
Write-Host "Log: $log"

$ok = ($code -eq 0 -and $errors -eq 0)
if ($Tests -and $resultsXml -and (Test-Path -LiteralPath $resultsXml)) {
    try {
        [xml]$x = Get-Content -LiteralPath $resultsXml -Raw
        $run = $x.'test-run'
        Write-Host "Tests ($Tests): total $($run.total), passed $($run.passed), failed $($run.failed), skipped $($run.skipped)"
    } catch { Write-Host "Tests: results file could not be parsed ($resultsXml)" }
} elseif ($Tests) {
    Write-Host "Tests ($Tests): no results file written (Test Framework missing or compile failure)."
    $ok = $false
}
# Unity's -runTests exit code is 2 when tests fail.
if ($ok) { Write-Host 'PASSED'; exit 0 } else { Write-Host 'FAILED'; exit 1 }
