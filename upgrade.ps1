<#
.SYNOPSIS
  Upgrade an existing FrogBox Unity Pack installation (core + already-installed modules) to this pack version.
.DESCRIPTION
  Same engine and safety rules as install.ps1, but refuses to run where the pack is not installed yet.
  Exit codes: 0 = ok, 1 = error, 2 = completed with conflicts.
.EXAMPLE
  .\upgrade.ps1 -Target C:\Dev\MyGame -DryRun
  .\upgrade.ps1 -Target C:\Dev\MyGame
#>
[CmdletBinding()]
param(
    [string]$Target = (Get-Location).Path,
    [string[]]$Module = @(),
    [string[]]$RemoveModule = @(),
    [switch]$DryRun,
    [switch]$Force
)
$splat = @{ Target = $Target; Module = $Module; RemoveModule = $RemoveModule; RequireExisting = $true }
if ($DryRun) { $splat.DryRun = $true }
if ($Force) { $splat.Force = $true }
& (Join-Path $PSScriptRoot 'install.ps1') @splat
exit $LASTEXITCODE
