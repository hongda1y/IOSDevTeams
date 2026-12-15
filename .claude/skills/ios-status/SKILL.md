---
name: ios-status
description: Show where every feature stands right now — each /ios-feature step done, failed, waiting or left, test counts, open Handoffs, review items, API-PENDING count, git state — and the exact command to continue. Read-only, no subagent, no build, a few seconds. Use when the user runs /ios-status or asks what's done, what's left, or where a feature or run stopped.
argument-hint: [feature name]   (empty = every feature)
---
# Status board

Arguments: `$ARGUMENTS` — a feature name, or empty for every feature.

You are the **main session**. Read files and run read-only commands only: no subagents, no
builds, no tests, no git writes, and don't change any file. This is a snapshot for the user,
not a report — for a saved report over a date range, point them to `/ios-report`.

## 1. Read the log
Don't read all of `Docs/Progress.md` — it grows with every feature. With a feature name, take
its rows with the one-feature `grep` in `.claude/team/main-session.md` ("The progress log");
without one, take each feature's latest row per step with the `awk` line there, then the full
rows only for features that aren't `Feature complete`. Group the rows by **Feature** (case-insensitive). Re-runs and fix
rounds add later rows, so for each step the **latest row wins**.

`/ios-feature` steps, in order:
Design · Design questions · Plan · Plan approval · QA cases · Project setup · Data · UI ·
Extensions · Test · QA automated · Review · Docs · Full test suite · Feature complete.
QA cases and QA automated are optional (`/ios-feature … qa` or `/ios-qa`): no row → ⏭, not ⬜.

**Split features:** when `Docs/Plans/<feature>.md` has a Parts table, steps Project setup to
Review are logged per part under `<Feature>-<part>`. Show the feature's own rows (Design, Plan,
Docs, Full test suite, Feature complete) and one line per part in the table's order —
`list ✅ · detail ⏳ at Test (round 2) · edit ⬜` — then the step table for the part in progress.
Fix rounds (`Fix round n` rows) belong to Test or Review — show how many were used (max 3).

Status per step:
- `done` / `decided` → ✅ · `skipped` → ⏭ · `deferred` → ↪ (left for later, not blocking)
- `failed` → ❌ · `waiting for user` → ⏸ · no row yet → ⬜ left
- Extensions with no row: ⬜ if the plan (`Docs/Plans/<feature>.md`) has an Extensions /
  section 7b with tasks, otherwise `n/a`.

Rows from other skills (`/ios-fix`, `/ios-localize`, `/ios-design-update`, `/ios-api-sync`) go
under **Other runs**: one line per run with its last step and result. A run whose last row
isn't `done` is unfinished — say where it stopped.

## 2. Add the facts the log doesn't hold
Run these and skip any that don't apply (no git repo, no `Core/`, no gate log yet):
- Plans with no rows yet: `ls Docs/Plans/*.md` → "planned, not started".
- Open Handoffs: in `Docs/Handoffs/<feature>.md`, count `- [ ]` lines under "Open handoffs".
- Git: `git branch --show-current`; `git branch --list 'feature/*' 'fix/*' 'design/*' 'api/*' 'l10n/*'`;
  `git status --short | wc -l` (uncommitted files); per branch,
  `git rev-parse --verify --quiet refs/remotes/origin/<branch>` (pushed?) and
  `git rev-list --count origin/<branch>..<branch>` (commits not pushed).
  Open PR, only if `gh` is logged in: `gh pr list --head <branch> --json url,state -q '.[0]'`.
- Last build check: the first line of `.claude/logs/gate-latest.txt` and when it was written
  (`stat -f '%Sm' -t '%Y-%m-%d %H:%M'`). Call it "last check at <time>", not the current state.
- API: `grep -rn "API-PENDING" Core | wc -l`.

## 3. Show it
One block per feature, newest activity first:

```
## Favorites — in progress · branch feature/favorites · 2 uncommitted · not pushed
| Step | Status | When | Notes |
|---|---|---|---|
| Design | ✅ | 11-10 09:12 | 6 screens · design-src/app.jsx |
| … | | | |
| Test | ❌ | 11-10 15:40 | 39/42 passing · 3 of 3 fix rounds used |
| Review | ⬜ | | |
Open Handoffs: 1 (swiftui-developer) · API-PENDING: 4
Next: <one line — see below>
```

Feature state: **not started** (plan only) · **in progress** · **waiting for you** (latest
non-done step is ⏸) · **blocked** (❌ with all fix rounds used) · **done, not pushed** ·
**in review** (PR open) · **done**.

**Next** — the one thing to do now, with the exact command. The design file comes from the
Design row's Notes; if it isn't there, write `<design file>`:
- ⏸ design questions or plan approval → "Answer the questions / approve the plan:
  `/ios-feature <design> <Feature>` resumes there."
- ❌ or ⬜ with fix rounds left → "`/ios-feature <design> <Feature>` resumes at <step>" (and
  the part, for a split feature).
- Blocked after 3 fix rounds → name the failing items, then "`/ios-fix <the failing test>`, then
  `/ios-feature <design> <Feature>` to finish Review."
- Done, not pushed → "Say: push `feature/<feature>` and open a PR."
- PR open → "Review and merge <PR link>." · Done and merged → nothing.
- Unfinished other run → the same command again (each skill keeps using its branch).

End with one summary line across everything:
`3 features: 1 done · 1 in progress · 1 not started · last build check PASS at 15:42 · API-PENDING 4`
