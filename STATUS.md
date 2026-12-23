# Status

<!-- Rewritten (not appended) at every session end. At most 60 lines. The only file a new
     session reads besides AGENTS.md. History lives in git, steps in steps.json. -->

Last session: 2026-12-23.

## Where we stand

- All staged steps in `steps.json` now pass (tier 1): 0.1–0.6, M0, and progression-engine
  1.1–1.6. Full `swift test` runs 83 tests with 0 failures.
- Steps 1.5 and 1.6 landed on `progression-engine-1.5-1.6` (`1a71f0d`, `b3fa215`).
- Progression engine generates the 14-week/42-day schedule from rules; the new load layer
  resolves working kg per Plan-sheet formulas, Notes `Referenzwerte` mapping (Start weeks
  1–5, Tag 15 weeks 6–10, Tag 30 weeks 11–14), and 0.5 kg rounding:
  - Klimmzug: % × total-load 1RM − reference-day bodyweight.
  - Bankdrücken: % × 1RM.
  - Finger: % × (reference-day bodyweight + 7s-Max added) − bodyweight, per grip.
- Missing lift/finger references, unresolved `?` and test-day loads throw typed errors.
  `ProgressionPlanBuilder` emits a validated 14-week `Plan` (absolute kg working sets,
  flagged test days without guessed sets) that round-trips through `PlanCodec` with schema
  version 1.
- `ProgressionLoadResolver.resolveAdjustedLift` composes the existing adjustment rule
  before kg resolution: 2 consecutive missed training days lower the generated percent by
  5 pp (non-cumulative, test-day reset, active only global AND per-plan), matching
  hand-computed sheet values.
- Toolchain unchanged: xtool 2.0.0-beta.5 pin, device budget 2/2 consumed, host 7.7 GiB
  (`taskset -c 0,1`, scratch on /home).

## What changed

- Step 1.5 (`1a71f0d`): `ProgressionLoads.swift`, `ProgressionReferenceFixture.swift`,
  `ProgressionIntegrationTests.swift`; `steps.json` 1.5 pass.
- Step 1.6 (`b3fa215`): `ProgressionAdjustedLoads.swift`, `ProgressionAdjustmentTests.swift`;
  `steps.json` 1.6 pass.
- No criteria weakened, no new measurements, no ADR.

## Next step

- `steps.json` has no pending steps left. After this PR merges, stage the next component
  (`/not-vibing:stage`) — remaining open components include persistence-migrations,
  timer-timestamps, in-app-timer, sharing-backup, app-shell, localization.

## Waiting for the user

- Review/merge the draft PR for `progression-engine-1.5-1.6` once CI is green.
