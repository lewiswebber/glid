//
//  Theme.swift
//  Glid
//
//  Created by Lewis Webber on 31/10/2026.
//

import Foundation

/// A look a wallet can have, with the variants of it to choose from. A wallet stores its theme and the variant
/// it has picked.
///
/// The theme switcher zooms out to previews of the wallets, and a sheet lists the themes as tabs with the variants of
/// the one picked below. Each theme draws its own background, in its own folder.
struct Theme {
    /// How a theme draws its background. `ThemeBackground` switches on it.
    enum Kind {
        /// The gradient alone.
        case solid
        /// A tighter gradient from the top to the bottom, like the one behind the wallet creation screens.
        case gradient
        /// The gradient, with a soft white and a soft black light drifting over it.
        case glow
        /// Silky ridges in the variant's colours, drifting slowly.
        case wave

        /// Whether the background moves. An animated one is drawn by the shared `BackgroundClock` and slows to a stop
        /// while something covers it (see `ThemeBackground`); a static one is drawn once.
        var isAnimated: Bool {
            switch self {
            case .solid, .gradient: false
            case .glow, .wave: true
            }
        }

        /// How much the background is blurred while an overlay (send, receive, the wallet manager) covers the screen. 0 for
        /// a theme with nothing to blur, which then doesn't pay for a blur.
        var coveredBlurRadius: CGFloat {
            switch self {
            case .solid, .gradient: 0
            case .glow, .wave: 80
            }
        }
    }

    /// Identifies the theme, e.g. "solid". Wallets and iCloud backups store this, so it changes only with a `legacyIDs` entry, unlike `name`.
    let id: String
    let name: String
    let kind: Kind
    /// The variants to pick from, in the order the theme switcher lists them. The first is the fallback. Each carries the `tintOpacity`
    /// the theme was made with.
    let variants: [ThemeVariant]
    /// Ids this theme had before it was renamed, so what was saved under one (a wallet's record, an iCloud backup) still finds it. Add
    /// the old id here whenever `id` changes, and never reuse one for another theme (`ThemeTests` checks).
    var legacyIDs: [String]

    /// How strong a variant's tint is over glass (cards, pills, buttons, sheets), in light and dark mode. Each theme sets its own.
    struct TintOpacity {
        let light: Double
        let dark: Double

        static let standard = TintOpacity(light: 0.1, dark: 0.25)

        func value(isDark: Bool) -> Double { isDark ? dark : light }
    }

    init(id: String, name: String, kind: Kind, variants: [ThemeVariant], tintOpacity: TintOpacity = .standard, legacyIDs: [String] = []) {
        self.id = id
        self.name = name
        self.kind = kind
        self.variants = variants.map { variant in
            var variant = variant
            variant.tintOpacity = tintOpacity
            return variant
        }
        self.legacyIDs = legacyIDs
    }

    /// The theme saved under this id, whether it is the current one or an old one, or nil if this version has none like it.
    static func matching(id: String, in themes: [Theme] = all) -> Theme? {
        themes.first { $0.id == id || $0.legacyIDs.contains(id) }
    }

    /// The variant with this id, or the first if the theme has none like it.
    func variant(id: String) -> ThemeVariant {
        variants.first { $0.id == id } ?? variants[0]
    }
}

/// Stored as just its id, e.g. `"solid"`. An unknown id decodes as the first theme.
extension Theme: Decodable {
    init(from decoder: Decoder) throws {
        let id = try decoder.singleValueContainer().decode(String.self)
        self = Self.matching(id: id) ?? Self.all[0]
    }
}

extension Theme {
    /// How long one variant takes to fade into another, in every theme.
    static let variantFadeDuration = 0.3

    /// The variants every theme shares: same colours, drawn differently.
    private static let sharedVariants: [ThemeVariant] = [.sky, .sunset, .graphite, .forest, .sand]

    static let solid = Theme(id: "solid", name: "Solid", kind: .solid, variants: sharedVariants, tintOpacity: .init(light: 0.1, dark: 0.25))

    /// A tighter gradient from the top to the bottom.
    static let gradient = Theme(id: "gradient", name: "Gradient", kind: .gradient, variants: sharedVariants, tintOpacity: .init(light: 0.1, dark: 0.1))

    /// The Solid theme with lights over it.
    static let glow = Theme(id: "glow", name: "Glow", kind: .glow, variants: sharedVariants, tintOpacity: .init(light: 0.1, dark: 0.15))

    /// Silky ridges drifting over the gradient.
    static let wave = Theme(id: "wave", name: "Wave", kind: .wave, variants: sharedVariants, tintOpacity: .init(light: 0.1, dark: 0.25))

    /// Every theme, in the order the theme switcher lists them. The first is the fallback.
    static let all: [Theme] = [.solid, .gradient, .glow, .wave]
}
