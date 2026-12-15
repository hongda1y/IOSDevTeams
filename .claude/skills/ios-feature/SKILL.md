---
name: ios-feature
description: Build an iOS feature end to end with the subagent team — design screenshots, architecture plan, data layer, SwiftUI screens, tests and review, plus docs only when asked. Use when the user asks to build a feature from a JSX/HTML design or runs /ios-feature.
argument-hint: <design file> <feature name> [api=<spec path>] [qa] [docs] [guide] [auto] [push] [restart]
disable-model-invocation: true
---
# Build an iOS feature with the subagent team

Arguments: `$ARGUMENTS` — the design file (.jsx / .tsx / .html), the feature name, and
optionally `api=<path>` (the backend API spec, e.g. `api=Docs/API/openapi.yaml`), `qa`
(manual QA test cases, steps 2b and 6b), `docs` (developer docs), `guide` (user guide), `auto`, `push` (push the branch and open a PR at the end without
asking) and `restart` (start again from step 1 instead of resuming — see step 0).
If the design file or feature name is missing, ask the user before starting.

**API spec:** use `api=<path>` if given, otherwise the "API spec" line in CLAUDE.md. If neither
names a file, the feature is **mock-first**: the app runs on `Core/Mocks` in Debug and the live
endpoints are provisional (`API-PENDING`) until the backend spec arrives. Don't stop to ask for
a spec — mock-first is the normal path when the backend isn't ready.

**`auto` (autopilot):** don't stop at the two checkpoints (design questions, plan approval) —
decide with sensible defaults, log each decision with Result `decided`, and keep going.
Without `auto`, stop and wait for the user at both checkpoints.

You are the **main session**: you coordinate the subagents in `.claude/agents/`, pass handoffs
between them, and own `project.pbxproj` / `Package.swift`. Subagents don't see this
conversation, so every prompt you give one must include the feature name, the file paths and
anything decided so far. Don't write feature code yourself.

**Read `.claude/team/main-session.md` first** — workflow, report files, the progress log,
session boundaries and version control all live there; this skill only adds the steps.

**Report files:** every agent prompt ends with
`Report file: Docs/Handoffs/<feature>/<nn>-<role>.md` (`01-ui-design-analyst.md`,
`02-ios-architect.md`, `02b-ios-qa-writer.md`, `04-ios-data-engineer.md`,
`05-swiftui-developer.md`, `05b-ios-extensions-developer.md`, `06-ios-test-engineer.md`,
`07-ios-reviewer.md`, `08-…`; re-runs and fix rounds add `-r2`, `-r3`, and the role fixing a
bug gets its own `-fix` file, e.g. `06-swiftui-developer-fix-r1.md`). Agents return a short
summary; open the file only when you need a detail. Pass **paths**, not copied text.

**One shared build folder:** never run two building agents at the same time, and don't build
yourself while one is running. Run the steps below in order, waiting for each to finish.

**Handoffs:** every implementer's report has a Handoffs section. Pass **every** Handoff to the
role it names — in that role's next prompt if it runs later in the pipeline, or by running it
again now if it already ran. Never drop one.

**Handoff file:** a run can stop halfway (session closed, fix rounds used up, waiting for
you), and anything that lives only in this conversation is lost. So keep
`Docs/Handoffs/<feature>.md` (main session only) with two sections:
- `## Open handoffs` — one line per Handoff not yet delivered:
  `- [ ] <to role>: <file> — <what and why> (from <role>, step <n>)`. Tick it (`- [x]`) when
  you pass it on.
- `## Carried forward` — what later steps need, as **paths** plus short notes: the report
  file with swiftui-developer's **Launch arguments** and **Accessibility identifiers**, the
  answers to the design questions, and the bug IDs still open with their report file.
Commit it with the step that changed it.

**Build check:** after each building step (4, 5, 5b, 6 and any fix rounds), read
`.claude/logs/gate-latest.txt`. If it says `FAIL` or `WARN`, the build or test targets are
broken somewhere — send the listed errors to the owning role before moving on.

**Version control:** follow main-session.md "Version control". Before step 1, create or switch to
`feature/<feature>`. After each step below (and each fix round), commit that step's changes
with its `Docs/Progress.md` row — e.g. `docs(<feature>): plan approved`,
`feat(<feature>): data layer`, `test(<feature>): 42 tests, 0 failing`. Push only in step 9.

