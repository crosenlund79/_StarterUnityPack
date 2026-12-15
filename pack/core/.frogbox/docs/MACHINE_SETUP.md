# One-time machine setup (Windows) (pack-managed)

Do this once per development PC. Nothing here is project-specific.

1. **Git for Windows** - https://git-scm.com (includes Git Credential Manager for GitHub sign-in). Then:
   ```powershell
   git config --global core.longpaths true
   ```
2. **PowerShell 7** (recommended; Windows PowerShell 5.1 also works):
   ```powershell
   winget install --id Microsoft.PowerShell -e
   ```
   Allow local scripts once: `Set-ExecutionPolicy -Scope CurrentUser RemoteSigned`
3. **Unity Hub** - https://unity.com/download. Sign in and activate a license (batch mode needs it).
   Install each Unity version your projects use (`ProjectSettings/ProjectVersion.txt`), with the build support modules you build for (e.g. *Windows Build Support (IL2CPP)*, *Linux Build Support*). The scripts never install or upgrade Unity for you.
   Non-default install location? Either register it in Unity Hub, or set `FROGBOX_UNITY_EDITORS_DIR` (folder containing `<version>\Editor\Unity.exe`) or `FROGBOX_UNITY_EDITOR` (one exact `Unity.exe`):
   ```powershell
   [Environment]::SetEnvironmentVariable('FROGBOX_UNITY_EDITORS_DIR', 'D:\Unity\Editors', 'User')
   ```
4. **Claude Code** - native installer, then sign in:
   ```powershell
   irm https://claude.ai/install.ps1 | iex
   ```
5. **Daily workflow**
   ```powershell
   cd C:\Dev\MyGame
   claude
   ```
   Claude reads `CLAUDE.md` (which imports the shared FrogBox guidelines) and uses the `.frogbox/scripts` for compile checks and builds.

6. **Status reporting (optional, once per machine)** - projects with FrogBox status reporting publish only where the `FROGBOX_TRACKER_TOKEN` user environment variable is set (plus `FROGBOX_MACHINE`): see the [GameDevTracker machine setup](https://github.com/crosenlund79/GameDevTracker/blob/main/docs/MACHINE_SETUP.md). Without it, development is unaffected. Claude Code on the web needs no token: Claude attaches the tracker repository itself.

## Check the machine
```powershell
cd C:\Dev\MyGame
pwsh -File .frogbox/scripts/detect.ps1
```
It should show the project's Unity version and an `Editor :` path. `NOT FOUND` means that version is not installed (or not discoverable).

## Optional
- Git LFS for large binary assets - a per-project decision; the pack does not require it.
- Visual Studio / Rider with Unity support for C# editing.
