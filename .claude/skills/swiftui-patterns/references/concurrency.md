# Swift 6 concurrency in the UI layer

## First, check the project's settings
```
xcodebuild -scheme <AppName> -showBuildSettings 2>/dev/null | grep -E "SWIFT_VERSION|SWIFT_DEFAULT_ACTOR_ISOLATION|SWIFT_APPROACHABLE_CONCURRENCY|SWIFT_STRICT_CONCURRENCY"
```
- `SWIFT_DEFAULT_ACTOR_ISOLATION = MainActor` (Xcode 26 default for new apps): every type in the
  target is `@MainActor` unless marked `nonisolated`. Still write `@MainActor` on view models —
  it documents intent and keeps working if the setting changes.
- Work that must leave the main actor (image decoding, big JSON) belongs in `Core/`; if you
  must do it in `App/`, use a `nonisolated` (or `@concurrent` with approachable concurrency)
  `async` function, never `Task.detached`.

## Where tasks start
| Need | Use |
|---|---|
| Load when the screen appears | `.task { await viewModel.load() }` |
| Reload when an input changes | `.task(id: input) { … }` — the previous run is cancelled |
| Pull to refresh | `.refreshable { await viewModel.load() }` |
| Button tap | `Button { Task { await viewModel.save() } }` |
| Search-as-you-type | `.task(id: query)` with a short sleep (below) |
| Long-lived work owned by a view model (polling, a stream) | stored `Task` handle (below) |

Never `onAppear { Task { … } }` — nothing cancels it.

## Debounced search — let SwiftUI cancel
```swift
import Combine
import SwiftUI

struct SearchExampleView: View {
    @StateObject private var viewModel: SearchExampleViewModel

    init(repository: any FavoritesRepository) {
        _viewModel = StateObject(wrappedValue: SearchExampleViewModel(repository: repository))
    }

    var body: some View {
        List(viewModel.results) { Text(verbatim: $0.title) }
            .searchable(text: $viewModel.query)
            .task(id: viewModel.query) {
                do {
                    try await Task.sleep(nanoseconds: 300_000_000)
                } catch {
                    return // a newer query replaced this one
                }
                await viewModel.search()
            }
    }
}

@MainActor
final class SearchExampleViewModel: ObservableObject {
    @Published var query = ""
    @Published private(set) var results: [Favorite] = []
    private let repository: any FavoritesRepository

    init(repository: any FavoritesRepository) {
        self.repository = repository
    }

    func search() async {
        do {
            let all = try await repository.favorites()
            results = query.isEmpty ? all : all.filter { $0.title.localizedStandardContains(query) }
        } catch {
            // CancellationError or a failed search: keep the last results.
        }
    }
}
```
`Task.sleep(for:)` is iOS 16 — use `Task.sleep(nanoseconds:)`.

## A task the view model owns
Only when the work outlives one view event (polling, an `AsyncSequence`). Prefer writing it
as `func run() async` and calling it from `.task`, which cancels it for you:
```swift
import Combine
import Foundation

@MainActor
final class LiveCountViewModel: ObservableObject {
    @Published private(set) var count = 0

    /// Call from `.task { await viewModel.run() }`; ends when the view goes away.
    func run() async {
        while !Task.isCancelled {
            count += 1
            do {
                try await Task.sleep(nanoseconds: 5_000_000_000)
            } catch {
                return
            }
        }
    }
}
```
If it really must be started and stopped by hand, keep the `Task` handle, cancel the old one
before starting a new one, and cancel it in a `stop()` the view calls from `.onDisappear`.

## Common errors → the right fix
| Error says | Fix | Not this |
|---|---|---|
| main actor-isolated … from a nonisolated context | Make the caller `@MainActor`, or make it `async` and `await` the call | `MainActor.assumeIsolated`, `DispatchQueue.main.async` |
| sending '…' risks causing data races | Pass a `Sendable` value (struct of `Sendable` fields) or keep it on one actor | `@unchecked Sendable`, `nonisolated(unsafe)` |
| capture of non-sendable '…' in a `@Sendable` closure | Use `Task { }` (inherits `@MainActor`) instead of `Task.detached`; capture values, not the object | `@unchecked Sendable` |
| static property '…' is not concurrency-safe | `static let` of a `Sendable` type, or mark it `@MainActor` | `nonisolated(unsafe) static var` |
| main actor-isolated method can't satisfy nonisolated protocol requirement | Isolated conformance: `extension X: @MainActor SomeProtocol` (Swift 6.2+), or make the requirement `async` | `nonisolated` + unsafe access inside |
| UIKit / AVFoundation delegate callback is nonisolated | `nonisolated func …` then `Task { @MainActor in self.handle(value) }` with `Sendable` values | marking the delegate type `@unchecked Sendable` |
| `CancellationError` shown as an error state | `catch is CancellationError { }` before the general `catch` | — |

If the right fix needs a change in `Core/` (a type isn't `Sendable`, a protocol isn't
`async`), don't work around it — put it under **Handoffs** for ios-data-engineer.
