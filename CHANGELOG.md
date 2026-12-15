# FrogBox Unity Starter Pack - changelog

Pack versions (`VERSION`) are independent of game versions. Tag releases `vX.Y.Z` on `main`.

## [1.0.0] - 2026-12-15
- First release (milestone M001).
- Core: shared `CLAUDE.shared.md`, skills `frogbox-build` / `frogbox-milestone` / `frogbox-pack`, credential deny rules.
- PowerShell automation: Unity version / render pipeline / input detection, headless compile check, headless builds with preserved, pinnable builds and rollback, pack self-update.
- Editor-only build runner (`Assets/FrogBox/Editor`).
- Installer/upgrader: dry run, hash-based conflict detection, managed blocks for `.gitignore` and `CLAUDE.md`, JSON merge for `.claude/settings.json`, idempotent, module add/remove.
- Optional modules: graphics-presets, perf-overlay (F9), audio-volume, audio-loader, settings.
- Docs: conventions (milestones, versioning, releases, rollback), build, modules, machine setup; reserved GameDevTracker integration point.
