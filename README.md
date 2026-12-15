# iOS Dev Team — Claude Code subagent kit

A ready-made Claude Code setup for building iOS apps with a team of **subagents**. It starts
from a single-file **JSX or HTML** UI design and ends with a tested SwiftUI app, docs, a user
guide, release notes and progress reports. Works in the **Claude Code desktop app** and the CLI.

```
design.jsx / design.html
   │   /ios-feature <design> <feature>   (the main session coordinates)
   ▼  ui-design-analyst ── renders every screen → Design/screens/*.png, SCREENS.md, tokens.md
   ▼  ios-architect ────── plan, protocols, tasks → Docs/Plans/<feature>.md   ← you approve
   ▼  ios-qa-writer ────── manual test cases → Docs/QA/<feature>.md + .csv (only with `qa`)
   ▼  ios-data-engineer ── models, repositories, mocks
   ▼  swiftui-developer ── screens against the plan's protocols
   ▼  ios-extensions-developer ── widgets, Live Activities, App Intents… (only if planned)
   ▼  ios-test-engineer ── bugs go back to the owning role
   ▼  ios-reviewer ─────── read-only final review (writes only its report)
   ▼  ios-docs-writer ── dev docs / user guide, optional, only when you ask
   every step is logged in Docs/Progress.md · run it again to resume where it stopped

/ios-status                    ← any time: what's done, failed, waiting or left per feature + the next command
/ios-report this week          ← any time: ios-reporter → Docs/Reports/<date>-this-week.md
/ios-fix <bug | crash logs>    ← ios-debugger: root cause, smallest fix, regression test
/ios-localize km               ← ios-localizer, then swiftui-developer for layout fixes
/ios-design-update <design>    ← design changed: re-render, update the plan, build only what changed
/ios-api-sync <spec>           ← backend spec arrived: pending endpoints → ready, tests from its examples
/ios-qa <feature> | release    ← ios-qa-writer: manual test cases (Markdown + CSV), release regression list
/ios-feedback <what went wrong> ← an agent did it wrong: app-only rule now, kit feedback for later
ios-kit feedback               ← (terminal) send the app's kit feedback to the kit maintainer
```
Building agents run **one at a time** because they share one build folder (see "One build").

## What's in the kit

