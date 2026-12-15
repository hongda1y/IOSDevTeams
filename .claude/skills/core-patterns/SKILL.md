---
name: core-patterns
description: The project's data-layer code patterns for iOS 15+ — keeping Core/ off the main actor, the shared RepositoryError contract, domain models, live repositories, stateful mocks with MockScenario and fixed SampleData, plus references for networking (APIClient, Endpoint, HTTPAPIClient, retries, pagination), Core Data persistence, auth tokens and Core-side concurrency. Preloaded into ios-data-engineer and ios-reviewer, loaded by ios-debugger when a fix touches Core/; use it whenever writing, fixing or reviewing Swift in Core/.
user-invocable: false
---
# Data-layer patterns for this project (iOS 15+)

These are **the** shapes for code in `Core/`. Copy them, rename `Favorites` / `Favorite` to your
feature, and keep the structure. The UI (`swiftui-patterns`) is written against exactly these
names: `RepositoryError`, `MockScenario`, `SampleData`, `<Name>Repository`,
`Live<Name>Repository(client:)`, `Mock<Name>Repository(scenario:)`, `HTTPAPIClient(configuration:)`.
Every template compiles with a deployment target of **iOS 15.0**.

**The project's own rules win.** Where `CLAUDE.md` Conventions or `.claude/rules/` (above all
`house-style.md`) say something different from a template here, follow the project's rule
and keep the rest of the template.

Read the matching reference **before** writing that kind of code:

| Writing… | Read |
|---|---|
| `APIClient`, `Endpoint`, `HTTPAPIClient`, DTOs, retries, pagination, uploads | `references/networking.md` |
| Core Data model, store, App Group store, cache, migrations | `references/persistence.md` |
| logins, tokens, Keychain, 401 refresh (Security level `high`, or the plan has auth) | `references/auth.md` |
| actors, `@concurrent`, `Sendable` errors, streams, anything `Task` | `references/concurrency.md` |

Paths are relative to `.claude/skills/core-patterns/`.

## Rule 1 — `Core/` never runs on the main actor
New Xcode 26 targets set `SWIFT_DEFAULT_ACTOR_ISOLATION = MainActor`, and `Core/` is compiled
into the app target, so an unmarked `struct` in `Core/` is **main-actor isolated**: decoding,
mapping and database work would run on the main thread, and nothing warns you. So in `Core/`:
- Every `struct`, `enum`, `class`, `protocol` and `extension` starts with **`nonisolated`**.
  Mutable shared state lives in an **`actor`** (already off the main actor).
- Work that must leave the caller's actor (network calls, decoding, big mappings) is
  `@concurrent` (`concurrency.md`).
- This is correct whatever the build setting says, so do it even when the default is
  `nonisolated`. Find anything you missed (no output = done):
  `grep -rnE "^(public |internal |private |fileprivate )?(final )?(struct|enum|class|protocol|extension) " Core`

