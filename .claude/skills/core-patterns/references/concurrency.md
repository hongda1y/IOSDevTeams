# Swift 6 concurrency in `Core/`

## Where does this code run?
Check the target's settings first:
```
xcodebuild -scheme <AppName> -showBuildSettings 2>/dev/null | grep -E "SWIFT_VERSION|SWIFT_DEFAULT_ACTOR_ISOLATION|SWIFT_APPROACHABLE_CONCURRENCY|SWIFT_UPCOMING_FEATURE_NONISOLATED_NONSENDING_BY_DEFAULT"
```

| Declaration | Runs on |
|---|---|
| unmarked type, `SWIFT_DEFAULT_ACTOR_ISOLATION = MainActor` | **the main actor** — the trap |
| `nonisolated` sync method | the caller's thread |
| `nonisolated` async method, approachable concurrency on | **the caller's actor** (the main actor when the UI calls it) |
| `nonisolated` async method, approachable concurrency off | a background thread |
| `@concurrent` async method | always a background thread |
| `actor` method | that actor, one call at a time |

So, in `Core/`:
- Mark every type and extension `nonisolated` (SKILL.md, Rule 1).
- Mark the async methods that do real work — the network call, decoding, mapping large
  payloads, image processing — `@concurrent`, so they leave the main actor whatever the
  settings. Thin async methods that only forward to `client.send` or an actor don't need it.
- Shared mutable state (caches, tokens, the mock store, the Core Data container) lives in an
  `actor`.

## Heavy mapping off the main actor
```swift
import Foundation

nonisolated enum FavoritesMapper {
    /// Thousands of rows: map off the caller's actor.
    @concurrent
    static func map(_ dtos: [FavoriteDTO]) async throws -> [Favorite] {
        var result: [Favorite] = []
        result.reserveCapacity(dtos.count)
        for (index, dto) in dtos.enumerated() {
            if index.isMultiple(of: 500) { try Task.checkCancellation() }
            result.append(try dto.toDomain())
        }
        return result
    }
}
```

## A small actor cache
```swift
import Foundation

actor MemoryCache<Key: Hashable & Sendable, Value: Sendable> {
    private var values: [Key: (value: Value, storedAt: Date)] = [:]
    private let lifetime: TimeInterval

    init(lifetime: TimeInterval = 300) {
        self.lifetime = lifetime
    }

    func value(for key: Key) -> Value? {
        guard let entry = values[key], Date().timeIntervalSince(entry.storedAt) < lifetime else { return nil }
        return entry.value
    }

    func store(_ value: Value, for key: Key) {
        values[key] = (value, Date())
    }

    func removeAll() {
        values = [:]
    }
}
```
Actor methods can be re-entered at every `await`: read state, `await`, then **re-check** it
before writing (see `AuthSession.refreshAccessToken` and `CoreDataStore.loadStores`, which store
the in-flight `Task` so callers share it).

## Rules
- Domain models, DTOs, errors, endpoints: `Sendable` value types.
- No `Task.detached`, `DispatchQueue`, `NSLock`, semaphores or completion handlers in new code.
  Wrap an old callback API once with `withCheckedThrowingContinuation`, resuming exactly once.
- No `@unchecked Sendable` and no `nonisolated(unsafe)`. An Apple type that isn't `Sendable`
  (`NSPersistentContainer`, `NSManagedObjectContext`, `JSONDecoder` on iOS 15) stays private
  inside one actor or one `perform` closure, or is created per call.
- Long loops check `Task.checkCancellation()`; `URLSession` async calls cancel themselves.
- `CancellationError` is never turned into `RepositoryError`.
- Streams (`AsyncStream`) for "tell me when this changes": set `onTermination` to clean up.

## Common errors → the right fix
| Error says | Fix | Not this |
|---|---|---|
| call to main actor-isolated … in a nonisolated context (in `Core/`) | The type is missing `nonisolated` — add it to the type or extension | `await MainActor.run`, `MainActor.assumeIsolated` |
| non-`Sendable` type '…' … crossing actor boundary | Make it a `Sendable` struct; for Apple types keep them inside one actor / `perform` | `@unchecked Sendable` |
| sending '…' risks causing data races (Core Data) | Return domain structs from the `perform` closure, not managed objects | passing the context or objects out |
| capture of '…' with non-sendable type in a `@Sendable` closure | Capture `Sendable` values (IDs, structs) instead of the object | `nonisolated(unsafe) let` |
| actor-isolated property can't be referenced from a nonisolated context | Make the caller `async` and `await`, or make the property a `nonisolated let` of a `Sendable` type | `nonisolated(unsafe)` |
| reference to var 'NSMergeByPropertyObjectTrumpMergePolicy' is not concurrency-safe | `NSMergePolicy(merge: .mergeByPropertyObjectTrumpMergePolicyType)` — build it, don't use the global | `nonisolated(unsafe)` |
| main actor-isolated conformance … (e.g. `Decodable` on a DTO) | The DTO isn't `nonisolated` — add it | — |