| Path | Purpose |
|---|---|
| `.claude/agents/*.md` | The 15 subagent roles |
| `.claude/skills/ios-feature/SKILL.md` | `/ios-feature` — runs the whole pipeline above |
| `.claude/skills/ios-status/SKILL.md` | `/ios-status` — status board per feature (steps done / left, Handoffs, git) and the next command; no agent, no build |
| `.claude/skills/ios-report/SKILL.md` | `/ios-report` — progress report for a date range, or release notes |
| `.claude/skills/ios-fix/SKILL.md` | `/ios-fix` — bug, crash or failing test → `ios-debugger`; groups a folder of crash logs first |
| `.claude/skills/ios-localize/SKILL.md` | `/ios-localize` — translate and check every screen per language, then layout fixes |
| `.claude/skills/ios-design-update/SKILL.md` | `/ios-design-update` — changed design → list of changed screens → plan update → only the changed work |
| `.claude/skills/ios-api-sync/SKILL.md` | `/ios-api-sync` — backend spec arrived for a mock-first feature → architect → data → test → review |
| `.claude/skills/ios-feedback/SKILL.md` | `/ios-feedback` — record a miss: app-only rules → `.claude/rules/house-style.md`, kit-wide → `Docs/KitFeedback.md` |
| `.claude/skills/kit-triage/SKILL.md` | `/kit-triage` — **master kit only** (never copied to apps): group sent feedback, propose and apply kit fixes |
| `Docs/KitFeedback.md` | Per app: kit feedback waiting to be sent (`new`), sent (`sent #12`) or fixed (`done`) |
| `.claude/skills/ios-qa/SKILL.md` | `/ios-qa` — manual QA cases for a feature, the release regression list, or a format check → `ios-qa-writer` |
| `.claude/skills/swiftui-patterns/`, `core-patterns/` | Code templates for `App/` and `Core/`. Preloaded into the agents that write that code and the reviewer; the debugger loads them when a fix needs them |
| `Docs/Progress.md` | Step log kept by the skills, read by `/ios-status`, resume and the reporter |
| `.gitattributes` | `Docs/Progress.md merge=union`: rows added on two branches both survive a merge |
| `.claude/settings.json` | Pre-approves Xcode/simulator commands, registers the build gate, protects gate files |
| `.claude/hooks/ios-test-gate.sh` | Build gate: when an implementer finishes, builds the app and sends back errors in its own folders |
| `.claude/ios-team.conf` | Scheme, simulator, gate mode, folder ownership for the gate |
| `.mcp.json` | Playwright browser, used by the design analyst for screenshots |
| `tools/design/serve.sh` + `harness.html` | Serves a JSX/TSX/HTML design so it can be rendered |
| `tools/design/side-by-side.swift` | Makes one labeled image of design vs. simulator screenshots for every screen (`--labels` for before/after or English/Khmer) |
| `install.sh` | One-line setup per Mac: clones the kit to `~/.ios-kit` and adds the `ios-kit` command |
| `tools/ios-kit` | `ios-kit install` / `update` / `feedback` / `upgrade` / `version` — wraps `install-kit.sh` and `kit-feedback.py`. Stays in the kit |
| `tools/install-kit.sh` | Copies the kit into an app folder (`--update` refreshes agents and skills later). Stays in the kit; maintainers can run it straight from a local copy |
| `tools/qa/qa-cases.py` | Checks `Docs/QA/<feature>.md` and generates its CSV and `Docs/QA/Regression.*` |
| `tools/crash/group-crashes.py` | Groups `.ips` / `.crash` logs by exception and first app frame, most frequent first |
| `Screenshots/` (git-ignored) | Simulator screenshots and comparison images, `Screenshots/<feature>/<role>/` |
| `CLAUDE.md` | What **every** agent needs: project facts, build commands, folder ownership, report format — **fill in the `<…>` placeholders** |
| `.claude/team/main-session.md` | Main session only: workflow, report files, progress log, session boundaries, git |
| `.claude/rules/` | Folder rules (`app.md`, `core.md`, `tests.md`, `tuist.md`) that load only when an agent opens a file in that folder |
| `Docs/API/` | Your backend API spec (agents only read it) |
| `Docs/TeamFlow.html` | One-page visual guide to the team: setup, the feature flow, commands, roles |
| `Design/`, `Docs/` | Output folders |

### The roles

| Agent | Model | Owns |
|---|---|---|
| `ui-design-analyst` | Sonnet | `Design/` |
| `ios-architect` | Opus | `Docs/Plans/` (plans only, no Swift) |
| `swiftui-developer` | Opus | `App/` (entry point, Features, Shared, DesignSystem) |
| `ios-data-engineer` | Opus | `Core/` (Models, Networking, Persistence, Repositories, Mocks) |
| `ios-extensions-developer` (when planned or asked) | Opus | `Extensions/` (widgets, Live Activities, App Intents, notification / share extensions, `Extensions/Shared/`) |
| `ios-test-engineer` | Opus | `Tests/`, `UITests/` |
| `ios-docs-writer` (optional) | Sonnet | `Docs/Architecture.md`, `*.docc`, `README.md`, `CHANGELOG.md`, `///` comments, `Docs/UserGuide/` (dev docs and user guide modes) |
| `ios-reporter` (on demand) | Sonnet | `Docs/Reports/`, `Docs/ReleaseNotes/` — progress reports and release notes |
| `ios-project-onboarder` (once per project) | Opus | `CLAUDE.md`, agent scope paths, first `Docs/Architecture.md` |
| `ios-debugger` (on demand) | Opus | any Swift file, minimal fix + regression test |
| `ios-localizer` (on demand) | Sonnet | `*.xcstrings`, `Docs/Localization/` |
| `ios-release-manager` (on demand) | Sonnet | `Docs/AppStore/`, `PrivacyInfo.xcprivacy`, version/build numbers |
| `ios-security-auditor` (on demand) | Opus | `Docs/Security/` (read-only on code) |
| `ios-qa-writer` (with `qa`, or on demand) | Sonnet | `Docs/QA/` — manual test cases; CSV and regression list generated by `tools/qa/qa-cases.py` |
| `ios-reviewer` | Opus | nothing but its report file (read-only for code) |

