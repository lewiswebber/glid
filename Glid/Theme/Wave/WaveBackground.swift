//
//  WaveBackground.swift
//  Glid
//
//  Created by Lewis Webber on 03/11/2026.
//

import SwiftUI

/// The Wave theme's background: a few silky ridges in the variant's colours, drifting slowly. They are drawn by a
/// Metal shader (`WaveShader.metal`) in one pass.
struct WaveBackground: View {
    let variant: ThemeVariant
    /// The moment to draw, in seconds, from the shared `BackgroundClock`. Where the ridges are depends only on it, not on
    /// when this view appeared, so a background swapped for another shows the ridges exactly where the one it replaces
    /// has them, and the two fade across without a jump.
    let time: TimeInterval

    var body: some View {
        WaveRidges(variant: variant, time: time)
    }
}

/// The ridges at one moment, filling the space it is given. Shared by the background and the thumbnail.
struct WaveRidges: View {
    let variant: ThemeVariant
    let time: TimeInterval
    /// Whether this is a thumbnail in the theme switcher: small, and showing just the shape, so the shader leaves out
    /// the back ridge, the black at the top and the dark mode lift, and shades and stretches the ridge differently.
    var isThumbnail = false
    @Environment(\.colorScheme) private var colorScheme

    /// The time after which the ridges' movement repeats. The shader's wave speeds are whole numbers of cycles per loop,
    /// so the movement joins up exactly where the time wraps round.
    private let loopSeconds = 80.0

    var body: some View {
        Rectangle()
            .colorEffect(
                ShaderLibrary.waveRidges(
                    // The view's own bounds, so no reader is needed to measure it on every frame.
                    .boundingRect,
                    // Where the ridges are in their loop, as an angle: a full turn is one loop. Worked out here, in double
                    // precision, so the shader's float keeps its precision.
                    .float(2 * .pi * time.truncatingRemainder(dividingBy: loopSeconds) / loopSeconds),
                    // The variant's colour for the colour scheme.
                    .color(colorScheme == .dark ? variant.darkGradientColor : variant.lightGradientColor),
                    .color(variant.glowColor),
                    .float(colorScheme == .dark ? 1 : 0),
                    .float(isThumbnail ? 1 : 0)
                )
            )
    }
}
