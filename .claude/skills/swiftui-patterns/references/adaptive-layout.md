# Adaptive layout: iPhone, iPad, rotation and multitasking

## First, which devices does the app support?
```
xcodebuild -scheme <AppName> -showBuildSettings 2>/dev/null | grep -E "TARGETED_DEVICE_FAMILY|UISupportedInterfaceOrientations|UIRequiresFullScreen"
```
- `TARGETED_DEVICE_FAMILY = 1` → iPhone only. Still handle every iPhone width (SE to Pro Max)
  and whatever orientations are listed. Skip the iPad parts below.
- `1,2` → universal. Everything below applies. CLAUDE.md "Devices" says the same.
- iPad must allow all four orientations and must **not** set `UIRequiresFullScreen` (deprecated
  as of iPadOS 26 — windows resize freely). Wrong values are a Handoff to the main session
  (Info.plist / build settings), not something you change.

## The rule: adapt to the space, not the device
An iPad window can be 320pt wide (Slide Over, narrow Split View, a small iPadOS 26 window)
and an iPhone Pro Max in landscape is regular width. So:
- Never branch on `UIDevice.current.userInterfaceIdiom` or screen size for layout.
- Branch on `@Environment(\.horizontalSizeClass)` (compact / regular), or let the layout pick
  with adaptive grid columns, or `NavigationSplitView`'s own collapsing (iOS 16+;
  `ViewThatFits` is iOS 16+ too — only behind `if #available`).
- Every screen must work at **both** size classes, and while the width changes live.

| Situation | Width class |
|---|---|
| iPhone portrait, any iPhone landscape except Plus/Pro Max | compact |
| iPhone Pro Max landscape | regular |
| iPad full screen, large windows, wide Split View side | regular |
| iPad Slide Over, narrow Split View side, small windows | compact |

## List → detail: a split flow
On regular width, list-detail flows (mail, settings, catalogs) use `NavigationSplitView`, which
collapses to a normal push stack at compact width by itself. It's **iOS 16+**: on iOS 15 the
same flow falls back to a `RoutedStack` (one column, push to detail — fine on iPad, just not
side by side). The plan's Navigation section says which flows are **split** and which are
**stack** (`navigation.md`).
```swift
import Combine
import SwiftUI

@MainActor
final class FavoritesSplitRouter: ObservableObject {
    @Published var selection: Favorite.ID?
    @Published var detailPath: [FavoritesRoute] = []
    @Published var sheet: FavoritesSheet?
}

struct FavoritesSplitFlow: View {
    let repository: any FavoritesRepository
    @ObservedObject var router: FavoritesSplitRouter

    var body: some View {
        if #available(iOS 16, *) {
            NavigationSplitView {
                FavoritesSidebar(repository: repository, selection: $router.selection)
                    .navigationTitle("Favorites")
            } detail: {
                NavigationStack(path: $router.detailPath) {
                    Group {
                        if let id = router.selection {
                            detail(for: id).id(id)
                        } else {
                            EmptyStateView(title: "Select a favorite", systemImage: "heart")
                        }
                    }
                    .navigationDestination(for: FavoritesRoute.self, destination: destination)
                }
            }
            .onChange(of: router.selection) { _ in router.detailPath = [] }
        } else {
            // iOS 15: one column. The list pushes the detail through the same path.
            RoutedStack(path: $router.detailPath) {
                FavoritesListView(repository: repository) { router.detailPath = [.detail($0)] }
            } destination: { route in
                destination(route)
            }
        }
    }

    private func detail(for id: Favorite.ID) -> some View {
        Text("Detail \(id.uuidString)") // FavoriteDetailView(id: id, repository: repository)
    }

    @ViewBuilder private func destination(_ route: FavoritesRoute) -> some View {
        switch route {
        case .detail(let id):
            detail(for: id)
        }
    }
}

@available(iOS 16, *)
struct FavoritesSidebar: View {
    @StateObject private var viewModel: FavoritesListViewModel
    @Binding var selection: Favorite.ID?

    init(repository: any FavoritesRepository, selection: Binding<Favorite.ID?>) {
        _viewModel = StateObject(wrappedValue: FavoritesListViewModel(repository: repository))
        _selection = selection
    }

    var body: some View {
        Group {
            switch viewModel.state {
            case .loaded(let items):
                List(items, selection: $selection) { item in
                    NavigationLink(value: item.id) { FavoriteRow(favorite: item) }
                        .accessibilityIdentifier("favorites.list.row.\(item.id)")
                }
            case .loading:
                ProgressView()
            case .empty:
                EmptyStateView(title: "No favorites yet", systemImage: "heart")
            case .failed(let message):
                EmptyStateView(title: "Something went wrong",
                               systemImage: "exclamationmark.triangle", message: message)
            }
        }
        .task { await viewModel.load() }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("favorites.list")
    }
}
```
- Sidebar rows use `NavigationLink(value:)` with the **selection's** type; the split view turns
  that into selection (regular) or a push (compact). That's why the sidebar is
  `@available(iOS 16, *)` — the iOS 15 branch uses the ordinary list screen instead.
- `.id(id)` on the detail is required: without it, the detail's `@StateObject` view model
  survives a selection change and keeps showing the old item.
