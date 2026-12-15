---
name: swiftui-patterns
description: The project's SwiftUI code patterns for iOS 15+ — screen and view model templates, LoadState, shared state views, previews per mock scenario, navigation that works on iOS 15 and 16+, the Debug start screen, composition root, design system, Swift 6 concurrency fixes, accessibility and iPad layouts. Preloaded into swiftui-developer, ios-extensions-developer and ios-reviewer, loaded by ios-debugger when a fix touches App/ or Extensions/; use it whenever writing, fixing or reviewing Swift in App/.
user-invocable: false
---
# SwiftUI patterns for this project (iOS 15+)

These are **the** shapes for code in `App/`. Copy them, rename `Favorites` / `Favorite` to your
feature, and keep the structure. Rules come from CLAUDE.md; this file shows the code.
The example feature is `Favorites` with a `FavoritesRepository` protocol from `Core/`.
Every template compiles with a deployment target of **iOS 15.0**.

**The project's own rules win.** Where `CLAUDE.md` Conventions or `.claude/rules/` (above all
`house-style.md`) say something different from a template here, follow the project's rule
and keep the rest of the template.

Read the matching reference **before** writing that kind of code:

| Writing… | Read |
|---|---|
| tabs, stacks, sheets, deep links, `App/DebugLaunch.swift` | `references/navigation.md` |
| `App/AppDependencies.swift`, the `@main` app, `SceneRoot` | `references/composition-root.md` |
| `App/DesignSystem/` (colors, fonts, spacing, buttons) | `references/design-system.md` |
| a Swift 6 concurrency error, or any `Task {}` in a view model | `references/concurrency.md` |
| labels, grouping, large text layouts, identifiers | `references/accessibility.md` |
| any screen in a universal app; iPad, rotation, multitasking, split view, multiple windows | `references/adaptive-layout.md` |

Paths are relative to `.claude/skills/swiftui-patterns/`.

## iOS 15: what to use instead
The minimum is iOS 15. Anything newer goes inside `if #available(iOS 16, *)` (or 17) **with a
working iOS 15 fallback** — never raise the deployment target to avoid writing one.

| Don't (newer) | Use (iOS 15) |
|---|---|
| `@Observable`, `@Bindable`, `.environment(obj)`, `@Environment(Type.self)` (17) | `ObservableObject` + `@Published`, `@StateObject` / `@ObservedObject`, `.environmentObject` / `@EnvironmentObject` |
| `NavigationStack`, `.navigationDestination`, `NavigationLink(value:)` (16) | `RoutedStack` (`navigation.md`): stack on 16+, `NavigationView` on 15; rows push through the router |
| `NavigationSplitView` (16) | split on 16+, `RoutedStack` fallback on 15 (`adaptive-layout.md`) |
| `ContentUnavailableView` (17) | `EmptyStateView` (below) |
| `LocalizedStringResource` (16) | `LocalizedStringKey`, or `String(localized:)` |
| `AnyLayout`, `HStackLayout`, `ViewThatFits` (16) | `if … { HStack {…} } else { VStack {…} }` over shared content |
| `Task.sleep(for:)` (16) | `Task.sleep(nanoseconds:)` |
| `.onChange(of:) { old, new in }` (17) | `.onChange(of:) { new in }` |
| `Button("…", systemImage:)`, `.contentShape(.rect)`, `.rect(cornerRadius:)` (16–17) | `Button { } label: { Label(…) }`, `Rectangle()`, `RoundedRectangle(cornerRadius:)` |
| `#Preview(traits:)`, `#Preview(as:)` (17) | plain `#Preview`, or `@available(iOS 17, *)` on the line above the macro |
| `presentationDetents` (16), `presentationSizing` (18), `scrollContentBackground` (16) | behind `if #available`; iOS 15 gets the default |
| `url.host()` (16) | `url.host` |

## Files per feature
```
App/Features/Favorites/
  FavoritesListView.swift        view + its #Previews
  FavoritesListViewModel.swift   ObservableObject, @MainActor
  FavoriteDetailView.swift / FavoriteDetailViewModel.swift
  FavoritesRoute.swift           route + sheet enums, router (navigation.md)
  FavoritesFlow.swift            the flow's stack, destinations and sheets
  Components/FavoriteRow.swift   pieces used only by this feature
App/Shared/                      used by 2+ features: LoadState, StateViews, RoutedStack
App/DesignSystem/                tokens and styles only
```

