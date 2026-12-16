---
name: frogbox-milestone
description: Start, track and close a FrogBox milestone (M###) - record owner-approved scope, keep to it, deliver with essential checks, update changelog/version only on approval, and give the standard report. Use when the owner approves, asks about, or wants to close a milestone or release.
---

# FrogBox milestone workflow

Files: `docs/MILESTONES.md` (current + history), `docs/BACKLOG.md`, `CHANGELOG.md`, conventions in `.frogbox/docs/CONVENTIONS.md`.

## Start
1. Confirm the owner approved the milestone in this conversation. A proposal, backlog item or doc entry is not approval.
2. Record it under **Current** in `docs/MILESTONES.md`: ID, title, status `Approved`/`In progress`, scope, out of scope, acceptance (what the owner will test), target version, build required (target).
3. With status reporting installed: `bash .claude/gdt/gdt.sh headline "M008 - <title>"` (id and title only; best-effort).
4. Restate scope and acceptance in one short paragraph. Ask only if something blocks the work.

## During
- Implement only the recorded scope; keep changes small and preserve working behaviour.
- Put unrelated findings in `docs/BACKLOG.md` (date, observation, context) and move on.
- If scope, risk or dependencies grow materially, stop and ask.
- Commit coherent steps on the working branch.

## Deliver
1. Compile check (`frogbox-build` skill). Build only if the milestone requires it.
2. Set status `Delivered`, add a `CHANGELOG.md` line under `[Unreleased]`.
3. Report: changed | verification (passed / failed / NOT RUN + why) | incomplete items | backlog additions | owner test checklist (3-6 bullets tied to acceptance).

## Accept / release (owner decides)
- On owner acceptance: status `Accepted`, move the entry to History.
- Keep `## Planned` in `docs/MILESTONES.md` to the milestones the owner has named (remove the one that became Current). Never invent future milestones.
- Only if the owner approves a release: bump `bundleVersion` in `ProjectSettings/ProjectSettings.asset` (edit that single line), move `[Unreleased]` to `[x.y.z] - date`, commit, release build, `builds.ps1 -Pin <name>`, then an annotated tag `vX.Y.Z` if the owner approves tagging.
