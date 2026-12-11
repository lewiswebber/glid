//
//  ThemeVariant.swift
//  Glid
//
//  Created by Lewis Webber on 26/10/2026.
//

import SwiftUI

/// One look of a `Theme`, e.g. Sky or Sunset in the Solid theme: the colours of its background, the
/// pull-to-refresh glow that suits it, and its accent colour. Only the middle of the background gradient, the
/// glow and the accent vary between variants.
///
/// For now the fields are those every theme needs (they all share variants). A theme with other needs
/// gets its own fields then.
struct ThemeVariant {
    /// Identifies the variant within its theme, e.g. "sky". Wallets store this, so it never changes, unlike `name`.
    let id: String
    /// The variant's name for display, e.g. "Sky". Independent of the name of any wallet that uses it.
    let name: String
    /// The middle colour of the background gradient, in light and dark mode. The ends are shared by every variant.
    let lightGradientColor: Color
    let darkGradientColor: Color
    /// The pull-to-refresh glow's colour at its edge. Its core is always white.
    let glowColor: Color
    /// The variant's accent: the tint over its frosted-glass surfaces and the colour of text, icons and dots on them.
    /// Write the colour as hex: `Color(hex: 0xRRGGBB)`.
    let tintColor: Color
    /// How strong the tint is over glass, in light and dark mode. Set by the theme the variant is used in (`Theme.TintOpacity`), so
    /// the same variant can be stronger in one theme than in another.
    var tintOpacity: Theme.TintOpacity = .standard
}

extension ThemeVariant {
    static let sky = ThemeVariant(
        id: "sky",
        name: "Sky",
        lightGradientColor: Color(hex: 0x517386),
        darkGradientColor: Color(hex: 0x2B4E64),
        glowColor: Color(hex: 0x4FA5D5),
        tintColor: Color(hex: 0x0B3449)
    )

    static let sunset = ThemeVariant(
        id: "sunset",
        name: "Sunset",
        lightGradientColor: Color(hex: 0xAC5D31),
        darkGradientColor: Color(hex: 0x88441E),
        glowColor: Color(hex: 0xE8651E),
        tintColor: Color(hex: 0x552409)
    )

    static let graphite = ThemeVariant(
        id: "graphite",
        name: "Graphite",
        lightGradientColor: Color(hex: 0x555562),
        darkGradientColor: Color(hex: 0x3A3A45),
        glowColor: Color(hex: 0x7878B6),
        tintColor: Color(hex: 0x1A172C)
    )

    static let sand = ThemeVariant(
        id: "sand",
        name: "Sand",
        lightGradientColor: Color(hex: 0xA77070),
        darkGradientColor: Color(hex: 0x774646),
        glowColor: Color(hex: 0xD05959),
        tintColor: Color(hex: 0x552323)
    )

    static let forest = ThemeVariant(
        id: "forest",
        name: "Forest",
        lightGradientColor: Color(hex: 0x486650),
        darkGradientColor: Color(hex: 0x395340),
        glowColor: Color(hex: 0x34A051),
        tintColor: Color(hex: 0x072A10)
    )
}

extension EnvironmentValues {
    /// The variant of the theme of the wallet on screen. Glass surfaces read their tint from it.
    @Entry var themeVariant: ThemeVariant = .sky
    /// True while the wallet screen is a skeleton of itself, as in the theme switcher: the texts and icons on buttons
    /// and cards fade out, leaving their shapes. A view that is to keep its content sets this back to false.
    @Entry var isSkeleton: Bool = false
    /// Whether a theme's background moves. False for one that can't be seen (behind the theme switcher's previews, or
    /// off to the side of them), where it would only cost frames.
    @Entry var animatesBackground: Bool = true
}
