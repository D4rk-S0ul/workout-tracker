# Status

<!-- Rewritten (not appended) at every session end. At most 60 lines. The only file a new
     session reads besides AGENTS.md. History lives in git, steps in steps.json. -->

Last session: 2026-12-31 (post-merge bookkeeping: PR #32 recorded as merged, PR #31 closed; repeat-day step 5.5 next).

## Where we stand

- `main` at `259aee6`: PR #32 merged 2026-12-31 (stage-1 shell plus stage-2 UI and the
  complete SPEC logic layer, step 5.4); CI run `53000294614` on `main` succeeded
  (`check`, 2026-12-31T16:34:18Z). PR #31 was closed as superseded.
- Steps 0.1–0.6, M0, 1.1–1.6, 2.1–2.5, 3.1–3.6, 4.1, 5.1 and 5.2 pass on tier-1
  evidence. Step 5.3 is `pass: false`: stage 2 was built/installed but the user's
  walkthrough ended unhappy with the current UI/UX; UI work is paused pending the
  user's own screen/workflow sketches (Plan feedback deferred).
- Step 5.4 (new `app-logic` component) passes on tier-1 evidence: all remaining
  SPEC.md logic implemented and covered by 30 new tests. Full suite 171 tests, 0 failures
  (WorkoutCoreTests 123, WorkoutStoreTests 43, WorkoutAppTests 5); `swift build` and
  `xtool dev build --ipa` exit 0 (IPA sha256 `32cafcaca9c0480488cca88d4dc3cc69aa6157d885c72eaa1d06893870a2bd29`).
- Step 5.5 (repeat a completed day without touching the plan) is staged in `steps.json`
  and being implemented on branch `app-logic-repeat-day`. Observed components
  `in-app-timer` and `localization` have no tier-1/2 evidence.
- Toolchain facts (incl. anisette override, device registration expiry): `steps.json`
  M0. Host 7.7 GiB: cap Swift commands with `taskset -c 0,1`; test scratch is
  `~/.cache/workout-tracker-tests` (`WORKOUT_TEST_SCRATCH` override). iOS build uses
  extracted xtool 2.0.0-beta.5 with `LD_LIBRARY_PATH=<swiftly 6.4.4>/usr/lib/swift/linux:<...>/pm/ManifestAPI`
  and, when provisioning, `XTL_OMNISETTE_URL=https://ani3.stikstore.app`; device install:
  `... dev run --usb`. SwiftUI bodies do not compile on Linux.

## What changed

- 5.4 logic layer in `WorkoutCore` (plus store tests): block/week progression with
  overrides/deload/compounding references (`PlanProgression`), exercise kinds, variants
  and superset/contrast groupings (`Plan`, `ExerciseVariants`), reference records/test
  proposals/confirmation-gated updates (`References`), cycle restart and history
  (`PlanCycles`), immutable log targets + actuals/skip/note/resume/cycle and adjustment
  metadata (`SessionLog`), adjustment application/marking (`AdjustmentApplication`),
  timestamp-driven exercise timer/cues/failure capture (`ExerciseTimer`), rest
  notification/Live Activity payloads with 8h stale handling (`TimerPayloads`),
  previous-performance and estimated-1RM history (`TrainingHistory`),
  bodyweight+added/negative added load resolution (`LoadResolution`), expanded settings
  (`AdjustmentRules`), and backward-compatible validation/sharing/backup with legacy
  v1/v2 plan, v1 log and v1 settings decoding.
- New tests: `PlanLogicTests` 11, `LoggingTimerSettingsTests` 12,
  `CompatibilityValidationTests` 5, `Stage2PersistenceTests` 2. Stage-2 UI/model fixes
  from the prior session included. No criteria weakened.
- Bookkeeping: `STATUS.md` reconciled with the merged `main`; superseded PR #31 closed.

## Next step

- Implement and verify step 5.5 (`SessionRepeat`: repeat a completed day, keep both
  attempts, plan unchanged, latest attempt drives progression/adjustment), record tier-1
  evidence, push branch and open a draft PR for CI.

## Waiting for the user

- UI/UX sketches/screen flows to replace the current app shell (Plan feedback deferred).