Subagents can't message each other. Each one writes its **full report** to
`Docs/Handoffs/<feature>/<nn>-<role>.md` and returns a short summary (format in `CLAUDE.md`
"Reports"); the main session passes Handoffs and bug IDs — as file paths — to the owning role.

## Setup

1. **Install the kit into your app.** Once per Mac, set up the `ios-kit` command (it clones the
   kit to `~/.ios-kit` and links the command into `~/.local/bin`; run it again to update):
   ```bash
   curl -fsSL https://raw.githubusercontent.com/hongda1y/IOSDevTeams/main/install.sh | bash
   ```
   Then, in the app folder (new or existing Xcode project):
   ```bash
   cd ~/Code/MyApp && ios-kit install
   ```
   It copies `.claude/`, `.mcp.json`, `tools/`, `CLAUDE.md`, `Design/` and `Docs/` into the app,
   adds the kit's `.gitignore` lines, and never overwrites a file the app already has (it lists
   those, e.g. an existing `CLAUDE.md`, for you to merge). `ios-kit install --dry-run` shows what
   it would do.
   **Kit improved later?** `ios-kit update` (in the app folder) pulls the latest kit, then
   refreshes agents, skills, the hook and tools (old copies go to `.claude/kit-backup/`). It never touches the app's
   `CLAUDE.md`, `ios-team.conf`, `settings.json`, `Design/` or `Docs/`.
2. **Fill in `CLAUDE.md`** — app name, scheme, iOS version. If your folder layout differs from
   `App/` + `Core/` + `Extensions/`, update the ownership table, each agent's "Scope" section, and the `OWN_*`
   lines in `.claude/ios-team.conf`.
3. **Edit `.claude/ios-team.conf`** — scheme (blank = auto-detect) and simulator.
4. **Requirements**: Xcode 26, Node.js (for `npx` / Playwright), Python 3 (for `serve.sh` and crash grouping),
   Google Chrome (Playwright MCP uses it; or run `npx playwright install chrome`).
5. **Open the folder in a new session** — Claude Code desktop app (Code tab) or `claude` in a
   terminal. Approve the `playwright` MCP server and trust the folder when asked.
6. **Git (recommended).** `git init -b main` and a first commit — or let the first skill run do
   it. To push and open PRs, add a remote once and log in to the GitHub CLI:
   `gh auth login`, then `gh repo create <name> --private --source . --remote origin`
   (or `git remote add origin <url>` for an existing repo). Fill in the "Git" line in CLAUDE.md.

## Using it

### Whole feature
```text
/ios-feature design-src/app.jsx Favorites
/ios-feature design-src/app.jsx Favorites docs guide     ← also write developer docs + user guide
/ios-feature design-src/app.jsx Favorites auto           ← autopilot: no stops, decisions logged
/ios-feature design-src/app.jsx Favorites api=Docs/API/openapi.yaml   ← use the backend API spec
/ios-feature design-src/app.jsx Favorites auto push      ← also push the branch + open a PR at the end
```
**Git.** Each skill run works on its own branch (`feature/favorites`, `fix/…`, `l10n/km`…) and
the main session commits after every step, so `git log` shows Design → Plan → Data → UI → Test →
Review. Subagents never commit. Nothing is pushed until you say so: at the end you're asked
"Push and open a PR?" (or add `push` to the command). The PR targets `main`; you review and
merge it yourself. See `.claude/team/main-session.md` "Version control".

The main session runs every step, stops for you to answer the design's open questions and to
approve the plan (unless `auto`), and finishes with a report and a design-vs-app comparison image.
Docs are skipped unless you add `docs` / `guide` (or ask later).

**Status and resume.** `/ios-status` (or `/ios-status Favorites`) shows each feature's steps —
done, failed, waiting for you, or left — with test counts, open Handoffs, the branch and whether
it's pushed, and the exact command to continue. It reads files only, so it's instant and free to
run. If a run stops halfway (you closed the session, it's waiting for your approval, fix rounds
ran out), run the same `/ios-feature …` command again: it resumes at the first unfinished step
on the same branch. Add `restart` to start over from step 1.

