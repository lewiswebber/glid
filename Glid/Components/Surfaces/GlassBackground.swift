//
//  GlassBackground.swift
//  Glid
//
//  Created by Lewis Webber on 26/10/2026.
//

import SwiftUI

/// How a glass surface looks. The first group is glass that follows the colour scheme, the rest are fixed to light or
/// dark; the `Tint` ones lay the current wallet theme's tint over the material, the others keep the
/// material's own colours. `black` and `white` aren't glass but solid fills, for buttons that must stand out, and `flat`
/// is a `FlatBackground`, for screens with nothing behind.
enum GlassStyle {
    /// The device's colour scheme.
    case automatic, automaticTint
    /// Always light glass.
    case light, lightTint
    /// Always dark glass.
    case dark, darkTint
    /// Solid black at 90% with white content.
    case black
    /// Solid white at 90% with black content.
    case white
    /// Not glass: a `FlatBackground`, for a surface on a screen with nothing behind it. Follows the colour scheme.
    case flat

    var isTinted: Bool {
        switch self {
        case .automaticTint, .lightTint, .darkTint: true
        default: false
        }
    }

    /// The solid colour for `black` and `white`; `nil` for glass.
    var solidColor: Color? {
        switch self {
        case .black: .black.opacity(UISettings.blackOpacity)
        case .white: .white.opacity(0.9)
        default: nil
        }
    }

    /// The colour scheme the surface and its content should use, given the device's.
    func colorScheme(deviceScheme: ColorScheme) -> ColorScheme {
        switch self {
        case .automatic, .automaticTint, .flat: deviceScheme
        case .light, .lightTint, .white: .light
        case .dark, .darkTint, .black: .dark
        }
    }
}

extension View {
    /// Sets the colour scheme the style asks for, so content on the glass (text, icons) stays readable.
    func glassColorScheme(_ style: GlassStyle) -> some View {
        modifier(GlassColorSchemeModifier(style: style))
    }
}

private struct GlassColorSchemeModifier: ViewModifier {
    @Environment(\.colorScheme) private var deviceScheme
    let style: GlassStyle

    func body(content: Content) -> some View {
        let scheme = style.colorScheme(deviceScheme: deviceScheme)
        content
            .environment(\.colorScheme, scheme)
            // Light glass has dark content, whatever the flow around it has.
            .environment(\.iconsAreDark, scheme == .light)
    }
}

/// The app's frosted glass in a shape: the material, with the current theme's tint laid over it.
/// Every glass surface uses this, so `Theme` controls them all. The material follows the style's colour
/// scheme (light or dark glass); the tint is stronger on dark glass.
///
///     .background { GlassBackground(shape: Capsule()) }
///     .background { GlassBackground(shape: Capsule(), style: .light) }
///
/// The style only changes the background. Use `glassColorScheme(_:)` on the content to match it.
///
/// Glass blurs what is behind it, for surfaces over content. On a screen with nothing behind (the onboarding screens,
/// over their gradient) use `FlatBackground` instead.
struct GlassBackground<S: Shape>: View {
    let shape: S
    var style: GlassStyle = .automaticTint

    var body: some View {
        if style == .flat {
            FlatBackground(shape: shape)
        } else if let solid = style.solidColor {
            shape.fill(solid)
        } else {
            GlassMaterial(shape: shape, isTinted: style.isTinted)
                .glassColorScheme(style)
        }
    }
}

private struct GlassMaterial<S: Shape>: View {
    @Environment(\.themeVariant) private var variant
    @Environment(\.colorScheme) private var colorScheme
    let shape: S
    let isTinted: Bool

    /// Set by the wallet's theme (`Theme.TintOpacity`), carried by its variant.
    private var tintOpacity: Double {
        variant.tintOpacity.value(isDark: colorScheme == .dark)
    }

    var body: some View {
        if UISettings.liquidGlass {
            // Liquid Glass, with the theme's tint as its own tint.
            Color.clear
                .glassEffect(
                    isTinted ? .regular.tint(variant.tintColor.opacity(tintOpacity)) : .regular,
                    in: shape
                )
        } else {
            shape
                .fill(.ultraThinMaterial)
                .overlay {
                    if isTinted {
                        shape.fill(variant.tintColor.opacity(tintOpacity))
                    }
                }
        }
    }
}
