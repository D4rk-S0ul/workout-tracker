# Spec: workout-tracker

Native iOS workout planner & tracker (Swift / SwiftUI), built on Linux with xtool,
sideloaded as an `.ipa` via SideStore on a free Apple ID. Replaces a rigid Excel
workout spreadsheet (the attached `Krafttraining.xlsx` is the design reference only —
no importer).

## Mission

Users build, follow, edit, share, and log structured multi-week block-periodized
training plans locally on the device. Reference use case: a 14-week periodized
climbing program (hypertrophy / maximal-strength / contrast blocks, deloads, test
weeks), generic enough for any block-periodized plan.

Hard constraints:
- No Excel/CSV importer; plans created natively with the spreadsheet's structure.
- No assumption of iCloud/CloudKit/push/App Groups — free-account-safe; data never
  leaves the device unless the user shares a plan file.
- Resolved targets are snapshotted into each log; plan edits never rewrite history.
- Reference values (training maxes) never update silently; user confirms.
- kg, seconds; English first, German-ready externalized strings.
- Repository contains no signing identities, Apple credentials, or personal data;
  bundle-id prefix configurable.
- Build with SwiftPM for iOS from Linux.

## Users

- Me plus a handful of friends, sideloaded `.ipa`. No analytics; nothing leaves the
  device except files the user explicitly shares.

## Components (kind of truth, reference, proxy)

| Component | Kind | Truth | Reference | Cheapest way | Proxy (tier) |
|---|---|---|---|---|---|
| Progression engine (block/week rules, overrides) | computable | Loads/reps/rest match Krafttraining.xlsx per week | Sheet + spec §5.6 | `swift test` on Linux | Hand-computed from sheet (3) |
| Load resolution / Brzycki | computable | % of reference, bodyweight+added, nRM→1RM, 0.5 kg rounding | Spec §5.6 | `swift test` known values | Formula vs. calculator (3) |
| Adjustment rules (−5 pp, training-day counting, test reset, non-cumulative) | computable | Matches spec §5.7 + sheet | Spec §5.7 + sheet | `swift test` across days | Manual day trace (3) |
| Plan serialization + schema versioning | computable | Encode/decode identity; version carried | Spec §5.6, §6.2, §7.3 | `swift test` round-trip | Codable equality (3) |
| Plan validation | computable | Missing ref / negative load / empty day rejected | Spec §6.1 | `swift test` | Expected errors (3) |
| Persistence + migrations (GRDB) | bounded+specified | Migrations versioned day one, no log loss | GRDB docs + spec §7.3 | GRDB test on Linux | In-memory stub (3) |
| Logging model (Session/SetLog snapshot) | computable | Resolved target snapshotted, immutable | Spec §5.8 | `swift test` | Snapshot==target (3) |
| Timers on absolute end timestamps | bounded | Survives suspension/relaunch | Spec §6.4.3 | Timestamp-math unit test | Pure-Swift logic (3) |
| Live Activity rest timer + widget | specified→observed | ActivityKit `Text(timerInterval:)`, local notification, 8 h, staleDate | ActivityKit docs; xtool `[Guessing]` | M0 spike on device | Compiles + notification (3) |
| In-app hang/interval timer | observed | Haptic/audio cues, screen awake, result capture | Spec §6.4.2 + AVFoundation | Device test | Timer logic (3) |
| Sharing + backup | specified | File export/import, range-picking, schema version, full backup, no logs shared | Spec §6.2 | Encode plan to file | Round-trip to data (3) |
| SwiftUI app shell | observed | User builds/navigates a plan | Spec §4 | xtool build + M0 | Compiles (3) |
| Localization | observed | Strings externalized, German-ready | Spec §2 | String wrapper | Wrapper function (3) |

Every proxy is tier 3 until checked against its reference; `pass` in `steps.json` is
`false` until tier 1 or 2 evidence exists.

## Never-rules

1. No Excel/CSV importer (spec non-goal) — plans built natively. Enforced by test: no importer code.
2. No iCloud/CloudKit/push assumed — data stays local, free-account-safe. Enforced by boundary rule: core must not import CloudKit/Network (precommit + CI).
3. Logs never rewritten by plan edits — resolved targets snapshotted into each session. Enforced by `SessionLog` + `LoggingModelTests` (CI `swift test`).
4. Reference values never updated silently — user confirms before a training max changes. Enforced by UI ask rule (user action).
5. No signing identities, Apple credentials, personal data in repo — bundle-id prefix configurable. Enforced by CI secret scan + `.gitignore`.
6. Adjustment rule active only when on globally AND per plan; reduction amount user-configurable. Enforced by `AdjustmentSettings` + `AdjustmentRuleTests` (CI `swift test`).

Rules a hook/CI enforces for every agent leave AGENTS.md (the mechanism's message says what to do). Rules enforced for Claude Code only are marked as such. Bash can still write protected paths indirectly; the hooks guard edit tools, not the shell. A never-rule that must hold against the shell gets a test in the git hook and CI.

## Stack & hosting

- Language: Swift + SwiftUI. Build tool: xtool (`Package.swift` + `xtool.yml`), `xtool dev build --ipa` (`[Likely]`).
- Persistence: GRDB.swift (SQLite via SwiftPM); SwiftData fallback if it compiles on Linux.
- Observation: `ObservableObject` / `@Published`; `@Observable` fallback if macros work.
- Localization: simple string wrapper; String Catalog only if xtool supports it.
- Tests: `swift test` on Linux (WorkoutCore, WorkoutStore). CI on PRs and `main`.
- Hosting: public GitHub repo; sideloaded `.ipa`, no cloud backend.

## Agents

Multiple agents inside opencode. `AGENTS.md` is the shared instruction file; the git
hook + CI carry enforcement for every agent/machine. The Claude Code guard covers
Claude Code; CI covers all agents.

## Milestones

M0 toolchain spike (ipa + Live Activity countdown + local notification + one GRDB table + one macro feature),
M1 core domain model/progression/adjustment/load resolution/Brzycki/serialization/tests,
M2 store + plan creation/editing,
M3 session logging + history,
M4 timers (Live Activity rest timer, hang/interval timer, notifications),
M5 sharing + backup,
M6 polish (history, test-week flow, configurable values).

## Non-goals (v1)

No Excel/CSV importer; no cloud sharing backend; no German localization; no lb unit
switch; no widget until M0 confirms xtool app-extension support.
