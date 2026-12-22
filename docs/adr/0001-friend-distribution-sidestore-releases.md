# 0001. Friend distribution: each device seeds SideStore once with its own Apple ID; ipa via GitHub Releases

Date: 2026-12-22. Status: accepted.

Only for a decision that would surprise a newcomer. Never rewritten; superseded by a new ADR.

## Context

The mission sideloads the app on a free Apple ID. The toolchain path is now measured
(M0 spike session 1, 2026-12-22, tier 1): `xtool dev build --ipa` exits 0 on the Linux dev
host and embeds a WidgetKit extension; signed builds need a device registered with the team
(Apple 409 without one). The user wants to share the app with friends who can install and
re-sign it without access to the user's PC, including while away from home. SideStore is not
yet set up on any device. Free Apple ID signatures expire after 7 days.

## Decision

- The user builds the `.ipa` with xtool on the home PC and publishes it as a **GitHub
  Release** asset on the public repo; friends download from there. The user's PC is never in
  a friend's install or update loop.
- Each friend's device is seeded once: SideStore installed over USB from any computer (the
  friend's own or the user's), then the friend adds **their own free Apple ID** in SideStore —
  never the user's (free-team device/app limits; credential separation).
- After seeding, SideStore signs, installs and auto-refreshes on-device; no computer needed
  afterwards, anywhere.
- `xtool dev run` (USB) stays the user's own dev path: build → register → sign → install.

## Consequences

- Easier: friends are self-sufficient; an update is a Release asset, not a meetup.
- Harder: every device needs the one-time USB seed; the public repo publishes binaries
  (acceptable now — sample app, no personal data; revisit if that changes).
- Friends need iOS 16.1+ for Live Activities (17+ preferred), Developer Mode on, and the
  profile trusted. Live Activities and local notifications need no special entitlement, so
  they should work under free signing — to be confirmed on device in M0 session 2.
- Revisit if: Apple changes free-account signing (7-day expiry or limits), SideStore's
  on-device refresh proves unreliable, or a paid Developer Program enrollment makes
  TestFlight viable.