## LoadState — one per screen (`App/Shared/LoadState.swift`)
```swift
import SwiftUI

enum LoadState<Value> {
    case loading
    case empty
    case loaded(Value)
    case failed(LocalizedStringKey)
}
```
Messages are `LocalizedStringKey` literals, so they're localizable and `Text` shows them
directly. A screen with extra states (e.g. a form: editing / saving / saved) gets its own enum —
still one `state` property, never separate `isLoading` / `errorMessage` flags.

## View model
```swift
import Combine
import Foundation

@MainActor
final class FavoritesListViewModel: ObservableObject {
    @Published private(set) var state: LoadState<[Favorite]> = .loading
    private let repository: any FavoritesRepository

    init(repository: any FavoritesRepository) {
        self.repository = repository
    }

    func load() async {
        do {
            let items = try await repository.favorites()
            state = items.isEmpty ? .empty : .loaded(items)
        } catch is CancellationError {
            // The view went away mid-load: keep the current state, show nothing.
        } catch {
            state = .failed(RepositoryError.message(for: error))
        }
    }
}
```
- Takes the **protocol** (`any FavoritesRepository`), never `Live…` / `Mock…` / `HTTPAPIClient`.
- `async` methods, called by the view's `.task` / `.refreshable` / button actions. No `Task {}`
  inside unless `references/concurrency.md` says so.
- Repositories throw only `RepositoryError` (from `Core/`, see the core-patterns skill) or
  `CancellationError`. The UI owns the wording: one message per case, below. A screen that
  needs different wording for one case switches on it before falling back to `message(for:)`.
- Only `@Published private(set)` state; the view changes things by calling methods.

## Error messages (`App/Shared/RepositoryError+Message.swift`)
```swift
import SwiftUI

extension RepositoryError {
    /// The text the UI shows for an error. Every case needs a line; a new case in `Core/`
    /// arrives as a Handoff and gets one here.
    var message: LocalizedStringKey {
        switch self {
        case .offline: "You're offline. Check your connection and try again."
        case .unauthorized: "Your session has ended. Please sign in again."
        case .forbidden: "You don't have access to this."
        case .notFound: "This item is no longer available."
        case .conflict: "This was changed somewhere else. Reload and try again."
        case .rejected: "Some details weren't accepted. Check them and try again."
        case .rateLimited: "Too many tries. Wait a moment and try again."
        case .server: "Something went wrong on our side. Try again later."
        case .decoding, .unknown: "Something went wrong. Try again."
        case .storage: "Couldn't read saved data on this device."
        case .notConfigured: "The app isn't connected to a server yet."
        }
    }

    static func message(for error: any Error) -> LocalizedStringKey {
        (error as? RepositoryError ?? .unknown).message
    }
}
```
`.unauthorized` usually also sends the user to sign-in — that's the app's job (it listens to
`AuthSession.events`), not each screen's.

## Shared state views (`App/Shared/StateViews.swift`)
`ContentUnavailableView` is iOS 17, so every screen uses these instead.
```swift
import SwiftUI

struct EmptyStateView<Actions: View>: View {
    let title: LocalizedStringKey
    let systemImage: String
    var message: LocalizedStringKey?
    @ViewBuilder var actions: () -> Actions

    var body: some View {
        VStack(spacing: Spacing.md) {
            Image(systemName: systemImage)
                .font(.appLargeTitle)
                .foregroundStyle(.textSecondary)
                .accessibilityHidden(true)
            Text(title)
                .font(.appTitle)
                .foregroundStyle(.textPrimary)
                .multilineTextAlignment(.center)
            if let message {
                Text(message)
                    .font(.appBody)
                    .foregroundStyle(.textSecondary)
                    .multilineTextAlignment(.center)
            }
            actions()
        }
        .padding(Spacing.lg)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .accessibilityElement(children: .contain)
    }
}

extension EmptyStateView where Actions == EmptyView {
    init(title: LocalizedStringKey, systemImage: String, message: LocalizedStringKey? = nil) {
        self.init(title: title, systemImage: systemImage, message: message) { EmptyView() }
    }
}

/// A list row that pushes a screen: the row content plus a chevron, as one button.
struct NavigationRow<Content: View>: View {
    let action: () -> Void
    @ViewBuilder var content: () -> Content

    var body: some View {
        Button(action: action) {
            HStack(spacing: Spacing.sm) {
                content()
                Spacer(minLength: 0)
                Image(systemName: "chevron.right")
                    .font(.appCaption.weight(.semibold))
                    .foregroundStyle(.textSecondary)
                    .accessibilityHidden(true)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}
```

