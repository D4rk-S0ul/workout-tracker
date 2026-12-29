---
name: session-end
description: End a work session - rewrite STATUS.md, update steps.json, commit after the user's okay, merge on the user's okay once CI is green. Use when the session's step is done or the session stops.
disable-model-invocation: true
---

Before we stop. One session is one step, or a batch of Linux-computable steps (AGENTS.md);
keep this short, the next session starts fresh.

1. Each step's result in `steps.json` (a batched session reports one result per step). `pass: true` only if the criterion as first written is
   met, on evidence of tier 1 or 2. Otherwise `pass: false` with the number against that
   criterion in `result`. Say which it is, with the command and its output, before writing.
2. Anything relaxed this session (a criterion, a threshold, a check) goes under the step's
   `weakened` with date and reason. Say it in one line, or say "nothing".
3. New measurements of a component go under its `measurements`, with tier and source.
4. Rewrite `STATUS.md` (don't append; at most 60 lines): where we stand, what changed, the
   next step, what waits for the user.
5. A decision that would surprise a newcomer: an ADR in `docs/adr/`. Anything else: nowhere
   else. No notes, plan or parked files.
6. Open findings become expected-failure probe tests (see the finding skill). A mistake made
   this session that is already in a note or a pitfall line happened twice: propose a hook,
   script or test for it instead of another note.
7. Show the proposed commit message (subject under 72 characters, saying what changed in the
   domain; the rest in the body) and commit after the user's okay. Don't run the checks
   separately: the pre-commit hook runs them, and its output is what you report. If it
   fails, fix and commit again; never skip it.
8. Push the work branch and open or update its draft pull request (CI runs there). Don't
   block on CI in the foreground: start a background watcher for that run (for example
   background Bash `gh run watch <run-id> --exit-status`) and tell the user the run id.
   When the watcher finishes, notify the user of the conclusion (phone notification tool if
   available, otherwise a session message): red -> report the failing job/step and log
   excerpt; green -> include the run id and step evidence and ask the merge question from
   step 9. Never end with only the run id and no watcher. If CI is rationed, slow or down,
   run `node tools/not-vibing/full-check.mjs` before the push and report its output: it
   records the commit the full suite passed on. The next session start reports its result.
9. Merging into `main`: once CI on the pull request is green, ask the user once, with the CI
   run id and the step's evidence in the question: "okay to merge?" On the yes: mark the
   draft ready (`gh pr ready <n>`) and merge (`gh pr merge <n> --squash --delete-branch`).
   Without an answer, or on a no: the pull request stays open for the next session. `main`
   changes only through that merge — never merge with CI red, never merge unasked. After a
   merge, the branch's STATUS line naming the PR is stale: record the merged state in the
   next docs-only follow-up PR or at the next session start (session-start/audit flag it).
