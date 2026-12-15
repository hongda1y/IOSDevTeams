---
name: ios-fix
description: Fix a bug, crash or failing test with the ios-debugger subagent — root cause, smallest fix, regression test, full test run and a Docs/Progress.md row. Also triages a folder of crash logs (Xcode Organizer, .ips, .crash) and fixes the most common crash first. Use when the user runs /ios-fix.
argument-hint: <what's wrong | failing test name | crash log file or folder> [auto] [push]
disable-model-invocation: true
---
# Fix a bug or crash with ios-debugger

Arguments: `$ARGUMENTS` — one of:
- a description of the bug ("the app crashes when I tap Pay twice"), with steps if the user gave them
- a failing test name (`FavoritesViewModelTests/testRemove`)
- a crash log file, or a **folder of crash logs** (`.ips`, `.crash`, an Xcode Organizer
  `.xccrashpoint` export) → crash triage first (step 2)
- optionally `auto`: don't stop to ask which crash to fix — take the most frequent one.

If nothing is given, ask the user what's wrong. A pasted crash log in the conversation counts.

You are the **main session**. You don't fix code yourself: `ios-debugger` does. You choose
what it works on, pass it everything it needs (it doesn't see this conversation), check its
result and log it.

**Runs alone:** `ios-debugger` builds, and every agent shares one build folder. Don't start
this while `/ios-feature`, `/ios-localize` or another building agent is running. If one is,
tell the user and stop.

**Read `.claude/team/main-session.md` first** — report files, the progress log and git.
Every agent prompt names a report file `Docs/Handoffs/<area>/<nn>-<role>.md` (area: `fix-<short-bug-name>`);
agents return a short summary and you pass paths, not copied text.

**Version control:** follow main-session.md "Version control": before the first step, create or
switch to `fix/<short-bug-name>`; after each step, commit its changes with its `Docs/Progress.md` row
(`fix(<area>): <root cause in a few words>`); at the end, push and open a PR only when the arguments include `push` or the
user says yes when you ask in the report.

## 1. Collect what the debugger needs
- The symptom in one sentence, the steps to reproduce, expected vs. actual.
- Any crash log, error text or failing test output the user gave (paste it in full into the
  prompt, or give the file path).
- The feature or area, if you can tell (`Docs/Plans/*.md`, `Design/SCREENS.md`).
If the steps are missing and the bug isn't a crash log or a failing test, ask the user once.
Then go on with what you have (`auto`: go on without asking).

## 2. Crash triage (only for a folder or several crash logs)
Group them:
`python3 tools/crash/group-crashes.py <folder or files>`
It prints a table: one row per crash group (same exception and same first frame in the app's
own code), most frequent first, with versions, iOS versions, dates seen and one example file.
- Show the user the table (top 10 rows at most) and ask which group to fix — default the top
  one. `auto`: take the top one.
- A Crashlytics CSV export is already grouped by issue: sort it by crash count instead.
- Groups whose frame says `(no app frame)` crashed inside Apple or third-party code. Still
  fixable (the cause is usually in how the app calls it), but say so to the debugger.
- Log one row: `| <time> | <area> | Crash triage | done | <n> crashes, <g> groups, fixing #<k> |`
Fix **one group per debugger run**. After it's done, ask the user whether to do the next one
(`auto`: stop after one, and list the rest).

## 3. Run `ios-debugger`
Prompt it with:
- the project root, and that it runs alone (no other building agent is running)
- the symptom, steps, expected vs. actual, and the full log or file path from step 1
- for a crash group: the example file, the count, app and iOS versions, dates seen, and the
  other files in the group so it can check that the fix covers them
- "append your row to `Docs/Progress.md` as your instructions say"

## 4. Check the result
Read its summary; open its report file (Symptom · Root cause · Fix · Regression test ·
Verified · Risk) when you need the details for the user.
- **Fixed** — the debugger isn't covered by the build gate, so check it yourself: run the
  CLAUDE.md "Build" command (`build-for-testing`), then "Test with counts". If either fails,
  send the errors back to `ios-debugger` once. If it still fails, stop and tell the user.
- **Files changed** — the change should be small and at the root cause. If it touched
  `project.pbxproj`, `Package.swift` or `.claude/`, or rewrote far more than the fix needs,
  tell the user before going on.
- **Not reproduced** — show the user what it tried and ask for more detail (exact steps,
  device, iOS version, a full crash log). Don't retry without new information.
- **Needs decision** — the app does what the plan says and the plan is wrong. Give the user
  the question; it's not a bug fix (a plan change goes to `ios-architect`).
- **Handoffs** it lists (for example a project-file change) → pass them on as CLAUDE.md says.

## 5. Log
`ios-debugger` appends its own row to `Docs/Progress.md`. Check that it's there and correct.
If it's missing, add it yourself (`date '+%Y-%m-%d %H:%M'` for the time):
`| 2026-11-10 14:05 | <feature or area> | Bug fix | done | <root cause in a few words>; test <name>; <n> tests passed |`
Results: `done`, `not reproduced`, `needs decision`, `failed`.

## 6. Report to the user
Short, in this order:
- **Symptom** and **root cause** (file:line, one or two sentences)
- **Fix** (files changed) and **regression test** (name)
- **Tests**: counts from your run in step 4
- **Risk / follow-ups**, and for crash triage the groups not fixed yet
