# Status

<!-- Rewritten (not appended) at every session end. At most 60 lines. The only file a new
     session reads besides AGENTS.md. History lives in git, steps in steps.json. -->

Last session: 2026-12-23.

## Where we stand

- All staged steps in `steps.json` now pass (tier 1): 0.1–0.6, M0, progression-engine
  1.1–1.6, and persistence-migrations 2.1–2.5. Full `swift test` runs 95 tests with
  0 failures (WorkoutCoreTests 83, WorkoutStoreTests 12).
- `sharing-backup` is now stage-planned: steps 3.1–3.5 are open in `steps.json`
  (criteria written before any result, all `pass: false`). It is a specified component,
  checked by tier-1 Linux conformance tests.
- Stage plan: 3.1 shared-plan file conformance (schema version carried, malformed or
  unsupported files refused, sender logs excluded); 3.2 fixed-or-range numeric
  prescriptions (sets, reps, rest) with stored v1 plans/logs preserved; 3.3 import
  requires an in-range pick for every range and stores changeable picks; 3.4 versioned
  `AdjustmentSettings` store migration and repository; 3.5 full atomic backup/restore of
  plans, logs and settings.
- Sharing and backup packages are file-based UTF-8 JSON with no backend (ADR 0002);
  share-sheet/document-picker UI wiring waits for the observed `app-shell` component.
- Toolchain unchanged: xtool 2.0.0-beta.5 pin, device budget 2/2 consumed (M0 sessions),
  host 7.7 GiB (`taskset -c 0,1`, scratch on /home).

## What changed

- Stage-planned `sharing-backup` in `steps.json` (3.1–3.5) and drafted ADR 0002.
- No production code, no measurements, no criteria weakened.

## Next step

- Run step 3.1: `SharingConformanceTests` spec conformance suite for the shared-plan
  file contract (Linux-computable, tier 1). Then 3.2–3.5 in order.

## Waiting for the user

- Confirm two plan choices before implementation: single-file UTF-8 JSON share/backup
  packages, and restore replacing existing local plans/logs/settings atomically.
- Review/merge the stage-plan draft PR once CI is green.
