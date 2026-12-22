# Status

<!-- Rewritten (not appended) at every session end. At most 60 lines. The only file a new
     session reads besides AGENTS.md. History lives in git, steps in steps.json. -->

Last session: 2026-12-22.

## Where we stand

- M0 spike PASSES: all five clauses tier 1 (device session 2026-12-22, iPhone17,1 /
  iOS 27.3, free team XTL-36B8YGZDSS). Artifacts in ~/Documents/Programming/m0spike/
  evidence/: session2b syslog + digest, two lock-screen screenshots (Live Activity
  4:33/3:21 + delivered banner), 3-row GRDB sqlite pulled from device, v2 ipa + logs.
  steps.json M0: pass true, per-clause artifact paths, 6 findings.
- Toolchain: xtool 2.0.0-beta.5 (AppImage extracted at ~/xtool-work/squashfs-root/
  usr/bin/xtool). 1.26.0 stable dead-strips widget appexes (upstream #313, fix PR #393
  unmerged) — never use 1.26 for widget work. v2 needs the swiftly workarounds recorded
  in steps.json M0 findings (symlinked PackageDescription module, LD_LIBRARY_PATH).
- Kill-line rules (a)–(d): none triggered. Device session budget 2/2 consumed; none
  needed for M0 — any later step needing a device session requires asking the user.
- Host: 7.7 GiB RAM box — cap builds (`taskset -c 0,1`), scratch on /home, never /tmp
  (tmpfs is RAM and died with the reboot mid-session).

## What changed

- steps.json: M0 pass true; perClause 1–4 tier 1 with artifact paths; findings added
  (toolchain dead-strip, v2 workarounds, --sign 409/USB registration, host memory,
  notification-race fix, silent-by-design sound). STATUS rewritten.
- m0spike spike code (separate dir, not this repo): notification authorize→add race fix.
- Evidence added to m0spike/evidence/: screenshots, 3-row sqlite, v2 ipa + build/run
  logs, session2b syslog + digest.

## Next step

- Batch candidate (new session rule): 0.2–0.5 are all Linux-computable, so one session
  may close all four. Start with 0.2: load resolver (percentOfReference /
  percentOfTotalLoad / bodyweight → kg, Brzycki + 0.5 kg rounding); extend
  `LoadResolutionTests`, then `swift test --filter LoadResolutionTests`.
- When xtool 2.0.0 stable ships, re-verify the spike against it (beta pin is temporary).

## Waiting for the user

- Nothing blocking 0.2.