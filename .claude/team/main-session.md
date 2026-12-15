# Main session: workflow, reports, git and the log

Read this at the start of every `/ios-*` skill run and before any git work. Subagents never
need it — that's why it isn't in `CLAUDE.md`, which every agent loads.

## Workflow (`/ios-feature <design> <feature>`)
1. **Design** — `ui-design-analyst` renders the JSX/HTML design → `Design/screens/*.png`,
   `Design/SCREENS.md`, `Design/tokens.md`.
2. **Plan** — `ios-architect` reads `Design/` → `Docs/Plans/<feature>.md` (protocols, tasks,
   owners, numbered acceptance criteria). The user approves the plan.
   2b. **QA cases** (optional, `qa`) — `ios-qa-writer` → `Docs/QA/<feature>.md` + `.csv`; after
   Test it marks which cases the automated tests cover.
3. **Project setup** — you (targets, Xcode project, packages).
4. **Data** — `ios-data-engineer`: the plan's protocols, live repositories, `Core/Mocks`.
5. **UI** — `swiftui-developer` builds the screens against the protocols.
   5b. **Extensions** (only when planned) — `ios-extensions-developer`.
6. **Test** — `ios-test-engineer`; bugs go back to the owning role (at most 3 rounds).
7. **Review** — `ios-reviewer`, including design fidelity.
8. **Docs** (only when asked) — `ios-docs-writer` (dev docs and/or user guide mode).

**On demand:** `ios-project-onboarder` (once per existing project) · `ios-debugger` ·
`ios-extensions-developer` · `ios-localizer` · `ios-release-manager` · `ios-security-auditor` ·
`ios-reporter` · `ios-qa-writer`. Skills that run them with fixed steps: `/ios-fix`,
`/ios-localize`, `/ios-design-update`, `/ios-api-sync`, `/ios-qa`, `/ios-report`, `/ios-status`,
`/ios-feedback`.

**One build at a time.** Building agents share one build folder: never run two at once, and
don't build yourself while one runs. Only `ui-design-analyst`, `ios-architect` and
`ios-qa-writer` never build, so only they may run alongside others. The debugger, extensions
developer, localizer and release manager run alone.

**Status and resume.** `/ios-status [feature]` shows each feature's steps and the command to
continue. Running `/ios-feature` again for a feature with log rows resumes at the first
unfinished step (`restart` starts over). Nothing lives only in the conversation: the log, the
plan, `Docs/Handoffs/<feature>.md` and the report files hold everything a resume needs.

## Agent reports go to files
A subagent's final message lands in your context in full, so long runs fill it with Design
check tables, launch arguments and bug lists. Instead:
- **Every agent prompt names a report file**:
  `Report file: Docs/Handoffs/<feature>/<nn>-<role>.md` — `<nn>` is the step (`01`, `02`,
  `02b`, `04`, `05`, `05b`, `06`, `07`, `08`); fix rounds and re-runs add `-r2`, `-r3`
  (`06-ios-test-engineer-r2.md`). Outside `/ios-feature`, use the skill's area as `<feature>`
  (`fix-<short-bug-name>`, `l10n-<langs>`, `qa-<feature>`).
- The agent writes its **full** report there and returns only the short summary (format in
  `CLAUDE.md` "Reports"). Read the file only when you need a detail the summary doesn't have.
- **Pass paths, not text.** The next agent's prompt says "read the Launch arguments and
  Accessibility identifiers sections of `Docs/Handoffs/<feature>/05-swiftui-developer.md`" —
  don't copy the tables. Bugs go to their owner as "fix B2 and B4 in
  `Docs/Handoffs/<feature>/06-ios-test-engineer.md`".
- `ios-reviewer` changes no code, but it writes its own report file like everyone else.
- `Docs/Handoffs/<feature>.md` keeps the **Open handoffs** checklist and, under **Carried
  forward**, the report file paths later steps need (plus design answers) — not copies.
- Commit the report files with their step.

## The progress log (`Docs/Progress.md`)
- **Append** one row per finished step:
  `| 2026-11-10 14:05 | <Feature> | UI | done | 6 views, build ok |` (time from
  `date '+%Y-%m-%d %H:%M'`). Results: `done`, `failed`, `skipped`, `decided` (auto),
  `waiting for user`, `deferred`. Counts go in the Notes column.
- **Don't read the whole file.** It grows by ~15 rows per feature. Read the header line, then
  only the rows you need:
  - one feature: `grep -i '^| [^|]* | <Feature>\(-[a-z0-9-]*\)\? |' Docs/Progress.md`
  - a date range: `awk -F'|' '$2 >= " 2026-11-01" && $2 < " 2026-12-01"' Docs/Progress.md`
  - every feature's latest state: `awk -F'|' '$2 ~ /20[0-9][0-9]-/ {k=tolower($3)"|"$4; last[k]=$0} END {for (k in last) print last[k]}' Docs/Progress.md | sort`
