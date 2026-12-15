---
name: ios-feedback
description: Record feedback about the agent team — an agent, skill, command or the build gate did something wrong or not your way. Fixes that apply only to this app are written into the app's own rules right away; fixes the whole kit needs are logged in Docs/KitFeedback.md for `ios-kit feedback` to send.
argument-hint: <what went wrong, e.g. "test engineer skipped the iPad screenshots"> [kit | app]
disable-model-invocation: true
---
# Record feedback about the agent team

Arguments: `$ARGUMENTS` — what went wrong, in the user's words, optionally ending in `kit` or
`app` to force the scope. Empty → ask what went wrong and stop.

You are the **main session**. Don't run subagents or builds. You change only
`.claude/rules/house-style.md`, the **Conventions** section of `CLAUDE.md` and
`Docs/KitFeedback.md` — never `.claude/agents/`, `.claude/skills/`, `.claude/hooks/` or `tools/`:
`ios-kit update` overwrites those, so a fix there would be lost.

## 1. Work out what happened
From the user's words and this conversation, fill in:
- **Agent / part**: the agent (`ios-test-engineer`…), skill (`/ios-feature` step 6,
  `swiftui-patterns`…), `ios-kit`, or the build gate.
- **Where**: the report file (`Docs/Handoffs/<feature>/<nn>-<role>.md`), the files or the
  command involved. Read the report file if it helps; quote at most 5 lines.
- **What happened** and **what was expected** — one or two sentences each, concrete.
- **Kind**: `style` (code written differently from how this team writes it) · `behavior` (a
  step skipped, done wrong or out of order) · `missing` (something the kit doesn't cover) ·
  `bug` (a script, hook or command failed) · `docs` (instructions wrong or unclear).
Anything you can't tell → ask the user one short question; don't guess.

## 2. Decide the scope
- **app** — true only for this project: its own style, libraries, folder names, architecture
  ("we use Combine here", "view models are called Stores"). Fixed in step 3, not sent.
- **kit** — any app using the kit would hit it: a step an agent skips, a wrong instruction, a
  template that's wrong for everyone, a script bug. Logged in step 4 and sent later.
- **both** — fix it here now, and log it so the kit can decide whether to adopt it.
The user's `kit` / `app` argument wins. Unsure → say which you'd pick and why in one line, and
ask.

## 3. App fix → the app's own rules (scope app or both)
- **Default:** `.claude/rules/house-style.md`. Create it if missing with this header, then add
  the rule as one bullet under the right heading (`## UI`, `## Data`, `## Tests`, `## General`):
  ```markdown
  ---
  paths:
    - "App/**"
    - "Core/**"
    - "Extensions/**"
    - "Tests/**"
    - "UITests/**"
  ---
  # House style — this app's own rules
  These override the `swiftui-patterns` / `core-patterns` templates and the kit's agent
  instructions where they differ.
  ```
  Use the app's real folders in `paths:` (the ones in CLAUDE.md "Folder ownership").
- **CLAUDE.md Conventions** instead, only when the rule replaces or contradicts a line already
  there (e.g. "iOS 17 minimum, use `@Observable`") — edit that line; don't add a second one.
- Write the rule as an instruction an agent can follow: "View models are named
  `<Screen>Store`." — not a story about what went wrong.
- Fix the code it was about? Only if the user asks; then send it to the owning agent.

## 4. Kit feedback → `Docs/KitFeedback.md` (scope kit or both)
Create the file from the kit's template if missing (header line and format, no entries). Add
one entry at the **end**, numbered after the highest existing `F<n>`:
```markdown
## F<n> · new · <YYYY-MM-DD>
- Agent: <agent / skill / step / ios-kit / build gate>
- Kind: <style | behavior | missing | bug | docs>
- What happened: <one or two sentences>
- Expected: <one or two sentences>
- Suggested fix: <which kit file and what to change, if you can tell — else "none">
- Context: <report file path, command, short quote — no secrets, no customer data>
- Applied here: <the house-style rule you added in step 3, or "no">
```
`ios-kit feedback` sends `new` entries and changes the status to `sent #<issue>`; the kit
maintainer sets `done` after the fix ships. Never change other entries' status yourself.
Keep entries free of secrets, tokens, customer names and personal data: the destination may
be a public repo. Describe code by its shape, not by pasting proprietary logic.

## 5. Tell the user
One or two lines: what you added where, e.g. "Added to `.claude/rules/house-style.md`: view
models are named `<Screen>Store`. Logged F4 for the kit — run `ios-kit feedback` to send it."
Don't commit here; the next step's commit (or the user) picks the files up.
