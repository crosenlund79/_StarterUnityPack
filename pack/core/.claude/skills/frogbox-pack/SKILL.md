---
name: frogbox-pack
description: Install, upgrade or inspect the FrogBox Unity Starter Pack in a Unity repository, add or remove optional modules (graphics-presets, perf-overlay, audio-volume, audio-loader, settings), and resolve pack conflicts. Use when asked to apply, update or check the FrogBox pack or its modules.
---

# FrogBox Unity Starter Pack

Source: https://github.com/crosenlund79/_StarterUnityPack (versioned independently; `.frogbox/install.json` records the installed version, modules and file hashes). Installing or upgrading never needs Unity, never builds, and never touches ProjectSettings, Packages or the render pipeline.

## Already installed (`.frogbox/install.json` exists)
```
pwsh -NoProfile -File .frogbox/scripts/update-pack.ps1 -DryRun     # preview
pwsh -NoProfile -File .frogbox/scripts/update-pack.ps1             # apply (latest main)
pwsh -NoProfile -File .frogbox/scripts/update-pack.ps1 -Ref v1.0.0 # specific pack version
pwsh -NoProfile -File .frogbox/scripts/update-pack.ps1 -Module perf-overlay,settings
pwsh -NoProfile -File .frogbox/scripts/update-pack.ps1 -RemoveModule perf-overlay
```
Status reporting (GameDevTracker), only when the owner asks for it, with the public alias they give: `pwsh -NoProfile -File .frogbox/scripts/tracker.ps1 -Name "<alias>"` (`-DryRun` first). Upgrades keep an installed tracker at the release the pack pins.

## Not installed yet
Run from the Unity repository root (must contain `Assets/` and `ProjectSettings/ProjectVersion.txt`):
```
git clone --depth 1 --branch main https://github.com/crosenlund79/_StarterUnityPack <temp>/frogbox-unity-pack
pwsh -NoProfile -File <temp>/frogbox-unity-pack/install.ps1 -Target . -DryRun
pwsh -NoProfile -File <temp>/frogbox-unity-pack/install.ps1 -Target .
```
Add `-TrackerName "<alias>"` to both commands when the owner wants status reporting.
Use a temp folder outside the repository (e.g. `$env:TEMP` on Windows, the session scratchpad in Claude Code Web).

## No PowerShell (e.g. Claude Code Web on Linux)
Install PowerShell 7 locally for the session (no root package manager needed):
```
curl -sSL -o /tmp/pwsh.tgz https://github.com/PowerShell/PowerShell/releases/download/v7.4.6/powershell-7.4.6-linux-x64.tar.gz
mkdir -p /tmp/pwsh && tar -xzf /tmp/pwsh.tgz -C /tmp/pwsh && chmod +x /tmp/pwsh/pwsh
/tmp/pwsh/pwsh -NoProfile -File ...
```
If that is impossible, report it; do not copy files by hand (hashes and merges would be skipped).

## Reading the result
Exit 0 ok, 1 error, 2 completed with conflicts. Lines: `added`, `updated`, `merged`, `kept` (project-owned file left alone), `removed`, `CONFLICT`.
- **CONFLICT** on a pack-managed file: the local file was kept; the new version is in `.frogbox/conflicts/<path>`. Diff them. Move project-specific changes into project-owned files (`CLAUDE.md`, game code), then re-run with `-Force` (the local copy is backed up to `.frogbox/backup/<stamp>/`). Ask the owner before discarding their edits.
- Managed blocks (`.gitignore`, `CLAUDE.md` import) only replace text between the FrogBox markers.
- After applying: `git status`, run `check.ps1` if modules were added (or report NOT RUN), commit `.frogbox/`, `.claude/` (including `.claude/gdt/` when reporting was installed), `Assets/FrogBox/` (with `.meta` files once Unity created them) and merged files.
