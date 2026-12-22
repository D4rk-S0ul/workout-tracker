# workout-tracker

<!-- Not Vibing template. Budget about 80 lines (Anthropic's limit is 200): only what an
     agent can't learn from the repo. No architecture overview, no directory listing. A line
     that keeps being missed belongs in a hook, not in capitals. Delete this comment when
     filled. -->

Read `STATUS.md` first (where we stand, the next step). Steps and evidence: `steps.json`.

## Mission

Native iOS workout planner & tracker (Swift, SwiftUI, built on Linux with xtool,
sideloaded `.ipa` via SideStore on a free Apple ID). Users build, follow, edit, share
and log block-periodized training plans locally. No Excel/CSV importer; no cloud/
iCloud/CloudKit/push assumed — data never leaves the device. kg, seconds; English first,
German-ready strings.

## Commands

- install: `swift build` (then once per clone: `git config core.hooksPath .githooks`)
- test one file: `swift test --filter <TestCase>`
- all checks: `swift test` (CI runs this on PRs and `main`; locally
  `node tools/not-vibing/full-check.mjs` runs it and records the commit it passed on)
- typecheck: `swift build` (under ~30 s)
- lint: `swift-format lint` (fallback: swiftlint)
- ipa: `xtool dev build --ipa` (verified 2026-12-22: exits 0, writes the .ipa; `--sign`
  needs a device registered with the Apple team — 409 without one)

> Toolchain note (measured 2026-12-22): Swift 6.4.4 + xtool 1.26.0 **are** installed here;
> `swift build` exits 0 and `xtool dev build --ipa` built an iOS .ipa (M0 spike, steps.json);
> signed builds 409 without a registered device. Not Vibing enforcement runs in Node.

## How we work

- One step per session. The criterion is written in `steps.json` before any result; a
  weakened criterion is recorded under `weakened` with date and reason, never edited away.
- Every claim names evidence and tier: 1 = truth source, 2 = proxy shown to agree, 3 =
  proxy never checked. Tier 3 may describe, never decide.
- Report checks as command + output, not "tests pass".
- A known defect becomes a probe test expected to fail, before the fix.
- A mistake noted a second time gets a hook/script/test. Long-running scripts run under
  `node tools/not-vibing/lock.mjs <name> -- "<command>"`.
- Work on a branch; open a draft PR (runs CI); `main` changes only through that merge.
- One home per fact: `STATUS.md`, `steps.json`, `docs/adr/`, git history. No side plan
  files.
- Session routine: `.claude/skills/*/SKILL.md` (session-start, session-end, finding,
  stage).

## Never

- No Excel/CSV importer (spec non-goal) — plans built natively. Enforced by test: no
  importer code (CI).
- No iCloud/CloudKit/push assumed — data stays local, free-account-safe. Enforced by
  boundary rule: core must not import CloudKit/Network (precommit text/boundary + CI).
- Logs never rewritten by plan edits — resolved targets snapshotted into each session.
  Enforced by snapshot-immutability test (CI).
- Reference values never updated silently — user confirms before a training max changes.
  Enforced by UI ask rule (user action; Claude Code only).
- No signing identities, Apple credentials, personal data in repo — bundle-id prefix
  configurable. Enforced by CI secret scan + `.gitignore`.
- Adjustment rule active only when on globally AND per plan; reduction amount
  user-configurable. Enforced by computable setting + test (CI).

Bash can still write protected paths indirectly: the hooks guard the edit tools, not the
shell. A never-rule that must hold against the shell gets a test in the git hook and CI.

## Pitfalls

- xtool widget-extension support verified 2026-12-22 (M0 spike): embeds via `extensions:`
  in xtool.yml. `@Observable` compiles for iOS targets; SwiftData still unverified — GRDB +
  `ObservableObject` fallbacks stay chosen. xtool.sh is a JS SPA: `webfetch` returns empty;
  use websearch or the raw DocC sources in github.com/xtool-org/xtool.
- Dev host is Fedora 45 + swiftly Swift 6.4.4 (Fedora not officially supported). Two
  setup steps the pre-commit hook (`swift build`) depends on:
  `sudo dnf install -y libxml2_2.13` (toolchain binary needs `libxml2.so.2`; Fedora 45
  ships `.so.16`), and GNU gold as the linker — Swift probes `/usr/sbin/ld -version_details`
  for gold's JSON, which binutils 2.47 `ld.bfd` no longer emits, so
  `sudo dnf install -y binutils-gold && sudo alternatives --set ld /usr/bin/ld.gold`.
  Revert with `sudo alternatives --auto ld`. CI runs on a pinned `ubuntu-24.04` runner where
  plain `swift build` works (the linker probe passes there); keep the CI command plain, and do
  **not** switch CI to `ubuntu-latest` — it is now Ubuntu 26.04, which `swift-actions/setup-swift`
  rejects.
- The OpenCode iPad app fetches slash commands when it connects and ignores `command.updated`
  events: after adding or editing `.opencode/commands/`, quit and reopen the app — a server-side
  `opencode reload` does not refresh a running app session (seen on v2.6.6).
