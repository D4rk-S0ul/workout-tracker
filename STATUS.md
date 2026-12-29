# Status

<!-- Rewritten (not appended) at every session end. At most 60 lines. The only file a new
     session reads besides AGENTS.md. History lives in git, steps in steps.json. -->

Last session: 2026-12-29.

## Where we stand

- Steps 0.1–0.6, M0, progression-engine 1.1–1.6, persistence-migrations 2.1–2.5 and
  sharing-backup 3.1–3.5 all pass (tier 1). Full `swift test` runs 121 tests with 0
  failures (WorkoutCoreTests 83, WorkoutStoreTests 38).
- Sharing and backup packages are file-based UTF-8 JSON with no backend (ADR 0002);
  the user accepted the single-file package choice. Share-sheet/document-picker UI
  wiring waits for the observed `app-shell` component.
- Toolchain unchanged: xtool 2.0.0-beta.5 pin, device budget 2/2 consumed (M0 sessions),
  host 7.7 GiB (`taskset -c 0,1`, scratch on /home).

## What changed

- 3.1: `SharedPlanCodec` UTF-8 JSON envelope (`schemaVersion` 1 + `plan`) refuses empty,
  truncated, malformed, unsupported-version files; `sharedPlanData(id:)` excludes logs.
- 3.2: `PrescriptionRange`/`IntPrescription` allow fixed or inclusive-range set count,
  reps and rest; fixed values keep plain JSON numbers; plan schema v2 accepts v1 plans
  unchanged; invalid ranges refused by validation/decode; unresolved ranges make
  `SessionLog.start` throw; seeded v1 plan/log payload bytes unchanged after migration.
- 3.3: `PlanImporter` requires an explicit in-range pick for every range (missing picks
  list every unpicked range), refuses out-of-bounds/non-integer/unknown picks, stores
  picks on ranges, and lets stored picks change within the same bounds.
- 3.4: versioned `AdjustmentSettings` behind `AdjustmentSettingsRepository`; migration
  `v2_adjustment_settings` adds one settings row leaving plans/logs byte-identical;
  malformed/unsupported payloads throw typed errors.
- 3.5: versioned full backup carries raw plan/log/settings payloads; restore validates
  before writing and replaces everything in one transaction (failure rolls back).
- Added tests: `SharingConformanceTests` (5), `PlanRangeTests` (5),
  `PlanImportPickingTests` (7), `SettingsPersistenceTests` (5), `BackupRestoreTests` (4);
  no criteria weakened.

## Next step

- Review and merge `step-3.1-sharing-conformance` via a draft PR, then choose the next
  stage (observed UI / app-shell wiring needs device or user eyes).

## Waiting for the user

- Okay to commit steps 3.1–3.5 (currently all uncommitted on the branch) and open the
  draft PR. Each step is meant to have its own commit; the working tree changes overlap,
  so say whether to split them into per-step commits or use one sharing-backup commit.
