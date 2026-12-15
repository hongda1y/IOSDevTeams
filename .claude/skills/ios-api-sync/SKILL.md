---
name: ios-api-sync
description: The backend API spec arrived (or changed) for a feature built mock-first — ios-architect updates the plan's API contract from pending to ready, ios-data-engineer replaces the API-PENDING code, ios-test-engineer updates the API mapping tests with the spec's examples, then ios-reviewer checks. Use when the user runs /ios-api-sync.
argument-hint: <spec path, e.g. Docs/API/openapi.yaml> [feature] [auto] [push]
disable-model-invocation: true
---
# Bring a real API spec into a mock-first feature

Arguments: `$ARGUMENTS`:
- the **API spec** (OpenAPI / Swagger YAML or JSON, a Postman collection, or a plain endpoint
  list), required. If it's missing, use the "API spec" line in `CLAUDE.md`; if that's empty
  too, ask.
- the **feature** (optional). Without it, sync every plan in `Docs/Plans/` that has
  `pending` rows in its API contract.
- `auto`: don't stop at the checkpoint; decide with sensible defaults and log each decision
  with Result `decided`.

You are the **main session**, with the same job and rules as in `/ios-feature`
(`.claude/skills/ios-feature/SKILL.md`): you coordinate subagents, pass **every** Handoff,
run **one building agent at a time**, read `.claude/logs/gate-latest.txt` after each building
step, and log every step in `Docs/Progress.md`. Read that file first and follow those rules
here. Subagents don't see this conversation, so give each one the spec path, the feature
name(s), the plan paths and everything decided so far.

The point of this skill: with the real spec, **only `Core/` changes** — DTOs, endpoints and
mapping. Repository protocols, screens and mocks stay as they are (CLAUDE.md Conventions, "Data layer is
swappable"). Watch for anything that breaks that rule and tell the user.

**Read `.claude/team/main-session.md` first** — report files, the progress log and git.
Every agent prompt names a report file `Docs/Handoffs/<area>/<nn>-<role>.md` (area: `<feature>`, steps prefixed `api-`);
agents return a short summary and you pass paths, not copied text.

**Version control:** follow main-session.md "Version control": before the first step, create or
switch to `api/<feature>`; after each step, commit its changes with its `Docs/Progress.md` row
(`feat(<feature>): replace API-PENDING with spec endpoints`); at the end, push and open a PR only when the arguments include `push` or the
user says yes when you ask in the report.

## 1. Check the starting point
- The spec should live in `Docs/API/` (agents only read it there). If it's somewhere else,
  ask the user whether to copy it in (`auto`: copy it and say so). If CLAUDE.md's "API spec"
  line is still a placeholder, offer to fill it in.
- Count what's waiting: the `pending` rows in each affected plan's API contract, and
  `grep -rn "API-PENDING" Core`. Nothing pending and no `ready` row the spec changed? Tell
  the user and stop.
Log: `| <time> | <feature> | API sync | done | spec <file>; <p> pending endpoints, <m> API-PENDING markers |`

## 2. Contract update → `ios-architect`
Prompt: read the spec and each affected plan. In each plan, update the **API contract** table
and add a section `## API sync <date>` with:
- one row per endpoint: before (`pending` guess) → after (the spec's method, path, fields,
  errors), and a verdict: `ready` (in the spec), `still pending` (not in the spec yet) or
  `changed` (a `ready` row the new spec changed)
- any **protocol change** — marked clearly, with the reason. It should be rare: the protocol
  uses domain models, so different field names or nesting are a mapping change, not a
  protocol change. A protocol change also needs `swiftui-developer` and `Core/Mocks` tasks.
- data the screens need that the spec doesn't have → questions for the backend team
- tasks: `ios-data-engineer` (DTOs, endpoints, mapping, remove `API-PENDING` for `ready`
  rows), `ios-test-engineer` (API mapping tests with the spec's examples), and others only
  for protocol changes. Exact files and acceptance criteria, as in a normal plan.
Show the user a short summary — ready / still pending / changed counts, protocol changes,
backend questions — and **wait for approval** (`auto`: approve and log it).
Log: `| <time> | <feature> | API contract update | done | <r> ready, <s> still pending, <c> protocol changes |`
and a `Plan approval` row.

## 3. Data → `ios-data-engineer`
Prompt: its `API sync` tasks and the spec path. Match the spec exactly (paths, `CodingKeys`,
optional vs. required, date formats, error codes). Remove the `API-PENDING` marker from every
endpoint and DTO that is now `ready`; leave it on `still pending` ones. Don't change protocols
unless the approved plan says so, and keep `Core/Mocks` working.
Afterwards check: `grep -rn "API-PENDING" Core` matches the plan's `still pending` rows.
Log: `| <time> | <feature> | Data (API sync) | done | <n> endpoints ready, <m> API-PENDING left |`

## 4. UI → `swiftui-developer` (only for protocol changes)
No protocol change → skip (log `skipped`). Otherwise prompt it with those tasks and every
Handoff for it so far.

## 5. Test → `ios-test-engineer`
Prompt: update the **API mapping** tests for every `ready` endpoint with the spec's example
JSON (success and error responses), plus every Handoff for it so far. Run "Test with counts".
Bugs found → owning role, at most 3 rounds, as in `/ios-feature`.
Log: `| <time> | <feature> | Test (API sync) | done | <passed>/<total> passed |`

## 6. Review → `ios-reviewer`
Prompt: review the changed `Core/` and `Tests/` files against the spec and the plan's
`API sync` section. Check that DTOs match the spec, errors map to the typed errors the UI
shows, no protocol or screen changed without an approved task, and the remaining
`API-PENDING` markers match the plan. Feature findings (Blocker / Major) → owners, then
re-check, as in `/ios-feature`.
Log: `| <time> | <feature> | Review (API sync) | done | <b> blockers, <j> majors open |`

## 7. Report to the user
- A table, one row per endpoint: `| Endpoint | Before | Now | Test |`
- `API-PENDING` count before → after. Any left still block a release (the reviewer checks).
- Protocol changes, if any, and questions for the backend team.
- How to try the real server: set `API_BASE_URL` for the Debug configuration (a dev or staging
  server), then run the app **without** `-UseMockData`. Don't call the server yourself.
- Append `| <time> | <feature> | API sync complete | done / done with open items | <n> ready, <m> still pending |`.
