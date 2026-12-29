# Status

<!-- Rewritten (not appended) at every session end. At most 60 lines. The only file a new
     session reads besides AGENTS.md. History lives in git, steps in steps.json. -->

Last session: 2026-12-29 (step 4.1 timer-timestamps stage 0, merged).

## Where we stand

- `main` at `0522b77`; PRs #24–#28 are merged (sharing-backup, CI watcher, outside
  review, F1–F9 fixes, timer timestamps).
- Steps 0.1–0.6, M0, 1.1–1.6, 2.1–2.5, 3.1–3.6 and 4.1 pass on tier-1 evidence (131
  tests, 0 failures: WorkoutCoreTests 91, WorkoutStoreTests 40; PR #28 CI run
  52546446069).
- Sharing-backup codec/store layer passes; its user-facing UI is still open pending the
  observed app-shell and a user test (`steps.json` component `scope`).
- Observed components `app-shell`, `in-app-timer` and `localization` have no tier-1/2
  evidence. M0 consumed the 2/2 device-session budget, but the user granted a device
  budget on 2026-12-29 (`steps.json` app-shell constraints). Toolchain facts: `steps.json`
  M0. Host 7.7 GiB: cap Swift commands with `taskset -c 0,1`; test scratch is
  `~/.cache/workout-tracker-tests` (`WORKOUT_TEST_SCRATCH` override).

## What changed

- 4.1: `RestTimerState`/`IntervalTimerState` (absolute end timestamps) and
  `TimerSnapshot`/`TimerClock`/`TimerError` added in
  `Sources/WorkoutCore/TimerTimestamps.swift` with no imports; `TimerTimestampTests`
  (8 tests) checks a hand-computed `TimerOracle` for rest and interval timers across
  before-start/start/mid-phase/boundary/past-end, encode/advance/decode simulated
  suspension/relaunch, 1 s clock stepping vs one jump, backwards clock clamping, and
  zero/negative durations refused with typed errors.
- Device budget: user granted budget for observed work, count unspecified (recorded in
  `steps.json` app-shell constraints and here).
- Post-merge STATUS update: PR #28 is merged and `main` is at `0522b77`.
- No criteria weakened.

## Next step

- Stage the observed `app-shell` step with the `stage` skill (device budget granted) and
  put a navigable plan shell in the user's hands with a captured verdict.

## Waiting for the user

- Device-budget session count (1 or 2, or leave unspecified for staging).
- Okay on the app-shell stage-0 step and its device-test scope.
