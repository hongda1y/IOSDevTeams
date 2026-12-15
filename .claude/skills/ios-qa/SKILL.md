---
name: ios-qa
description: Manual QA test cases with the ios-qa-writer subagent — write or update a feature's cases (Markdown plus a CSV for Excel or a test-management tool), mark which ones automated tests cover, check every QA file, or build the release regression list. No builds. Use when the user runs /ios-qa or asks for test cases, a QA checklist or a regression list.
argument-hint: <feature> [auto] | release | check
disable-model-invocation: true
---
# Manual QA test cases

Arguments: `$ARGUMENTS` — one of:
- `<feature>` — write the feature's cases, or update them if `Docs/QA/<feature>.md` exists.
  Optional `auto`: don't stop to ask about gaps in the plan; note them and keep going.
- `release` — build the release regression list from every feature's cases.
- `check` — validate every QA file and show the counts. Changes nothing.
If nothing is given, ask which feature (list the `Docs/Plans/*.md` files).

You are the **main session**. `ios-qa-writer` writes the cases; `tools/qa/qa-cases.py` checks
them and generates the CSV and regression files. Neither builds, so this can run while
`/ios-feature` or another building agent is running — but don't commit while another run is
committing on the same branch.

Read `.claude/team/main-session.md` first. The agent's report file is
`Docs/Handoffs/<feature>/qa-ios-qa-writer.md` (`-r2` on re-runs). Follow its "Version control":
not on the base branch → use the current branch; on the
base branch → create `qa/<feature>` (or `qa/release-<yyyymmdd>`). Commit each step with its
`Docs/Progress.md` row (`docs(<feature>): QA cases — 24 cases, 9 P1`).

## `<feature>`
1. Check `Docs/Plans/<feature>.md` exists. No plan → stop: "Run `/ios-feature` (or at least its
   plan step) first — test cases are written from the plan's acceptance criteria."
2. Look for the feature's tests: `ls Tests/<Feature> UITests/<Feature>`.
3. Run `ios-qa-writer`. Prompt: the feature name; the plan path (and part plans); "write the
   cases" or "update the existing cases in `Docs/QA/<feature>.md` — keep existing IDs"; if
   tests exist, "then do the automation pass against `Tests/<Feature>/` and
   `UITests/<Feature>/`"; the CLAUDE.md Devices, minimum iOS and Languages lines.
4. Run `python3 tools/qa/qa-cases.py csv Docs/QA/<feature>.md` yourself. Errors → send them
   back to `ios-qa-writer` (at most 2 rounds).
5. Its **Gaps in the plan** and **Open questions**: show them to the user and ask whether to
   send them to `ios-architect` (`auto`: list them in the report only). **Handoffs** to
   ios-test-engineer (cases worth automating): list them; they're picked up the next time tests
   run for this feature.
6. Log `| <time> | <Feature> | QA cases | done | <n> cases · <P1> P1 · <manual> manual |` and
   commit.
7. Report: the counts by priority and type, manual vs automated, the coverage table
   (AC → cases), gaps, and the two file paths — "`Docs/QA/<feature>.csv` opens in Excel or
   imports into TestRail / Xray / Zephyr (one row per case; Result, Tested by, Date, Build and
   Notes columns are empty for the test run)."

## `release`
1. `python3 tools/qa/qa-cases.py all` — checks every file, rewrites each CSV, writes
   `Docs/QA/Regression.md` / `.csv`, prints the summary. Errors → run `ios-qa-writer` for that
   feature to fix them, then run it again.
2. Features in `Docs/Progress.md` with a `Feature complete` row but no `Docs/QA/<feature>.md` →
   list them: "No test cases for: … — run `/ios-qa <feature>` for each" (offer to do it now).
3. If the plan or the Core Data model changed since the last release tag
   (`git diff --stat <last tag>..HEAD -- Core/Persistence Core/Auth`), say that **Upgrade**
   cases matter for this release and check the regression list has one.
4. Log `| <time> | Release | QA regression | done | <n> cases · <manual> manual · <features> features |`
   and commit.
5. Report: the summary table, the manual case count (what the QA team runs by hand), the two
   file paths, and "ios-release-manager uses `Docs/QA/Regression.md` for the TestFlight What to
   Test notes."

## `check`
Run `python3 tools/qa/qa-cases.py check` and `… summary`; show the problems (file:line) and
the table. Change nothing, commit nothing, log nothing.
