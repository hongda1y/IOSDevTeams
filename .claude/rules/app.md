---
paths:
  - "App/**"
  - "Extensions/**"
  - "UITests/**"
---
# UI rules (`App/`, `Extensions/`, `UITests/`)

Code templates: the `swiftui-patterns` skill.

- Colors, fonts and spacing come only from `App/DesignSystem` — no hex values or point sizes in
  views. Every view has a `#Preview` (previews that use mocks inside `#if DEBUG`), accessibility
  labels, Dynamic Type and Dark Mode.
- **Accessibility identifiers** (UI tests find elements by these, never by text):
  `<feature>.<screen>.<element>` in lowerCamelCase, e.g. `favorites.list.addButton`; list rows
  add the model id (`favorites.list.row.<id>`); the screen's root view is `<feature>.<screen>`
  (`.accessibilityElement(children: .contain)` first).
- **Localizable text:** `Text("…")` literals, `LocalizedStringKey` or `String(localized:)` — never
  a plain `String` variable shown to users (`Text(verbatim:)` only for user data). Don't
  hand-edit `*.xcstrings`: command-line builds don't fill them; `ios-localizer` (or opening the
  project in Xcode) syncs them.
- **Errors:** screens show `RepositoryError` cases through `App/Shared/RepositoryError+Message.swift`.
- **Composition root:** only `App/AppDependencies.swift` names live repositories,
  `HTTPAPIClient` or mocks (plus mock sample IDs in `App/DebugLaunch.swift`, Debug only). Debug
  uses `.mock` with `-UseMockData YES` or when `APIBaseURL` is empty; Release is always `.live`.
- **Debug launch arguments** (Debug builds only): `-StartScreen <case>` opens a screen directly,
  `-MockScenario filled|empty|error|loading` picks the data state, `-SimulateWidth <points>`
  renders a narrow iPad window. Every screen in `Design/SCREENS.md` has a `StartScreen` case.
