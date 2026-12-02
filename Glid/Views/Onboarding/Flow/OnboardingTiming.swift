//
//  OnboardingTiming.swift
//  Glid
//

import SwiftUI

/// The numbers that tune how the wallet creation flow moves, beyond what every step flow shares (`StepTiming`). Times
/// are in seconds. The gradient and the content each have their own, so they can run at different speeds.
enum OnboardingTiming {
    // MARK: Gradient

    /// The gradient morphing between Get Started's look and the steps'.
    static let gradientResponse = 1.2

    // MARK: Get Started and the first step

    /// Get Started and the first step blurring in and out of each other, and the logo fading with them.
    static let contentResponse = 0.35
    /// How blurred the logo gets as it fades out.
    static let logoBlur = 10.0

    // MARK: PIN entry

    /// A dot filling or going red.
    static let dotFade = 0.15
    /// How long the last dot stays in view before the step is done, or the PIN is rejected.
    static let pinCompletionDelay = 0.25
    /// How long a rejected PIN stays shown before the entry starts over.
    static let mismatchDuration = 0.7
    /// The dots' shake on a rejected PIN: how far they go to each side, and the length of its swings (the first and
    /// last are half swings).
    static let shakeDistance = UISettings.spacingMedium
    static let shakeSwing = 0.1

    // MARK: Animations

    static var gradient: Animation { StepTiming.spring(gradientResponse) }
    static var content: Animation { StepTiming.spring(contentResponse) }
}
