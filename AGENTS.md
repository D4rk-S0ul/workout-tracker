# workout-tracker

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
- ipa: `xtool dev build --ipa` (evidence, versions and the `--sign` 409: steps.json, M0)

## How we work

- One step per session; a session may batch several steps only when every one of them is
  Linux-computable (tier-1/2 evidence without a device or the user's eyes) — observed or
  device steps stay one per session. Each step's criterion is written in `steps.json`
  before any result and each step gets its own commit; a weakened criterion is recorded
  under `weakened` with date and reason, never edited away.
- Every claim names evidence and tier (definitions: steps.json `about`); tier 3 may
  describe, never decide.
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

- No Excel/CSV importer (spec non-goal) — plans built natively. To be enforced by a
  no-importer test (future; no test exists yet).
- No iCloud/CloudKit/push assumed — data stays local, free-account-safe. Enforced by
  boundary rule: core must not import CloudKit/Network (precommit text/boundary + CI).
- Logs never rewritten by plan edits — resolved targets snapshotted into each session.
  Enforced by `SessionLog` + `LoggingModelTests` (snapshot == hand-computed target;
  encoded log byte-identical under plan edits; step 0.6, CI `swift test`).
- Reference values never updated silently — user confirms before a training max changes.
  Enforced by UI ask rule (user action; Claude Code only).
- No signing identities, Apple credentials, personal data in repo — bundle-id prefix
  configurable. Enforced by CI secret scan (credential and signing-artifact patterns) +
  `.gitignore`.
- Adjustment rule active only when on globally AND per plan; reduction amount
  user-configurable. Enforced by `AdjustmentSettings` + `AdjustmentRuleTests`
  (gating, configurability, non-cumulative reduction; step 0.3, CI `swift test`).

Bash can still write protected paths indirectly: the hooks guard the edit tools, not the
shell. A never-rule that must hold against the shell gets a test in the git hook and CI.

## Pitfalls

- xtool build/widget-extension measurements (versions, `extensions:` embed, `@Observable`,
  `--sign` 409): one home is steps.json (`live-activity-widget`, M0). SwiftData stays
  unverified, so GRDB + `ObservableObject` remain chosen. xtool.sh is a JS SPA: `webfetch`
  returns empty; use websearch or the raw DocC sources in github.com/xtool-org/xtool.
  Widget builds need xtool 2.0.0-beta.5 (extracted AppImage at ~/xtool-work); 1.26.0
  stable dead-strips widget appexes (upstream xtool-org/xtool#313). Full story and the
  swiftly/LD_LIBRARY_PATH workarounds: steps.json M0 findings.
- Dev host is Fedora 45 + swiftly Swift 6.4.4 (Fedora not officially supported). Two
  setup steps the pre-commit hook (`swift build`) depends on:
  `sudo dnf install -y libxml2_2.13` (toolchain binary needs `libxml2.so.2`; Fedora 45
  ships `.so.16`), and GNU gold as the linker — Swift probes `/usr/sbin/ld -version_details`
  for gold's JSON, which binutils 2.47 `ld.bfd` no longer emits, so
  `sudo dnf install -y binutils-gold && sudo alternatives --set ld /usr/bin/ld.gold`.
  Revert with `sudo alternatives --auto ld`. CI runs on a pinned `ubuntu-24.04` runner; keep
  the CI command plain and do **not** switch CI to `ubuntu-latest` (why the pin: the comment
  in `.github/workflows/ci.yml`).
- Host has 7.7 GiB RAM: unbounded `swift build` froze the machine twice (2026-12-22).
  Cap builds/runs with `taskset -c 0,1`; keep scratch dirs on disk (`/home/...`), never
  `/tmp` — tmpfs is RAM and is wiped on reboot.
- The OpenCode iPad app fetches slash commands when it connects and ignores `command.updated`
  events: after adding or editing `.opencode/commands/`, quit and reopen the app — a server-side
  `opencode reload` does not refresh a running app session (seen on v2.6.6).
