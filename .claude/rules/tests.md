---
paths:
  - "Tests/**"
  - "UITests/**"
---
# Test rules (`Tests/`, `UITests/`)

- Tests are grouped by feature: `Tests/<Feature>/`, `UITests/<Feature>/`, and every suite or test
  class name starts with the feature name (`FavoritesListViewModelTests`), so one feature's tests
  can run alone (CLAUDE.md "Feature tests only").
- Each test for an acceptance criterion has its ID in a comment above it (`// AC3`) — the QA
  cases are matched to tests by it.
- Every test target needs at least one test file — an empty test bundle has no binary and makes
  `xcodebuild test` fail to load it.
- UI tests launch with `-UseMockData YES` (plus `-MockScenario` / `-StartScreen` as needed) and
  find elements by accessibility identifier, never by text. No `sleep` — wait for elements.
- Screenshots and result bundles go under `Screenshots/<feature>/test/`, never inside `Tests/` or
  `UITests/` (synchronized folders are copied into the test bundle).
