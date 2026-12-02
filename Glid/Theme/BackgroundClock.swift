//
//  BackgroundClock.swift
//  Glid
//

import SwiftUI
import Observation

/// The time the animated themes' backgrounds move by, shared by every one of them.
///
/// It runs at the clock's pace and can be paused, slowing to a stop rather than stopping at once, and speeding back up
/// the same way. The time is a single running total, not a clock each background keeps, so that a background swapped for
/// another (swiping to another wallet, picking a variant) is where the one it replaces is, paused or not, and the two fade
/// across without a jump.
@MainActor @Observable
final class BackgroundClock {
    static let shared = BackgroundClock()

    /// Seconds for the speed to fall (or rise) by a factor of e, the way a pause or a resume eases.
    private static let easing = 0.4

    /// How long a pause takes to come to rest, near enough: the speed is under 1% by then.
    static let settleDuration = easing * log(100.0)

    /// Whether the clock is slowing to a stop, or stopped. Set through `setPaused`.
    private(set) var isPaused = false

    /// The running total, in seconds. It starts at the wall clock's time and moves at `speed` seconds a second.
    @ObservationIgnored private var time = Date.now.timeIntervalSinceReferenceDate
    /// 1 at full pace, 0 stopped.
    @ObservationIgnored private var speed = 1.0
    @ObservationIgnored private var lastUpdate = Date.now

    /// The time now. Called by each background as it draws, and moves on only when the date has.
    func now() -> TimeInterval {
        advance(to: .now)
        return time
    }

    /// Slows the clock to a stop, or brings it back up to pace.
    func setPaused(_ paused: Bool) {
        guard paused != isPaused else { return }
        // Up to now at the old pace, so the change starts from here.
        advance(to: .now)
        isPaused = paused
    }

    /// Moves the total on to `date`. The speed follows an exponential approach to its target, so the distance covered is
    /// worked out exactly rather than frame by frame, and doesn't depend on how often this is called.
    private func advance(to date: Date) {
        let elapsed = date.timeIntervalSince(lastUpdate)
        guard elapsed > 0 else { return }
        let target = isPaused ? 0.0 : 1.0
        let decay = exp(-elapsed / Self.easing)
        time += target * elapsed + (speed - target) * Self.easing * (1 - decay)
        speed = target + (speed - target) * decay
        lastUpdate = date
    }
}

/// Draws an animated background by the shared `BackgroundClock`, redrawing about 30 times a second. Backgrounds move
/// slowly and are soft, so that looks the same as the screen's full rate, at half or less of the cost.
///
/// The redraws stop once a pause has come to rest, and when the background can't be seen (`animatesBackground`) or Reduce
/// Motion is on, which shows it at time 0.
struct MotionTimeline<Content: View>: View {
    @ViewBuilder let content: (TimeInterval) -> Content
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.animatesBackground) private var animatesBackground
    private let clock = BackgroundClock.shared
    /// Whether the clock has come to rest after a pause, so the timeline has nothing left to redraw.
    @State private var hasSettled = false

    private let frameInterval = 1.0 / 30

    var body: some View {
        // The time is read as the view is drawn, not taken from the timeline's date: while the timeline is paused its date
        // stays where it stopped, and a background that starts again would show where it was then until the next tick.
        TimelineView(.animation(minimumInterval: frameInterval, paused: reduceMotion || !animatesBackground || hasSettled)) { _ in
            content(reduceMotion ? 0 : clock.now())
        }
        .task(id: clock.isPaused) {
            guard clock.isPaused else {
                hasSettled = false
                return
            }
            try? await Task.sleep(for: .seconds(BackgroundClock.settleDuration))
            if !Task.isCancelled { hasSettled = true }
        }
    }
}
