<#
.SYNOPSIS
  Install, upgrade or switch off FrogBox status reporting (GameDevTracker) at the release pinned by this pack.
.DESCRIPTION
  Fetches the GameDevTracker release named in .frogbox/integrations/gamedevtracker.json (a gdt-vX.Y.Z tag) into the
  system temp folder and runs that release's own installer against this repository. The installer adds .claude/gdt/,
  merges the reporting hooks into .claude/settings.json and a short block into CLAUDE.md, keeps everything else,
  never commits and needs no token. Reporting is best-effort and never blocks development. Try -DryRun first.
  Exit codes (from the tracker installer): 0 = ok, 1 = error, 2 = completed with conflicts.
.EXAMPLE
  pwsh .frogbox/scripts/tracker.ps1 -Name "My Game" -DryRun
  pwsh .frogbox/scripts/tracker.ps1 -Name "My Game"
  pwsh .frogbox/scripts/tracker.ps1             # upgrade to the pinned release, keeping the name
  pwsh .frogbox/scripts/tracker.ps1 -Disable    # stop reporting (hooks stay, do nothing)
#>
[CmdletBinding()]
param(
    [string]$Name,      # public alias shown on the dashboard; required the first time, never taken from the folder name
    [switch]$Disable,
    [switch]$Enable,
    [switch]$DryRun,
    [string]$Target,    # project root (default: the project this script belongs to)
    [string]$Ref,       # override the pinned release (gdt-vX.Y.Z)
    [string]$Source     # override the source repository (mirror or local clone, for testing)
)
$ErrorActionPreference = 'Stop'
. (Join-Path $PSScriptRoot 'FrogBox.Common.ps1')
if (-not $Target) { $Target = Get-FrogBoxProjectRoot }

$pinFile = Join-Path (Split-Path -Parent $PSScriptRoot) 'integrations/gamedevtracker.json'
$pin = Get-Content -LiteralPath $pinFile -Raw | ConvertFrom-Json
if (-not $Ref) { $Ref = [string]$pin.ref }
if (-not $Source) { $Source = [string]$pin.source }
if ($Ref -notmatch '^gdt-v\d+\.\d+\.\d+$') { Write-Host "FAILED: '$Ref' is not a GameDevTracker release tag (gdt-vX.Y.Z)."; exit 1 }
if (-not (Get-Command git -ErrorAction SilentlyContinue)) { Write-Host 'FAILED: git is not available.'; exit 1 }

$tmp = Join-Path ([IO.Path]::GetTempPath()) ('frogbox-gdt-' + [guid]::NewGuid().ToString('N').Substring(0, 8))
try {
    Write-Host "Fetching GameDevTracker $Ref ..."
    $ErrorActionPreference = 'Continue'
    & git -c advice.detachedHead=false clone --quiet --depth 1 --branch $Ref $Source $tmp 2>&1 | Out-Null
    $cloned = ($LASTEXITCODE -eq 0)
    $ErrorActionPreference = 'Stop'
    if (-not $cloned) { Write-Host "FAILED: could not fetch $Ref (network or repository access). Nothing changed; retry later."; exit 1 }
    $installer = Join-Path $tmp 'tools/install.ps1'
    if (-not (Test-Path -LiteralPath $installer)) { Write-Host "FAILED: $Ref has no tools/install.ps1."; exit 1 }
    $p = @{ Target = $Target }
    if ($Name) { $p.PublicName = $Name }
    if ($Disable) { $p.Disable = $true }
    if ($Enable) { $p.Enable = $true }
    if ($DryRun) { $p.DryRun = $true }
    & $installer @p
    $code = $LASTEXITCODE
} finally {
    if (Test-Path -LiteralPath $tmp) { Remove-Item -LiteralPath $tmp -Recurse -Force -ErrorAction SilentlyContinue }
}
exit $code
