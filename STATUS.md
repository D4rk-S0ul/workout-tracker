# Status

<!-- Rewritten (not appended) at every session end. At most 60 lines. The only file a new
     session reads besides AGENTS.md. History lives in git, steps in steps.json. -->

Last session: 2026-12-31 (post-merge bookkeeping done; repeat-day step 5.5 passes tier 1; draft PR #33 CI green).

## Where we stand

- `main` at `259aee6`: PR #32 merged 2026-12-31 (stage-1 shell plus stage-2 UI and the
  complete SPEC logic layer, step 5.4); CI run `53000294614` on `main` succeeded
  (`check`, 2026-12-31T16:34:18Z). PR #31 was closed as superseded.
- Branch `app-logic-repeat-day` (pushed) holds bookkeeping and step 5.5 repeat-day logic
  in draft PR #33; CI run `53002636737` passed (`check`). Step 5.5 passes tier 1: `SessionRepeat` creates a new in-progress log from a completed source with the same plan/cycle/block/week/day and
  target snapshots plus `repeatsSessionID`; source log and plan stay byte-identical; both
  attempts persist and list; `latestCompleted`/`repeatLast` scope to a plan and chain
  repeats; `PlanEditing.nextDay` returns the day after the repeated day; adjustment
  derivation counts only the latest attempt per scheduled day. 7 new tests; full suite
  178 tests, 0 failures (WorkoutCoreTests 128, WorkoutStoreTests 44, WorkoutAppTests 6);
  `node tools/not-vibing/full-check.mjs` passed.
- Step 5.5 covers the computable logic layer only: the UI control to trigger a repeat is
  deferred with the paused app-shell UI work.
- Steps 0.1–0.6, M0, 1.1–1.6, 2.1–2.5, 3.1–3.6, 4.1, 5.1 and 5.2 pass on tier-1
  evidence. Step 5.3 is `pass: false`: stage 2 was built/installed but the user's
  walkthrough ended unhappy with the current UI/UX; UI work is paused pending the
  user's own screen/workflow sketches (Plan feedback deferred).
- Step 5.4 (new `app-logic` component) passes on tier-1 evidence: all remaining
  SPEC.md logic implemented and covered by 30 new tests; `xtool dev build --ipa` exits 0
  (IPA sha256 `32cafcaca9c0480488cca88d4dc3cc69aa6157d885c72eaa1d06893870a2bd29`).
  Observed components `in-app-timer` and `localization` have no tier-1/2 evidence.
- Toolchain facts (incl. anisette override, device registration expiry): `steps.json`
  M0. Host 7.7 GiB: cap Swift commands with `taskset -c 0,1`; test scratch is
  `~/.cache/workout-tracker-tests` (`WORKOUT_TEST_SCRATCH` override). iOS build uses
  extracted xtool 2.0.0-beta.5 with `LD_LIBRARY_PATH=<swiftly 6.4.4>/usr/lib/swift/linux:<...>/pm/ManifestAPI`
  and, when provisioning, `XTL_OMNISETTE_URL=https://ani3.stikstore.app`; device install: `... dev run --usb`. SwiftUI bodies do not compile on Linux.

## What changed

- 5.5 repeat-day logic: `SessionLog.repeatsSessionID` (optional, legacy-compatible),
  `SessionRepeat` (`latestCompleted`, `repeatLast`, `repeatSession`) and
  `AdjustmentApplication.matchingLog` using the latest completed/recorded attempt per
  scheduled day. Tests: `SessionRepeatTests` 5, `SessionRepeatStoreTests` 1,
  `SessionRepeatAppTests` 1. SPEC §6.3 updated. No criteria weakened.
- 5.4 logic layer in `WorkoutCore` (plus store tests): progression/overrides/deload,
  kinds/variants/groupings, references/test proposals/confirmation, cycle restart/history,
  rich immutable log targets/actuals/resume, adjustment application, timestamp timer/cues/
  failure capture, rest notification/Live Activity payloads, training history, total/
  negative-load references, expanded settings, legacy-compatible validation/sharing/
  backup. Prior 5.4 tests: `PlanLogicTests` 11, `LoggingTimerSettingsTests` 12,
  `CompatibilityValidationTests` 5, `Stage2PersistenceTests` 2.
- Bookkeeping: `STATUS.md` reconciled with the merged `main`; superseded PR #31 closed.

## Next step

- On user approval, mark PR #33 ready and merge step 5.5 after review.

## Waiting for the user

- Review/approval of PR #33 (repeat-day logic, draft, CI green).
- UI/UX sketches/screen flows to replace the current app shell (Plan feedback deferred).
