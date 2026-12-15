# Build automation (pack-managed)

All scripts run from the repository root with Windows PowerShell 5.1 or PowerShell 7 (`pwsh`). They detect the project's Unity version from `ProjectSettings/ProjectVersion.txt`, find that editor via Unity Hub, and never install or upgrade Unity or packages. Close the Unity Editor first: batch mode cannot open a project that is already open.

| Command | Purpose |
| --- | --- |
| `pwsh -File .frogbox/scripts/detect.ps1 [-Json]` | Unity version, render pipeline, input handling, editor location. |
| `pwsh -File .frogbox/scripts/check.ps1` | Headless compile check. `-Tests EditMode` runs Test Framework tests if the project has them. |
| `pwsh -File .frogbox/scripts/build.ps1` | Headless build (default `-Target Win64`). `-Development`, `-Label x`, `-Keep 5`, `-DryRun`. |
| `pwsh -File .frogbox/scripts/builds.ps1` | List builds; `-Pin`, `-Unpin`, `-SetLatest` (rollback). |
| `pwsh -File .frogbox/scripts/update-pack.ps1` | Upgrade the pack / add modules (`-DryRun` first). |
| `pwsh -File .frogbox/scripts/tracker.ps1 -Name "<alias>"` | Install or upgrade status reporting (GameDevTracker) at the pinned release. |

(`powershell -ExecutionPolicy Bypass -File ...` works the same on machines without `pwsh`.)

## Exit codes
`0` success, `1` failed, `3` not run (editor missing or project open). With status reporting installed, runs started by Claude record these as succeeded / failed / not run (dry runs are not recorded). `check.ps1`/`build.ps1` print a short summary of compiler errors and `[FrogBox]` lines; full logs are in `Logs/frogbox/`.

## Builds
- Output: `Builds/<Target>/<yyyyMMdd-HHmmss>_v<bundleVersion>_<commit>[_dev][_label]/` with the player, `build.log` and `build-info.json` (version, commit, Unity version, pipeline, duration, size).
- Built in `_staging` and moved into place only on success; failed builds leave earlier builds untouched and keep their log in `_failed/`.
- `latest.txt` names the newest successful build. Retention: newest `-Keep` (default 5); pinned builds (`.pinned`) and `latest` are never pruned. `-Keep 0` keeps everything.
- Scenes: those enabled in Build Settings (`EditorBuildSettings.scenes`). Unity 6 Build Profiles with their own scene-list override are not handled specially; check the build log's scene count. The project's own player, quality and pipeline settings are used unchanged.
- The build runner is `Assets/FrogBox/Editor/FrogBoxBuildRunner.cs` (editor-only). Without it, Win64/Win32/Linux64/OSX release builds fall back to Unity's built-in `-build...Player` flags.
- Targets: `Win64`, `Win32`, `Linux64`, `OSX`, `WebGL`, `Android`, `iOS` - each needs that build support module installed in Unity Hub.

## Editor discovery order
`-UnityPath` > `FROGBOX_UNITY_EDITOR` (full path to the editor executable) > `FROGBOX_UNITY_EDITORS_DIR\<version>` > Unity Hub default and secondary install folders > editors registered in Unity Hub.

## Notes
- The first batch run of a fresh clone imports the whole project and can take a long time.
- Batch mode needs an activated Unity license on the machine (sign in to Unity Hub once).
