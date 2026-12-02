//
//  SendReviewShade.swift
//  Glid
//

import SwiftUI

/// In light mode the review's white text needs more than the bright background gives it, so the lower part of the screen
/// darkens, in the variant's colour and in black. It fades in and out with `isShown`, and only ever shows in light mode:
/// dark mode is dark enough. Put it behind the flow.
struct SendReviewShade: View {
    let isShown: Bool

    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.themeVariant) private var variant

    /// How far down the screen the shade starts, as a share of its height.
    private let start = 0.35
    /// How strong it is at the bottom of the screen: the variant's colour, and black.
    private let colorOpacity = 0.3
    private let blackOpacity = 0.1

    var body: some View {
        ZStack {
            gradient(variant.lightGradientColor, opacity: colorOpacity)
            gradient(.black, opacity: blackOpacity)
        }
        .ignoresSafeArea()
        .opacity(isShown && colorScheme == .light ? 1 : 0)
        .animation(StepTiming.step, value: isShown)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    /// Clear down to `start`, then to `color` at `opacity` by the bottom.
    private func gradient(_ color: Color, opacity: Double) -> some View {
        LinearGradient(
            stops: [
                .init(color: color.opacity(0), location: start),
                .init(color: color.opacity(opacity), location: 1)
            ],
            startPoint: .top,
            endPoint: .bottom
        )
    }
}
