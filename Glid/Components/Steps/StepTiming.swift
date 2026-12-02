//
//  StepTiming.swift
//  Glid
//

import SwiftUI

/// The numbers that tune how a step flow moves, shared by every flow made of steps (wallet creation, send): change one
/// and everything that uses it follows. Times are in seconds. A flow's own numbers live beside it
/// (`OnboardingTiming`), and the keypad's in `KeypadTiming`.
///
/// Everything moves with a spring, and all of them settle the same way (`damping`). A spring's `response` is roughly
/// how long it takes.
enum StepTiming {
    /// How the springs settle. 1 or more settles without overshooting; the more, the more slowly it creeps in.
    static let damping = 1.5

    /// A step's content and buttons coming in, and the progress line growing. They start `contentOffset` of the
    /// screen's width to the side (the right going forward, the left going back), `contentBlur` blurred and invisible.
    static let stepResponse = 0.3
    static let contentOffset = 0.1
    static let contentBlur = 20.0
    /// A screen that replaces another within its step (the iCloud backup's confirmation) starts this much of the screen's
    /// width below its place, and rises into it.
    static let riseOffset = 0.15

    /// A button fading to or from disabled, as what it waits for is done or undone.
    static let buttonEnableFade = 0.2

    static var step: Animation { spring(stepResponse) }

    /// A spring with the shared damping, for the animations of a flow or of a part of one.
    static func spring(_ response: Double) -> Animation {
        .spring(response: response, dampingFraction: damping)
    }
}