Keep the user's task list current: one item per step below.

**Progress log** (format and how to read it without loading the whole file:
main-session.md "The progress log"). Rows for this skill: Design (Notes: screen count and the design file path, e.g. `6 screens · design-src/app.jsx`
— `/ios-status` and resume read it) · Design questions · Plan (Notes: `API: <spec> · n ready` or `API: mock-first · n pending`) · Plan approval · QA cases · Project setup · Data · UI · Extensions · Test (with
counts) · QA automated · each fix round (`Fix round <n>`) · Review · each deferred review item · Docs · Full test suite (with counts) · Feature complete ·
`Resume` / `Restart` (step 0).
Write a `waiting for user` row whenever you stop for the user, so a closed session can resume.
Put counts in Notes (screens, files, tests passed/failed, review blockers/majors open).
`ios-reporter` builds `/ios-report` from this log, so keep it accurate.

## 0. Resume or start
Get this feature's rows with the one-feature `grep` in main-session.md (case-insensitive,
includes `<Feature>-<part>` rows; the latest row per step wins) — don't read the whole log.
- **No rows** → start at step 1.
- **`restart`** → log `| … | <Feature> | Restart | done | from step 1 |` and start at step 1 on
  the same branch. Files from the earlier run stay; the agents overwrite them.
- **`Feature complete` row** → don't redo anything. Show the `/ios-status` table for it, then
  offer what's left: push and PR if not pushed, otherwise "run again with `restart`, or use
  `/ios-design-update` for design changes".
- **Otherwise resume** at the first step, in pipeline order, whose latest row is not `done`,
  `decided` or `skipped` (no row counts as not done; Extensions with no tasks in the plan
  counts as skipped):
  - `waiting for user` at Design questions / Plan approval → show the open questions or the
    plan summary again and wait (`auto`: decide and log it).
  - Test or Review with 3 fix rounds already used and still failing → don't start a 4th round
    on your own: show what's still failing and ask (`auto`: stop and report).
  - QA cases / QA automated with no row and `qa` not in the arguments → skipped.
  - Docs not requested and everything before is done → go to step 9.
  - **Split feature** (the plan has a Parts table): parts log steps 3–7 under
    `<Feature>-<part>`. Resume in the first part whose Review isn't done, at its first
    unfinished step; finished parts are skipped.

Before skipping finished steps, check their output still exists: `Design/SCREENS.md` (1),
`Docs/Plans/<feature>.md` (2), the `feature/<feature>` branch. A missing one → resume from the
first step whose output is missing. If the design file given now differs from the one in
the Design row's Notes, or changed after that row's time (`stat -f '%Sm'`), ask whether to run
`/ios-design-update` instead (`auto`: continue and note it).

When resuming: switch to `feature/<feature>`, read `Docs/Handoffs/<feature>.md` (open
Handoffs and Carried forward go into the next prompts as if this were one run), run the
CLAUDE.md Build command once before a building step so the agent starts from a known state
(failures go to the owning role first), tell the user in one line —
"Resuming Favorites at step 6 (Test): steps 1–5 are done on feature/favorites." — and log
`| … | <Feature> | Resume | done | from step <n> |`. Show only the remaining steps on the task
list.

## 1. Design → `ui-design-analyst`
Prompt: render `<design file>`, capture every screen and state into `Design/screens/`,
write `Design/SCREENS.md` and `Design/tokens.md`.
Then show the user the screen count and the **Open questions**, and get answers before step 2
(`auto`: answer them yourself and log the answers).

## 2. Plan → `ios-architect`
Prompt: write `Docs/Plans/<feature>.md` from `Design/`, including the answers from step 1,
and the API spec path — or "no API spec: plan mock-first".
Then show the user a short summary of the plan (screens → modules, protocols, API contract
with ready / pending counts, task list — and the Parts table if the architect split it) and
**wait for approval** (`auto`: approve it yourself and log that). Apply any changes by sending
them back to `ios-architect`. After logging `Plan approval`, give the session-break tip once
(main-session.md "Session boundaries") — skip it with `auto`.

