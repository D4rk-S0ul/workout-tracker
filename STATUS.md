# Status

<!-- Rewritten (not appended) at every session end. At most 60 lines. The only file a new
     session reads besides AGENTS.md. History lives in git, steps in steps.json. -->

Last session: 2026-12-22.

## Where we stand

- All 7 findings of the first outside review are settled: F1/F2/F7 by PR #10; F3–F6 by
  PR #12 (main `93e6206`), merged 2026-12-22 with CI green (run 51049880232).
- F3: CI runs the boundary check (`text-check-all.mjs` now calls `checkBoundaries`) and a
  secret scan (`tools/not-vibing/secret-scan.mjs`, new). Probed before the fix: a planted
  `import CloudKit` passed the CI text check with exit 0; after, it exits 1, as does a
  planted AWS key. The three "enforced by test (CI)" claims in AGENTS.md are reworded as
  future work (no such tests exist yet).
- F4: Sources/ + Tests/ formatted (43 indentation warnings → 0); the lint hook uses
  `swift-format lint --strict`, so it fails on warnings (probed: exit 1 on a misindented
  file, 0 on a clean one). `swift build` + `swift test` 3/3 after formatting.
- F5: AGENTS.md 85 → 76 lines: toolchain and tier-definition facts now point at steps.json
  (their home); the template comment is gone (it said "delete when filled"); finding/stage
  shims added so all 4 skills are reachable as /commands; audit.mjs checks skill↔shim
  agreement. ADR 0001 keeps its snapshot — an ADR is a record, never rewritten.
- F6: audit.mjs fixed — the caveat regex finds "to be confirmed" (flags ADR 0001:35,
  correctly: unsettled until the M0 device session); boundary rules count for never-lines
  (10/10 → 9/10); string measurements parse, so live-activity-widget's tier-1 measurement
  is no longer misreported as none. The review verified the audit's component findings as
  accurate; that one (its finding 15) was not — corrected here on evidence.
- M0 spike still `pass: false`: clauses 2–4 device-unverified. Device registration is
  USB-only; the device session needs the user at home with phone + cable. Auth token valid
  to 2027-12-21. Spike project: ~/Documents/Programming/m0spike.

## What changed

- tools/not-vibing/: text-check-all.mjs (boundaries), secret-scan.mjs (new), audit.mjs
  (caveat regex, boundary matching, measurement parsing, shim check), config.json (strict lint).
- .github/workflows/ci.yml: secret-scan step. AGENTS.md: claims reworded, facts homed.
- .opencode/commands/: finding.md + stage.md shims. Sources/ + Tests/: formatted.

## Next step

- The M0 device session (needs user at home with phone + cable): capture exactly the
  artifacts the evidence block names (session log, screenshot/recording, GRDB DB file);
  flip `pass` only per the flipRule; on any failure apply kill-line rules (a)–(d) as
  recorded; the session counts against the budget only if the attempt reaches the test.
  Optional same evening: seed SideStore (ADR 0001).
- Then step 0.2: load resolver (percentOfReference / percentOfTotalLoad / bodyweight →
  kg, Brzycki + 0.5 kg rounding); extend `LoadResolutionTests`, then
  `swift test --filter LoadResolutionTests`.

## Waiting for the user

- Phone + cable at home for the M0 device session.
