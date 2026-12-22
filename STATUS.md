# Status

<!-- Rewritten (not appended) at every session end. At most 60 lines. The only file a new
     session reads besides AGENTS.md. History lives in git, steps in steps.json. -->

Last session: 2026-12-22.

## Where we stand

- Stage 0 complete (0.1-0.5 all pass, PR #16 merged): load resolution, adjustment rules,
  schema-versioned plan codec, plan validation. `swift test` 34/34; WorkoutCore carries
  all four surfaces.
- Progression oracle landed: `reference/Krafttraining.xlsx` - the user's 14-week workbook,
  sanitized before committing (Log entries cleared, string table rebuilt; Plan formulas +
  cached values and Notes methodology intact). The untouched original stays outside the
  repo. M1 progression work is unblocked; the full spec doc (§5.x) still lives outside.
- AGENTS.md/SPEC.md never-rule 6 now names its enforcement (`AdjustmentSettings` +
  `AdjustmentRuleTests`, step 0.3). Rules 1 and 3 still say future - correctly.
- Toolchain: xtool 2.0.0-beta.5 (1.26 stable dead-strips widget appexes, upstream #313);
  device-session budget 2/2 consumed; host 7.7 GiB RAM - `taskset -c 0,1`, scratch on /home.

## What changed

- 0.2-0.5 (PR #16, merged 42ed5e9): LoadResolution + 11 tests; AdjustmentSettings/
  AdjustmentRules + 11; Plan model + PlanCodec + 6; PlanValidator + 6; steps.json results
  and tier-1 measurements. Nothing weakened.
- This session: rule-6 wording fix (AGENTS.md, SPEC.md); `reference/Krafttraining.xlsx`
  landed sanitized - 237 Log cells cleared, 137->107 strings, personal-data token scan
  clean; sanitizer/verifier in ~/Documents/Programming/xlsx-scratch, kept out of the repo.

## Next step

- Every step in steps.json passes. Stage-plan the next component: persistence-migrations
  (GRDB, bounded) or logging-model (computable; carries the never-rule 3 snapshot-
  immutability test). The xlsx Plan sheet + Notes now supply the §5.x facts for
  progression work.
- Re-verify the M0 spike when xtool 2.0.0 stable ships (beta pin is temporary).

## Waiting for the user

- Full spec document (§5.x) - still outside the repo; steps.json components carry the
  extracted facts.
- This session's PR (#17, xlsx + wording): merge decision once CI is green.