## 2b. QA cases → `ios-qa-writer` (only with `qa`)
Prompt: the feature name, the plan path, "write the cases", and the CLAUDE.md Devices, minimum
iOS and Languages lines. It doesn't build, so it may run while you do step 3, but **wait for
it before committing** step 3 — its files belong in their own commit. Then run
`python3 tools/qa/qa-cases.py csv Docs/QA/<feature>.md` (errors → back to it, at most 2 rounds),
commit `docs(<feature>): QA cases — <n> cases`, and log `QA cases` with the counts. Its **Gaps in
the plan** go to the user now (`auto`: to `ios-architect` before step 4); its Handoffs to
ios-test-engineer go into step 6's prompt.
Split features: run it once for the whole feature, before the first part.

## Big features: one part at a time
If the approved plan has a **Parts** table (more than ~6 screens or ~25 tasks —
main-session.md "Large apps"), run steps 3–7 once per part, in the table's order, on the same branch:
- Each agent's prompt names the part plan `Docs/Plans/<feature>-<part>.md` (its tasks) **and**
  the overview `Docs/Plans/<feature>.md` (shared models, protocols, navigation).
- Log those rows with Feature `<Feature>-<part>` (e.g. `Favorites-list`), and commit per step
  as usual (`feat(favorites-list): UI`).
- Finish a part's Review (fixes included) before starting the next part. Open Handoffs carry
  over in `Docs/Handoffs/<feature>.md`.
- Steps 8 and 9 run once, after the last part.
Tell the user when a part is done: "Part 2 of 3 (detail) done — starting part 3 (edit)."

## 3. Project setup → you
Do the plan's "Main session" tasks yourself (targets, files added to the Xcode project,
packages). Tips:
- **Tuist** (CLAUDE.md "Project generator"): edit the manifests instead — targets, modules and
  extensions in `Project.swift`, packages in `Tuist/Package.swift` (then `tuist install`) — and
  run `tuist generate --no-open`. Never edit the generated project. The tips below about
  `project.pbxproj`, synchronized folders and Xcode templates don't apply.
- Prefer folders the project already syncs (Xcode 16+ synchronized groups) — new Swift files
  there need no `project.pbxproj` change.
- A new test target needs: target + synchronized folder + build phases + configurations +
  target dependency in `project.pbxproj`, a `TestableReference` in the shared scheme, and **one
  placeholder test file** (an empty bundle fails with "Failed to load the test bundle").
- The plan may ask for the `API_BASE_URL` build setting and the `APIBaseURL` Info.plist key
  (`$(API_BASE_URL)`). Leave the value empty when there's no backend yet — Debug then uses mocks.
  An Info.plist inside a synchronized folder needs a membership exception, or it gets copied
  twice ("Multiple commands produce").
- **Extension targets** (plan section 7b): create each target from its template (File → New →
  Target in Xcode is safest — ask the user to do it if editing `project.pbxproj` by hand is
  risky), with its folder at `Extensions/<Target>/`, bundle ID `<app bundle ID>.<suffix>`, the
  app's deployment target, and "Embed Foundation Extensions" in the app target. Add the App
  Group capability to the app and each extension, add `Extensions/Shared/` to the app and every
  extension target, and any `Core/` / `App/DesignSystem` files the plan says the extension
  needs. Live Activities: `NSSupportsLiveActivities = YES` in the app's Info.plist.
Check with the CLAUDE.md "Build" command (`build-for-testing`) and the test command before step 4.

## 4. Data → `ios-data-engineer`
Prompt: its tasks from the plan — models, protocol implementations and `Core/Mocks`, plus
the API spec path or "mock-first: implement the `pending` endpoints as provisional and mark
them `API-PENDING`".

## 5. UI → `swiftui-developer`
Prompt: its tasks from the plan, plus every Handoff addressed to it so far.
Afterwards run the CLAUDE.md "Build" command (`build-for-testing`, so broken test code shows
up now, not in step 6). If it fails, send the errors to the role that owns the failing file.

## 5b. Extensions → `ios-extensions-developer` (only if the plan has its tasks)
Prompt: its tasks and the plan's Extensions section, plus every Handoff addressed to it so far.
No extension tasks → skip (log `skipped`). Its Handoffs usually need you (targets, membership,
capabilities) and `swiftui-developer` (app-side calls): do your part, run swiftui-developer for
its part, then run `ios-extensions-developer` again if it was blocked on a missing target.

