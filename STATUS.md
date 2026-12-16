# Status

<!-- Rewritten (not appended) at every session end. At most 60 lines. The only file a new
     session reads besides AGENTS.md. History lives in git, steps in steps.json. -->

Last session: 2026-12-16.

## Where we stand

- Repository initialized (`git init -b main`), empty of code. Not Vibing templates
  installed into `.claude/`, `.githooks/`, `.github/`, `tools/not-vibing/`, `AGENTS.md`,
  `CLAUDE.md`, `STATUS.md`, `steps.json`, `.gitattributes`, `docs/adr/0000-template.md`.
- SPEC.md written from the attached spec sheet + Krafttraining.xlsx (Plan/Log/Notes
  sheets confirmed). Interview answers recorded: multiple opencode agents; stack GRDB +
  ObservableObject + string wrapper; never-rules confirmed with one revision
  (Live-Activity/notification rule removed — it's a try-it capability, not a never).
- steps.json filled: components with kind of truth, reference, cheapest way, proxy tier;
  stage-0 steps with criteria, all `pass: false`.
- Toolchain set up via swiftly: Swift 6.4.4 on Fedora 45 (not officially supported). Two
  fixes the pre-commit hook needs — `libxml2_2.13` (for `libxml2.so.2`) and GNU gold as
  the default linker (Swift probes `/usr/sbin/ld -version_details`; binutils 2.47 bfd no
  longer emits it). `swift build` compiles the full package. `xtool` still blocked on an
  Apple 503 from `gsa.apple.com` (auth service), needed only for M0 (.ipa), not for this setup.

## Next step

- Step 0.1 in steps.json: pure-Swift package skeleton compiles on Linux
  (`swift build` exits 0). Criterion: `swift build` passes with no placeholder sources.
  Evidence kind: computable, tier 1, command `swift build`.

## Waiting for the user

- Confirm the proposed commands and never-rules (already in AGENS.md/AGENTS.md) before
  the first commit; after that, start M0 toolchain spike on the Swift machine.
