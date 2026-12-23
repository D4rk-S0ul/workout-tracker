# 0002. Plan sharing and full backup are file-based versioned JSON packages

Date: 2026-12-23. Status: accepted.

Only for a decision that would surprise a newcomer. Never rewritten; superseded by a new ADR.

## Context

SPEC §6.2 leaves the sharing mechanism undecided (file-based, backend-based or other)
and requires a full local backup because a SideStore reinstall wipes app data. Section 3
assumes no backend, cloud, push, App Groups or paid capabilities; data stays local on a
free Apple ID. Plans and session logs already persist as schema-versioned JSON payloads,
and the sharing/backup requirements are testable on Linux with `swift test`.

## Decision

- Plan sharing is file-based: one UTF-8 JSON file carrying the plan JSON and its schema
  version. It never contains the sender's session logs. Import is strict: malformed,
  empty, truncated or unsupported-version files are refused; every range requires an
  explicit in-range pick, stored with the importer's copy and changeable later.
- Full backup is one versioned file containing every plan, session log and settings
  record; restore validates the whole file first and replaces the destination's plans,
  logs and settings in one transaction. A failed validation or write leaves prior data
  untouched.
- No server, account or cloud sync is part of v1. Moving files between devices is done
  with iOS file/share UI wired later with the app shell; the Linux-tested layer is the
  file codec and store import/restore.

## Consequences

- Easier: works offline and on a free account; packages are portable, inspectable and
  testable on Linux; no backend secrets or operational cost.
- Harder: users choose where to send files; no automatic multi-device sync; a backup
  grows with the number of stored logs.
- Revisit if: sharing needs automatic sync, or free-account constraints change.
