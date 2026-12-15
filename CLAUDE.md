# Maintaining the FrogBox Unity Starter Pack

This repository is the reusable pack, **not a game and not a Unity project**. Owner approval in conversation is required for scope; keep changes small.

- Payload: `pack/core` (managed, mirrors the target repo), `pack/seed` (project-owned starters), `pack/merge` (blocks/JSON), `modules/<name>/files`. The installer discovers files by folder; there is no file list to maintain.
- Never add: a Unity project, ProjectSettings, package manifests, a fixed Unity version or render pipeline, scenes, gameplay, paid assets, new dependencies.
- PowerShell must run on Windows PowerShell 5.1 and PowerShell 7: ASCII only, no `??`/ternary/`-AsHashtable`, no `$IsWindows`.
- C# modules: independent (no module references another), own asmdef, pipeline-agnostic, never throw on missing assets/audio; guard version-specific APIs with `UNITY_x_y_OR_NEWER`.
- Keep `.frogbox/CLAUDE.shared.md` concise - it loads into every session of every game.
- GameDevTracker: `.frogbox/integrations/` stays documentation-only until its protocol exists.
- Before committing: `pwsh -NoProfile -File tools/Test-Pack.ps1` must pass. Bump `VERSION` and `CHANGELOG.md` for any payload change. Report what was and was not verified (Unity compile/builds cannot run in Claude Code Web).
