# Integrations (pack-managed)

## GameDevTracker: FrogBox status reporting

Optional, per project. Once installed, every `claude` session in the repository reports automatically: session activity, commission completion, compile checks, tests and builds. Nothing is run by hand, and no token is stored in the repository. Reporting is best-effort: without network or a token, development goes on normally.

- **Pinned release:** `gamedevtracker.json` names the GameDevTracker release (`gdt-vX.Y.Z`) this pack version installs. A pack upgrade that moves the pin also upgrades the tracker.
- **Install** (once per project, from the repository root):
  ```powershell
  pwsh -NoProfile -File .frogbox/scripts/tracker.ps1 -Name "<public alias>" -DryRun
  pwsh -NoProfile -File .frogbox/scripts/tracker.ps1 -Name "<public alias>"
  ```
  Or, when installing the pack: `install.ps1 -Target <repo> -TrackerName "<public alias>"`. The public alias is what the dashboard shows. It is never taken from the folder or repository name. Review the changes with `git status`, then commit them.
- **What it adds:** `.claude/gdt/` (reporter and project config), the reporting hooks in `.claude/settings.json`, a short `FrogBox GDT` block in `CLAUDE.md` and a line in `.gitattributes`. Existing settings, hooks and instructions are kept.
- **Switch off / on:** `tracker.ps1 -Disable` or `-Enable`.
- **Compile, test and build results:** `check.ps1` and `build.ps1` report themselves when `.claude/gdt/` exists and Claude runs them (the session sets `GDT_SESSION_ID`). Run by hand outside Claude, they report nothing. Dry runs are never reported. Exit codes: 0 succeeded, 3 not run (Unity missing or project open), anything else failed.
- **Claude Code on the web:** there's no token in cloud sessions. On its first turn, Claude attaches the tracker repository once with push access and runs `bash .claude/gdt/gdt.sh flush`; later hooks publish on their own. The `FrogBox GDT` block in `CLAUDE.md` (tracker 0.2.2+) tells Claude to do this, so you don't need to ask. If attaching isn't possible, Claude doesn't retry, and work carries on.
- **Per machine (once):** the reporting token, set as the `FROGBOX_TRACKER_TOKEN` user environment variable. See the [GameDevTracker machine setup](https://github.com/crosenlund79/GameDevTracker/blob/main/docs/MACHINE_SETUP.md). Without it, sessions keep working and nothing is published.

- **Everyday use, onboarding and maintenance:** [GameDevTracker operations handover](https://github.com/crosenlund79/GameDevTracker/blob/main/docs/OPERATIONS.md). The dashboard is https://frogbox.games/dev/.

The protocol, installer and dashboard live in the GameDevTracker repository. This pack doesn't copy its files.
