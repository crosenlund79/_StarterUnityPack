<#
.SYNOPSIS
  Fetch the FrogBox Unity Starter Pack and upgrade this repository's infrastructure (or add/remove modules).
.DESCRIPTION
  Shallow-clones the pack (default: the source recorded in .frogbox/install.json, branch main) into the
  system temp folder, then runs its upgrade.ps1 against this project. Does not need Unity, never builds,
  never changes Unity version, packages or render pipeline. Always try -DryRun first.
.EXAMPLE
  pwsh .frogbox/scripts/update-pack.ps1 -DryRun
  pwsh .frogbox/scripts/update-pack.ps1
  pwsh .frogbox/scripts/update-pack.ps1 -Module perf-overlay
  pwsh .frogbox/scripts/update-pack.ps1 -Ref v1.0.0
#>
[CmdletBinding()]
param(
    [string]$Ref = 'main',
    [string]$Source,
    [string]$PackPath,
    [string[]]$Module = @(),
    [string[]]$RemoveModule = @(),
    [switch]$DryRun,
    [switch]$Force
)
$ErrorActionPreference = 'Stop'
. (Join-Path $PSScriptRoot 'FrogBox.Common.ps1')
$root = Get-FrogBoxProjectRoot

if (-not $PackPath) {
    if (-not $Source) {
        $state = Join-Path $root '.frogbox/install.json'
        if (Test-Path -LiteralPath $state) { $Source = [string]((Get-Content -LiteralPath $state -Raw | ConvertFrom-Json).source) }
        if (-not $Source) { $Source = 'https://github.com/crosenlund79/_StarterUnityPack' }
    }
    if (-not (Get-Command git -ErrorAction SilentlyContinue)) { Write-Host 'FAILED: git is not available.'; exit 1 }
    $PackPath = Join-Path ([IO.Path]::GetTempPath()) 'frogbox-unity-pack'
    if (Test-Path -LiteralPath $PackPath) {
        # Only ever delete our own previous checkout.
        if (Test-Path -LiteralPath (Join-Path $PackPath 'pack/core')) { Remove-Item -LiteralPath $PackPath -Recurse -Force }
        else { Write-Host "FAILED: $PackPath exists and is not a FrogBox pack checkout; remove it or pass -PackPath."; exit 1 }
    }
    Write-Host "Fetching $Source ($Ref) ..."
    & git clone --quiet --depth 1 --branch $Ref $Source $PackPath
    if ($LASTEXITCODE -ne 0) { Write-Host "FAILED: could not clone $Source at '$Ref'."; exit 1 }
}

$upgrade = Join-Path $PackPath 'upgrade.ps1'
if (-not (Test-Path -LiteralPath $upgrade)) { Write-Host "FAILED: $upgrade not found."; exit 1 }
$splat = @{ Target = $root; Module = $Module; RemoveModule = $RemoveModule }
if ($DryRun) { $splat.DryRun = $true }
if ($Force) { $splat.Force = $true }
& $upgrade @splat
exit $LASTEXITCODE
