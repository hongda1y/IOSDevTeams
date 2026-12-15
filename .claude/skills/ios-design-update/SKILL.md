---
name: ios-design-update
description: The JSX/HTML design changed — re-render it with ui-design-analyst, list new, changed and removed screens, have ios-architect update the plan, then build, test and review only what changed, checking that every changed screen reaches the app. Use when the user runs /ios-design-update.
argument-hint: <design file> [feature] [auto] [push]
disable-model-invocation: true
---
# Bring a changed design into the app

Arguments: `$ARGUMENTS`:
- the changed **design file** (.jsx / .tsx / .html), required. If it's missing, ask.
- the **feature** whose plan it belongs to (optional). Without it, the architect finds the
  affected plans in `Docs/Plans/` from the screens that changed.
- `auto`: don't stop at the checkpoints; decide with sensible defaults and log each decision
  with Result `decided`.

You are the **main session**, with the same job and rules as in `/ios-feature`
(`.claude/skills/ios-feature/SKILL.md`): you coordinate subagents, pass **every** Handoff,
own `project.pbxproj` / `Package.swift`, run **one building agent at a time**, read
`.claude/logs/gate-latest.txt` after each building step, and log every step in
`Docs/Progress.md`. Read that file first and follow those rules here. Subagents don't see
this conversation, so give each one the design file, the feature name(s), the paths below
and everything decided so far.

The point of this skill: **every screen that changed in the design must be traced to a task
and checked in the app.** `Design/CHANGES.md` is that list. Keep coming back to it.

**Read `.claude/team/main-session.md` first** — report files, the progress log and git.
Every agent prompt names a report file `Docs/Handoffs/<area>/<nn>-<role>.md` (area: `<feature>`, steps prefixed `du-`, e.g. `du-05-swiftui-developer.md`);
agents return a short summary and you pass paths, not copied text.

**Version control:** follow main-session.md "Version control": before the first step, create or
switch to `design/<feature>-<yyyymmdd>`; after each step, commit its changes with its `Docs/Progress.md` row
(`docs(<feature>): design update — 2 new, 3 changed`); at the end, push and open a PR only when the arguments include `push` or the
user says yes when you ask in the report.

## 1. Re-render → `ui-design-analyst`
Prompt: "The design changed. Follow your **Design updates** instructions for `<design file>`:
keep the old set in `Design/_previous/`, re-render, keep old file names, and write
`Design/CHANGES.md` and `Screenshots/design-update/design/before-after.png`."
Then show the user the counts (new / changed / removed / unchanged), the CHANGES.md table,
the before/after image and the **Open questions**, and get answers (`auto`: answer them
yourself and log the answers).
**Nothing changed?** Log it, tell the user, and stop.
Log: `| <time> | <feature> | Design update | done | <n> new, <c> changed, <r> removed |`

## 2. Plan update → `ios-architect`
Prompt: read `Design/CHANGES.md`, the new `Design/` files, the answers from step 1 and the
affected plans (`Docs/Plans/<feature>.md`, or all plans if no feature was given). In each
affected plan, add a section `## Design update <date>` with:
- what changes per screen (views, models, navigation), and any **protocol change**, marked
  clearly because the UI and tests are built against the protocols
- tasks per role in run order, with exact files and acceptance criteria, as in a normal plan
- a **Change coverage** table: every row of CHANGES.md that isn't `unchanged` → its task(s),
  or "no code change" with the reason
New screens that don't belong to any existing feature go into a new plan (tell the user).
Then check the Change coverage table yourself against CHANGES.md: every new, changed and
removed screen must be there. If one is missing, send it back to `ios-architect`.
Show the user a short summary and **wait for approval** (`auto`: approve and log it).
Log: `| <time> | <feature> | Plan update | done | <t> tasks, <p> protocol changes |` and a
`Plan approval` row.

## 3. Build, test and review only what changed
Run the `/ios-feature` steps **Project setup → Data → UI → Extensions → Test → Review**, with these
differences:
- Skip a role that has no tasks in the `Design update` section (log it as `skipped`).
- Give each role only its `Design update` tasks, plus every Handoff for it so far.
- `swiftui-developer` and `ios-test-engineer`: the design check must cover every screen that
  is `new` or `changed` in CHANGES.md, and confirm `removed` screens are gone from the app.
- `ios-reviewer`: give it `Design/CHANGES.md` and ask it to confirm each row is in the app.
- Same fix loops as `/ios-feature`: bugs back to the owning role (at most 3 rounds), Blocker
  and Major review findings back to owners, release-readiness findings deferred.
- If `Docs/QA/<feature>.md` exists: after Test, run `ios-qa-writer` with `Design/CHANGES.md` —
  "update only the cases for new, changed and removed screens, keep IDs, then do the
  automation pass" — then `python3 tools/qa/qa-cases.py csv Docs/QA/<feature>.md`, log
  `QA cases` (`updated · <n> cases`).
- If the design added or changed user-facing text and the app has more than one language,
  add one line for the user: "Run `/ios-localize` for the new text."

## 4. Report to the user
- A coverage table, one row per CHANGES.md row that isn't `unchanged`:
  `| Screen | Change | Task(s) | Done | Matches design |`
- A design-vs-app comparison image of the new and changed screens:
  `swift tools/design/side-by-side.swift Screenshots/design-update/compare.png <name> Design/screens/<f>.png <app.png> …`
  Show the pages (2 screens each) — at most the first 3 to the user, the rest by path — together
  with the `before-after` pages.
- Test counts, open review items, open questions.
- Append `| <time> | <feature> | Design update complete | done / done with open items | <n>/<m> changed screens in the app |`.
