# Status

<!-- Rewritten (not appended) at every session end. At most 60 lines. The only file a new
     session reads besides AGENTS.md. History lives in git, steps in steps.json. -->

Last session: 2026-12-22.

## Where we stand

- Stage 0 complete: 0.1-0.5 all pass. 0.2-0.5 closed 2026-12-22 as one Linux-computable
  batch (tier 1: `swift test` 34/34, full-check recorded on c53acf0, PR #16 draft).
  M0 passed earlier the same day (device session 2, all five clauses tier 1).
- WorkoutCore now carries: load resolution (four LoadBasis cases -> kg, 0.5 kg rounding,
  Brzycki, missing-reference throw); adjustment rules (non-cumulative -5 pp after 2
  consecutive missed training days, test-day reset, per lift, global+per-plan gating);
  plan model + schema-versioned JSON codec (unknown versions/malformed payloads refused);
  plan validation (missing ref / negative load / empty day, all issues with locations).
- Toolchain: xtool 2.0.0-beta.5 (1.26 stable dead-strips widget appexes, upstream #313);
  v2 workarounds in steps.json M0 findings. Device-session budget 2/2 consumed; any later
  device step requires asking the user.
- Host: 7.7 GiB RAM box - cap builds (`taskset -c 0,1`), scratch on /home, never /tmp
  (tmpfs is RAM and died with the reboot).

## What changed

- 0.2: `LoadResolution.resolve` + `LoadContext` + `LoadResolutionError`; LoadResolutionTests 11.
- 0.3: `AdjustmentSettings` / `TrainingDayRecord` / `AdjustmentRules`; AdjustmentRuleTests 11.
- 0.4: Plan model, LoadBasis Codable, `PlanCodec` + `PlanSerializationError`;
  SerializationTests 6; shared `TestPlans` fixture.
- 0.5: `PlanValidator` + `PlanValidationIssue` (`SetLocation` / `DayLocation`);
  ValidationTests 6.
- steps.json: 0.2-0.5 pass true with command+output results; tier-1 measurements on the
  four components. Nothing weakened.

## Next step

- Every step in steps.json passes. Next: stage-plan the next component - candidates are
  persistence-migrations (GRDB, bounded) or logging-model (computable; the never-rule 3
  snapshot-immutability test). The M1 progression-engine needs Krafttraining.xlsx first.
- Re-verify the M0 spike when xtool 2.0.0 stable ships (beta pin is temporary).

## Waiting for the user

- Krafttraining.xlsx (or its Plan-sheet values): the progression-engine oracle is not on
  disk; needed before M1 progression work. The full spec document (§5.x) also lives
  outside the repo; steps.json components carry the extracted facts.
- PR #16: merge decision once CI is green (run 51150696016).
