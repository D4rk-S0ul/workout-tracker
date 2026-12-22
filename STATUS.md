# Status

<!-- Rewritten (not appended) at every session end. At most 60 lines. The only file a new
     session reads besides AGENTS.md. History lives in git, steps in steps.json. -->

Last session: 2026-12-22.

## Where we stand

- PR #10 merged (main `9d8b460`): the M0 block is settled in writing per review F1/F2/F7 —
  evidence names a per-clause artifact + tier for all 5 clauses plus a flipRule (the build
  command alone can never carry clauses 2–4); the kill line carries decision rules (a) build,
  (b) Live Activity, (c) notification, (d) GRDB, with clause 3 judged by "fired and
  delivered"; a new `sessionCounting` field: only an attempt that reaches the test consumes
  the two-session budget, postponement consumes and triggers nothing.
- M0 spike still `pass: false`: clauses 2–4 (Live Activity start, notification firing, GRDB
  read/write) are device-unverified. The `pass` flip is now defined in advance by the flipRule.
- First outside review (`docs/reviews/2026-12-22-Qwen4-35B-A3B-FP8.md`): 7 findings; F1/F2/F7
  settled by PR #10; F3/F4/F5/F6 still open.
- Device registration is USB-only; signing and `xtool dev run` need the phone connected at
  least once. Auth token valid to 2027-12-21. Spike project: ~/Documents/Programming/m0spike.

## What changed

- Settled F1+F2+F7 in the `steps.json` M0 block; merged via draft PR #10 (CI green, squash).
  `criterion`/`criterionWritten`/`pass` byte-identical (diff grep empty); nothing weakened;
  no new measurements; no ADR (a re-scope ADR is only due if a re-scope happens).
- STATUS.md rewritten (this file).

## Next step

- Fix the remaining review findings:
  1. F3: make the AGENTS.md enforcement claims true or future — add `checkBoundaries` to
     `text-check-all.mjs` (one line), secret-scan step or strike the claim, reword the three
     "enforced by test (CI)" lines as step 0.x futures.
  2. F4: format `Sources/` (11 measured warnings) and make the lint hook able to judge,
     or remove it.
  3. F5: one home per M0/toolchain fact; skill↔shim consistency check (2 of 4 shims
     exist). F6: fix audit.mjs's caveat regex ("to be confirmed") and boundary counting.
- Then the M0 device session (needs user at home with phone + cable): capture exactly the
  artifacts the evidence block names (session log, screenshot/recording, GRDB DB file);
  flip `pass` only per the flipRule; on any failure apply kill-line rules (a)–(d) as
  recorded; the session counts against the budget only if the attempt reaches the test.
  Optional same evening: seed SideStore (ADR 0001).
- Then step 0.2: load resolver (percentOfReference / percentOfTotalLoad / bodyweight →
  kg, Brzycki + 0.5 kg rounding); extend `LoadResolutionTests`, then
  `swift test --filter LoadResolutionTests`.

## Waiting for the user

- Phone + cable at home for the M0 device session.