## 6. Test → `ios-test-engineer`
Prompt: tests for every acceptance criterion in the plan (AC ID in a comment above each test),
the design check, the accessibility check (audit + largest text size on every screen), every
Handoff addressed to it so far (with `qa`: ios-qa-writer's "worth automating" case IDs), and
"read the **Launch arguments** and **Accessibility identifiers** sections of
`Docs/Handoffs/<feature>/05-swiftui-developer.md`" (the path, not a copy — after a resume, the
path is under "Carried forward" in `Docs/Handoffs/<feature>.md`).
Tell it to run **only this feature's tests** (CLAUDE.md "Feature tests only"), not the whole suite.
Send the **Bugs found** IDs to their owning roles (one role at a time) as "fix B2 and B4 in
`Docs/Handoffs/<feature>/06-ios-test-engineer.md`", then re-run
`ios-test-engineer` to confirm — again feature tests only. At most 3 rounds; after that, list
what's still failing for the user.

## 6b. QA automation pass → `ios-qa-writer` (only with `qa`)
After the last Test round: prompt "automation pass for `Docs/QA/<feature>.md` against
`Tests/<Feature>/` and `UITests/<Feature>/`". Then `python3 tools/qa/qa-cases.py csv
Docs/QA/<feature>.md`, commit `docs(<feature>): QA automation pass`, log `QA automated` with
`<automated>/<total> automated · <manual P1> manual P1`.

## 7. Review → `ios-reviewer`
Prompt: the feature (or part) plan, the base branch from CLAUDE.md, and "review only this
branch's changes (`git diff <base>...HEAD`)". Re-checks get only the findings that were fixed.
It writes its report to `Docs/Handoffs/<feature>/07-ios-reviewer.md` (re-checks `-r2`, `-r3`)
and returns the summary; open the file for the findings list.
- **Feature** findings, Blocker and Major: send to the owning pipeline role, then ask
  `ios-reviewer` to re-check just those.
- **Release readiness** findings (owned by on-demand roles like `ios-release-manager`,
  `ios-localizer`, `ios-security-auditor`): don't run those agents — list them for the user and
  log each as `deferred`.
- Minor/Nit: list for the user, don't fix unless asked.

## 8. Docs — only if the arguments include `docs` / `guide`, or the user asks
Run `ios-docs-writer` once, naming the mode in its prompt: `docs` → "dev docs", `guide` →
"user guide", both → "both" (report file `08-ios-docs-writer.md`). Otherwise skip this step (log `skipped`).
Release notes and progress reports are not part of this pipeline — the user gets them with
`/ios-report`.

## 9. Full test suite, then report to the user
First run the **whole** suite once yourself (CLAUDE.md "Test with counts"; on a large app this is
the slow one, so run it in the background). Failures in this feature's tests → back to step 6.
Failures elsewhere are regressions this branch may have caused: send each to its owning role
with the failing test, re-run the suite, and log a `Full test suite` row with the counts.
Then report:
- What was built (screens, files), test results with counts (feature tests and full suite)
- API: `ready` endpoints, and `API-PENDING` count (`grep -rn "API-PENDING" Core | wc -l`)
  with "the app uses mock data in Debug until the backend spec arrives" if any are pending
- Anything left: failing tests, open questions, review items not fixed, release-readiness items
- A design-vs-app comparison image of the main screens:
  `swift tools/design/side-by-side.swift Screenshots/<feature>/main-session/compare.png <name> <design.png> <app.png> …`
  — show the user the first page or two of the main screens; list the other pages by path
- With `qa`: QA cases with counts (total, P1, manual vs automated) and the paths
  `Docs/QA/<feature>.md` / `.csv`; without it, one line: "No manual QA cases — run `/ios-qa
  <feature>` when your QA team needs them."
- If docs were skipped, one line: "Developer docs / user guide not written — run
  `ios-docs-writer` (dev docs or user guide mode) when you need them."
- Open Handoffs still unticked in `Docs/Handoffs/<feature>.md` → list them under "Anything left".
- Append a final `| … | <Feature> | Feature complete | done / done with open items | … |` row
  to `Docs/Progress.md` and commit it.
- **Push:** with `push` in the arguments, push `feature/<feature>` and open the PR now
  (main-session.md "Version control" step 3). Otherwise end the report with "Push `feature/<feature>` and open a
  PR?" and do it only when the user says yes. Give the user the PR link.
