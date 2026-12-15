---
name: frogbox-build
description: Compile-check or headless-build this Unity project with the FrogBox PowerShell scripts, list/pin/roll back builds, or detect the Unity version and render pipeline. Use when asked to verify compilation, make or roll back a build, or check project setup.
---

# FrogBox build and compile checks

Run from the repository root. Use `pwsh` if present, otherwise `powershell -ExecutionPolicy Bypass`.

1. **Detect** (cheap, run first when unsure): `pwsh -NoProfile -File .frogbox/scripts/detect.ps1`
   - `Editor : NOT FOUND` -> Unity for this project is not installed here. Do not install or upgrade Unity; report compile/build as NOT RUN.
   - Project open in the Editor -> ask the owner to close Unity, then continue.
2. **Compile check:** `pwsh -NoProfile -File .frogbox/scripts/check.ps1`
   - Exit 0 = clean. Exit 1 = read the printed `error CS....` lines, fix, re-run. Exit 3 = not run (state why).
   - Only add `-Tests EditMode` if the project already has tests and the task needs them.
3. **Build** (only when the milestone or owner asks): `pwsh -NoProfile -File .frogbox/scripts/build.ps1 [-Target Win64] [-Development] [-Label name]`
   - Success prints `SUCCEEDED: <folder>`; earlier builds are kept. Failure never touches earlier builds.
   - `-DryRun` shows the Unity command without running it.
4. **Builds/rollback:** `builds.ps1` lists; `-Pin <name>` keeps a build forever; `-SetLatest <name>` rolls back `latest.txt`.

## Rules
- Don't paste whole logs. The scripts print a summary; grep `Logs/frogbox/*.log` for `error CS|\[FrogBox\]|Error building` if more is needed.
- Status reporting: if `.claude/gdt/` exists, `check.ps1` and `build.ps1` record their own results (compile = check, `-Tests` = test, build). Run them directly, never through `gdt run`.
- Report exactly what ran: "compile check passed (Unity 6000.0.x)", "build failed: <reason>", or "NOT RUN: <reason>". Never imply a build or compile you did not run.
- First run on a fresh clone imports the whole project; allow it time (default timeouts: check 60 min, build 120 min).
- Do not change Player/Quality/Graphics settings, scenes in Build Settings, packages or the render pipeline to make a build pass without owner approval; report the blocker instead.
