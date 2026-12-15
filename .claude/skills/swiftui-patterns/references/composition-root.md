# Composition root and the `@main` app

`App/AppDependencies.swift` is the only file that names concrete repositories,
`HTTPAPIClient` or mocks (plus `App/DebugLaunch.swift` for sample IDs). Everything else gets
protocols. Type names below (`APIConfiguration`, `HTTPAPIClient(configuration:)`,
`LiveFavoritesRepository(client:)`) are examples — use what `Core/` actually declares.

## `App/AppDependencies.swift`
```swift
import Foundation

struct AppDependencies {
    let favorites: any FavoritesRepository

    static func live(configuration: APIConfiguration) -> AppDependencies {
        let client = HTTPAPIClient(configuration: configuration)
        return AppDependencies(
            favorites: LiveFavoritesRepository(client: client)
        )
    }

    #if DEBUG
    static func mock(scenario: MockScenario) -> AppDependencies {
        AppDependencies(
            favorites: MockFavoritesRepository(scenario: scenario)
        )
    }
    #endif

    /// Debug: mocks with `-UseMockData YES` or when no API base URL is set.
    /// Release: always live.
    static func current() -> AppDependencies {
        let configuration = APIConfiguration()
        #if DEBUG
        let defaults = UserDefaults.standard
        if defaults.bool(forKey: "UseMockData") || configuration.baseURL == nil {
            let scenario = defaults.string(forKey: "MockScenario")
                .flatMap(MockScenario.init(rawValue:)) ?? .filled
            return .mock(scenario: scenario)
        }
        #endif
        return .live(configuration: configuration)
    }
}
```
- One property per repository protocol. A new repository = one property + one line in
  `live` + one line in `mock`.
- Launch arguments arrive in `UserDefaults` (`-UseMockData YES` → `bool(forKey:)` is `true`).
- One scenario for all mocks at once; that's what screenshots and UI tests need.

## The `@main` app (`App/<AppName>App.swift`)
```swift
import SwiftUI

@main
struct FavoritesApp: App {
    private let dependencies: AppDependencies

    init() {
        dependencies = AppDependencies.current()
    }

    var body: some Scene {
        WindowGroup {
            SceneRoot(dependencies: dependencies)
        }
    }
}

/// One per window. On iPad each window has its own navigation state.
struct SceneRoot: View {
    let dependencies: AppDependencies
    @StateObject private var router: AppRouter

    init(dependencies: AppDependencies) {
        self.dependencies = dependencies
        _router = StateObject(wrappedValue: Self.makeRouter())
    }

    var body: some View {
        RootView(dependencies: dependencies)
            .environmentObject(router)
            #if DEBUG
            .debugSimulatedWidth()
            #endif
    }

    private static func makeRouter() -> AppRouter {
        let router = AppRouter()
        #if DEBUG
        StartScreen.fromLaunchArguments?.apply(to: router)
        #endif
        return router
    }
}
```
- Dependencies (repositories, the API client) are built once in the app's `init` and shared
  by all windows. Navigation state (`AppRouter`) is built per window in `SceneRoot` — a router
  in the `App` struct would make every iPad window navigate together.
- `StateObject(wrappedValue:)` runs `makeRouter()` once per window, not on every redraw.
- `debugSimulatedWidth()` is in `adaptive-layout.md`.
- Build everything in `init`, never in `body`.
