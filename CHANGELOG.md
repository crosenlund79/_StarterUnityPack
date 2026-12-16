# FrogBox Unity Starter Pack - changelog

Pack versions (`VERSION`) are independent of game versions. Tag releases `vX.Y.Z` on `main`.

## [1.3.0] - 2026-12-16
- **Dev Center conventions** (M012), canonical in GameDevTracker `docs/DEVELOPMENT_CONVENTION.md`:
  - commission headline at the start of every commission (`frogbox-milestone` skill, CONVENTIONS);
  - `docs/MILESTONES.md` seed gains a `## Planned` section (owner-named milestones only; the Dev Center shows Current and the next planned entries);
  - optional artwork `.frogbox/icon.png` and `.frogbox/gameplay.jpg` from existing material (project-owned).
- Status reporting pinned to GameDevTracker `gdt-v0.2.4` (encrypted commission headline). Projects with reporting move to it on the next pack upgrade; existing `docs/MILESTONES.md` files are project-owned and never overwritten.

## [1.2.0] - 2026-12-15
- **Mandatory GitHub convention** (M008) in the shared guidelines (`## Git (mandatory)`):
  - work only in a GitHub-connected clone;
  - before the first edit, a one-line sync check (repository, branch, local changes, ahead/behind);
  - fast-forward when safe; stop on divergence;
  - never overwrite local work or force-push;
  - commit and push completed commissions.

  Canonical text: GameDevTracker `docs/DEVELOPMENT_CONVENTION.md`.
- Status reporting pinned to GameDevTracker `gdt-v0.2.3`. An interrupted or killed `check.ps1`/`build.ps1` is recorded as `aborted`, never as a failure, and never replaces a verified result. Projects with reporting move to it on the next pack upgrade.
- Integrations README links the GameDevTracker operations handover (everyday use, onboarding games and machines).

## [1.1.2] - 2026-12-15
- Operational rollout (M007): the machine setup links the GameDevTracker machine setup (token per machine; none needed on the web). The README and integrations README describe the standard web startup. Tracker pin unchanged (`gdt-v0.2.2`).

## [1.1.1] - 2026-12-15
- Status reporting pinned to GameDevTracker `gdt-v0.2.2`. Its `CLAUDE.md` block carries the standard Claude Code on the web startup: attach the tracker repository once, then flush. Projects with reporting move to it on the next pack upgrade.
- Integrations README: the web startup.

## [1.1.0] - 2026-12-15
- GameDevTracker status reporting (milestone M004), optional per project:
  - `.frogbox/integrations/gamedevtracker.json` pins the tracker release (`gdt-v0.2.1`).
  - `.frogbox/scripts/tracker.ps1` installs, upgrades, disables or enables it with that release's own installer. Nothing is vendored and no token is needed.
- `install.ps1 -TrackerName "<public alias>"` installs reporting together with the pack. Upgrades move an installed tracker to the pinned release.
- `check.ps1` and `build.ps1` record their own compile, test and build results when the project has reporting and Claude runs them. Exit codes: 0 succeeded, 3 not run, other failed. Dry runs are never recorded.
- Docs: shared guidelines, the `frogbox-build` skill, BUILD, CONVENTIONS and the integrations README.
- Distribution: `main` carries the latest release, and releases are tagged `vX.Y.Z`.

## [1.0.0] - 2026-12-15
- First release (milestone M001).
- Core: shared `CLAUDE.shared.md`, skills `frogbox-build` / `frogbox-milestone` / `frogbox-pack`, credential deny rules.
- PowerShell automation: Unity version / render pipeline / input detection, headless compile check, headless builds with preserved, pinnable builds and rollback, pack self-update.
- Editor-only build runner (`Assets/FrogBox/Editor`).
- Installer/upgrader: dry run, hash-based conflict detection, managed blocks for `.gitignore` and `CLAUDE.md`, JSON merge for `.claude/settings.json`, idempotent, module add/remove.
- Optional modules: graphics-presets, perf-overlay (F9), audio-volume, audio-loader, settings.
- Docs: conventions (milestones, versioning, releases, rollback), build, modules, machine setup; reserved GameDevTracker integration point.
