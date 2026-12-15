<#
.SYNOPSIS
  Report this project's Unity version, render pipeline, input handling and whether a matching editor is installed.
.EXAMPLE
  pwsh .frogbox/scripts/detect.ps1
  pwsh .frogbox/scripts/detect.ps1 -Json
#>
[CmdletBinding()]
param(
    [switch]$Json,
    [string]$UnityPath
)
$ErrorActionPreference = 'Stop'
. (Join-Path $PSScriptRoot 'FrogBox.Common.ps1')

$root = Get-FrogBoxProjectRoot
$info = Get-UnityProjectInfo $root
$editor = Find-UnityEditor $info.UnityVersion $UnityPath
$info | Add-Member -NotePropertyName EditorPath -NotePropertyValue $editor.Path
$info | Add-Member -NotePropertyName EditorOpen -NotePropertyValue (Test-UnityProjectOpen $root)

if ($Json) {
    $info | ConvertTo-Json -Depth 5
} else {
    Write-Host "Project root    : $($info.ProjectRoot)"
    Write-Host "Unity project   : $($info.IsUnityProject)"
    Write-Host "Unity version   : $($info.UnityVersion)"
    Write-Host "Product         : $($info.ProductName) ($($info.CompanyName)) v$($info.BundleVersion)"
    Write-Host "Render pipeline : $($info.RenderPipeline)"
    foreach ($e in $info.PipelineEvidence) { Write-Host "                  - $e" }
    Write-Host "Input handling  : $($info.InputHandling)"
    Write-Host "FrogBox pack    : $($info.PackVersion)"
    if ($editor.Path) { Write-Host "Editor          : $($editor.Path)" }
    else {
        Write-Host "Editor          : NOT FOUND for $($info.UnityVersion) (install it via Unity Hub, or set FROGBOX_UNITY_EDITOR)"
        foreach ($s in $editor.Searched) { Write-Host "                  searched: $s" }
    }
    if ($info.EditorOpen) { Write-Host "Note            : the project is open in the Unity Editor (close it before batch runs)" }
}
if (-not $info.IsUnityProject) { exit 1 }
