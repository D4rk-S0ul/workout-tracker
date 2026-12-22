# Status

<!-- Rewritten (not appended) at every session end. At most 60 lines. The only file a new
     session reads besides AGENTS.md. History lives in git, steps in steps.json. -->

Last session: 2026-12-22.

## Where we stand

- Setup live on the public repo; CI is a real gate (green baseline run 49892172681); branch
  protection on `main` — green PR with `check` required, enforced for admins. License:
  PolyForm Noncommercial 1.0.0. steps.json: step 0.1 pass (tier 1); 0.2–0.5 and M0 still
  `pass: false`.
- Harness: `/session-start` and `/session-end` work as OpenCode slash commands via
  `.opencode/commands/` shims that load the `.claude/skills/` routines (PR #5, CI `check`
  green, run 51026800311, awaiting the user's merge decision). OpenCode skills are **not**
  slash commands there; the iPad app fetches the command list at connect time — quit and
  reopen the app after command changes (AGENTS.md → Pitfalls).
- Toolchain on the dev host: Swift 6.4.4 (swiftly, Fedora 45) and **xtool 1.26.0, installed
  2026-12-22** (`/usr/local/bin/xtool`). The AGENTS.md note "Swift and xtool are not
  installed on this host" is stale — replace it with measured results when M0 runs.

## What changed

- Fixed `/session-start` missing in OpenCode (it had cost several sessions): added the
  project command shims and the AGENTS.md pitfall; verified tier 1 via `/api/command` at
  this location and in the app after a restart. The global shim that leaked `session-end`
  into every project was removed from the dev machine (outside this repo).

## Next step

- xtool first-app tutorial (https://xtool.sh/tutorials/xtool/first-app — the page returned
  empty to the fetcher on 2026-12-22; drive from `xtool --help` and retry the page), as the
  lead-in to step M0: verify `xtool dev build --ipa` exits 0 (criterion as written; kill
  line: two sessions), then update the stale AGENTS.md toolchain note with what was measured.
- After that, step 0.2: load resolver (`percentOfReference` / `percentOfTotalLoad` /
  `bodyweight` → kg, Brzycki + 0.5 kg rounding); extend `LoadResolutionTests`, then
  `swift test --filter LoadResolutionTests`.

## Waiting for the user

- Merge PR #5? `check` green (run 51026800311); docs/commands-only change.
- M0's Apple-ID auth question (an earlier 503 at `gsa.apple.com`) — the xtool build will
  show whether it still blocks signing.
- Proposal, undecided: a consistency check (audit or hook) that every `.claude/skills/`
  routine has a matching `.opencode/commands/` shim, so this class of gap cannot recur
  silently.