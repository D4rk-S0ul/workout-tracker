# Project Spec: Native iOS Workout Planner & Tracker (Swift / SwiftUI, built on Linux with xtool)

## 0. Environment notes

- Development happens on Linux with xtool: no Xcode, no simulator, no SwiftUI previews. On-device testing happens by sideloading.
- Since there is no simulator, keeping business logic in a pure-Swift package that builds and tests on Linux (`swift test`) is preferred, with only UI/platform code iOS-only.
- The attached Excel file is the example of the plan structure the app must be able to express. It is a design reference only; there is no importer.

## 1. Product vision

Replace a rigid Excel workout spreadsheet with a native iOS app in which users **build, follow, edit, share, and log** structured multi-week training plans. The reference use case is a 14-week periodized strength program for climbing (blocks of hypertrophy, maximal strength, and contrast training, with deloads and test weeks), but the app must be generic enough for any block-periodized plan.

Core principles:
- **No Excel/CSV importer.** Users create plans natively in the app, with the same structure as the spreadsheet (block lengths, training days, exercises, sets, reps, loads, rest, per-week variation).
- **Plan sharing.** Users can share plans (and edited variations of them) with each other. The sharing mechanism is not decided yet.
- **Logging.** Users log completed sets, reps, and weights per session, with reference to previous performance and block targets.
- **Local database** for plans and logs on the device.

## 2. Target users & platform

- Me plus a handful of friends, sideloaded as an `.ipa`. English UI first; structure all strings for later German localization (`String(localized:)` / String Catalog if xtool supports it, otherwise a simple wrapper).
- Minimum iOS version: no restriction; the latest iOS is fine.
- Units: kg, seconds. (Unit setting is a later feature; do not hard-code kg into stored data names, e.g. store `loadKg`.)

## 3. Distribution context (free Apple ID + SideStore)

- Distribution: `.ipa` sideloaded with SideStore (auto-refresh every 7 days) using a free Apple ID.
- Free Apple IDs generally cannot provision paid capabilities such as APNs/remote push, iCloud/CloudKit, App Groups, HealthKit, Associated Domains, or the Time-Sensitive Notification entitlement. Nothing is forbidden: the design simply does not assume any of them will work. If one turns out to work, it can be used. `[Likely]` for the capability list; unverified.
- App IDs: free accounts are limited to roughly 10 App IDs per 7 days and 3 active sideloaded apps. The intended structure is the main app `com.<username>.workouttracker` plus a widget extension `com.<username>.workouttracker.widget` (prefixed with the main ID), so more targets or extensions cost more App IDs.
- Live Activities: the intended approach is to pass all data via `ActivityAttributes` / `ContentState` when the activity is requested, with local updates only (no push tokens) and without App Groups. The main app needs `NSSupportsLiveActivities = true` in its Info.plist. Whether this works under a free account is to be tried.
- Data: a SideStore refresh keeps app data; deleting and reinstalling the app destroys it (see backup in 6.2).

## 4. Tech stack & build pipeline

- Linux host, **xtool** (`Package.swift` + `xtool.yml`), build with `xtool dev build --ipa`. `[Likely]` command name.
- Swift + SwiftUI. Widget/Live Activity via WidgetKit + ActivityKit.
- **Persistence:** local database. Options are GRDB.swift (SQLite via SwiftPM) or SwiftData. SwiftData's `@Model` macro lives in Xcode's toolchain and may not compile on Linux `[Likely]`; it can be tried. GRDB is the fallback. Storage can sit behind repository protocols so the backend can be swapped.
- Observation: `@Observable` and other macros may or may not work with the xtool toolchain; they can be tried, with `ObservableObject` / `@Published` as the alternative.
- SwiftUI `#Preview` is macro-based and probably unusable on Linux.
- Assets/app icon: `[Guessing]` asset catalog compilation (actool) is not available on Linux. How xtool handles icons/resources has to be established.
- **Widget extension in xtool:** `[Guessing]` that xtool supports app extensions via `xtool.yml`. Widget extension support is a prerequisite for the Live Activity requirement.

