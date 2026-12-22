# Status

<!-- Rewritten (not appended) at every session end. At most 60 lines. The only file a new
     session reads besides AGENTS.md. History lives in git, steps in steps.json. -->

Last session: 2026-12-22.

## Where we stand

- M0 spike, session 1 of the 2-session kill line: `xtool dev build --ipa` exits 0 on the
  dev host — unsigned 5.0 MB .ipa with embedded WidgetKit extension (`m0spikeWidget.appex`,
  widgetkit-extension plist), `NSSupportsLiveActivities` injected via app `infoPath`,
  `@Observable` macro compiles (Swift 6 mode, iOS 27.3 SDK). steps.json: 0.1 pass; M0
  `pass: false` with clause-by-clause result; 0.2–0.5 still `pass: false`.
- Signed builds 409 ("no current IOS devices on this team") until a device is registered —
  auth itself works (`xtool auth status`: logged in, token to 2027-12-21).
- CI green on main (run 51030357704, PR #6); main == origin; no releases, no tags.
- Spike project lives outside the repo: `~/Documents/Programming/m0spike` (evidence/ holds
  the build logs and the unsigned .ipa).

## What changed

- M0 build increment done: `xtool new` → GRDB + Live Activity widget extension +
  `UNTimeIntervalNotificationTrigger` + `@Observable` model; five builds to exit 0 (API
  findings recorded under the live-activity-widget measurement). AGENTS.md toolchain note,
  ipa command line and widget-extension pitfall replaced with measured facts.

## Next step

- M0 device session (needs the user + the phone; consumes kill-line session 2): connect the
  phone via USB (start `usbmuxd`; `xtool dev run` registers it) or try SideStore with the
  unsigned .ipa — then verify Live Activity start, notification firing and the GRDB
  read/write, and flip M0 `pass` only if the criterion as written is met. If the Live
  Activity cannot start, record the re-scope decision in docs/adr/ per the kill line.
- After that, step 0.2: load resolver (`percentOfReference` / `percentOfTotalLoad` /
  `bodyweight` → kg, Brzycki + 0.5 kg rounding); extend `LoadResolutionTests`, then
  `swift test --filter LoadResolutionTests`.

## Waiting for the user

- Phone access for M0's device clauses (USB or SideStore) — everything else is done.
- Proposal, undecided: a consistency check (audit or hook) that every `.claude/skills/`
  routine has a matching `.opencode/commands/` shim.
- Outside review is due (never done; 7+ commits, 2 active weeks): `/not-vibing:review`
  before the next number-driven decision.
