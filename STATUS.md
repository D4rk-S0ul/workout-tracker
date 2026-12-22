# Status

<!-- Rewritten (not appended) at every session end. At most 60 lines. The only file a new
     session reads besides AGENTS.md. History lives in git, steps in steps.json. -->

Last session: 2026-12-22.

## Where we stand

- PR #8 merged (main `fe1f1e3`): ADR 0001 in force — friends seed SideStore once per device
  and sign with their own free Apple ID; user publishes .ipa assets to GitHub Releases;
  `xtool dev run` (USB) stays the dev path.
- First outside review done and recorded: `docs/reviews/2026-12-22-Qwen4-35B-A3B-FP8.md`
  (reviewer Qwen4-35B-A3B-FP8; the work reviewed was mostly written with qwen 3.8 —
  different model, same family). 7 findings; the user deferred all fixes to the next
  session. High impact: F1 M0's tier-1 evidence command cannot judge its own criterion
  (clauses 2–4); F2 the kill line has no decision rule for notification/GRDB failure and
  the criterion says "scheduled" while the session tests "firing"; F3 AGENTS.md claims CI
  enforcement that does not exist (no secret scan; boundary check not in CI; three
  "enforced by test (CI)" lines point at tests not yet written).
- M0 spike still `pass: false`: build clause tier-1 verified (PR #7); Live Activity start,
  notification firing, GRDB read/write device-unverified. Kill line: device session is
  session 2 of 2 — settle F1/F2/F7 in writing before it (next step 1).
- Device registration is USB-only; signing and `xtool dev run` need the phone connected at
  least once. Auth token valid to 2027-12-21. Spike project: ~/Documents/Programming/m0spike.

## What changed

- Merged PR #8 on the user's okay (ADR 0001 + the previous session-end updates).
- Ran the overdue outside review; recorded it under docs/reviews/ — first entry, so the
  audit's "last review" now reads 2026-12-22.
- steps.json untouched: no step executed this session, nothing weakened, no measurements.

## Next step

- Fix the review findings — the user deferred all of them to the next session:
  1. F1+F2+F7: settle M0's evidence block, kill-line coverage and session counting in
     writing before any device session (steps.json M0 block; ADR if a re-scope changes).
  2. F3: make the AGENTS.md enforcement claims true or future — add `checkBoundaries` to
     `text-check-all.mjs` (one line), secret-scan step or strike the claim, reword the
     three "enforced by test (CI)" lines as step 0.x futures.
  3. F4: format `Sources/` (11 measured warnings) and make the lint hook able to judge,
     or remove it.
  4. F5: one home per M0/toolchain fact; skill↔shim consistency check (2 of 4 shims
     exist). F6: fix audit.mjs's caveat regex ("to be confirmed") and boundary counting.
- Then the M0 device session (needs user at home with phone + cable): 3-tap test; flip
  `pass` only per the criterion as fixed in 1; if the Live Activity cannot start, record
  the re-scope ADR per the kill line. Optional same evening: seed SideStore (ADR 0001).
- Then step 0.2: load resolver (percentOfReference / percentOfTotalLoad / bodyweight →
  kg, Brzycki + 0.5 kg rounding); extend `LoadResolutionTests`, then
  `swift test --filter LoadResolutionTests`.

## Waiting for the user

- Phone + cable at home for the M0 device session.
- Okay to merge the review/session-end PR once its CI is green.
