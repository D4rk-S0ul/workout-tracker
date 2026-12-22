# Status

<!-- Rewritten (not appended) at every session end. At most 60 lines. The only file a new
     session reads besides AGENTS.md. History lives in git, steps in steps.json. -->

Last session: 2026-12-22.

## Where we stand

- Steps 0.1–0.6 + M0 pass (tier 1). Progression-engine is now stage-planned: steps 1.1–1.6
  are open in `steps.json` (criteria written before any result, all `pass: false`).
- Stage plan follows the component's truth: `Krafttraining.xlsx` Plan sheet (42 day rows,
  14 weeks, 6 blocks) + Notes rules. Oracle first (1.1), then Hypertrophie/Maximalkraft
  rules (1.2), Taper/test/Kontrast (1.3), finger protocols (1.4), loads + Plan
  validation/codec (1.5), adjustment-rule composition (1.6). "Overrides" was dropped from the
  component truth: plan edits are ordinary Plan values, no separate override layer.
- Sheet facts now homed in the 1.x criteria: literal prescription cells (percent/sets/
  reps/rest/finger protocol); weight cells H/O/AA/AB are formulas whose Log inputs were
  cleared in the sanitized workbook, so they are unresolved oracle cells, not literals.
- Toolchain unchanged: xtool 2.0.0-beta.5 pin, device budget 2/2 consumed, host 7.7 GiB
  (`taskset -c 0,1`, scratch on /home).

## What changed

- Stage-planned progression-engine in `steps.json`: added 1.1 Plan-sheet oracle,
  1.2 Hypertrophie/Maximalkraft rules, 1.3 Taper/test/Kontrast, 1.4 finger protocols,
  1.5 weekly loads + Plan validation/codec, 1.6 adjustment composition. No production code,
  no measurements, no weakened criteria, no ADR.

## Next step

- Run step 1.1: independent Plan-sheet oracle + `ProgressionOracleTests` (Linux-computable,
  tier 1). Then 1.2–1.6 in order.
- Alternative if preferred over progression-engine: stage-plan `persistence-migrations`.

## Waiting for the user

- Confirm the extracted Notes rules are the §5.6 facts (full spec is still outside the
  repo); if §5.6 adds rules, name or paste them before 1.5/1.6.
- Merge decision for this stage-plan PR once CI is green.
