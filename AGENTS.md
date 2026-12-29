# workout-tracker

Read `STATUS.md` first (where we stand, the next step). Steps and evidence: `steps.json`.

## Mission

Native iOS workout planner & tracker (Swift, SwiftUI, built on Linux with xtool,
sideloaded `.ipa` via SideStore on a free Apple ID). Users build, follow, edit, share
and log block-periodized training plans locally. No Excel/CSV importer; no cloud/
iCloud/CloudKit/push assumed — data never leaves the device. kg, seconds; English first,
German-ready strings.

## Commands

- install: `taskset -c 0,1 swift build` (then once per clone: `git config core.hooksPath .githooks`)
- test one file: `taskset -c 0,1 swift test --filter <TestCase>`
- all checks: `node tools/not-vibing/full-check.mjs` runs the CI steps locally and records
  the commit it passed on; `taskset -c 0,1 swift test` runs tests only (CI runs everything
  on PRs and `main`)
- typecheck: `taskset -c 0,1 swift build` (under ~30 s)
- lint (non-blocking): `swift-format lint` (fallback: swiftlint)
- ipa: `xtool dev build --ipa` (evidence, versions and the `--sign` 409: steps.json, M0)

## How we work

- One step per session; a session may batch several steps only when every one of them is
  Linux-computable (tier-1/2 evidence without a device or the user's eyes) — observed or
  device steps stay one per session. Each step's criterion is written in `steps.json`
  before any result and each step gets its own commit; a weakened criterion is recorded
  under `weakened` with date and reason, never edited away (pre-commit rejects edits to an
  existing criterion/`criterionWritten` and non-append-only `weakened` entries).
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
  Tested by `SessionLog` + `LoggingModelTests` (snapshot == hand-computed target;
  encoded log byte-identical under plan edits; step 0.6, CI `swift test`).
- Reference values never updated silently — user confirms before a training max changes.
  Requirement; not yet implemented/tested (app-shell).
- No signing identities, Apple credentials, personal data in repo — bundle-id prefix
  configurable. Enforced by CI secret scan (credential and signing-artifact patterns) +
  `.gitignore`.
- Adjustment rule active only when on globally AND per plan; reduction amount
  user-configurable. Tested by `AdjustmentSettings` + `AdjustmentRuleTests`
  (gating, configurability, non-cumulative reduction; step 0.3, CI `swift test`).

Bash can still write protected paths indirectly: the hooks guard the edit tools, not the
shell. A never-rule that must hold against the shell gets a test in the git hook and CI.

## Pitfalls

- xtool/widget/Live Activity toolchain facts (versions, `extensions:` embed, `@Observable`,
  `--sign` 409, swiftly/LD_LIBRARY_PATH workarounds, dev-host setup): one home is
  `steps.json` (`live-activity-widget`, M0). SwiftData stays unverified, so GRDB +
  `ObservableObject` remain chosen. xtool.sh is a JS SPA: `webfetch` returns empty; use
  websearch or the raw DocC sources in github.com/xtool-org/xtool.
- CI runs on a pinned runner (version and reason: the comment in `.github/workflows/ci.yml`);
  keep the CI command plain and do **not** switch CI to `ubuntu-latest`.
- Host has 7.7 GiB RAM: unbounded `swift build` froze the machine twice (2026-12-22).
  Tooling caps builds with `taskset -c 0,1`; tests keep scratch under
  `~/.cache/workout-tracker-tests` (`WORKOUT_TEST_SCRATCH` override), never `/tmp` — tmpfs
  is RAM and is wiped on reboot. Full host/setup facts: steps.json M0 findings.
- The OpenCode iPad app fetches slash commands when it connects and ignores `command.updated`
  events: after adding or editing `.opencode/commands/`, quit and reopen the app — a server-side
  `opencode reload` does not refresh a running app session (seen on v2.6.6).
