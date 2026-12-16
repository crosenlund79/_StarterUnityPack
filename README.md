# FrogBox Unity Starter Pack

Reusable development infrastructure for FrogBox Games Unity projects: shared Claude guidelines and skills, Windows PowerShell build automation, milestone/versioning/release conventions, build preservation for rollback, Unity Git exclusions and optional runtime modules.

**This is not a Unity project.** Create the project with Unity Hub (your Unity version, template and render pipeline), then apply this pack. The pack never imposes a Unity version, ProjectSettings, package manifest, render pipeline, scenes or gameplay code, and it never upgrades Unity, installs packages or changes the pipeline.

Pack version: see [`VERSION`](VERSION) - [`CHANGELOG.md`](CHANGELOG.md). Versioned independently of the games that use it.

## What gets installed

| Target path | Class | Contents |
| --- | --- | --- |
| `.frogbox/CLAUDE.shared.md` | managed | Concise shared Claude guidelines |
| `.frogbox/scripts/` | managed | `detect`, `check` (compile), `build`, `builds` (list/pin/rollback), `update-pack`, `tracker` |
| `.frogbox/docs/` | managed | [Conventions](pack/core/.frogbox/docs/CONVENTIONS.md), [Build](pack/core/.frogbox/docs/BUILD.md), [Modules](pack/core/.frogbox/docs/MODULES.md), [Machine setup](pack/core/.frogbox/docs/MACHINE_SETUP.md) |
| `.frogbox/integrations/` | managed | GameDevTracker status reporting: pinned release and how to enable it ([README](pack/core/.frogbox/integrations/README.md)) |
| `.frogbox/install.json` | state | Installed pack version, modules, file hashes - commit it |
| `.claude/skills/frogbox-*` | managed | Skills: `frogbox-build`, `frogbox-milestone`, `frogbox-pack` |
| `Assets/FrogBox/Editor/` | managed | Editor-only headless build runner (asmdef `FrogBox.Editor`) |
| `CLAUDE.md` | seed + block | Project instructions; a marked block imports the shared guidelines |
| `docs/PROJECT_BRIEF.md`, `docs/MILESTONES.md`, `docs/BACKLOG.md`, `CHANGELOG.md` | seed | Project-owned starting docs |
| `.gitignore` | block | Unity exclusions in a marked block, existing lines kept |
| `.claude/settings.json` | merge | Deny rules for credential files, existing settings kept |

- **managed** - pack-owned. Upgraded when unmodified; if edited locally it is reported as a conflict and kept (new version saved to `.frogbox/conflicts/`). `-Force` replaces it after backing it up to `.frogbox/backup/`.
- **seed** - created only if missing, never overwritten.
- **block / merge** - only the FrogBox-marked block or missing entries are touched.

Optional modules (never installed automatically): `graphics-presets`, `perf-overlay` (F9), `audio-volume`, `audio-loader`, `settings` - see [MODULES.md](pack/core/.frogbox/docs/MODULES.md).

## Install (new or existing Unity repository)

Prerequisites: [one-time machine setup](pack/core/.frogbox/docs/MACHINE_SETUP.md) (Git, PowerShell, Unity Hub, Claude Code). Unity does not need to be running; nothing is built.

```powershell
git clone --depth 1 --branch main https://github.com/crosenlund79/_StarterUnityPack "$env:TEMP\frogbox-unity-pack"   # or --branch v1.3.0 for an exact release
cd C:\Dev\MyGame                                   # Unity project root (Assets/, ProjectSettings/)
& "$env:TEMP\frogbox-unity-pack\install.ps1" -Target . -TrackerName "My Game" -DryRun     # preview
& "$env:TEMP\frogbox-unity-pack\install.ps1" -Target . -TrackerName "My Game"             # apply
& "$env:TEMP\frogbox-unity-pack\install.ps1" -Target . -Module perf-overlay,audio-volume   # optional modules
git status; git add -A; git commit -m "Apply FrogBox Unity Starter Pack"
```
The shared guidelines (`.frogbox/CLAUDE.shared.md`) include the mandatory GitHub convention: one sync check before the first edit, fast-forward only, never overwrite local work, push completed commissions. `-ListModules` lists modules. Exit codes: `0` ok, `1` error, `2` completed with conflicts. Re-running is safe and changes nothing when already current.

`-TrackerName "<public alias>"` also installs FrogBox status reporting (GameDevTracker) at the release pinned by this pack version; leave it out to skip reporting. Afterwards every `claude` session reports itself, and `check.ps1`/`build.ps1` record their results with no extra commands. In Claude Code on the web, Claude attaches the tracker repository once and flushes on its first turn, with no setup. See [integrations/README.md](pack/core/.frogbox/integrations/README.md).

**Releases:** `main` carries the latest release; each release is tagged `vX.Y.Z` (see the CHANGELOG). Use a tag for a reproducible install or upgrade.

## Upgrade / add or remove modules (from inside the game repository)

```powershell
pwsh -File .frogbox/scripts/update-pack.ps1 -DryRun
pwsh -File .frogbox/scripts/update-pack.ps1                         # latest main
pwsh -File .frogbox/scripts/update-pack.ps1 -Ref v1.3.0             # pinned pack version
pwsh -File .frogbox/scripts/update-pack.ps1 -Module settings
pwsh -File .frogbox/scripts/update-pack.ps1 -RemoveModule perf-overlay
```
Equivalent from a pack checkout: `upgrade.ps1 -Target <repo>`. Where status reporting is installed, an upgrade also moves it to the release the new pack version pins.

## Using Claude

```powershell
cd C:\Dev\MyGame
claude
```
Claude loads `CLAUDE.md` -> shared guidelines + project brief, and has the `frogbox-build`, `frogbox-milestone` and `frogbox-pack` skills. In any Unity repository (local or Claude Code Web) you can ask: *"Apply the FrogBox Unity pack from https://github.com/crosenlund79/_StarterUnityPack"* - the steps Claude follows are in [`frogbox-pack/SKILL.md`](pack/core/.claude/skills/frogbox-pack/SKILL.md) (shallow clone to a temp folder, dry run, apply, report conflicts; installs a session-local PowerShell 7 on Linux if `pwsh` is missing). Compile checks and builds need Unity, so in Claude Code Web they are reported as NOT RUN.

## Build automation

```powershell
pwsh -File .frogbox/scripts/detect.ps1          # Unity version, render pipeline, input handling, editor path
pwsh -File .frogbox/scripts/check.ps1           # headless compile check
pwsh -File .frogbox/scripts/build.ps1           # Win64 build -> Builds/Win64/<stamp>_v<version>_<commit>/
pwsh -File .frogbox/scripts/builds.ps1          # list; -Pin / -SetLatest for rollback
```
Details: [BUILD.md](pack/core/.frogbox/docs/BUILD.md).

## Repository layout (this pack)

```
install.ps1 / upgrade.ps1    installer engine and upgrade wrapper
VERSION / CHANGELOG.md       pack version and history
pack/core/                   managed files (mirrors target layout)
pack/seed/                   project-owned starter docs
pack/merge/                  .gitignore block, .claude/settings.json rules
modules/<name>/              module.json + files/ (mirrors target layout)
tools/Test-Pack.ps1          self-test (fake Unity projects; no Unity needed)
```
Maintainers: see [`CLAUDE.md`](CLAUDE.md).