### Suggested package layout

- `WorkoutCore` (pure Swift, Linux-testable): domain models, plan/progression engine, Brzycki/1RM math, load resolution, plan serialization + schema versioning, validation.
- `WorkoutStore` (Linux-testable if GRDB builds there): repositories, migrations.
- `WorkoutApp` (iOS only): SwiftUI views, view models, timers, notifications, platform glue.
- `WorkoutWidget` (iOS only): Live Activity UI.
- `ActivityAttributes` type must be shared by app and widget; put it in a small shared module that both targets import (no App Group needed for compile-time sharing).

## 5. Domain model (requirements; exact types are left open)

**Plan** → ordered **Blocks** → each Block has a length in weeks, a set of **Training Days** (named slots, e.g. "Tuesday – Push/Pull", with a suggested weekday), and per-**Week** metadata.

Requirements the model must satisfy:

1. **Block length and week types are editable.** A week has a kind: `loading`, `deload`, `test`, `custom`, plus a label. Example block shapes: 4 loading + 1 deload; 3 loading + 1 test.
2. **Per-week progression without duplicating the whole block.** A block defines the base prescription once; weeks apply progression rules and/or explicit overrides. Required rule types:
   - constant weekly increment in percentage points (e.g. +1.5 %-points/week);
   - compounding increment on a reference value (e.g. reference 1RM grows ~1–1.5 %/week while percentage values stay fixed);
   - volume scaling for deloads (e.g. −40–50 % sets at maintained intensity) and intensity scaling (e.g. −10 %);
   - explicit per-week, per-exercise, per-set overrides (sets/reps/load/rest).
3. **Exercise types:**
   - `weightReps` (e.g. bench press);
   - `bodyweightPlusAdded` (e.g. weighted pull-ups: total load = body weight + added; support negative added load for assisted/unloaded hangs);
   - `timedHold` (e.g. 7 s max hang);
   - `timedIntervals` (e.g. 10 s on / 6 s off, N reps per set, rest between sets; the sheet uses up to 12 hangs per set, one set per grip. The number of hangs is a result, not a prescription: a set ends at the first hang that fails to reach the target duration, so the timer needs an input to mark a failed hang, and the hang count is logged per set and grip, e.g. 11/9).
   - Exercises can have **variants** (e.g. grip types Half crimp / Open) with separate reference values, and a plan can alternate or order variants by week or session (e.g. H/O alternating within a set, or which grip comes first switching weekly).
4. **Set prescription:** reps or duration; load as one of `absoluteKg`, `percentOfReference(lift, %)`, `percentOfTotalLoad(%)` (fingerboard-style, body weight + added), or `bodyweight`; target RIR (optional); rest after set (seconds, with a plan-level default); free-text note. Support "N sets × template" plus per-set deviations (e.g. 12/10/8/6 reps at 65–80 %).
   - **Ranges:** any numeric prescription value (sets, reps, duration, rest, and similar) can be a fixed value or a range (e.g. sets 4–5, 3–5 attempts). When a plan is imported, the importing user must pick a value within each range (no silent default), and the chosen values are stored with their copy of the plan. The chosen value can be changed later.
5. **Grouping:** superset groups and **contrast pairs** (heavy conditioning set → pause → explosive set → pause), with the intra-pair pause configurable and usable by the timers.
6. **Reference values ("training maxes")** per lift: value, kind (direct 1RM / estimated from nRM), date, source. Loads defined as % of a reference resolve at session time. Support the **Brzycki** formula (`1RM = w / (1.0278 − 0.0278·reps)`) for nRM → 1RM estimation, noting it is most reliable below 10 reps. Loads for bodyweight-based exercises, fingerboard hangs (per grip) included, follow one rule: the percentage applies to the reference **total load** (body weight + added load, both from the reference day), and the displayed added load is `% × reference total load − reference-day body weight` (negative when unloading below body weight). Resolved weights are rounded to 0.5 kg (rounding step configurable). Which test supplies the reference for which blocks/weeks is part of the plan (in the sheet: start test → block 1 and its taper, day-15 test → block 2 and its taper, day-30 test → block 3 and its taper; fingers per cycle phase likewise). A **test week/day** records an nRM or direct 1RM and can update the reference values for subsequent blocks or a restarted cycle (user confirms; never silently).
   - For bodyweight exercises, the reference states whether percentages apply to **total load** or **added load**, as an explicit per-lift setting. In the reference sheet, pull-up percentages apply to total load (body weight + added) and the displayed added load is the resolved total minus body weight.
