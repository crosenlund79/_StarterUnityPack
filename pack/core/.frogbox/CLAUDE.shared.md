# FrogBox shared Unity guidelines

Pack-managed (FrogBox Unity Starter Pack) - do not edit; put project rules in the project's `CLAUDE.md`, which wins on conflict.
Details on demand only: `.frogbox/docs/CONVENTIONS.md`, `BUILD.md`, `MODULES.md`.

## Priorities
- Deliver the approved milestone efficiently. Save tokens: read only what the task needs, grep logs instead of dumping them, keep replies short.
- The owner does gameplay testing. You do essential checks only: compile check, plus a build when the milestone needs one.
- No speculative systems, refactors, extra tests or guardrails beyond the scope.
- Preserve working functionality. Make small, reversible changes.

## Scope
- Work only on what the owner approved in conversation; `docs/MILESTONES.md` records it, it does not authorize.
- Out-of-scope findings go to `docs/BACKLOG.md`. If scope grows materially or requirements conflict, stop and ask.

## Unity
- Never change the Unity version, the render pipeline, or add/upgrade/remove packages (`Packages/manifest.json`) unless the owner explicitly asks.
- Prefer code over hand-editing scenes, prefabs and `ProjectSettings/*`; when unavoidable, keep YAML diffs minimal.
- Keep each asset's `.meta` with it; never delete or regenerate `.meta` files of existing assets (GUIDs hold references).
- Game code under `Assets/<Game>/`. `Assets/FrogBox/` and `.frogbox/` are pack-managed.
- Check pipeline and input handling with `.frogbox/scripts/detect.ps1`; keep code pipeline-agnostic unless the project needs otherwise.
- Missing optional assets or audio must never block gameplay: warn, fall back, continue.

## Verify
- Compile: `pwsh -NoProfile -File .frogbox/scripts/check.ps1`. Build: `pwsh -NoProfile -File .frogbox/scripts/build.ps1` (keeps earlier builds).
- Unity can't open the project while the Editor has it open; ask the owner to close it.
- Without Unity (e.g. Claude Code Web) report compile/build as NOT RUN. Never claim unverified results.
- Status reporting (`.claude/gdt/` present): `check.ps1` and `build.ps1` record their own results; run them directly, never inside `gdt run`.

## Git
- Commit finished work on the working branch with concise messages. Never force-push, rewrite history, delete branches/tags, merge or push to `main`, or tag a release without owner approval.
- Never commit `Library/`, `Temp/`, `Logs/`, `Builds/`, `UserSettings/`.

## Credentials
Never read, print or commit secrets (`.env`, keystores, license files, API keys). If one is tracked, stop and tell the owner.

## Task report
Changed | verification (compile/build: passed / failed / NOT RUN + why) | incomplete or failed items | backlog additions | short owner test checklist.