## Rule 2 — repositories throw `RepositoryError` (or `CancellationError`), nothing else
The UI turns each case into a message, so every error a repository can throw must be one of
these. `URLError`, `DecodingError`, Core Data errors… are mapped at the edge, never passed up.
`Core/Models/RepositoryError.swift`:
```swift
import Foundation

nonisolated enum RepositoryError: Error, Equatable, Sendable {
    /// No connection or the request timed out — "check your connection".
    case offline
    /// Signed out or the session expired and couldn't be refreshed — show sign-in.
    case unauthorized
    /// Signed in but not allowed (403).
    case forbidden
    /// The thing no longer exists (404).
    case notFound
    /// Changed elsewhere since it was loaded (409, 412).
    case conflict
    /// The server rejected the input (400, 422). `code` is the server's error code, if any.
    case rejected(code: String?)
    /// Too many requests (429).
    case rateLimited
    /// The server failed (5xx).
    case server(status: Int)
    /// The response didn't match what we expect — a bug or an API change.
    case decoding
    /// The local database failed.
    case storage
    /// No API base URL is set (live repository in a build without a backend).
    case notConfigured
    /// Anything else.
    case unknown
}

nonisolated extension RepositoryError {
    /// HTTP status → error. `nil` for 2xx.
    static func from(status: Int, code: String? = nil) -> RepositoryError? {
        switch status {
        case 200..<300: nil
        case 401: .unauthorized
        case 403: .forbidden
        case 404: .notFound
        case 409, 412: .conflict
        case 400, 422: .rejected(code: code)
        case 429: .rateLimited
        case 500..<600: .server(status: status)
        default: .unknown
        }
    }

    /// Any thrown error → `RepositoryError`. Cancellation is rethrown as `CancellationError`,
    /// because the UI ignores it instead of showing an error.
    static func map(_ error: any Error) throws -> RepositoryError {
        if error is CancellationError { throw CancellationError() }
        if let error = error as? RepositoryError { return error }
        if let error = error as? URLError {
            switch error.code {
            case .cancelled:
                throw CancellationError()
            case .notConnectedToInternet, .networkConnectionLost, .timedOut,
                 .cannotFindHost, .cannotConnectToHost, .dataNotAllowed, .internationalRoamingOff:
                return .offline
            default:
                return .unknown
            }
        }
        if error is DecodingError { return .decoding }
        return .unknown
    }
}
```
- A feature needing a new case (e.g. `.paymentDeclined`) adds it here and lists it under
  **Handoffs** for swiftui-developer (the UI's message switch must cover it).
- Error cases never carry user-facing text — the UI owns wording and translation.

## Domain model and protocol (`Core/Models/`, `Core/Repositories/`)
```swift
import Foundation

nonisolated struct Favorite: Identifiable, Hashable, Sendable {
    let id: UUID
    var title: String
    var addedAt: Date
}

/// Throws `RepositoryError` or `CancellationError` only.
nonisolated protocol FavoritesRepository: Sendable {
    func favorites() async throws -> [Favorite]
    func favorite(id: Favorite.ID) async throws -> Favorite
    func add(title: String) async throws -> Favorite
    func remove(id: Favorite.ID) async throws
}
```
- Domain models: `struct`, `Sendable`, `Hashable`, IDs as `UUID` (or a typed ID) — never DTOs,
  never `NSManagedObject`.
- Protocol signatures are copied **exactly** from the plan. Can't implement one as written →
  closest version + a **Handoff**, never a silent change.

## Live repository (`Core/Repositories/LiveFavoritesRepository.swift`)
```swift
import Foundation

nonisolated struct LiveFavoritesRepository: FavoritesRepository {
    private let client: any APIClient

    init(client: any APIClient) {
        self.client = client
    }

    func favorites() async throws -> [Favorite] {
        try await run { try await client.send(FavoritesAPI.list()).items.map { try $0.toDomain() } }
    }

    func favorite(id: Favorite.ID) async throws -> Favorite {
        try await run { try await client.send(FavoritesAPI.detail(id: id)).toDomain() }
    }

    func add(title: String) async throws -> Favorite {
        try await run { try await client.send(FavoritesAPI.add(title: title)).toDomain() }
    }

    func remove(id: Favorite.ID) async throws {
        try await run { _ = try await client.send(FavoritesAPI.remove(id: id)) }
    }

    /// Every public method goes through here, so only `RepositoryError` / `CancellationError` escape.
    private func run<T: Sendable>(_ work: () async throws -> T) async throws -> T {
        do {
            return try await work()
        } catch {
            throw try RepositoryError.map(error)
        }
    }
}
```
The endpoints (`FavoritesAPI`) and DTOs (`toDomain()`) are in `references/networking.md`.

## Mocks (`Core/Mocks/`, all inside `#if DEBUG`)
One `MockScenario` for the whole app, fixed sample data, and mocks that **keep changes** in
memory, so a UI test can add an item and then find it in the list.
```swift
#if DEBUG
import Foundation

nonisolated enum MockScenario: String, CaseIterable, Sendable {
    case filled, empty, error, loading
}

nonisolated enum SampleData {
    /// Fixed IDs: the same on every launch, so screenshots, UI tests and `-StartScreen` agree.
    static func id(_ n: UInt8) -> UUID {
        UUID(uuid: (0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, n))
    }

    /// 1 Jan 2026 plus `days`, so dates never change between runs.
    static func date(daysAfterStart days: Double) -> Date {
        Date(timeIntervalSince1970: 1_767_225_600 + days * 86_400)
    }

    static let favorites: [Favorite] = [
        Favorite(id: id(1), title: "Morning coffee", addedAt: date(daysAfterStart: 3)),
        Favorite(id: id(2), title: "Riverside walk", addedAt: date(daysAfterStart: 2)),
        Favorite(id: id(3), title: "Night market", addedAt: date(daysAfterStart: 1)),
    ]
}

actor MockFavoritesRepository: FavoritesRepository {
    private let scenario: MockScenario
    private let failure: RepositoryError
    private var items: [Favorite]

    init(scenario: MockScenario = .filled, failure: RepositoryError = .offline) {
        self.scenario = scenario
        self.failure = failure
        items = scenario == .filled ? SampleData.favorites : []
    }

    func favorites() async throws -> [Favorite] {
        try await simulate()
        return items.sorted { $0.addedAt > $1.addedAt }
    }

    func favorite(id: Favorite.ID) async throws -> Favorite {
        try await simulate()
        guard let item = items.first(where: { $0.id == id }) else { throw RepositoryError.notFound }
        return item
    }

    func add(title: String) async throws -> Favorite {
        try await simulate()
        let item = Favorite(id: UUID(), title: title, addedAt: SampleData.date(daysAfterStart: 30))
        items.append(item)
        return item
    }

    func remove(id: Favorite.ID) async throws {
        try await simulate()
        items.removeAll { $0.id == id }
    }

    private func simulate() async throws {
        switch scenario {
        case .filled, .empty:
            return
        case .error:
            throw failure
        case .loading:
            try await Task.sleep(nanoseconds: 3_600_000_000_000) // until cancelled
        }
    }
}
#endif
```
- `filled` = the design's sample data; `empty` = nothing; `error` = throws `failure`
  (tests pass a specific case); `loading` = never returns until cancelled.
- Sample text and numbers come from the design (`Design/SCREENS.md` "Data shown"), so
  screenshots match the design images.
- New items may use `UUID()`; **sample** items never do.
- Mocks never touch the network, disk or Keychain.

## Done-check for `Core/` work
- [ ] Every type and extension is `nonisolated` (or an `actor`); the grep above prints nothing
- [ ] Protocols match the plan exactly; anything else is a Handoff
- [ ] Repositories throw only `RepositoryError` / `CancellationError`
- [ ] DTOs stay in `Core/Networking/DTOs/`; `NSManagedObject`s never leave `context.perform`
- [ ] Every protocol has a stateful mock covering all four `MockScenario` cases, inside `#if DEBUG`
- [ ] Each endpoint is `ready` (matches the spec) or marked `// API-PENDING: <unknown>`
- [ ] Nothing newer than iOS 15 outside `if #available`
- [ ] No secrets, tokens or personal data in code or logs