**Backend API.** Put the spec (OpenAPI/Swagger YAML or JSON, a Postman collection, or a plain
endpoint list) in `Docs/API/` and pass `api=…`, or name it once in CLAUDE.md. No spec yet? Just
leave it out: the feature is built **mock-first**. Screens run on `Core/Mocks` sample data in
Debug, the live repositories use provisional endpoints marked `API-PENDING`, and the reviewer
and reports show how many are still waiting. Everything goes through repository protocols and
an `APIClient` protocol, so switching from mock to the real API changes only `Core/` — never
the screens. See CLAUDE.md Conventions and the `core-patterns` skill.
Keep design source files in `design-src/` — not `design/`, which is the same folder as the
analyst's `Design/` output on macOS (case-insensitive file system).

### Large apps
Same commands; four things change automatically (`.claude/team/main-session.md` "Large apps"):
- **Tests:** agents run only the feature's tests (`Tests/<Feature>/`, `UITests/<Feature>/`); the
  whole suite runs once, at the end of `/ios-feature`, before the PR.
- **Review:** the reviewer reads only the branch's changes (`git diff main...HEAD`).
- **Big features:** over ~6 screens or ~25 tasks, the architect splits the plan into parts
  (`Docs/Plans/<feature>-<part>.md`) and `/ios-feature` builds them one after another.
  `/ios-status` shows each part.
- **Several developers:** `Docs/Progress.md` merges without conflicts (`.gitattributes`).

**Tuist — only for big apps** (roughly 10+ modules, 1,000+ Swift files, builds over 5 minutes, or
several developers). The onboarder detects it (`Tuist.swift` / `Project.swift` / `Tuist/`) and
sets "Project generator: Tuist" in CLAUDE.md. Then the main session edits the manifests instead
of `project.pbxproj`, anyone may run `tuist generate --no-open`, and the build gate generates
before each check. For a big app that edits `project.pbxproj` by hand, the onboarder suggests
moving to Tuist but never does it itself. Small apps stay on a plain Xcode project.

### Single steps
```text
Use ui-design-analyst to render design-src/app.html and write the screen spec.
Use ios-architect to plan the Profile feature from Design/.
Use ios-data-engineer, then swiftui-developer, on Docs/Plans/profile.md.
Use ios-reviewer to review my changes.
Use ios-docs-writer in user guide mode to write the getting-started guide.
```
Or `@`-mention one: `@"ios-test-engineer (agent)" add tests for FavoritesViewModel`.

