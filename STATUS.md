# Status

<!-- Rewritten (not appended) at every session end. At most 60 lines. The only file a new
     session reads besides AGENTS.md. History lives in git, steps in steps.json. -->

Last session: 2026-12-31 (step 5.4 app-logic complete; step 5.3 recorded not passed; changes uncommitted on branch `app-shell-stage2`, no PR yet).

## Where we stand

- `main` at `892042b` (stage 0 / PR #30 merged). Branch `app-shell-stage2` starts at
  `8c28a88` (step 5.3 criterion) and currently holds all uncommitted stage-2 UI work,
  the new logic layer, tests, `steps.json` result updates and this STATUS.
- Steps 0.1–0.6, M0, 1.1–1.6, 2.1–2.5, 3.1–3.6, 4.1, 5.1 and 5.2 pass on tier-1
  evidence. Step 5.3 is recorded `pass: false`: stage 2 was built/installed but the
  user's walkthrough verdict was changed/unhappy with the current UI/UX; UI work is
  paused pending the user's own screen/workflow sketches.
- Step 5.4 (new `app-logic` component) passes on tier-1 evidence: all remaining
  SPEC.md logic is implemented and covered by new tests. Full suite now 171 tests,
  0 failures (WorkoutCoreTests 123, WorkoutStoreTests 43, WorkoutAppTests 5); `swift
  build` and `xtool dev build --ipa` exit 0.
- PR #31 (stage 1 branch) shows one failing check; the stage-2 branch has no PR yet.
- Observed components `in-app-timer` and `localization` have no tier-1/2 evidence.
  Toolchain facts (incl. anisette override, device registration expiry): `steps.json` M0.
  Host 7.7 GiB: cap Swift commands with `taskset -c 0,1`; test scratch is
  `~/.cache/workout-tracker-tests` (`WORKOUT_TEST_SCRATCH` override).
- iOS build on this host uses extracted xtool 2.0.0-beta.5 with
  `LD_LIBRARY_PATH=<swiftly 6.4.4>/usr/lib/swift/linux:<...>/pm/ManifestAPI` and, when
  provisioning, `XTL_OMNISETTE_URL=https://ani3.stikstore.app`; device install:
  `... dev run --usb`. SwiftUI bodies do not compile on Linux.

## What changed

- 5.4 logic layer (uncommitted, `WorkoutCore` unless noted): block/week progression
  with overrides/deload/compounding references (`PlanProgression`), exercise kinds,
  variants and superset/contrast groupings (`Plan`, `ExerciseVariants`), reference
  records/test proposals/confirmation-gated updates (`References`), cycle restart and
  history (`PlanCycles`), immutable log targets + actuals/skip/note/resume/cycle and
  adjustment metadata (`SessionLog`), adjustment application/marking
  (`AdjustmentApplication`), timestamp-driven exercise timer/cues/failure capture
  (`ExerciseTimer`), notification/Live Activity payloads with 8h stale handling
  (`TimerPayloads`), previous-performance and estimated-1RM history
  (`TrainingHistory`), bodyweight+added/negative added load resolution
  (`LoadResolution`), backward-compatible optional persistence for validation,
  sharing, backup and legacy v1/v2 plan, v1 log and v1 settings payloads.
- New tests: `PlanLogicTests` 11, `LoggingTimerSettingsTests` 12,
  `CompatibilityValidationTests` 5, `Stage2PersistenceTests` 2. Stage-2 UI/model fixes
  from the prior session remain included.
- No criteria weakened.

## Next step

- Wait for the user's UI/UX sketches before more UI work. In the meantime, push
  `app-shell-stage2` and open its draft PR for CI; optionally review logic/doc
  boundaries, or fix PR #31's failing check if it is not superseded.

## Waiting for the user

- Okay to commit and push step 5.4 + recorded 5.3 result and open the draft PR.
- UI/UX sketches/screen flows to replace the current app shell (Plan feedback was
  deferred).