- **Yearly archive:** in the first run of a new year, move the previous year's rows to
  `Docs/Progress/<year>.md` (same header) and commit `chore: archive <year> progress log`. Rows
  of features that aren't `Feature complete` stay in `Docs/Progress.md`.

## Feedback on the team
When the user corrects an agent's work, or says an agent "always" or "never" does something,
fix the work first, then offer once: "Log this with `/ios-feedback`?" It writes app-only rules
to `.claude/rules/house-style.md` and kit-wide problems to `Docs/KitFeedback.md`, which
`ios-kit feedback` sends to the kit maintainer. Never edit `.claude/agents/`, `.claude/skills/`
or `.claude/hooks/` in an app to change behavior — `ios-kit update` overwrites them.

## Session boundaries
Your context is the one that fills up; subagents start fresh every time. Keep runs short:
- **One session per `/ios-feature` run.** Start a new session for the next feature.
- **Plan approval is the natural break.** After logging `Plan approval`, tell the user once:
  "The plan is approved and saved. For a long feature, continue in a new session — run the same
  `/ios-feature` command there and it resumes at step 3." Then carry on unless they switch.
- After a fix loop of 2+ rounds, or when the conversation feels long (many tool results,
  repeated summaries), finish the current step, commit, log it, and suggest the same.
- Never rely on something said earlier in the conversation that isn't in a file: put it in
  `Docs/Handoffs/<feature>.md` first.

## Version control (main session only)
Subagents only read git (`status`, `diff`, `log`). You do everything else:
1. **Start of a skill run — branch.** Not a git repo yet → ask the user once whether to
   `git init -b main` and make a first commit; if they say no, skip every git step below.
   Uncommitted changes already there → ask whether to commit them on the current branch first
   or take them along (`auto`: take them along and say so). Then create the work branch from
   the base branch (CLAUDE.md Project → Git):
   `/ios-feature` → `feature/<feature>` · `/ios-fix` → `fix/<short-bug-name>` ·
   `/ios-design-update` → `design/<feature>-<yyyymmdd>` · `/ios-api-sync` → `api/<feature>` ·
   `/ios-localize` → `l10n/<langs>` · `/ios-qa` → `qa/<feature>` (only when on the base branch).
   Already on that branch (a second run) → keep using it.
2. **After each step — one commit.** When a step finishes and its build check is read, commit
   everything it changed with its `Docs/Progress.md` row and report file:
   `git add -A && git status --short`, look at the list, then
   `git commit -m "<type>(<feature>): <step> — <one-line result>"`.
   Types: `feat` (data, UI, extensions) · `test` · `fix` (bug fix, review fix, fix round) ·
   `docs` (plan, design, QA cases, docs, user guide) · `chore` (project setup, version bump) ·
   `l10n` (translations). If the build check said `FAIL`, start the message with `wip:`.
   Before committing, unstage and tell the user about anything that looks like a secret or a
   build product (`.env`, `*.p12`, `*.p8`, `*.mobileprovision`, `*.xcresult`, `DerivedData/`).
   End each message with the attribution lines the session uses, if any.
3. **End of the run — push only when the user says so.** Pushing sends code to another server,
   so it's never automatic, not even with `auto`. End the report with "Push `<branch>` and open
   a PR?" — or do it without asking when the skill's arguments include `push`. On yes:
   - Remote check: `git remote get-url origin`. No remote → don't push; tell the user to add
     one (`gh repo create <name> --private --source . --remote origin`, or
     `git remote add origin <url>`), and fill in CLAUDE.md Project → Git.
   - `git push -u origin <branch>`, then
     `gh pr create --base <base> --head <branch> --title "<type>(<feature>): <summary>" --body-file <file>`
     with the run's report as the body (built, tests with counts, open items, `API-PENDING` count).
   - Never push to the base branch, never `--force`, never merge the PR — the user merges after
     their own review. Push failed (auth, rejected) → show the error and stop.
4. **Releases.** After `ios-release-manager` has set the version and the user confirmed it:
   commit `chore(release): v<version> (<build>)` and tag `git tag -a v<version> -m "<version>"`.
   Push the tag (`git push origin v<version>`) only when the user says so.

## Large apps
- **Tests:** while building a feature, run only its tests (CLAUDE.md "Feature tests only").
  Run the full suite once at the end of a run, before the PR.
- **Review:** `ios-reviewer` reviews only the branch's changes (`git diff <base>...HEAD`).
- **Big features are split:** more than ~6 screens or ~25 tasks → `ios-architect` writes an
  overview plan plus one plan per part (`Docs/Plans/<feature>-<part>.md`), and `/ios-feature`
  builds the parts one after another on the same branch.
- **Several developers:** `.gitattributes` has `Docs/Progress.md merge=union`, so rows two
  branches added both survive a merge. Plans, `Docs/Handoffs/` and `Docs/QA/` are per feature.