## Screen
```swift
import SwiftUI

struct FavoritesListView: View {
    @StateObject private var viewModel: FavoritesListViewModel
    let onSelect: (Favorite.ID) -> Void

    init(repository: any FavoritesRepository, onSelect: @escaping (Favorite.ID) -> Void) {
        _viewModel = StateObject(wrappedValue: FavoritesListViewModel(repository: repository))
        self.onSelect = onSelect
    }

    var body: some View {
        content
            .navigationTitle("Favorites")
            .task { await viewModel.load() }
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier("favorites.list")
    }

    @ViewBuilder private var content: some View {
        switch viewModel.state {
        case .loading:
            ProgressView()
                .accessibilityIdentifier("favorites.list.loading")
        case .empty:
            EmptyStateView(
                title: "No favorites yet",
                systemImage: "heart",
                message: "Tap the heart on any item to save it here."
            )
            .accessibilityIdentifier("favorites.list.empty")
        case .failed(let message):
            EmptyStateView(title: "Something went wrong", systemImage: "exclamationmark.triangle",
                           message: message) {
                Button("Try Again") { Task { await viewModel.load() } }
                    .buttonStyle(.primary)
                    .accessibilityIdentifier("favorites.list.retryButton")
            }
        case .loaded(let items):
            List(items) { item in
                NavigationRow(action: { onSelect(item.id) }) {
                    FavoriteRow(favorite: item)
                }
                .accessibilityIdentifier("favorites.list.row.\(item.id)")
            }
            .refreshable { await viewModel.load() }
        }
    }
}

struct FavoriteRow: View {
    let favorite: Favorite

    var body: some View {
        Text(verbatim: favorite.title)
            .font(.appBody)
            .foregroundStyle(.textPrimary)
            .padding(.vertical, Spacing.xs)
    }
}
```
- The view owns its view model with `@StateObject`, built from the protocol passed in. Child
  views that only display get plain `let` values; a child that must observe a view model it
  doesn't own takes `@ObservedObject`.
- Screens don't know the router: they report taps through closures (`onSelect`), and the
  flow turns them into navigation (`navigation.md`). That keeps screens previewable alone.
- A button action may start `Task { await … }` — that's the one place a view writes `Task`.
- Every color, font and spacing comes from `App/DesignSystem` (`.textPrimary`, `.appBody`,
  `Spacing.xs`) — see `references/design-system.md`.
- Root identifier: `.accessibilityElement(children: .contain)` **then**
  `.accessibilityIdentifier(…)`, or the identifier overwrites every child's identifier.
- `Text(verbatim:)` only for user data (names, titles from the server) — never for app text.

## Previews — one per state
Mocks exist only in Debug, and `#Preview` code is compiled in Release too, so **wrap previews
that use mocks in `#if DEBUG`** or the archive build fails. Plain `#Preview` works on iOS 15;
previews with `traits:` need `@available(iOS 17, *)` on the line above.
```swift
#if DEBUG
#Preview("Loaded") {
    NavigationView { FavoritesListView(repository: MockFavoritesRepository()) { _ in } }
        .navigationViewStyle(.stack)
}

#Preview("Empty") {
    NavigationView { FavoritesListView(repository: MockFavoritesRepository(scenario: .empty)) { _ in } }
        .navigationViewStyle(.stack)
}

#Preview("Error") {
    NavigationView { FavoritesListView(repository: MockFavoritesRepository(scenario: .error)) { _ in } }
        .navigationViewStyle(.stack)
}

#Preview("Loading") {
    NavigationView { FavoritesListView(repository: MockFavoritesRepository(scenario: .loading)) { _ in } }
        .navigationViewStyle(.stack)
}

#Preview("Loaded – Dark") {
    NavigationView { FavoritesListView(repository: MockFavoritesRepository()) { _ in } }
        .navigationViewStyle(.stack)
        .preferredColorScheme(.dark)
}

#Preview("Row – Large Text") {
    List { FavoriteRow(favorite: SampleData.favorites[0]) }
        .dynamicTypeSize(.accessibility3)
}
#endif
```
Small components need only light, dark and largest text.

## Done-check for every screen
- [ ] One `state` enum; loading, empty, error and loaded all render
- [ ] `.task` loads; `.refreshable` on lists that the design lets you pull
- [ ] Previews for every state + dark, inside `#if DEBUG`
- [ ] Identifiers on the root, every control and every row (CLAUDE.md format)
- [ ] No literal colors, font sizes or paddings — only `App/DesignSystem`
- [ ] User-facing text is a literal or `LocalizedStringKey`, never a `String` variable
- [ ] Nothing newer than iOS 15 outside `if #available` (table above); each fallback works
- [ ] Reachable with `-StartScreen` (`references/navigation.md`)
- [ ] Works at compact **and** regular width and while resizing; layout branches on size
      class, never on device (`references/adaptive-layout.md`)