### Progress reports and release notes (on demand)
```text
/ios-report                       ← today
/ios-report this week
/ios-report last week
/ios-report since 2026-11-01
/ios-report 2026-11-01 to 2026-11-07
/ios-report release 1.2.0         ← release notes for version 1.2.0
```
`ios-reporter` reads `Docs/Progress.md` (the step log `/ios-feature` keeps), git history (or
changed files if there's no git), and `Docs/Plans/`, then writes a one-page report to
`Docs/Reports/`: summary, done, in progress, not started, quality, blockers, next. It never
builds. Work done outside `/ios-feature` shows up through git — or add a row to
`Docs/Progress.md` by hand.

### Bugs, crashes, languages (skills for on-demand agents)
```text
/ios-fix the app crashes when I tap Pay twice     ← paste the crash log too, if you have one
/ios-fix FavoritesViewModelTests/testRemove       ← a failing test
/ios-fix ~/Desktop/crashes                        ← a folder of crash logs (Xcode Organizer export, .ips, .crash)
/ios-localize                                     ← every language in CLAUDE.md
/ios-localize km check                            ← only check Khmer screens, don't translate
```
- **`/ios-fix`** runs `ios-debugger` alone, then builds and runs every test to confirm the fix,
  and logs a row. Given a folder of crash logs, it groups them first
  (`tools/crash/group-crashes.py`), shows you the groups, and fixes one group per run, the most
  frequent first.
- **`/ios-localize`** runs `ios-localizer`, sends its code and layout Handoffs to
  `swiftui-developer`, re-checks the changed screens (2 rounds at most), and shows one
  English-vs-language image per language. Translations stay `needs_review` until a native
  speaker checks them.

### On-demand agents
```text
Use ios-project-onboarder to set up the kit for this existing app.        ← once, before /ios-feature
Use ios-debugger: the app crashes when I tap Pay twice. <paste crash log>
Use ios-debugger to fix the failing test FavoritesViewModelTests.
Use ios-localizer to add Khmer and check every screen.
Use ios-release-manager to prepare version 1.2.0 for TestFlight.
Use ios-security-auditor to audit the app before release.
Use ios-extensions-developer to add a Home Screen widget that shows today's favorites.
```
- **Extensions developer** owns `Extensions/`. Each extension is its own Xcode target, which the
  main session (or you, in Xcode) creates first — the agent lists the exact target, App Group
  and app-side changes it needs under Handoffs. Inside `/ios-feature` it runs as step 5b when
  the plan has an Extensions section.
- **Onboarder** can't edit the protected `.claude/ios-team.conf`; it gives you the exact lines
  to paste there.
- **Debugger, extensions developer, localizer and release manager build the app**, so run them one at a time and not
  during `/ios-feature`.
- **Localizer** marks its translations `needs_review` in the String Catalog so a native
  speaker can check them.
- **Release manager** never uploads or submits; you archive and upload in Xcode. It doesn't
  repeat security checks: it reads the latest `Docs/Security/*-audit.md` and flags a missing
  or outdated audit, so run `ios-security-auditor` first.
- Fill in **Languages** and **Security level** in `CLAUDE.md` first.

### When the backend API spec arrives (for a mock-first feature)
```text
/ios-api-sync Docs/API/openapi.yaml Favorites
/ios-api-sync Docs/API/openapi.yaml                  ← every plan with pending endpoints
```
`ios-architect` updates the plan's API contract (each `pending` endpoint → `ready`, `still
pending` or `changed`) and lists questions for the backend team. You approve it. Then
`ios-data-engineer` replaces the `API-PENDING` code (DTOs, endpoints and mapping only),
`ios-test-engineer` updates the API mapping tests with the spec's examples, and `ios-reviewer`
checks that no protocol or screen changed. The report shows each endpoint before → now and the
`API-PENDING` count left. Run it again whenever the backend team updates the spec.
Set `API_BASE_URL` for each build configuration, then run the app without `-UseMockData` to try
the real server.

### When the design changes
```text
/ios-design-update design-src/app.jsx Favorites
/ios-design-update design-src/app.jsx                ← the architect finds the affected plans
```
The analyst keeps the old screens in `Design/_previous/`, re-renders, and writes
`Design/CHANGES.md`: every screen marked new, changed, removed or unchanged, plus a before/after
image. The architect adds a "Design update" section to the plan with a **Change coverage** table
(every changed screen → a task). You approve it, and then only the roles with tasks run (data → UI
→ test → review). The final report has one row per changed screen: task, done, matches design.

## When an agent doesn't work your way (feedback loop)
Agents follow the kit's templates. When your team works differently, or an agent misses a step,
don't edit `.claude/agents/` or `.claude/skills/` in the app — `ios-kit update` overwrites them.
```
 App A / App B                                Master kit (this repo)
 /ios-feedback "…"   → app-only: .claude/rules/house-style.md  (applied now, never sent)
                     → kit-wide: Docs/KitFeedback.md  (new)
 ios-kit feedback    → GitHub issues, label kit-feedback   →  /kit-triage: group, propose,
                       (preview + confirm; entry → sent #n)     you approve, commit, push,
                                                                close issues
 ios-kit update      ← every app gets the fix  ←──────────────────────────┘
```
- **Who wins:** `CLAUDE.md` Conventions and `.claude/rules/house-style.md` override the pattern
  skills and agent instructions; the reviewer doesn't flag code that follows a house rule.
- **Where feedback goes:** issues on the kit's own repo by default. That repo is public, so
  entries leave out client names, code and data, and `ios-kit feedback` warns and asks before
  sending. Use `--repo owner/private-repo` (or `IOS_KIT_FEEDBACK_REPO`) for a private inbox, or
  `--local <folder>` (`IOS_KIT_FEEDBACK_DIR`) for files; `--dry-run` previews.
- **In the master kit:** `/kit-triage` reads the open feedback, sorts it into fix / house style /
  already fixed / needs info / won't fix, and changes nothing until you approve. It asks before
  pushing and closing issues.

## Tips for designers (JSX/HTML)
- Put `data-screen="Login"` on each screen's root element — the analyst then captures every
  screen reliably instead of discovering them by clicking.
- `export default` the root component in JSX/TSX files.
- Include empty, loading and error states in the prototype, or the analyst will list them as
  open questions.
- To preview a design yourself: `tools/design/serve.sh design-src/app.jsx` and open the printed URL.

## Context and sessions (for the team)
Every agent starts with an empty context; the main session's is the one that fills up. The kit
keeps both small:
- **CLAUDE.md is only what every agent needs** (~120 lines). Main-session procedures live in
  `.claude/team/main-session.md`, folder rules in `.claude/rules/` (loaded only when an agent
  opens a file in that folder), code templates in the `swiftui-patterns` / `core-patterns` skills
  (preloaded only into the agents that write or review that code).
  Keep it that way when you add rules.
- **Agents write full reports to `Docs/Handoffs/<feature>/`** — the reviewer included — and
  return a ~15-line summary; the main session passes file paths between agents instead of
  copying tables.
- **One session per feature run.** After you approve the plan, you're offered a fresh session —
  run the same `/ios-feature` command there and it resumes at step 3. Nothing is lost: the plan,
  the log, the Handoffs file and the report files hold the state.
- **Design comparisons come in pages of 2 screens**, so every screenshot stays readable.
- **`Docs/Progress.md` is searched, not read whole**, and archived to `Docs/Progress/<year>.md`
  once a year.
- **Your personal `~/.claude/CLAUDE.md` loads into every agent too.** Keep it short, and put
  project-only notes in `CLAUDE.local.md` (git-ignored) instead.

## The build gate
When `swiftui-developer`, `ios-data-engineer`, `ios-extensions-developer` or `ios-test-engineer` tries to finish,
`ios-test-gate.sh` compiles the app **and its test targets** on the simulator
(`build-for-testing`). If there are compile errors **in that agent's own folders**, it keeps the
agent working and sends it the errors. Errors in other agents' folders don't block it — you get
a warning, and the result is written to `.claude/logs/gate-latest.txt`, which `/ios-feature`
checks after every building step. Limits: 3 blocks per agent run, then it lets the
agent finish and warns you. It skips when there's no Xcode project yet or nothing changed since
the last clean build, and runs one build at a time. Logs: `.claude/logs/`.
Set `GATE_MODE="off"` in `.claude/ios-team.conf` to disable it.

- **Gate the debugger too (optional).** It may edit any Swift file but isn't checked by default.
  Add `|ios-debugger` to the `SubagentStop` matcher in `.claude/settings.json` and
  `OWN_ios_debugger="App/ Core/ Extensions/ Tests/ UITests/"` to `.claude/ios-team.conf`.
- **Code in a folder named like the project** (Xcode's default `MyApp/MyApp/`): the hook cuts
  error paths at the last folder with that name, so the gate only warns and never sends the
  agent back. Fix line 117 of the hook to cut at the first match:
  `perl -pe "s#^.*?/\Q$(basename "$REAL_ROOT")\E/##"` instead of the `sed`.

## One build
All agents, the build gate and Xcode itself share **one build folder** (Xcode's normal
DerivedData), so the kit adds no extra disk space. The cost: two builds at the same time in one
folder fail with *"database is locked"*, so building agents run one after another, and you
shouldn't build in Xcode while an agent is building.
If you later want UI and data work in parallel, give those two roles separate
`-derivedDataPath` folders (about 2× the disk space).

## Notes
- Agents can't edit `.claude/hooks/`, `.claude/ios-team.conf` or `.claude/settings.json`
  (deny rules), so they can't switch the gate off. Edit those files yourself.
- Subagents cost much less than an agent team. For small jobs, use one subagent directly.
- Docs: [subagents](https://code.claude.com/docs/en/sub-agents) ·
  [skills](https://code.claude.com/docs/en/skills) · [hooks](https://code.claude.com/docs/en/hooks)
