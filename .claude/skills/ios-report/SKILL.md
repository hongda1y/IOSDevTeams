---
name: ios-report
description: Progress report for a time range (today, this week, last week, this month, or dates), or release notes for a version, written by the ios-reporter subagent.
argument-hint: [today | yesterday | this week | last week | this month | since YYYY-MM-DD | YYYY-MM-DD to YYYY-MM-DD | release <version>]
---
Run the `ios-reporter` subagent.

- Request: `$ARGUMENTS` — if empty, use "today".
- If it starts with `release`, ask for release notes for that version instead of a progress report.
- Tell it the project root and that it must not build.

When it finishes, show the user the report's date range, its Summary paragraph and a link to
the file. Don't repeat the whole report.
