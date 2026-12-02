//
//  WalletBackground.swift
//  Glid
//
//  Created by Lewis Webber on 26/10/2026.
//

import SwiftUI

/// The wallet's themed background, with the pull-to-refresh glow just above it.
struct WalletBackground: View {
    /// The theme and variant of each wallet, by index.
    let themes: [Theme]
    let variants: [ThemeVariant]
    /// The theme showing. When it changes (in an animation) the new theme fades in over `previousThemeIndex`.
    let themeIndex: Int
    let previousThemeIndex: Int
    /// 0 at rest, 1 once the pull reaches the refresh hold distance. Not capped.
    let pullProgress: CGFloat
    let isRefreshing: Bool
    /// Toggled back and forth (by a repeating animation) while refreshing, to make the glow pulse.
    let glowPulse: Bool
    /// Counts refresh releases. Each increase sends a set of ripples out from the glow down the screen.
    let rippleCount: Int
    /// Counts finished refreshes. Each increase sends a ring back in to the glow, quicker than the ones going out.
    let rippleInCount: Int
    /// How much the theme's background is blurred, while an overlay covers the screen. Only the background: the glow and
    /// ripples are drawn above it, unblurred. Inside a blur, even one on its way back to 0, they are drawn in a low
    /// resolution and come out blocky.
    var blurRadius: CGFloat = 0

    /// Glow size (in pull-progress units) while refreshing, and how much it swells while pulsing.
    private let refreshGlowProgress: CGFloat = 2.5
    private let refreshGlowPulse: CGFloat = 1

    var body: some View {
        // The glow sits just above the gradient and behind all content.
        ZStack(alignment: .top) {
            background
            pullGlow
            ripples
            returningRipples
        }
    }

    /// The theme stays as it was while swiping, then the new theme fades in over the old one when the swipe is released.
    private var background: some View {
        ZStack {
            // Only there during a fade: otherwise a second, identical background would run under the first. It comes
            // and goes at once, so it is solid under the new one: fading with the outgoing one, the two would let what
            // is behind them show through.
            if previousThemeIndex != themeIndex {
                ThemeBackground(theme: themes[previousThemeIndex], variant: variants[previousThemeIndex])
                    .transition(.identity)
            }
            // Fades in over the one underneath. The one it replaces goes at once.
            ThemeBackground(theme: themes[themeIndex], variant: variants[themeIndex])
                .id(themeIndex)
                .transition(.asymmetric(insertion: .opacity, removal: .identity))
        }
        // Opaque, so the edges of the screen don't fade out as the blur samples beyond them.
        .blur(radius: blurRadius, opaque: true)
    }

    /// A ring that spreads from the glow to the bottom of the screen when the pull is released.
    /// Changing the id on each release restarts them, even if the last ones are still travelling.
    @ViewBuilder
    private var ripples: some View {
        if rippleCount > 0 {
            ring(reversed: false)
                .id(rippleCount)
        }
    }

    /// The same ring played backwards when the refresh is done: it spreads back in to the glow, and is gone.
    @ViewBuilder
    private var returningRipples: some View {
        if rippleInCount > 0 {
            ring(reversed: true)
                .id(rippleInCount)
        }
    }

    private func ring(reversed: Bool) -> some View {
        GeometryReader { geometry in
            RippleRing(
                color: variants[themeIndex].glowColor,
                // Big enough that the ring has left the screen's bottom corners by the end.
                maxDiameter: geometry.size.height * 2.2,
                reversed: reversed
            )
            .frame(width: geometry.size.width, height: geometry.size.height, alignment: .top)
            // Centred on the glow, just below the top edge.
            .offset(y: -230)
        }
        .allowsHitTesting(false)
    }

