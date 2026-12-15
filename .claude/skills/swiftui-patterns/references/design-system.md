# Design system (`App/DesignSystem/`)

Built from `Design/tokens.md`. This is the **only** place hex values, font sizes and point
values appear; views use the names. Use the token names tokens.md suggests.

## Colors (`App/DesignSystem/Colors.swift`)
Light/dark pairs in code (no asset catalog to keep in sync). Name by role, not by hue.
```swift
import SwiftUI
import UIKit

extension Color {
    /// 0xRRGGBB for light and dark mode.
    init(light: UInt32, dark: UInt32) {
        self.init(uiColor: UIColor { traits in
            UIColor(rgb: traits.userInterfaceStyle == .dark ? dark : light)
        })
    }
}

private extension UIColor {
    convenience init(rgb: UInt32) {
        self.init(
            red: CGFloat((rgb >> 16) & 0xFF) / 255,
            green: CGFloat((rgb >> 8) & 0xFF) / 255,
            blue: CGFloat(rgb & 0xFF) / 255,
            alpha: 1
        )
    }
}

extension ShapeStyle where Self == Color {
    static var brandPrimary: Color { Color(light: 0x2F6BFF, dark: 0x5B8CFF) }
    static var surface: Color { Color(light: 0xFFFFFF, dark: 0x1C1C1E) }
    static var textPrimary: Color { Color(light: 0x111111, dark: 0xF2F2F2) }
    static var textSecondary: Color { Color(light: 0x6B6B6B, dark: 0xA1A1A6) }
}
```
Usage: `.foregroundStyle(.textPrimary)`, `.background(.surface)`.
If tokens.md has no dark values, pick ones with the same contrast and list them under
**Open questions** in your report.

## Fonts (`App/DesignSystem/Typography.swift`)
Every font scales with Dynamic Type: system text styles, or custom fonts `relativeTo:` one.
```swift
import SwiftUI

extension Font {
    // `.system(_:design:weight:)` is iOS 16 — on iOS 15 add the weight with `.weight(_:)`.
    static let appLargeTitle = Font.system(.largeTitle).weight(.bold)
    static let appTitle = Font.system(.title2).weight(.semibold)
    static let appBody = Font.system(.body)
    static let appCaption = Font.system(.caption)
    // Custom font from tokens.md (the font file must be in the target):
    // static let appBody = Font.custom("Inter-Regular", size: 17, relativeTo: .body)
}
```
Never `.font(.system(size: 17))` in a view — fixed sizes don't scale.

## Spacing, radius, sizes (`App/DesignSystem/Metrics.swift`)
```swift
import CoreGraphics

enum Spacing {
    static let xxs: CGFloat = 2
    static let xs: CGFloat = 4
    static let sm: CGFloat = 8
    static let md: CGFloat = 16
    static let lg: CGFloat = 24
    static let xl: CGFloat = 32
}

enum Radius {
    static let sm: CGFloat = 8
    static let md: CGFloat = 12
    static let lg: CGFloat = 20
}

enum IconSize {
    static let sm: CGFloat = 16
    static let md: CGFloat = 24
}

enum Layout {
    /// Apple's minimum tap target.
    static let minTapTarget: CGFloat = 44
    /// Widest a column of text or a form gets on iPad before it's centered.
    static let maxReadableWidth: CGFloat = 672
    /// Smallest grid cell; adaptive grids fit as many as the width allows.
    static let gridMinItemWidth: CGFloat = 160
}
```
Sizes that should grow with text (icons next to text, avatar circles): `@ScaledMetric` in the
view, seeded from a token — `@ScaledMetric(relativeTo: .body) private var iconSize = IconSize.md`.

## Reusable styles (`App/DesignSystem/ButtonStyles.swift`)
A component seen on 2+ screens (SCREENS.md lists them) becomes a style or view here.
```swift
import SwiftUI

struct PrimaryButtonStyle: ButtonStyle {
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.appBody.weight(.semibold))
            .foregroundStyle(.white)
            .frame(maxWidth: .infinity, minHeight: Layout.minTapTarget)
            .padding(.horizontal, Spacing.md)
            .background(.brandPrimary, in: RoundedRectangle(cornerRadius: Radius.md))
            .opacity(isEnabled ? (configuration.isPressed ? 0.8 : 1) : 0.4)
    }
}

extension ButtonStyle where Self == PrimaryButtonStyle {
    static var primary: PrimaryButtonStyle { PrimaryButtonStyle() }
}
```
Usage: `Button("Save") { … }.buttonStyle(.primary)`.

## iOS-native over pixel-perfect
Prefer the system version when the design imitates one: nav bar, tab bar, `List` rows,
`Toggle`, `Picker`, sheets, swipe actions. Match the design's colors and spacing inside them;
note each intentional difference in your report's Design check table.
