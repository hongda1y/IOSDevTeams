# Kit feedback

Feedback on the agent team that every app using the kit could hit. `/ios-feedback` adds
entries; `ios-kit feedback` sends the `new` ones to the kit maintainer and marks them
`sent #<issue>`. Status: `new` → `sent #<n>` → `done` (fix shipped; run `ios-kit update`).
Fixes for this app only go in `.claude/rules/house-style.md`, not here.

Entry format (one per problem, newest at the bottom):

```markdown
## F1 · new · 2026-12-15
- Agent: ios-test-engineer (/ios-feature step 6)
- Kind: behavior
- What happened: No iPad screenshots in the design check, although CLAUDE.md says iPhone + iPad.
- Expected: Every screen checked on both simulators.
- Suggested fix: ios-test-engineer.md "Design check" — loop over both devices.
- Context: Docs/Handoffs/favorites/06-ios-test-engineer.md, Design check table
- Applied here: no
```

<!-- entries below -->