7. **Cycles:** a plan can be restarted as a new cycle from updated reference values while keeping old logs and old cycle snapshots. When the final scheduled day of the current cycle has a completed attempt, the app automatically suggests the next cycle. The last cycle's final test results are proposed as the new cycle's start references (user confirms; never silently), and the start test the new cycle would otherwise schedule right after the final test is satisfied by the carried-over results, so the same 1RM is not tested twice on consecutive training days.
8. **Adjustment rules (v1):** the plan applies load adjustments automatically based on logged performance, as the Excel sheet does. The attached sheet is the reference for exact behavior. The rule currently used there:
   - tracked **separately per lift/exercise** (pull-up and bench independently);
   - set 1 counts as achieved only if **actual reps ≥ target reps and actual weight ≥ target weight** (an empty actual weight counts as the target weight);
   - counted in **training days** (sessions in which the lift was scheduled), not calendar days; days with no logged entry do not interrupt the series;
   - if set 1 is not achieved on **2 consecutive training days**, the next **2 training days** are reduced by **5 percentage points of 1RM** (e.g. 80 % → 75 %);
   - the reduction is **not cumulative**: it is always the configured reduction (default −5 percentage points) from the plan, and it triggers even if one of the two missed days was itself already reduced;
   - **test days reset** all adjustment state;
   - adjusted days are visibly marked in the plan and in the log;
   - the reduction is always in **percentage points of 1RM** (no percent-of-load mode).

   Settings: the reduction amount is **one global setting for all exercises** (default 5 percentage points). The adjustment rule can be **turned off entirely in the settings** and **per plan**; it is active only when it is on in both. Applied adjustments are visible in the resolved target for the affected sessions, and the adjustment applied is stored with each session's target snapshot.

**Logging model:** `Session` (date, plan/cycle/block/week/day refs, body weight at session, notes, start/end time) and `SetLog` (exercise, set index, target snapshot (including any applied adjustment), actual reps/duration/load, actual RIR, completion timestamp, skipped flag, note). Always **snapshot the resolved target** into the log so later plan edits never rewrite history.

## 6. Features by area

Screen layouts and navigation are not decided yet. This section describes capabilities only.

### 6.1 Plan creation & editing
- Create, duplicate, rename, and delete plans; define blocks, days, exercises, and sets.
- The resolved prescription (loads, reps, sets, rest) for any week of a plan can be computed from the plan and its reference values.
- Validation of plans (e.g. missing reference value, negative load, empty day).

### 6.2 Sharing
- Users can share plans with each other. The mechanism (e.g. file-based, backend-based, or other) is not decided yet; the constraints in section 3 apply to whatever is chosen.
- A shared plan carries a schema version so that plans from different app versions can be handled.
- Sharing a plan does not include the sender's logs.
- Importing a plan lets the importing user choose a value for every range in the plan (see ranges in section 5).
- A full backup/restore of all local data (plans, logs, settings) exists, because a SideStore reinstall wipes the app's data.

### 6.3 Logging
- Per set: actual reps or duration, actual load, and actual RIR are recorded against the target.
- Previous performance and the current block target are available when logging.
- Logging a set starts the configured rest timer (6.4).
- An interrupted session can be resumed after the app is killed.
- A completed session can be repeated as a fresh attempt of the same scheduled day without changing the plan; both attempts stay in the log, and the latest attempt is the one used for continuing the plan and for adjustment-rule counting.
- Per-exercise and per-lift history, including estimated 1RM over time.
- Test weeks: recording an nRM or direct 1RM, with the Brzycki estimate and a confirmation before reference values are updated; recorded test results belong to the test-day session log so they can carry over into the next cycle.

