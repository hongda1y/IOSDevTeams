---
name: ios-localize
description: Translate the app and check every screen in every language with the ios-localizer subagent (e.g. Khmer and English), send code and layout fixes to swiftui-developer, re-check, and log the result in Docs/Progress.md. Use when the user runs /ios-localize.
argument-hint: [languages, e.g. km] [check] [auto] [push]
disable-model-invocation: true
---
# Localize the app with ios-localizer

Arguments: `$ARGUMENTS`, all optional:
- **languages** (`km`, `km en`) — default: the Languages line in `CLAUDE.md`
- `check` — don't translate; only look for text that isn't localizable and screens that break
  in each language
- `auto` — don't stop to ask; send every fix on and log what you decided

You are the **main session**. You coordinate `ios-localizer` and `swiftui-developer`, pass
Handoffs between them and log each step. You don't translate or change Swift yourself.

**Runs alone:** both agents build and every agent shares one build folder. Don't start this
while `/ios-feature`, `/ios-fix` or another building agent is running. Run one agent at a time.

**Read `.claude/team/main-session.md` first** — report files, the progress log and git.
Every agent prompt names a report file `Docs/Handoffs/<area>/<nn>-<role>.md` (area: `l10n-<langs>`);
agents return a short summary and you pass paths, not copied text.

**Version control:** follow main-session.md "Version control": before the first step, create or
switch to `l10n/<langs>`; after each step, commit its changes with its `Docs/Progress.md` row
(`l10n: add km — 120 keys, 14 need review`); at the end, push and open a PR only when the arguments include `push` or the
user says yes when you ask in the report.

## 1. Check the setup
- `CLAUDE.md` must name the languages and the bundle ID. If they're still `<…>` placeholders
  and no languages were given, ask the user (`auto`: stop and say what's missing).
- Note the screens to check: every screen in `Design/SCREENS.md` (and the plans'
  screen maps), so the localizer checks all of them, not a sample.

## 2. Localize → `ios-localizer`
Prompt it with: the project root, the languages, `check` if given, the list of screens, and
the bundle ID. Ask it to:
- sync the keys with `-exportLocalizations` before translating (its instructions say how)
- mark every translation it writes `needs_review`, unless the user said translations are final
- screenshot every screen in every language and with pseudo-localization
- make comparison pages per language (2 screens per page) with
  `swift tools/design/side-by-side.swift --labels "English" "<Language>" Docs/Localization/compare-<lang>.png <screen> <en.png> <lang.png> …`
  and open every page it prints
- list code changes and layout problems as **Handoffs** to `swiftui-developer` (file:line,
  screenshot path, suggested fix)

Log: `| <time> | Localization | Localize <langs> | done | <n> keys added, <t> translated, <r> need review, <h> handoffs |`

## 3. Fixes → `swiftui-developer`
If there are Handoffs for `swiftui-developer`, show the user a short list first and ask
whether to fix them now (`auto`: yes). Then prompt it with **every** Handoff, the screenshot
paths and the rule from CLAUDE.md (user-facing text must use string literals,
`String(localized:)` or `LocalizedStringKey`). Read `.claude/logs/gate-latest.txt` after
it finishes, as in `/ios-feature`.
Log: `| <time> | Localization | Localize fixes | done | <n> handoffs fixed, build ok |`
Handoffs for other roles (for example App Store text for `ios-release-manager`) → list them
for the user; don't run those agents.

## 4. Re-check → `ios-localizer`
If step 3 changed code, run `ios-localizer` again, only for the keys and screens that
changed: sync and translate new keys, re-screenshot those screens. At most 2 rounds of
steps 3–4. After that, list what's still wrong for the user.
Log: `| <time> | Localization | Localize re-check | done / open items | <what's left> |`

## 5. Report to the user
- Languages done, keys added / translated / **needing review**. A native speaker should
  check `needs_review` strings: in Xcode, open `Localizable.xcstrings` and filter by
  "Needs Review", or send them the `.xcloc` from `Docs/Localization/export/`.
- The comparison image for each language: show it.
- Layout problems fixed, and anything still open.
