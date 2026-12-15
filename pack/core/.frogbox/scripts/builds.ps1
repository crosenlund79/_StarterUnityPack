<#
.SYNOPSIS
  List, pin or roll back preserved builds in Builds/<Target>.
.EXAMPLE
  pwsh .frogbox/scripts/builds.ps1                         # list Win64 builds
  pwsh .frogbox/scripts/builds.ps1 -Pin 20261215-101500_v0.2.0_abc1234
  pwsh .frogbox/scripts/builds.ps1 -SetLatest <name>       # roll back "latest" to an earlier build
#>
[CmdletBinding()]
param(
    [string]$Target = 'Win64',
    [string]$OutputRoot = 'Builds',
    [string]$Pin,
    [string]$Unpin,
    [string]$SetLatest
)
$ErrorActionPreference = 'Stop'
. (Join-Path $PSScriptRoot 'FrogBox.Common.ps1')

$root = Get-FrogBoxProjectRoot
$outRoot = if ([IO.Path]::IsPathRooted($OutputRoot)) { $OutputRoot } else { Join-Path $root $OutputRoot }
$targetDir = Join-Path $outRoot $Target
if (-not (Test-Path -LiteralPath $targetDir)) { Write-Host "No builds in $targetDir"; exit 0 }

function Get-BuildDir([string]$Name) {
    $dir = Join-Path $targetDir $Name
    if (-not (Test-Path -LiteralPath (Join-Path $dir 'build-info.json'))) { Write-Host "FAILED: no build named '$Name' in $targetDir"; exit 1 }
    return $dir
}

if ($Pin) { $d = Get-BuildDir $Pin; Set-Content -LiteralPath (Join-Path $d '.pinned') -Value 'pinned' -Encoding ASCII; Write-Host "Pinned $Pin (never pruned)"; exit 0 }
if ($Unpin) { $d = Get-BuildDir $Unpin; Remove-Item -LiteralPath (Join-Path $d '.pinned') -Force -ErrorAction SilentlyContinue; Write-Host "Unpinned $Unpin"; exit 0 }
if ($SetLatest) { [void](Get-BuildDir $SetLatest); Set-Content -LiteralPath (Join-Path $targetDir 'latest.txt') -Value $SetLatest -Encoding ASCII; Write-Host "latest -> $SetLatest"; exit 0 }

$latestFile = Join-Path $targetDir 'latest.txt'
$latest = if (Test-Path -LiteralPath $latestFile) { (Get-Content -LiteralPath $latestFile -TotalCount 1).Trim() } else { '' }
$rows = Get-ChildItem -LiteralPath $targetDir -Directory | Where-Object { -not $_.Name.StartsWith('_') } | Sort-Object Name -Descending | ForEach-Object {
    $infoFile = Join-Path $_.FullName 'build-info.json'
    if (Test-Path -LiteralPath $infoFile) {
        $bi = Get-Content -LiteralPath $infoFile -Raw | ConvertFrom-Json
        [pscustomobject]@{
            Latest  = $(if ($_.Name -eq $latest) { '*' } else { '' })
            Pinned  = $(if (Test-Path -LiteralPath (Join-Path $_.FullName '.pinned')) { 'pin' } else { '' })
            Name    = $_.Name
            Version = $bi.version
            Dev     = $bi.development
            Commit  = $bi.gitCommit
            MB      = [math]::Round(([double]$bi.sizeBytes) / 1MB, 1)
        }
    }
}
if (-not $rows) { Write-Host "No successful builds in $targetDir"; exit 0 }
$rows | Format-Table -AutoSize | Out-String -Width 200 | Write-Host
$failed = Join-Path $targetDir '_failed'
if (Test-Path -LiteralPath $failed) { Write-Host "Recent failed build logs: $failed" }
