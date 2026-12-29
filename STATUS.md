# Status

<!-- Rewritten (not appended) at every session end. At most 60 lines. The only file a new
     session reads besides AGENTS.md. History lives in git, steps in steps.json. -->

Last session: 2026-12-29 (outside-review F1–F9 fixes; no product step beyond F4).

## Where we stand

- `main` at `88dac96`; PR #24 (sharing-backup codecs/store), PR #25 and PR #26 (outside
  review) are merged. Branch `fix/outside-review-2026-12-29` carries the F1–F9 fixes.
- Steps 0.1–0.6, M0, 1.1–1.6, 2.1–2.5 and 3.1–3.6 pass on tier-1 evidence (123 tests,
  0 failures: WorkoutCoreTests 83, WorkoutStoreTests 40). Step 4.1
  (timer-timestamps stage 0) is staged, not started.
- Sharing-backup codec/store layer passes (including supported v1 plan payloads inside
  shared files); its user-facing share/import/backup UI is still open pending the
  app-shell UI and a user test (`steps.json` component `scope`).
- Observed components `app-shell`, `in-app-timer` and `localization` have no tier-1/2
  evidence. M0 consumed the 2/2 device-session budget; any device attempt needs a budget
  decision. Toolchain facts: `steps.json` M0. Host 7.7 GiB: tooling caps Swift commands
  with `taskset -c 0,1`; test scratch is `~/.cache/workout-tracker-tests`
  (`WORKOUT_TEST_SCRATCH` override).

## What changed

- F1: STATUS rewritten; `session-start.mjs`/`audit.mjs` flag STATUS claims contradicting
  git/GitHub state; `session-end` names the post-merge update.
- F2/F3: sharing-backup scope recorded separately; app-shell spec citation fixed;
  `xtool.yml` stale M0 comment fixed; device budget 2/2 recorded; timer-timestamps staged
  as Linux-computable step 4.1.
- F4: shared files accept supported v1 plan payloads via
  `PlanFormat.isSupportedSchemaVersion`; hand-written v1 and unsupported plan-version
  tests added (step 3.6).
- F5/F6: configured commands capped with `taskset -c 0,1`; tests use `/home` scratch;
  pre-commit runs build + full test suite; full-check mirrors CI (build, text check,
  secret scan, tests).
- F7/F8: false UI enforcement claim corrected; pre-commit rejects edits to existing
  `criterion`/`criterionWritten` and non-append-only `weakened`; blocking
  `swift-format` edit hook removed (lint stays non-blocking).
- F9: `progression-engine` measurements populated; audit skips `.build` and treats the
  ADR 0001 caveat as settled by M0; M0/toolchain facts have one home (`steps.json` M0);
  wrong spec citations fixed.

## Next step

- Start step 4.1 (timer-timestamps stage 0: hand-computed timestamp oracle,
  suspension/relaunch round-trip and clock-jump invariants) on a new branch. App-shell
  remains observed and needs user/device evidence after a device-budget decision.

## Waiting for the user

- Okay to merge the F1–F9 fix branch once its draft PR CI is green.
- Device-budget decision before any app-shell observed step.
