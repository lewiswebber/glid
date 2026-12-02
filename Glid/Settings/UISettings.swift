//
//  UISettings.swift
//  Glid
//
//  Created by Lewis Webber on 25/10/2026.
//

import SwiftUI

/// App-wide UI constants. Change a value here and every view that uses it follows.
/// Views take their sizes from here instead of hardcoding them: use the closest value, and if there is none,
/// hardcode a named constant and flag it. See `CLAUDE.md`.
enum UISettings {
    // MARK: Experiments

    /// Experiment: `true` draws every `GlassBackground` as Liquid Glass. `false` is the frosted material with the
    /// wallet's tint, as it has been.
    static let liquidGlass = false

    // MARK: Font sizes (base sizes; scaled with Dynamic Type via `appFont`)

    static let fontTiny: CGFloat = 13
    static let fontSmall: CGFloat = 15
    static let fontRegular: CGFloat = 16.5
    /// Also the BTC amount under the balance, which is slightly larger than `fontSmall` so it holds up next to `fontXL`.
    static let fontMedium: CGFloat = 18
    static let fontLarge: CGFloat = 24
    /// The amount being sent, big on the send steps.
    static let fontAmount: CGFloat = 50
    static let fontXL: CGFloat = 64

    // MARK: Spacing

    static let spacingXS: CGFloat = 6
    static let spacingSmall: CGFloat = 8
    static let spacingMedium: CGFloat = 12
    /// Also the horizontal inset of content from the screen edge (profile button, balance).
    static let spacingLarge: CGFloat = 20
    static let spacingXL: CGFloat = 28

    // MARK: Sizes

    // Elements that are measured in one dimension or both. Circular controls use the same value for width and height.
    // `PillSize` has the same names, so a pill button's size follows these.

    /// Small round marks: the pagination dots and the wallet theme dot.
    static let sizeXS: CGFloat = 8
    /// The pill icons. The icons in the asset catalog's `Icons` folder are 24pt, so changing it scales them.
    static let sizeSmall: CGFloat = 24
    static let sizeMedium: CGFloat = 54
    /// Smaller controls: the compact pill button, the top bars, the profile photo.
    static let sizeLarge: CGFloat = 68
    /// Larger controls: the standard pill button, the wallet pills, the scan button.
    static let sizeXL: CGFloat = 80

    // MARK: Colours

    /// What a message is about: the dot of a toast, and the offline pill's. Red for errors, orange for warnings, green for successes.
    static let errorColor = Color(hex: 0xFF0000)
    static let warningColor = Color(hex: 0xFF6E00)
    static let successColor = Color(hex: 0x00FF43)

    // MARK: Opacity

    /// How faint the placeholder of every text field is, so they all match.
    static let placeholderOpacity = 0.3

    /// How solid the black of the black pills (`PillButton`'s `.black` style), the slide to send's thumb and the offline pill is, so
    /// they all match.
    static let blackOpacity = 1.0

    // MARK: Text inputs

    // The big text inputs of the flows (the wallet name, a recovery phrase word, the send address, a backup password) look the
    // same wherever they are: change one here and they all follow. Their placeholder is `placeholderOpacity`.
    static let inputFont = AppFontStyle.large
    static let inputWeight = Font.Weight.regular
    /// The letter spacing, as a fraction of the font size.
    static let inputTracking: CGFloat = -0.07

    // MARK: Short and wide screens

    /// A screen shorter than this is a short one: a folding iPhone's closed display, its open display in landscape, or a small
    /// iPhone. The flows tighten their gaps there (see `StepLayout`) so everything fits above the keyboard.
    static let shortScreenHeight: CGFloat = 740
    /// The widest a flow's screens and the wallet manager get. On a wider display they are centred, over the fold too, instead of
    /// stretching across it.
    static let maxFlowWidth: CGFloat = 560

    // MARK: Corner radii

    static let cornerRadiusM: CGFloat = 30
    static let cornerRadiusL: CGFloat = 40
}

