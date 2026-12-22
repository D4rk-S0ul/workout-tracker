# Status

<!-- Rewritten (not appended) at every session end. At most 60 lines. The only file a new
     session reads besides AGENTS.md. History lives in git, steps in steps.json. -->

Last session: 2026-12-22.

## Where we stand

- M0 spike session 1 done and merged (PR #7, main `48fc546`; post-merge CI run
  51034600908 green): `xtool dev build --ipa` exits 0, unsigned 5.0 MB .ipa with embedded
  WidgetKit extension, `NSSupportsLiveActivities` injected, `@Observable` compiles (tier 1).
  M0 `pass: false` — clauses 2–4 (Live Activity start, notification firing, GRDB
  read/write) compile-only, device-unverified. Kill line: the device session is session 2
  of 2.
- ADR 0001 recorded on PR #8 (draft, CI run 51036701081 green, awaiting the merge okay):
  friends seed SideStore once per device and sign with their own free Apple ID; the user
  publishes .ipa assets to GitHub Releases; `xtool dev run` (USB) stays the dev path.
- Device registration is USB-only (`xtool ds devices` offers just `list`), so signing and
  `xtool dev run` need the phone connected at least once; auth itself works (token to
  2027-12-21).
- Spike project outside the repo: `~/Documents/Programming/m0spike` (evidence/ holds the
  build logs and the unsigned .ipa).

## What changed

- M0 build increment: `xtool new` → GRDB + Live Activity widget + notification trigger +
  `@Observable`; five builds to exit 0 (API findings in the live-activity-widget
  measurement). AGENTS.md toolchain note, ipa command and widget pitfall now measured facts.
- Distribution decision confirmed with the user → docs/adr/0001 (SideStore seed + GitHub
  Releases); this STATUS/steps update rides the same PR.
- Outside review deferred to the next session by the user.

## Next step

- Merge PR #8 on the user's okay (ADR 0001 + this session-end commit); CI green.
- `/not-vibing:review` is due — first action next session (never done; 9 commits).
- M0 device session (kill-line session 2, needs the user at home with the phone + cable):
  `xtool dev run` registers → signs → installs; then the 3-tap test (Live Activity
  countdown, 60 s notification, GRDB counter persisting across a restart). Flip M0 `pass`
  only if the criterion as written is met; if the Live Activity cannot start, record the
  re-scope decision in docs/adr/ per the kill line. Optional same evening: seed SideStore
  on the user's own phone for cable-free refresh (ADR 0001).
- After that, step 0.2: load resolver (`percentOfReference` / `percentOfTotalLoad` /
  `bodyweight` → kg, Brzycki + 0.5 kg rounding); extend `LoadResolutionTests`, then
  `swift test --filter LoadResolutionTests`.

## Waiting for the user

- Okay to merge PR #8 (asked; CI green).
- Phone + cable at home for the M0 device session.
- Proposal, undecided: a consistency check (audit or hook) that every `.claude/skills/`
  routine has a matching `.opencode/commands/` shim.
