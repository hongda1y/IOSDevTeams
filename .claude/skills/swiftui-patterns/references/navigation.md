# Navigation, tabs, sheets and the Debug start screen (iOS 15+)

One `AppRouter` per window holds all navigation state: the selected tab and one router per
flow. Views get the `AppRouter` with `@EnvironmentObject`; each flow gets **its own** router
passed in as `@ObservedObject`. This file shows a **stack** flow; list-detail flows that
become two columns on iPad are **split** flows (`adaptive-layout.md`).

`NavigationStack` is iOS 16+. `RoutedStack` (below) gives every flow one API: a typed `path`
array. It uses `NavigationStack` on iOS 16+ and `NavigationView` with hidden links on iOS 15.
Never write `NavigationStack`, `NavigationLink(value:)` or `.navigationDestination` outside it —
the one exception is the iOS 16 branch of a split flow (`adaptive-layout.md`).

## Routes, sheets and the flow router (`App/Features/Favorites/FavoritesRoute.swift`)
```swift
import Combine
import Foundation

enum FavoritesRoute: Hashable {
    case detail(Favorite.ID)
}

enum FavoritesSheet: String, Identifiable {
    case filter
    var id: Self { self }
}

@MainActor
final class FavoritesRouter: ObservableObject {
    @Published var path: [FavoritesRoute] = []
    @Published var sheet: FavoritesSheet?

    func push(_ route: FavoritesRoute) { path.append(route) }
    func popToRoot() { path = [] }
}
```
- Routes carry **IDs**, not whole models: they stay `Hashable`, cheap, and deep-linkable. The
  destination view loads the model by ID through its own view model.
- Sheets: an `Identifiable` enum + `.sheet(item:)`. Two sheets on one screen = two enum cases,
  not two booleans.

## App router (`App/AppRouter.swift`)
```swift
import Combine
import Foundation

enum AppTab: String, Hashable {
    case home, favorites, settings
}

@MainActor
final class AppRouter: ObservableObject {
    @Published var selectedTab: AppTab = .home
    let favorites = FavoritesRouter()

    /// Deep links: myapp://favorites/<uuid>
    func open(_ url: URL) {
        let parts = url.pathComponents.filter { $0 != "/" }
        switch (url.host, parts.first) {
        case ("favorites", let id?):
            guard let uuid = UUID(uuidString: id) else { return }
            selectedTab = .favorites
            favorites.path = [.detail(uuid)]
        case ("favorites", nil):
            selectedTab = .favorites
            favorites.popToRoot()
        default:
            break
        }
    }
}
```
**Nested `ObservableObject`s don't publish through their parent.** A view that observes
`AppRouter` does **not** update when `appRouter.favorites.path` changes — so the flow takes
`router.favorites` as its own `@ObservedObject` (see `RootView`).

## `RoutedStack` (`App/Shared/RoutedStack.swift`)
```swift
import SwiftUI

/// A navigation stack driven by a typed path: NavigationStack on iOS 16+,
/// NavigationView with one hidden link per path element on iOS 15.
struct RoutedStack<Route: Hashable, Root: View, Destination: View>: View {
    @Binding var path: [Route]
    @ViewBuilder var root: () -> Root
    @ViewBuilder var destination: (Route) -> Destination

    var body: some View {
        if #available(iOS 16, *) {
            NavigationStack(path: $path) {
                root().navigationDestination(for: Route.self) { destination($0) }
            }
        } else {
            NavigationView {
                root().background(
                    LegacyPathLink(path: $path, index: 0, destination: destination)
                )
            }
            .navigationViewStyle(.stack)
        }
    }
}

/// iOS 15 only: the link for `path[index]`, which nests the link for the next element.
private struct LegacyPathLink<Route: Hashable, Destination: View>: View {
    @Binding var path: [Route]
    let index: Int
    let destination: (Route) -> Destination

    var body: some View {
        NavigationLink(isActive: isActive) {
            if index < path.count {
                destination(path[index]).background(
                    AnyView(LegacyPathLink(path: $path, index: index + 1, destination: destination))
                )
            }
        } label: {
            EmptyView()
        }
        .hidden()
    }

    private var isActive: Binding<Bool> {
        Binding(
            get: { index < path.count },
            set: { isActive in
                if !isActive, index < path.count { path.removeSubrange(index...) }
            }
        )
    }
}
```
- Push: `router.push(.detail(id))`. Pop: `router.path.removeLast()`. Root: `router.popToRoot()`.
  The system back button and swipe-back update `path` on both iOS versions.