- Changing selection clears the detail's pushed screens.
- The two branches show the detail differently: on iOS 16+ it's the split view's detail
  column (from `selection`; `detailPath` holds only deeper screens), on iOS 15 it's
  `detailPath[0]`. Deep links and `StartScreen` set it to match:
  `if #available(iOS 16, *) { router.selection = id } else { router.detailPath = [.detail(id)] }`.

## Content that grows with the space
```swift
import SwiftUI

struct FavoritesGrid: View {
    let items: [Favorite]

    var body: some View {
        ScrollView {
            LazyVGrid(
                columns: [GridItem(.adaptive(minimum: Layout.gridMinItemWidth), spacing: Spacing.md)],
                spacing: Spacing.md
            ) {
                ForEach(items) { FavoriteRow(favorite: $0) }
            }
            .padding(Spacing.md)
            .frame(maxWidth: Layout.maxReadableWidth)
            .frame(maxWidth: .infinity)
        }
    }
}

struct ProfileHeader: View {
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass

    var body: some View {
        if horizontalSizeClass == .regular {
            HStack(spacing: Spacing.lg) { parts }
        } else {
            VStack(spacing: Spacing.md) { parts }
        }
    }

    @ViewBuilder private var parts: some View {
        Image(systemName: "person.crop.circle")
            .font(.appLargeTitle)
            .accessibilityHidden(true)
        Text("Your profile")
            .font(.appTitle)
    }
}
```
- Grids: `.adaptive(minimum:)` columns, so 2 columns on iPhone become 4–6 on iPad.
- Text, forms and single-column content: cap at `Layout.maxReadableWidth` and center it — a
  form stretched across 1,300pt is unreadable.
- Switching between `HStack` and `VStack` rebuilds the children, so keep state in the view
  model, not in `@State` inside them. (`AnyLayout` keeps identity, but it's iOS 16 — only behind
  `if #available`.)
- Combine with Dynamic Type: a regular-width HStack may still need to stack at accessibility
  text sizes (`accessibility.md`).

## Presentations on iPad
```swift
import SwiftUI

extension View {
    /// Form-sized sheet on iPad (iOS 18+); the default sheet on iOS 17.
    @ViewBuilder
    func formSheetSizing() -> some View {
        if #available(iOS 18, *) {
            presentationSizing(.form)
        } else {
            self
        }
    }
}
```
- `.popover` shows as a popover at regular width and a sheet at compact — attach it to the
  button that opens it.
- `.confirmationDialog` becomes a popover on iPad: attach it to the control that triggers it,
  not to the whole screen.
- Full-screen covers are rarely right on iPad; prefer a sheet.

## Tabs on iPad
iOS 15+: `TabView` with `.tabItem` as in `navigation.md` (tab bar on iPad too). The iOS 18
sidebar-adaptable tab view needs the `Tab(…)` API — only behind `if #available(iOS 18, *)` and
only if the plan asks for it.

## Keyboard, pointer, windows
- Primary actions get shortcuts: `.keyboardShortcut("n", modifiers: .command)` for New,
  `"f"` for Find; `.keyboardShortcut(.defaultAction)` on a form's Save button.
- Custom tappable views (not `Button`) get `.hoverEffect()` and `.contentShape(Rectangle())`.
- Long-press actions also go in `.contextMenu` — that's right-click with a pointer.
- Each window has its own navigation state: the `AppRouter` is created per window in
  `SceneRoot` (`composition-root.md`), never once for the whole app.

## Checking it (Debug only)
- **iPad simulator:** `iPad Pro 13-inch (M5)` (CLAUDE.md "Devices"). Boot it, install and
  launch by **name**, not `booted`, when two simulators are running.
- **Narrow iPad widths** (`simctl` can't make Split View): add `-SimulateWidth 375` (or 320,
  507, 678) — the app renders in a column that wide with the matching size class. It's an
  approximation; real multitasking is checked by hand before release.
- **Landscape:** `simctl` can't rotate; ios-test-engineer covers it with a UI test
  (`XCUIDevice.shared.orientation`). Look at it yourself with the previews below.

`App/DebugLaunch.swift` gets this next to `StartScreen`, applied in `SceneRoot`:
```swift
#if DEBUG
import SwiftUI

extension View {
    /// `-SimulateWidth <points>`: render in a column of that width with the matching
    /// horizontal size class (below 600pt → compact), to check narrow iPad windows.
    func debugSimulatedWidth() -> some View {
        modifier(SimulatedWidthModifier(width: UserDefaults.standard.double(forKey: "SimulateWidth")))
    }
}

private struct SimulatedWidthModifier: ViewModifier {
    let width: Double

    func body(content: Content) -> some View {
        if width > 0 {
            content
                .environment(\.horizontalSizeClass, width < 600 ? .compact : .regular)
                .frame(width: width)
                .frame(maxWidth: .infinity)
        } else {
            content
        }
    }
}
#endif
```

## Previews
Universal apps add, for each main screen, landscape and narrow-window previews. `traits:` is
iOS 17, so put `@available(iOS 17, *)` on the line above the macro:
```swift
#if DEBUG
@available(iOS 17, *)
#Preview("Grid – iPad landscape", traits: .landscapeLeft) {
    FavoritesGrid(items: SampleData.favorites)
}

@available(iOS 17, *)
#Preview("Grid – narrow window", traits: .fixedLayout(width: 375, height: 800)) {
    FavoritesGrid(items: SampleData.favorites)
        .environment(\.horizontalSizeClass, .compact)
}
#endif
```
