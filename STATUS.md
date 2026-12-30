# Status

<!-- Rewritten (not appended) at every session end. At most 60 lines. The only file a new
     session reads besides AGENTS.md. History lives in git, steps in steps.json. -->

Last session: 2026-12-30 (step 5.2 app-shell stage 1, device verdict captured; PR #31 draft).

## Where we stand

- `main` at `892042b` (stage 0 / PR #30 merged). Branch `app-shell-stage1` holds commit
  `a279ea2` plus the step 5.2 result/STATUS commit; PR #31 is a draft, CI green on the
  implementation commit (run 52594141220: build, text/secret checks, swift test).
- Steps 0.1–0.6, M0, 1.1–1.6, 2.1–2.5, 3.1–3.6, 4.1, 5.1 and 5.2 pass on tier-1
  evidence (132 tests, 0 failures: WorkoutCoreTests 91, WorkoutStoreTests 41).
- App-shell stage 1 passed with verdict **changed** (device session 2026-12-30 on the
  user's iPhone). The implemented shell compiles, installs, and the walkthrough was
  completed; all feedback is recorded in `steps.json` step 5.2 and is the next input.
- Observed components `in-app-timer` and `localization` have no tier-1/2 evidence.
  Device budget for observed work is granted, count unspecified.
  Toolchain facts (incl. anisette override, device registration expiry): `steps.json` M0.
  Host 7.7 GiB: cap Swift commands with `taskset -c 0,1`; test scratch is
  `~/.cache/workout-tracker-tests` (`WORKOUT_TEST_SCRATCH` override).
- iOS build on this host uses extracted xtool 2.0.0-beta.5 with
  `LD_LIBRARY_PATH=<swiftly 6.4.4>/usr/lib/swift/linux:<...>/pm/ManifestAPI` and, when
  provisioning, `XTL_OMNISETTE_URL=https://ani3.stikstore.app`; device install:
  `... dev run --usb`. SwiftUI bodies do not compile on Linux.

## What changed

- 5.2: replaced the stage-0 plan list with the approved three-tab shell — Today,
  Log, Plan, full-page Settings, Current Session (elapsed time, rest ring, steppers),
  phone plan editor (block picker, week strip, day/exercise editor, add-day/exercise/set
  reuse, archive + add menu, archived-plan detail actions), iPad three-column editor,
  plan-level supersets setting/grouping, and optional `SessionLog.planID` for plan-grouped
  logs without changing legacy payload bytes.
- Installed on device (RC=0, install+verify 100%). Verdict changed with feedback across
  General, Today, Session, Log and Plan; the full list lives in `steps.json` step 5.2.
- No criteria weakened.

## Next step

- Stage app-shell stage 2 from the 5.2 verdict: agree the next step's scope and criterion
  with the user before building (accent/tab icons, Today/Session fixes, Log redesign,
  Plan creation/editing/1RM UX).

## Waiting for the user

- Okay to commit the step 5.2 result/STATUS update, and okay to merge PR #31 once its CI
  is green.
- Stage-2 scope decisions from the 5.2 verdict.