### 6.4 Timers

1. **Rest timer (Live Activity):** logging a set starts a countdown using `Text(timerInterval:countsDown:)` inside the Live Activity (lock screen + Dynamic Island, compact/expanded/minimal), showing exercise name, set info, and the end timestamp, with no background execution needed to keep it ticking. Schedule a local `UNTimeIntervalNotificationTrigger` for the end of rest (alert + sound). Starting a new rest replaces the current activity/notification; skipping or finishing ends them. Handle the 8-hour Live Activity limit and stale state (use `staleDate`; end the activity on next app foreground if expired). Handle the user disabling Live Activities (graceful fallback to notification + in-app timer).
2. **In-app exercise timer (time-based sets):** a timer for `timedHold` and `timedIntervals`: pre-start countdown (configurable, e.g. 3–5 s), work/rest phases for interval protocols (e.g. 10 s on / 6 s off × N), **haptic and audible cues** at phase changes and the last 3 seconds, auto-advance, pause/abort, and result capture (actual hold time, reps completed before failure). Keep the screen awake while active (`isIdleTimerDisabled`). Use `AVAudioSession` for cues; also schedule end-of-set local notifications as a safety net if the app is backgrounded. Background audio modes may or may not work with a free account `[Guessing]`; they can be tried.
3. Timer state must be driven by absolute end timestamps, not by decrementing counters, so it survives suspension and relaunch.

### 6.5 User-configurable values
- Default rest times, timer countdown length, sound/haptic toggles, body weight (with history), adjustment rule on/off and reduction amount (global).

## 7. Non-functional requirements

1. **Testing:** unit tests for the progression engine, adjustment rules (including the non-cumulative case and the training-day counting), load resolution, Brzycki, plan serialization round-trip, schema-version handling, and migration. Ideally they run with `swift test` on Linux.
2. **Performance:** logging a set must feel instant; no blocking DB work on the main thread.
3. **Data safety:** migrations versioned from day one; never lose logs on schema change.
4. **Backup:** full-data backup/restore (see 6.2).
5. **Dependencies:** must build with SwiftPM for iOS from Linux.

## 8. Milestones

- **M0: Toolchain spike (first):** a trivial app + widget extension that (a) builds an `.ipa` with `xtool dev build --ipa`, (b) starts a Live Activity with a `Text(timerInterval:)` countdown, (c) schedules a local notification, (d) reads/writes one GRDB (or fallback) table, (e) uses at least one `@Observable`/macro feature to test macro support.
- **M1: Core:** domain model, progression engine, adjustment rules, load resolution, Brzycki, plan serialization, tests (Linux).
- **M2: Store + plan creation/editing** (a full multi-block plan can be created and edited).
- **M3: Session logging** + history basics.
- **M4: Timers** (Live Activity rest timer, in-app hang/interval timer, notifications).
- **M5: Sharing + backup.**
- **M6: Polish:** progress history, test-week flow, configurable values.
- **Stretch:** cycle restart wizard, German localization, unit switch (kg/lb).

## 9. Repository & licensing

- The project is developed in a public GitHub repository under the author's account. The source-code license is decided by the author and kept in a `LICENSE` file at the repo root; intended terms are that others may use, modify, and reuse the code (credit to the author is welcome) but may not use it commercially without the author's permission.
- The repository contains no signing identities, provisioning profiles, Apple ID credentials, or personal data. The bundle identifier prefix is configurable.
- Third-party dependencies are listed with their licenses.

## 10. Non-goals (v1)

No Excel/CSV importer.

## 11. Definition of done (v1)

I can build a plan equivalent to my reference spreadsheet inside the app (multi-block, per-week progression, deload and test weeks, contrast pairs, timed hangs), train through a week logging every set with a lock-screen rest countdown and a working hang timer, and share the plan so that a friend can train from it, all on a sideloaded free-account install with the App ID structure described in section 3.
