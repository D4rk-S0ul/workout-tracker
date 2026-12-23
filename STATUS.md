# Status

<!-- Rewritten (not appended) at every session end. At most 60 lines. The only file a new
     session reads besides AGENTS.md. History lives in git, steps in steps.json. -->

Last session: 2026-12-22.

## Where we stand

- Steps 0.1–0.6 + M0 pass (tier 1). On `progression-engine-1.1-1.4`, steps 1.1–1.4 now pass
  (tier 1, `swift test --filter ProgressionOracleTests|ProgressionRulesTests|ProgressionPhasesTests|FingerProtocolTests`);
  full `swift test` runs 70 tests, 0 failures.
- Full product spec landed in-repo as `SPEC.md` (`4938e98`), resolving the previous §5.6
  outside-repo blocker for steps 1.5/1.6.
- Progression engine in `Sources/WorkoutCore/ProgressionEngine.swift` now generates all 14
  weeks / 42 days from rules: linear Hypertrophie/Maximalkraft, Taper weeks 5/10/14 with
  flagged test days, Kontrast weeks 11–13 with explosive/contrast schemes, and finger
  protocols (Max Hang, intermittent, 7s-Max tests, Campus contrast) matching the Plan-sheet
  oracle.
- Test-only `SheetWorkbookReader` + `ProgressionOracle` independently parse
  `reference/Krafttraining.xlsx`; 230 formula cells and 34 `?` cells stay unresolved.
- Toolchain unchanged: xtool 2.0.0-beta.5 pin, device budget 2/2 consumed, host 7.7 GiB
  (`taskset -c 0,1`, scratch on /home).

## What changed

- Step 1.1 (`ee30a58`): independent Plan-sheet oracle + `ProgressionOracleTests`.
- Step 1.2 (`8dea866`): Hypertrophie/Maximalkraft linear block rules + `ProgressionRulesTests`.
- Step 1.3 (`a98ca9b`): Taper/test-day/Kontrast rules + `ProgressionPhasesTests`.
- Step 1.4 (`766303b`): finger protocols + `FingerProtocolTests`, typed missing/invalid
  protocol errors.
- No criteria weakened, no new measurements, no ADR.

## Next step

- Run step 1.5: weekly kg loads per spec §5.6 and sheet formulas (Klimmzug added load,
  Bankdrücken %1RM, finger added load, 0.5 kg rounding, Notes reference mapping) +
  `ProgressionIntegrationTests`; then 1.6 adjustment composition.

## Waiting for the user

- Review/merge the draft PR for `progression-engine-1.1-1.4` once CI is green.
