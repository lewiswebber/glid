//
//  ThemeBackground.swift
//  Glid
//
//  Created by Lewis Webber on 26/10/2026.
//

import SwiftUI

/// A theme's background in a variant's colours. Each theme draws its own, in its own folder, and shares no views
/// with the others; this only picks which.
///
/// An animated theme (`Theme.Kind.isAnimated`) is drawn from the time of the shared `BackgroundClock`, which is what
/// pauses and resumes the movement, so a theme only has to draw one moment, given the time.
struct ThemeBackground: View {
    let theme: Theme
    let variant: ThemeVariant

    var body: some View {
        if theme.kind.isAnimated {
            // The reader is outside the timeline, so only the drawing's numbers are redone on each frame, not the layout.
            GeometryReader { proxy in
                MotionTimeline { time in
                    animatedBackground(at: time, in: proxy.size)
                }
            }
            // The movement follows the clock alone. Without this, the spring that a released pull runs in (the glow and
            // the content settle in it) reaches the drawing's numbers too, and they jolt along it.
            .transaction { $0.animation = nil }
            .clipped()
            .allowsHitTesting(false)
        } else if theme.kind == .gradient {
            GradientBackground(variant: variant)
        } else {
            SolidBackground(variant: variant)
        }
    }

    @ViewBuilder
    private func animatedBackground(at time: TimeInterval, in size: CGSize) -> some View {
        switch theme.kind {
        case .glow: GlowBackground(variant: variant, time: time, size: size)
        case .wave: WaveBackground(variant: variant, time: time)
        // Static, so drawn above and never here.
        case .solid, .gradient: EmptyView()
        }
    }
}
