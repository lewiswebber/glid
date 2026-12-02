//
//  OnboardingBackground.swift
//  Glid
//

import SwiftUI

/// The gradient behind the wallet creation screens, running top to bottom in the variant's colours. Get Started and the
/// steps after it place the stops differently; switching `isGetStarted` inside an animation slides one into the other.
struct OnboardingBackground: View {
    let variant: ThemeVariant
    /// True for the Get Started gradient, false for the steps'.
    let isGetStarted: Bool

    var body: some View {
        BlendedGradient(variant: variant, progress: isGetStarted ? 0 : 1)
    }
}

/// The gradient at `progress` of the way from Get Started's (0) to the steps' (1). The stops are blended by
/// hand, because SwiftUI cross-fades two different gradients, which goes grey halfway.
private struct BlendedGradient: View, Animatable {
    let variant: ThemeVariant
    var progress: Double
    @Environment(\.colorScheme) private var colorScheme

    var animatableData: Double {
        get { progress }
        set { progress = newValue }
    }

    var body: some View {
        let isDark = colorScheme == .dark
        let middle = isDark ? variant.darkGradientColor : variant.lightGradientColor
        LinearGradient(
            stops: [
                stop(.black, .black, at: -0.2, 0.09),
                stop(middle, middle, at: 0.5, 0.34),
                stop(
                    Color(hex: isDark ? 0x7C7C7C : 0xBBBBBB),
                    Color(hex: isDark ? 0x9F9F9F : 0xBBBBBB),
                    at: isDark ? 0.9 : 1,
                    0.58
                )
            ],
            startPoint: .top,
            endPoint: .bottom
        )
    }

    /// A stop that moves from `getStartedLocation` to `stepsLocation`, and from one colour to the other, with `progress`.
    private func stop(_ getStarted: Color, _ steps: Color, at getStartedLocation: Double, _ stepsLocation: Double) -> Gradient.Stop {
        Gradient.Stop(
            color: getStarted.mix(with: steps, by: progress),
            location: getStartedLocation + (stepsLocation - getStartedLocation) * progress
        )
    }
}
