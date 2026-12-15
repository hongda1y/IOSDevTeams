---
paths:
  - "Core/**"
  - "Tests/**"
---
# Data-layer rules (`Core/`, `Tests/`)

Code templates: the `core-patterns` skill.

- `Core/Networking/`: `APIClient` protocol + `Endpoint`, `HTTPAPIClient`, `APIConfiguration`
  (reads `APIBaseURL`), DTOs in `DTOs/`. DTOs and `NSManagedObject`s never leave `Core/`;
  protocols use domain models.
- Everything in `Core/` is `nonisolated` or an `actor`, so it never runs on the main actor.
- Repositories throw only `RepositoryError` (`Core/Models/`) or `CancellationError`.
- Mocks (`Core/Mocks`, all inside `#if DEBUG`) are stateful actors that take a `MockScenario`
  (`filled` default, `empty`, `error`, `loading`) and a `failure:`; sample data has fixed IDs.
  Live code never depends on mocks or sample data.
- **No API spec yet (mock-first):** the plan's API contract marks endpoints `pending`; the live
  repository uses those provisional endpoints and each is marked `// API-PENDING: <unknown>`.
  Any `API-PENDING` left blocks a release, not a feature.
- **When the spec arrives:** it goes in `Docs/API/` and CLAUDE.md "API spec", then
  `/ios-api-sync <spec>` — only DTOs, endpoints and mapping change; protocols and UI don't.
