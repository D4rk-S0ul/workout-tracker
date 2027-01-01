# Status

<!-- Rewritten (not appended) at every session end. At most 60 lines. The only file a new
     session reads besides AGENTS.md. History lives in git, steps in steps.json. -->

Last session: 2027-01-01 (step 5.6 next-cycle suggestion and 1RM carry-over passes tier 1; draft PR #33 CI green).

## Where we stand

- `main` at `259aee6`: PR #32 merged 2026-12-31 (stage-1 shell plus stage-2 UI and the
  complete SPEC logic layer, step 5.4); CI run `53000294614` on `main` succeeded.
  PR #31 was closed as superseded.
- Branch `app-logic-repeat-day` (draft PR #33, pushed) holds bookkeeping, 5.5 and 5.6;
  CI passed on `36c2159` (`53120559711`, 1m40s) and `d61c4d3` (`53120789103`, 1m28s).
  - Step 5.5 passes tier 1: `SessionRepeat` creates a new in-progress log from a completed
    source with target snapshots and `repeatsSessionID`; adjustments count the latest
    attempt per scheduled day; 7 new tests.
  - Step 5.6 passes tier 1: `PlanCycle.nextCycleSuggestion`/`isCycleComplete` detects a
    finished cycle (latest final-day attempt completed) and suggests the next cycle;
    final-test 1RM comes from explicit `SessionLog.testResults` or actual sets (direct
    reps=1 or Brzycki; total-load lifts include bodyweight); `acceptNextCycleSuggestion`
    requires confirmation, restarts with a new cycle id/number, snapshots old references/
    carry-over unchanged, applies references with provenance and stores
    `PlanCycleCarryOver`; `PlanEditing.nextDay` skips carried-over start-test days while
    later test days stay scheduled; stale suggestions and unconfirmed calls are typed
    errors. 11 new tests.
  - Combined check: `taskset -c 0,1 swift test` -> 189 tests, 0 failures
    (WorkoutCoreTests 136, WorkoutStoreTests 45, WorkoutAppTests 8);
    `node tools/not-vibing/full-check.mjs` passed in 16 s on the step 5.6 working tree.
- Steps 0.1–0.6, M0, 1.1–1.6, 2.1–2.5, 3.1–3.6, 4.1, 5.1, 5.2, 5.5 and 5.6 pass on tier-1
  evidence. Step 5.3 is `pass: false`: UI work is paused pending the user's own
  screen/workflow sketches (Plan feedback deferred). Step 5.4 passes with 30 new tests;
  observed components `in-app-timer` and `localization` have no tier-1/2 evidence.
- UI triggers for repeat-day and next-cycle acceptance are not wired into the shell yet;
  logic is in `WorkoutCore`/`PlanEditing`.
- Toolchain facts (incl. anisette override, device registration expiry): `steps.json`
  M0. Host 7.7 GiB: cap Swift commands with `taskset -c 0,1`; test scratch is
  `~/.cache/workout-tracker-tests` (`WORKOUT_TEST_SCRATCH` override). SwiftUI bodies do
  not compile on Linux.

## What changed

- 5.6 next-cycle logic: `NextCycle.swift` (`PlanDayReference`, `PlanCycleCarryOver`,
  `NextCycleSuggestion`, completion/suggestion/accept/start-test-satisfied),
  `SessionLog.testResults` + `recordTestResult`, `Plan.cycleCarryOver`,
  `PlanCycleSnapshot` carry-over, `PlanEditing.nextDay` skip of satisfied start tests.
  Tests: `NextCycleTests` 8, `NextCycleStoreTests` 1, `NextCycleAppTests` 2.
- 5.5 repeat-day logic: `SessionLog.repeatsSessionID`, `SessionRepeat`,
  `AdjustmentApplication.matchingLog`. Tests: `SessionRepeatTests` 5,
  `SessionRepeatStoreTests` 1, `SessionRepeatAppTests` 1.
- 5.4 logic layer, bookkeeping reconciled in `STATUS.md`; no criteria weakened.

## Next step

- On user approval, mark PR #33 ready and merge steps 5.5 + 5.6 after review.

## Waiting for the user

- Review/approval of PR #33 (repeat-day + next-cycle logic, draft).
- UI/UX sketches/screen flows to replace the current app shell (Plan feedback deferred).
