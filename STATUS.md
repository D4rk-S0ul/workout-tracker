# Status

<!-- Rewritten (not appended) at every session end. At most 60 lines. The only file a new
     session reads besides AGENTS.md. History lives in git, steps in steps.json. -->

Last session: 2026-12-23.

## Where we stand

- All staged steps in `steps.json` now pass (tier 1): 0.1–0.6, M0, progression-engine
  1.1–1.6, and persistence-migrations 2.1–2.5. Full `swift test` runs 95 tests with
  0 failures (WorkoutCoreTests 83, WorkoutStoreTests 12).
- Persistence (`WorkoutStore`) uses GRDB 7.12.1: GRDB 6.29.3 failed to link on Linux
  (`sqlite3_snapshot_*` absent from system SQLite without `SQLITE_ENABLE_SNAPSHOT`);
  GRDB 7 defines `SQLITE_DISABLE_SNAPSHOT` on Linux.
- Schema v1 has `plans` and `session_logs`, keyed by UUID with `schema_version` and JSON
  `payload`. The versioned migration runner records each migration once and re-runs as a
  no-op.
- `GRDBPlanRepository` and `GRDBSessionLogRepository` sit behind protocols. Logs persist
  value- and byte-identically, stay unchanged when plans are edited or deleted, and a
  test-only v2 table rebuild preserves them; a failing v2 migration rolls back to v1.
- CI check job 51287169354 on pinned `ubuntu-24.04` was green in 75 s (≤ 5 min budget).
- Toolchain unchanged: xtool 2.0.0-beta.5 pin, device budget 2/2 consumed, host 7.7 GiB
  (`taskset -c 0,1`, scratch on /home).

## What changed

- Step 2.1 (`29a4f76`): `WorkoutStoreTests` target, `StoreBudgetTests`, GRDB requirement
  7.x (resolved 7.12.1; `Package.resolved` is gitignored).
- Step 2.2 (`982072a`): `WorkoutStore.swift` schema v1 migration runner; `StoreMigrationTests`.
- Step 2.3 (`6a2cd4a`): `PlanRepository.swift`; `PlanRepositoryTests`.
- Step 2.4 (`f3a8961`): `SessionLogRepository.swift`; `SessionLogStoreTests`.
- Step 2.5 (`55774f6`): `MigrationLogSafetyTests`.
- No criteria weakened, no new ADR.

## Next step

- `steps.json` has no pending steps left. After this PR merges, stage the next component
  (`/not-vibing:stage`) — remaining open components include timer-timestamps,
  in-app-timer, sharing-backup, app-shell, localization.

## Waiting for the user

- Review/merge the draft PR for `stage-persistence-migrations` once CI on the final head
  is green.