- **iOS 15 limits:** setting a path more than one level deep at once (a deep link to a detail
  of a detail) may stop after the first push. Keep deep links and `StartScreen` cases to one
  level where you can, and note any deeper ones as "iOS 15: first level only" in your report.

## Root view with tabs (`App/RootView.swift`)
```swift
import SwiftUI

struct RootView: View {
    let dependencies: AppDependencies
    @EnvironmentObject private var router: AppRouter

    var body: some View {
        TabView(selection: $router.selectedTab) {
            Text("Home")
                .tabItem { Label("Home", systemImage: "house") }
                .tag(AppTab.home)
                .accessibilityIdentifier("app.tab.home")
            FavoritesFlow(repository: dependencies.favorites, router: router.favorites)
                .tabItem { Label("Favorites", systemImage: "heart") }
                .tag(AppTab.favorites)
                .accessibilityIdentifier("app.tab.favorites")
        }
        .onOpenURL { router.open($0) }
    }
}
```
Use `.tabItem` + `.tag` (iOS 15). The iOS 18 `Tab(…)` API only behind
`if #available(iOS 18, *)`, and only if the plan asks for it.

## A flow: stack + destinations + sheets (`App/Features/Favorites/FavoritesFlow.swift`)
```swift
import SwiftUI

struct FavoritesFlow: View {
    let repository: any FavoritesRepository
    @ObservedObject var router: FavoritesRouter

    var body: some View {
        RoutedStack(path: $router.path) {
            FavoritesListView(repository: repository) { router.push(.detail($0)) }
                .toolbar {
                    Button {
                        router.sheet = .filter
                    } label: {
                        Label("Filter", systemImage: "line.3.horizontal.decrease")
                    }
                    .accessibilityIdentifier("favorites.list.filterButton")
                }
        } destination: { route in
            switch route {
            case .detail(let id):
                Text("Detail \(id.uuidString)") // FavoriteDetailView(id: id, repository: repository)
            }
        }
        .sheet(item: $router.sheet) { sheet in
            switch sheet {
            case .filter:
                NavigationView { Text("Filter") } // FavoritesFilterView(…)
                    .navigationViewStyle(.stack)
            }
        }
    }
}
```
- One `destination` switch per flow, covering every route case.
- A sheet with its own navigation gets its own `NavigationView` (or a `RoutedStack` with its
  own path, if it pushes screens).
- Dismiss a sheet from inside it with `@Environment(\.dismiss)`.

## Debug start screen (`App/DebugLaunch.swift`)
`simctl` can't tap, so every screen and UI state in `Design/SCREENS.md` must be reachable by a
launch argument. **Data** states (empty, error, loading) come from `-MockScenario`; this enum
covers **where** you are: tab, pushed screens, open sheet.
```swift
#if DEBUG
import Foundation

/// `-StartScreen <case>` opens one screen directly (Debug only).
/// Each case names the design image it matches.
enum StartScreen: String, CaseIterable {
    /// Design/screens/03-favorites.png (+ -empty / -error via -MockScenario)
    case favorites
    /// Design/screens/04-favorite-detail.png
    case favoriteDetail
    /// Design/screens/05-favorites-filter.png
    case favoritesFilterSheet

    static var fromLaunchArguments: StartScreen? {
        UserDefaults.standard.string(forKey: "StartScreen").flatMap(StartScreen.init(rawValue:))
    }

    @MainActor
    func apply(to router: AppRouter) {
        switch self {
        case .favorites:
            router.selectedTab = .favorites
        case .favoriteDetail:
            router.selectedTab = .favorites
            if let id = SampleData.favorites.first?.id {
                router.favorites.path = [.detail(id)]
            }
        case .favoritesFilterSheet:
            router.selectedTab = .favorites
            router.favorites.sheet = .filter
        }
    }
}
#endif
```
- Applied in `SceneRoot` when it builds the router (see `composition-root.md`), so the first
  frame is already the right screen.
- Like `AppDependencies.swift`, this file may use `Core/Mocks` sample IDs — it's Debug only.
- Unknown or missing value → `nil` → normal launch.
- Screenshots run on the iOS 26 simulator, so they show the `NavigationStack` path. The iOS 15
  path is only compile-checked.
- Add a case for every new screen or sheet in the same change that adds the screen, and put a
  row per design image in your report's **Launch arguments** table:
  `| 04-favorite-detail.png | -UseMockData YES -StartScreen favoriteDetail |`