/// The app's type scale. Sizes come from `UISettings`.
enum AppFontStyle {
    case tiny
    case small
    case regular
    case medium
    case large
    case amount
    case xl

    var size: CGFloat {
        switch self {
        case .tiny: UISettings.fontTiny
        case .small: UISettings.fontSmall
        case .regular: UISettings.fontRegular
        case .medium: UISettings.fontMedium
        case .large: UISettings.fontLarge
        case .amount: UISettings.fontAmount
        case .xl: UISettings.fontXL
        }
    }

    /// The system text style the size scales relative to for Dynamic Type.
    var textStyle: Font.TextStyle {
        switch self {
        case .tiny: .footnote
        case .small: .footnote
        case .regular: .body
        case .medium: .body
        case .large: .title2
        case .amount: .largeTitle
        case .xl: .largeTitle
        }
    }
}

extension Font.TextStyle {
    /// The largest Dynamic Type size text of this style still grows to. Display text (the balance, the amount being sent, a headline)
    /// is already large at the default size, so a larger setting leaves it as it is; the settings are for the text that is read. At
    /// or under the default size nothing changes.
    fileprivate var largestDynamicTypeSize: DynamicTypeSize {
        switch self {
        case .largeTitle: .large
        case .title, .title2, .title3: .xxxLarge
        default: .accessibility5
        }
    }
}

private struct AppFontModifier: ViewModifier {
    @ScaledMetric private var size: CGFloat
    private let weight: Font.Weight

    init(style: AppFontStyle, weight: Font.Weight) {
        _size = ScaledMetric(wrappedValue: style.size, relativeTo: style.textStyle)
        self.weight = weight
    }

    /// A size outside the type scale.
    init(size: CGFloat, textStyle: Font.TextStyle, weight: Font.Weight) {
        _size = ScaledMetric(wrappedValue: size, relativeTo: textStyle)
        self.weight = weight
    }

    func body(content: Content) -> some View {
        // `size` is already scaled by `@ScaledMetric`, so use a fixed size to avoid scaling twice.
        content.font(.custom(Self.fontName(for: weight), fixedSize: size))
    }

    /// Maps a weight to the bundled Geist Mono file (see the `Fonts` folder and `UIAppFonts`).
    fileprivate static func fontName(for weight: Font.Weight) -> String {
        switch weight {
        case .ultraLight, .thin: "GeistMono-ExtraLight"
        case .light: "GeistMono-Light"
        case .medium: "GeistMono-Medium"
        case .semibold, .bold, .heavy, .black: "GeistMono-SemiBold"
        default: "GeistMono-Regular"
        }
    }
}

/// `appFont` for UIKit, for the one field that is a `UITextField`.
enum AppUIFont {
    static func font(size: CGFloat, weight: Font.Weight) -> UIFont {
        UIFont(name: AppFontModifier.fontName(for: weight), size: size) ?? .systemFont(ofSize: size)
    }

    /// The app's font as a SwiftUI `Font`, for one run of text inside another (`size` already scaled by the caller).
    static func swiftUIFont(size: CGFloat, weight: Font.Weight) -> Font {
        .custom(AppFontModifier.fontName(for: weight), fixedSize: size)
    }
}

extension View {
    /// Applies the app's font (Geist Mono) at the given size in the type scale.
    func appFont(_ style: AppFontStyle, weight: Font.Weight = .regular) -> some View {
        modifier(AppFontModifier(style: style, weight: weight))
            .dynamicTypeSize(...style.textStyle.largestDynamicTypeSize)
    }

    /// Applies the app's font at a size that isn't in the type scale, scaling with Dynamic Type relative to `textStyle`.
    /// Only for a one-off size: if a size is used twice, add it to the scale.
    func appFont(size: CGFloat, relativeTo textStyle: Font.TextStyle, weight: Font.Weight = .regular) -> some View {
        modifier(AppFontModifier(size: size, textStyle: textStyle, weight: weight))
            .dynamicTypeSize(...textStyle.largestDynamicTypeSize)
    }
}
