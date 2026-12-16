# Status

<!-- Rewritten (not appended) at every session end. At most 60 lines. The only file a new
     session reads besides AGENTS.md. History lives in git, steps in steps.json. -->

Last session: 2026-12-16.

## Where we stand

- Setup is done and live on the **public** repo https://github.com/D4rk-S0ul/workout-tracker.
  First commit `chore: Not Vibing setup + Swift package skeleton` (templates, SPEC.md,
  AGENTS.md, STATUS.md, steps.json, hooks, CI, SwiftPM skeleton, tools/not-vibing/).
- Toolchain: Swift 6.4.4 via swiftly on Fedora 45 (not officially supported). Two fixes the
  `swift build` hook needs are recorded in AGENTS.md → Pitfalls: `libxml2_2.13` (for
  `libxml2.so.2`) and GNU gold as the default linker (Swift's `/usr/sbin/ld -version_details`
  probe; binutils 2.47 bfd no longer emits it). `swift build` + `swift test` pass.
- CI works end to end and is a real gate: green baseline on `main` (run 49892172681); a
  throwaway PR (#1, now closed) turned CI **red on a genuine test failure** while the narrow
  pre-commit hook (`--filter LoadResolutionTests`) let it through — the "second instance"
  earning its keep. Runner pinned to `ubuntu-24.04` because `ubuntu-latest` moved to 26.04,
  which `swift-actions/setup-swift` rejects.
- Branch protection on `main` (verified via API): a PR is required, the `check` job must pass
  and be current, no force-push or delete, enforced for admins. **`main` changes only by
  merging a green PR** — the pre-commit hook and CI are the layer beneath that.
- steps.json: step **0.1 pass** (skeleton compiles, tier 1). All other stage-0 steps still
  `pass: false`.

## Next step

- Step **0.2**: implement the load resolver (`percentOfReference` / `percentOfTotalLoad` /
  `bodyweight` → kg) and extend `LoadResolutionTests` to cover those, then
  `swift test --filter LoadResolutionTests`. Brzycki + 0.5 kg rounding are already tier 1;
  percent-resolution is still tier 3 (never tested).

## Waiting for the user

- Choose the license: a stray Apache `LICENSE.txt` sits untracked, but spec §9 wants a
  non-commercial license — it is not correct yet. Add the real LICENSE, then commit it via a
  PR (direct pushes to `main` are now blocked).
- M0 (`.ipa` / sideload) still needs `xtool` + Apple ID auth; it was blocked by an Apple 503
  at `gsa.apple.com`. Revisit on the device host. Not needed for stage-0 pure-Swift work.
