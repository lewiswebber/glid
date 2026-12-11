//
//  ThemeThumbnail.swift
//  Glid
//
//  Created by Lewis Webber on 01/11/2026.
//

import SwiftUI

/// A theme as a small circle, drawn in a variant's colours: the theme switcher's picture of it. Each theme's is drawn
/// on its own, with its own gradient and lights, so it can be tuned to look right at this size without touching the
/// theme's background. Still, even where the theme moves.
struct ThemeThumbnail: View {
    let theme: Theme
    let variant: ThemeVariant

    var body: some View {
        switch theme.kind {
        case .solid: SolidThumbnail(variant: variant)
        case .gradient: GradientThumbnail(variant: variant)
        case .glow: GlowThumbnail(variant: variant)
        case .wave: WaveThumbnail(variant: variant)
        }
    }
}

/// The Wave theme: its front ridge over the gradient, held still at a moment that shows them well.
private struct WaveThumbnail: View {
    let variant: ThemeVariant

    var body: some View {
        WaveRidges(variant: variant, time: 0, isThumbnail: true)
            .clipShape(Circle())
    }
}

/// The Solid theme: a gradient from the top-leading corner to the bottom-trailing one.
private struct SolidThumbnail: View {
    let variant: ThemeVariant
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        LinearGradient(stops: stops, startPoint: .bottomTrailing, endPoint: .topLeading)
            .clipShape(Circle())
    }

    private var stops: [Gradient.Stop] {
        let isDark = colorScheme == .dark
        return [
            .init(color: Color(hex: 0x000000), location: -1),
            .init(color: isDark ? variant.darkGradientColor : variant.lightGradientColor, location: 0.5),
            .init(color: Color(hex: isDark ? 0x7C7C7C : 0xBBBBBB), location: 1.5)
        ]
    }
}

/// The Gradient theme: its gradient from the top to the bottom, with the black starting above the circle and the grey at the
/// very bottom (the background's are closer in) so the transition is gentler in a circle this small.
private struct GradientThumbnail: View {
    let variant: ThemeVariant
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        LinearGradient(stops: stops, startPoint: .top, endPoint: .bottom)
            .clipShape(Circle())
    }

    private var stops: [Gradient.Stop] {
        var stops = GradientBackground.stops(for: variant, isDark: colorScheme == .dark)
        // The first stop (the black) starts above the circle, so less of it shows, and the last (the grey) moves to the very bottom.
        stops[0].location = -0.3
        stops[stops.count - 1].location = 1
        return stops
    }
}

/// The Glow theme: a gradient from the top to the bottom, with a blurred white and a blurred black light blended over
/// it with overlay, held still.
private struct GlowThumbnail: View {
    let variant: ThemeVariant
    @Environment(\.colorScheme) private var colorScheme

    /// One light. The centre and diameter are fractions of the thumbnail's width.
    private struct Light {
        let color: Color
        let diameter: CGFloat
        let centre: CGPoint
    }

    private let lights = [
        Light(color: .white, diameter: 0.8, centre: CGPoint(x: 0.6, y: 0.5)),
        Light(color: .black, diameter: 0.8, centre: CGPoint(x: 0.3, y: 0.5)),
        Light(color: .white, diameter: 0.5, centre: CGPoint(x: 0.6, y: 0.6)),
        Light(color: .black, diameter: 0.5, centre: CGPoint(x: 0.3, y: 0.6)),
    ]

    /// How blurred the lights are, as a fraction of the thumbnail's width.
    private let blurFraction: CGFloat = 0.25

    var body: some View {
        LinearGradient(stops: stops, startPoint: .bottom, endPoint: .top)
            .overlay {
                GeometryReader { proxy in
                    let side = proxy.size.width
                    ZStack {
                        ForEach(lights.indices, id: \.self) { index in
                            light(lights[index], side: side)
                        }
                    }
                }
            }
            // Keeps the lights' blend to the gradient alone.
            .compositingGroup()
            .clipShape(Circle())
    }

    private var stops: [Gradient.Stop] {
        let isDark = colorScheme == .dark
        return [
            .init(color: Color(hex: 0x000000), location: -1),
            .init(color: variant.darkGradientColor, location: 0.5),
            .init(color: Color(hex: isDark ? 0x7C7C7C : 0xBBBBBB), location: 1.5)
        ]
    }

    private func light(_ light: Light, side: CGFloat) -> some View {
        Circle()
            .fill(light.color)
            .frame(width: side * light.diameter, height: side * light.diameter)
            .blur(radius: side * blurFraction)
            .opacity(0.8)
            .blendMode(.overlay)
            .position(x: side * light.centre.x, y: side * light.centre.y)
    }
}
