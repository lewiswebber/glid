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
        case color
        /// The gradient, with a soft white and a soft black light drifting over it.
        case glow
        /// Silky ridges in the variant's colours, drifting slowly.
        case wave

        /// Whether the background moves. An animated one is drawn by the shared `BackgroundClock` and slows to a stop
        /// while something covers it (see `ThemeBackground`); a static one is drawn once.
        var isAnimated: Bool {
            switch self {
            case .color: false
            case .glow, .wave: true
            }
        }

        /// How much the background is blurred while an overlay (send, receive, the wallet manager) covers the screen. 0 for
        /// a theme with nothing to blur, which then doesn't pay for a blur.
        var coveredBlurRadius: CGFloat {
            switch self {
            case .color: 0
            case .glow, .wave: 80
            }
        }
    }

    /// Identifies the theme, e.g. "color". Wallets store this, so it never changes, unlike `name`.
    let id: String
    let name: String
    let kind: Kind
    /// The variants to pick from, in the order the theme switcher lists them. The first is the fallback.
    let variants: [ThemeVariant]

    /// The variant with this id, or the first if the theme has none like it.
    func variant(id: String) -> ThemeVariant {
        variants.first { $0.id == id } ?? variants[0]
    }
}

/// Stored as just its id, e.g. `"color"`. An unknown id decodes as the first theme.
extension Theme: Decodable {
    init(from decoder: Decoder) throws {
        let id = try decoder.singleValueContainer().decode(String.self)
        self = Self.all.first { $0.id == id } ?? Self.all[0]
    }
}

extension Theme {
    /// How long one variant takes to fade into another, in every theme.
    static let variantFadeDuration = 0.3

    /// The variants every theme shares: same colours, drawn differently.
    private static let sharedVariants: [ThemeVariant] = [.sky, .sunset, .graphite, .forest, .sand]

    static let color = Theme(id: "color", name: "Color", kind: .color, variants: sharedVariants)

    /// The Color theme with lights over it.
    static let glow = Theme(id: "glow", name: "Glow", kind: .glow, variants: sharedVariants)

    /// Silky ridges drifting over the gradient.
    static let wave = Theme(id: "wave", name: "Wave", kind: .wave, variants: sharedVariants)

    /// Every theme, in the order the theme switcher lists them. The first is the fallback.
    static let all: [Theme] = [.color, .glow, .wave]
}
