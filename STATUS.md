# Status

<!-- Rewritten (not appended) at every session end. At most 60 lines. The only file a new
     session reads besides AGENTS.md. History lives in git, steps in steps.json. -->

Last session: 2026-12-29 (step 5.1 app-shell stage 0, device verdict captured; PR #30 open).

## Where we stand

- `main` at `0522b77`; PR #30 (`app-shell-stage0`, draft → ready when merging) holds step 5.1
  plus the first-launch SQLite fix; not merged yet.
- Steps 0.1–0.6, M0, 1.1–1.6, 2.1–2.5, 3.1–3.6, 4.1 and 5.1 pass on tier-1 evidence
  (132 tests, 0 failures: WorkoutCoreTests 91, WorkoutStoreTests 41).
- App-shell stage 0 passed with verdict **changed** (device session 2026-12-29 on the
  user's iPhone). The shell compiles to an `.ipa`, installs, and navigates plan list →
  plan detail; feedback is recorded in `steps.json` step 5.1 and is the stage-1 input.
- Sharing-backup codec/store layer passes; user-facing UI still open pending app-shell.
- Observed components `in-app-timer` and `localization` have no tier-1/2 evidence.
  Device budget for observed work is granted, count unspecified.
  Toolchain facts (incl. anisette override, device registration expiry): `steps.json` M0.
  Host 7.7 GiB: cap Swift commands with `taskset -c 0,1`; test scratch is
  `~/.cache/workout-tracker-tests` (`WORKOUT_TEST_SCRATCH` override).

## What changed

- 5.1: device session through `xtool dev run --usb` (XTL_OMNISETTE_URL pinned to
  `ani3.stikstore.app` because SideStore relays were 502; device re-registered after the
  7-day free-account expiry; 409 propagation delay cleared on retry). First launch showed
  `SQLite error 14: unable to open database file`; fixed in `d0633fc` by
  `WorkoutStore.openLocalStore(in:filename:)` creating Application Support first, probe
  test `StoreMigrationTests.testOpenLocalStoreCreatesMissingDirectoryOnFreshInstall`
  failed with the same error before the fix. Reinstalled (RC=0) and the user completed the
  walkthrough.
- Verdict: changed — wants a bottom tab/app bar, an add-plan button under "No plans yet",
  the gap above the "Plans" title fixed, a native-looking plan-name sheet, a decision on
  single active plan + logs/archive vs plans list, Today and edit-plan screens, and a
  plan layout that scales to more days/exercises.
- No criteria weakened.

## Next step

- Stage app-shell stage 1 with the `stage` skill from the 5.1 verdict; agree its scope
  (navigation/tab structure, plan flow, Today/edit-plan screens) with the user before
  building.

## Waiting for the user

- Okay to commit the step 5.1 result/STATUS update and merge PR #30 once CI is green.
- Stage-1 scope decisions from the verdict (single active plan vs plans list, plan layout).