    /// A soft glow around the Dynamic Island. It grows with the pull, stays and pulses while refreshing,
    /// and shrinks away once the refresh finishes.
    ///
    /// It is a gradient that fades out to nothing at its edge, in a layer whose size never changes: only the gradient's reach
    /// and the layer's scale do. It was a blurred ellipse whose frame and blur grew with the pull, and a layer that changes size
    /// over the animated themes' shader showed stale bands at the sides of the screen for a moment when a fast pull was released.
    private var pullGlow: some View {
        let progress = isRefreshing
            ? refreshGlowProgress + (glowPulse ? refreshGlowPulse : 0)
            : pullProgress
        // The ellipse the glow used to be, and the blur it had: the gradient reaches as far as the blur did.
        let width = 126 + 120 * progress
        let height = 60 + 80 * progress
        let blur = 25 + 20 * progress
        let reachX = width / 2 + glowEdgeReach * blur
        let reachY = height / 2 + glowEdgeReach * blur
        let colour = variants[themeIndex].glowColor
        // The middle is lighter than the rest, over the same distance whatever the size. Only a tint: the blurred ellipse this
        // replaced spread its white thin.
        let middle = colour.mix(with: .white, by: glowWhiteness)
        // Sampled along the glow's width, from the middle out to its reach. Each sample is in order, so the gradient has no step.
        let samples = (0...glowSamples).map { sample -> Gradient.Stop in
            let fraction = CGFloat(sample) / CGFloat(glowSamples)
            let distance = fraction * reachX
            // How solid the blurred edge of the ellipse was at this distance from its middle.
            let solidity = glowPeak * 0.5 * erfc(Double((distance - width / 2) / (blur * 2.0.squareRoot())))
            let tint = middle.mix(with: colour, by: min(distance / glowWhiteReach, 1))
            // Faded out to nothing at the reach, so there is no edge to see.
            return .init(color: tint.opacity(sample == glowSamples ? 0 : solidity), location: fraction)
        }
        return Rectangle()
            .fill(RadialGradient(stops: samples, center: .top, startRadius: 0, endRadius: reachX))
            .frame(height: glowLayerHeight)
            // The gradient is a circle: squashed to the ellipse it reaches.
            .scaleEffect(y: reachY / reachX, anchor: .top)
            .opacity(isRefreshing ? 0.55 + (glowPulse ? 0.25 : 0) : min(progress * 1.5, 1) * 0.35)
            .allowsHitTesting(false)
    }

    /// How far past the old ellipse's edge, in blur radii, the glow's gradient reaches before it has faded out.
    private let glowEdgeReach: CGFloat = 3
    /// How solid the glow is at its middle, before the layer's own opacity.
    private let glowPeak = 0.86
    /// How many points along the gradient it is worked out at.
    private let glowSamples = 24
    /// How far from its middle, in points, the glow goes from its lighter middle to the variant's colour, and how light that is.
    private let glowWhiteReach: CGFloat = 100
    private let glowWhiteness = 0.3
    /// The glow layer's height, tall enough for the biggest the glow gets. Fixed: see `pullGlow`.
    private let glowLayerHeight: CGFloat = 800
}

/// The ring that grows from a point at the top of its frame and fades out as it spreads.
private struct RippleRing: View {
    let color: Color
    let maxDiameter: CGFloat
    /// False: spreads out from the glow, slowly. True: spreads back in to it, much quicker.
    let reversed: Bool

    /// 0 when the glow is the ring, 1 once it has spread fully. A reversed ring goes from 1 to 0.
    @State private var progress: CGFloat

    init(color: Color, maxDiameter: CGFloat, reversed: Bool) {
        self.color = color
        self.maxDiameter = maxDiameter
        self.reversed = reversed
        // Fully spread, the ring is invisible, so a reversed one doesn't pop in.
        _progress = State(initialValue: reversed ? 1 : 0)
    }

    var body: some View {
        RippleRingShape(progress: progress, color: color, maxDiameter: maxDiameter, reversed: reversed)
            .task {
                if reversed {
                    // Eases in and out: an ease-in alone would leave the ring invisible at the edge for the first moments.
                    withAnimation(.easeInOut(duration: 0.6)) { progress = 0 }
                } else {
                    withAnimation(.spring(response: 1.2, dampingFraction: 1.5)) { progress = 1 }
                }
            }
    }
}

/// Draws the ring for a given progress. It animates `progress` itself so the opacity curve below is followed
/// all the way; animating the opacity directly would only blend its start and end values, both 0.
///
/// The soft band is a radial gradient rather than a blurred stroke, which would re-render a screen-sized layer
/// on every frame.
private struct RippleRingShape: View, Animatable {
    var progress: CGFloat
    let color: Color
    let maxDiameter: CGFloat
    /// A returning ring is at its strongest as it starts back in, and fades out as it goes.
    let reversed: Bool

    var animatableData: CGFloat {
        get { progress }
        set { progress = newValue }
    }

    var body: some View {
        let diameter = 100 + maxDiameter * progress
        Circle()
            .fill(
                RadialGradient(
                    stops: [
                        .init(color: .clear, location: 0.2),
                        .init(color: color.opacity(0.8), location: 0.4),
                        .init(color: .white.opacity(1), location: 0.7),
                        .init(color: .clear, location: 1)
                    ],
                    center: .center,
                    startRadius: 0,
                    endRadius: diameter / 2
                )
            )
            .frame(width: diameter, height: diameter)
            .opacity(opacity)
            .blendMode(.overlay)
    }

    private var opacity: CGFloat {
        if reversed {
            // Fades in over the first moments so the ring doesn't pop in at the edge, then out all the way in.
            return min((1 - progress) * 8, 1) * progress * 0.6
        }
        // Fades in over the first moments so the ring doesn't pop in, then out as it spreads.
        return min(progress * 5, 1) * pow(1 - progress, 1.3) * 0.6
    }
}
