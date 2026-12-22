# Status

<!-- Rewritten (not appended) at every session end. At most 60 lines. The only file a new
     session reads besides AGENTS.md. History lives in git, steps in steps.json. -->

Last session: 2026-12-22.

## Where we stand

- Step 0.6 landed (PR #18, draft): logging-model stage 0 — `SessionLog`/`ExerciseLog`/`SetLog`
  value types + `SessionLog.start` snapshot factory; `LoggingModelTests` 7/7 (hand-computed kg
  oracle, byte-identity probe, adversarial refusals, Codable round-trip); full suite 41/41.
- Never-rule 3 (logs never rewritten by plan edits) now has its enforcement: `SessionLog` +
  `LoggingModelTests`; AGENTS.md/SPEC.md rule 3 names it (rule-6 pattern). Rule 1 (no-importer
  test) still says future — correctly.
- Progression oracle stays landed: `reference/Krafttraining.xlsx` (sanitized); its Log sheet's
  Soll/Ist structure grounded the snapshot model (log targets independent of the Plan sheet).
- Toolchain: xtool 2.0.0-beta.5 pinned (1.26 dead-strips widgets, upstream #313); device budget
  2/2 consumed; host 7.7 GiB RAM — `taskset -c 0,1`, scratch on /home.

## What changed

- 0.6 (PR #18, this session): SessionLog/ExerciseLog/SetLog + `SessionLog.start` (resolves via
  LoadResolution §5.6, snapshots targetKg/targetReps/targetRestSeconds, throws on unknown
  week/day and missing reference); 7 LoggingModelTests; steps.json criterion written before the
  result + tier-1 measurement; rule-3 wording in AGENTS.md/SPEC.md. Red run first (probe),
  nothing weakened, no ADR (no surprising decision).

## Next step

- Every step in steps.json passes. Stage-plan the next component: progression-engine (the xlsx
  Plan sheet + Notes now supply the §5.x facts) or persistence-migrations (GRDB, bounded; the
  Codable SessionLog is ready to store).
- Re-verify the M0 spike when xtool 2.0.0 stable ships (beta pin is temporary).

## Waiting for the user

- Full spec document (§5.x) — still outside the repo; steps.json components carry the
  extracted facts.
- PR #18: merge decision once CI is green.