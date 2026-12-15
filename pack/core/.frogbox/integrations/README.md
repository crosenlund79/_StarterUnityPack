# Integrations (reserved, pack-managed)

This folder is the reserved integration point for **GameDevTracker**, FrogBox's future cross-environment commission and build status reporting.

Current state: **not implemented.** There is no protocol, no hook and no network reporting. No script in this pack calls anything here.

When GameDevTracker defines its interface, a future pack version will add the integration in this folder and document how it is enabled per project. Existing local data it may use, without any promise of format:
- `Builds/<Target>/<build>/build-info.json` (written by `build.ps1`)
- `docs/MILESTONES.md`
- `.frogbox/install.json`

Do not add placeholder hooks or project-specific reporting code here.
