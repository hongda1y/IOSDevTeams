# Accessibility

The test engineer runs `performAccessibilityAudit()` (iOS 17+ simulator) on every screen and screenshots every
screen at the largest text size. Build for both from the start.

## Labels
```swift
import SwiftUI

struct AccessibilityLabelExamples: View {
    let favorite: Favorite
    let isFavorite: Bool
    let toggle: () -> Void

    var body: some View {
        VStack(spacing: Spacing.sm) {
            // Icon-only button: a Label gives VoiceOver its name; the style hides the text.
            Button(action: toggle) {
                Label(isFavorite ? "Remove from favorites" : "Add to favorites",
                      systemImage: isFavorite ? "heart.fill" : "heart")
                    .labelStyle(.iconOnly)
                    .frame(minWidth: Layout.minTapTarget, minHeight: Layout.minTapTarget)
            }
            .accessibilityIdentifier("favorites.detail.favoriteButton")

            // Decorative image: hide it.
            Image(systemName: "sparkles")
                .accessibilityHidden(true)

            // Section title: mark as a header so VoiceOver users can jump between them.
            Text("Recently added")
                .font(.appTitle)
                .accessibilityAddTraits(.isHeader)
        }
    }
}
```
- Labels say what it **is** or **does** ("Add to favorites"), not how it looks ("Heart").
- State goes in the label or `.accessibilityValue`, not in color alone.
- `.accessibilityHint` only when the result isn't obvious from the label.

## Rows: one element, read in a sensible order
```swift
import SwiftUI

struct FavoriteSummaryRow: View {
    let favorite: Favorite
    let addedOn: Date

    var body: some View {
        HStack(spacing: Spacing.sm) {
            Image(systemName: "heart.fill")
                .foregroundStyle(.brandPrimary)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: Spacing.xxs) {
                Text(verbatim: favorite.title).font(.appBody)
                Text(addedOn, style: .date).font(.appCaption).foregroundStyle(.textSecondary)
            }
        }
        .accessibilityElement(children: .combine)
    }
}
```
`.combine` reads the row as one item ("Coffee, November 10"). Interactive children (a
button inside a row) need `.contain` instead, or an `.accessibilityAction`.

## Largest text sizes
- No fixed heights on anything containing text; let it wrap (no `.lineLimit(1)` unless the
  design truncates on purpose — then `.lineLimit(2)` at accessibility sizes).
- No `.minimumScaleFactor` to squeeze text — it defeats Dynamic Type.
- Rows that are side-by-side at normal sizes stack at accessibility sizes:
```swift
import SwiftUI

struct AdaptiveStatRow: View {
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    let title: LocalizedStringKey
    let value: String

    var body: some View {
        if dynamicTypeSize.isAccessibilitySize {
            VStack(alignment: .leading, spacing: Spacing.xs) { parts }
        } else {
            HStack(spacing: Spacing.sm) { parts }
        }
    }

    @ViewBuilder private var parts: some View {
        Text(title).font(.appBody)
        Spacer(minLength: 0)
        Text(verbatim: value).font(.appBody.weight(.semibold))
    }
}
```
  (`Text(verbatim:)` only for values that aren't words — numbers, names, IDs.)
  `AnyLayout` and `ViewThatFits` are iOS 16: use them only inside `if #available(iOS 16, *)`
  with this `if`/`else` as the iOS 15 fallback.
- Long screens scroll: wrap fixed layouts in `ScrollView` so nothing is pushed off-screen.
- Tap targets ≥ `Layout.minTapTarget` (44pt): `.frame(minWidth:minHeight:)` +
  `.contentShape(Rectangle())` on small controls.

## Contrast
Use the design system's text colors on its surfaces; don't put `.textSecondary` on a tinted
background without checking. The audit flags contrast below 4.5:1 for body text.

## Identifiers for UI tests (format in CLAUDE.md)
- `<feature>.<screen>.<element>`, lowerCamelCase: `favorites.list.addButton`.
- Rows add the model ID: `favorites.list.row.\(item.id)`.
- Screen root: `.accessibilityElement(children: .contain)` then
  `.accessibilityIdentifier("favorites.list")`. Without `.contain`, an identifier on a
  container overwrites the identifiers of everything inside it.
- Identifiers are never shown or read aloud, so they're plain strings — not localized.
- Every control, field, row and tab gets one; list them per screen in your report.
