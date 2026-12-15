# FrogBox conventions (pack-managed)

## Documentation structure

| Path | Owner | Purpose |
| --- | --- | --- |
| `CLAUDE.md` | project | Project-specific Claude rules; imports the shared block below. |
| `.frogbox/CLAUDE.shared.md` | pack | Shared FrogBox guidelines (imported via a managed block in `CLAUDE.md`). |
| `docs/PROJECT_BRIEF.md` | project | Confirmed game facts and decisions. |
| `docs/MILESTONES.md` | project | Current approved milestone + history. |
| `docs/BACKLOG.md` | project | Deferred findings; never implicit authorization. |
| `CHANGELOG.md` | project | Player-facing changes per version. |
| `.frogbox/docs/*` | pack | Conventions, build, modules, machine setup. |
| `.frogbox/install.json` | pack | Installed pack version, modules and file hashes (commit it). |

Pack-owned files are replaced on upgrade; project-owned files are never overwritten.

## Milestones
- IDs `M001`, `M002`, ... Statuses: `Proposed` -> `Approved` -> `In progress` -> `Delivered` -> `Accepted` (or `Rejected` / `Parked`).
- Only the owner approves, in conversation. Claude records the approval in `docs/MILESTONES.md` (scope, out of scope, acceptance, target version, whether a build is required).
- One active milestone at a time. Discoveries go to `docs/BACKLOG.md`.
- Delivered = compiles, smoke-checked, build produced if required, report given. Accepted = owner tested it.

## Versioning
- Game version = `PlayerSettings.bundleVersion` (Player Settings > Version; `bundleVersion:` in `ProjectSettings/ProjectSettings.asset`). Builds are named from it.
- `MAJOR.MINOR.PATCH`; `0.x` until first public release. Accepted milestone -> MINOR bump; fixes only -> PATCH.
- Bump the version only when the owner accepts a release, and in the same commit add the `CHANGELOG.md` entry.
- The pack itself has its own version (`.frogbox/install.json` -> `packVersion`), independent of the game.

## Releases
1. Owner accepts the milestone and approves the release.
2. Bump `bundleVersion`, update `CHANGELOG.md`, commit.
3. `build.ps1` (release, not `-Development`); then `builds.ps1 -Pin <name>` so it is never pruned.
4. Annotated tag `vX.Y.Z` on that commit (owner approval required; never move or delete tags).

## Branches and checkpoints
- `main` plus one working branch (Claude's assigned branch); never more than three without approval.
- Checkpoints are tags (`vX.Y.Z`, `backup-YYYYMMDD`), created only with owner approval.
- Merges into `main` only with owner approval.

## Rollback
- **Builds:** every successful build stays in `Builds/<Target>/<stamp>_v<version>_<commit>/` with `build-info.json`. Failed builds never replace earlier ones. Run an older folder directly, or `builds.ps1 -SetLatest <name>`. Default retention: newest 5 + pinned.
- **Code:** `git revert` the offending commits, or branch from a release tag. Never rewrite published history.
- **Pack:** `.frogbox/backup/<stamp>/` holds files replaced with `-Force`; earlier pack versions via `update-pack.ps1 -Ref vX.Y.Z`.

## Instruction separation
- Shared guidance lives only in `.frogbox/CLAUDE.shared.md`; project rules only in `CLAUDE.md` (outside the managed block).
- Personal, uncommitted notes: `CLAUDE.local.md` (gitignored).

## Integrations
GameDevTracker status reporting is optional per project: `.frogbox/integrations/README.md`. Installed, it reports sessions, commission completion, compile checks, tests and builds automatically. It is best-effort and never blocks work.
