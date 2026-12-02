//
//  FrameHeartbeat.swift
//  Glid
//

import SwiftUI

/// Keeps the display running at a high, steady frame rate while `isActive`, drawing nothing.
///
/// A screen with nothing animating is only redrawn when a touch arrives, so a drag over static content is paced by the
/// touch events instead of the display, and the system lets the frame rate and clocks idle in between. That shows as
/// judder (the theme switcher's swipe with only static backgrounds). Something ticking every frame, even doing nothing,
/// keeps the display awake and paced. Use it for the length of a drag-heavy screen, not all the time: it costs power.
extension View {
    func holdsFrameRate(_ isActive: Bool) -> some View {
        modifier(FrameHeartbeatModifier(isActive: isActive))
    }

    /// Holds the frame rate for `duration` each time `trigger` changes, for an animation that follows it (an overlay
    /// opening), and then lets the display idle again. The heartbeat keeps going if the trigger changes again meanwhile,
    /// so an overlay opened soon after it closed is still paced. With `isEnabled` false (something else is already
    /// ticking every frame, such as an animated background) a change starts nothing.
    func holdsFrameRate<Trigger: Equatable>(
        whenChanged trigger: Trigger, for duration: Duration, isEnabled: Bool = true
    ) -> some View {
        modifier(FrameHeartbeatBurstModifier(trigger: trigger, duration: duration, isEnabled: isEnabled))
    }
}

private struct FrameHeartbeatModifier: ViewModifier {
    let isActive: Bool
    @State private var heartbeat = FrameHeartbeat()

    func body(content: Content) -> some View {
        content
            .onChange(of: isActive, initial: true) { _, isActive in
                if isActive { heartbeat.start() } else { heartbeat.stop() }
            }
            .onDisappear { heartbeat.stop() }
    }
}

/// The burst is the plain heartbeat, held on by a flag that a timer clears, so it shares the start and stop (and the stop
/// on disappearing) with `holdsFrameRate(_:)`.
private struct FrameHeartbeatBurstModifier<Trigger: Equatable>: ViewModifier {
    let trigger: Trigger
    let duration: Duration
    let isEnabled: Bool
    @State private var isHolding = false
    @State private var stopTask: Task<Void, Never>?

    func body(content: Content) -> some View {
        content
            .holdsFrameRate(isHolding)
            .onChange(of: trigger) {
                guard isEnabled else { return }
                isHolding = true
                stopTask?.cancel()
                stopTask = Task {
                    try? await Task.sleep(for: duration)
                    if !Task.isCancelled { isHolding = false }
                }
            }
            .onDisappear { stopTask?.cancel() }
    }
}

/// A display link that does nothing on each tick. It is its own target, as `CADisplayLink` needs an Objective-C one and
/// holds it strongly, so `stop` has to break that hold.
@MainActor
private final class FrameHeartbeat: NSObject {
    private var link: CADisplayLink?

    func start() {
        guard link == nil else { return }
        let link = CADisplayLink(target: self, selector: #selector(tick))
        link.preferredFrameRateRange = CAFrameRateRange(minimum: 60, maximum: 120, preferred: 120)
        link.add(to: .main, forMode: .common)
        self.link = link
    }

    func stop() {
        link?.invalidate()
        link = nil
    }

    @objc private func tick() {}
}
