//
//  SuccessCheckmark.swift
//  Glid
//

import ConfettiSwiftUI
import SwiftUI

/// A circle with a check in it, from the design, for a screen that says something went through. Both are drawn as it
/// appears: the circle first, then the check, with a tap and confetti as the check starts.
///
/// With `isLoading` it starts as a spinner instead, like the classic one: an arc is drawn out to most of the circle, then its
/// start catches up until little is left of it, then it is drawn out again, over and over, as the whole turns slowly, so there is
/// always a line on screen. When `isLoading` becomes false the same motion carries on: the arc is drawn out to the full circle
/// and stays, still turning, and the check is drawn in it. It is one movement from waiting to done, worked out from a single
/// clock (`arc(at:)`), with no animation started or stopped between.
struct SuccessCheckmark: View {
    /// Its size from the design, stroke included: bigger than any size in `UISettings` (`sizeXL` is 80).
    static let size: CGFloat = 138

    /// True while it is a spinner. See above.
    let isLoading: Bool

    /// The circle and the check start `drawDelay` after the screen does, which gives it time to rise in first. The check
    /// starts once the circle is most of the way round.
    private let drawDelay = 0.3
    private let circleDrawDuration = 0.7
    private let checkDrawDuration = 0.4
    /// How much of the circle the spinner's arc is at its longest and shortest, how long it takes to grow (and then to shrink),
    /// and how long the whole takes to turn once.
    private let spinnerLongest = 0.8
    private let spinnerShortest = 0.2
    private let spinnerStroke = 1.1
    private let spinDuration = 3.0
    /// How long the last draw, round to the full circle, takes.
    private let closeDuration = 1.0

    /// Drawn in the flow's text colour, so it is dark where the text is.
    @Environment(\.stepForeground) private var foreground
    /// How much of the circle is drawn, when it isn't a spinner.
    @State private var circleDrawn = 0.0
    @State private var checkDrawn = 0.0
    /// Counts the celebrations: the haptic and confetti that go off together as the check starts. Only one.
    @State private var celebration = 0

    /// Whether it began as a spinner, and when, which every frame of it is worked out from.
    private let startsAsSpinner: Bool
    @State private var spinnerStart = Date.now
    /// How the spinner ends, once it is told to: set when `isLoading` becomes false.
    @State private var finish: SpinnerFinish?
    /// True once the spinner has become the full circle, which then needs no clock.
    @State private var spinnerFinished = false

    /// Whether it is already whole when it appears, for a screen come back to: nothing is drawn, and there is no tap or confetti.
    private let startsDrawn: Bool

    init(isLoading: Bool = false, isAlreadyDrawn: Bool = false) {
        self.isLoading = isLoading
        startsAsSpinner = isLoading
        startsDrawn = isAlreadyDrawn && !isLoading
        _circleDrawn = State(initialValue: startsDrawn ? 1 : 0)
        _checkDrawn = State(initialValue: startsDrawn ? 1 : 0)
    }

    /// The last draw of the spinner's arc, round to the full circle.
    private struct SpinnerFinish {
        /// When it starts, in seconds from the spinner's start.
        let start: Double
        /// Where the arc starts, in turns, and how long it is (in turns) when this starts.
        let offset: Double
        let fromLength: Double
        /// Whether it takes over from an arc being drawn out, which is already moving, or starts from rest.
        let continuesDrawing: Bool
    }

    var body: some View {
        ZStack {
            circle
            CheckShape()
                .trim(from: 0, to: checkDrawn)
                .stroke(foreground, lineWidth: 2)
        }
        .frame(width: Self.size, height: Self.size)
        .task(id: isLoading) {
            if startsDrawn { return }
            if startsAsSpinner {
                guard !isLoading else { return }
                await finishSpinner()
            } else {
                await drawCircleAndCheck()
            }
        }
        // A tap and a burst of confetti from the checkmark, as the check starts to draw. The library's own haptic is off:
        // the tap is ours.
        .sensoryFeedback(.impact(weight: .medium), trigger: celebration)
        .confettiCannon(
            trigger: $celebration,
            num: 50,
            openingAngle: Angle(degrees: 0),
            closingAngle: Angle(degrees: 360),
            radius: 200,
            hapticFeedback: false
        )
    }

    // MARK: Circle

    @ViewBuilder
    private var circle: some View {
        if startsAsSpinner && !spinnerFinished {
            TimelineView(.animation) { context in
                let time = context.date.timeIntervalSince(spinnerStart)
                let arc = arc(at: time)
                ring(length: arc.length, turned: 360 * (arc.offset + time / spinDuration))
            }
        } else {
            ring(length: startsAsSpinner ? 1 : circleDrawn, turned: 0)
        }
    }

    /// The first `length` (a share of the way round) of the circle, from the top, turned by `turned` degrees.
    private func ring(length: Double, turned: Double) -> some View {
        Circle()
            // The design's circle is 2pt thick, drawn inside the frame.
            .inset(by: 1)
            .trim(from: 0, to: length)
            // Starts at the top.
            .rotation(.degrees(-90 + turned))
            .stroke(foreground, style: StrokeStyle(lineWidth: 2, lineCap: .round))
    }

    // MARK: The spinner's movement

    /// Where the arc starts (in turns, on top of the slow turning of the whole) and how long it is, `time` seconds after the
    /// spinner began. It is drawn out from nothing to its longest. Then, in rounds of two strokes, its start moves on until it is
    /// at its shortest, and its end is drawn out again to the longest, each round moving it on by the difference. Once told to
    /// finish, the end is drawn out to the whole circle instead, from wherever it is, or from the end of the shrinking if it was
    /// shrinking.
    private func arc(at time: Double) -> (offset: Double, length: Double) {
        if let finish, time >= finish.start {
            let progress = min((time - finish.start) / closeDuration, 1)
            let eased = finish.continuesDrawing ? easeOut(progress) : easeInOut(progress)
            return (finish.offset, finish.fromLength + (1 - finish.fromLength) * eased)
        }
        if time < spinnerStroke {
            return (0, spinnerLongest * easeInOut(time / spinnerStroke))
        }
        let (round, phase) = roundAndPhase(at: time)
        let shift = spinnerLongest - spinnerShortest
        let offset = shift * Double(round)
        if phase < spinnerStroke {
            // The start moves on.
            let eased = easeInOut(phase / spinnerStroke)
            return (offset + shift * eased, spinnerLongest - shift * eased)
        }
        // The end is drawn out again.
        return (offset + shift, spinnerShortest + shift * easeInOut((phase - spinnerStroke) / spinnerStroke))
    }

    /// Which round of shrinking and growing a time after the first stroke is in, and how far into it.
    private func roundAndPhase(at time: Double) -> (round: Int, phase: Double) {
        let sinceFirstStroke = time - spinnerStroke
        let length = spinnerStroke * 2
        let round = Int(sinceFirstStroke / length)
        return (round, sinceFirstStroke - Double(round) * length)
    }

    private func easeInOut(_ progress: Double) -> Double {
        progress < 0.5 ? 2 * progress * progress : 1 - pow(-2 * progress + 2, 2) / 2
    }

    private func easeOut(_ progress: Double) -> Double {
        1 - (1 - progress) * (1 - progress)
    }

    /// Carries the spinner on to the full circle and draws the check, then drops the clock.
    private func finishSpinner() async {
        let now = Date.now.timeIntervalSince(spinnerStart)
        let shift = spinnerLongest - spinnerShortest
        let result: SpinnerFinish
        if now < spinnerStroke {
            // The first stroke: the end is being drawn out from nothing, and carries on.
            result = SpinnerFinish(
                start: now, offset: 0, fromLength: spinnerLongest * easeInOut(now / spinnerStroke), continuesDrawing: true
            )
        } else {
            let (round, phase) = roundAndPhase(at: now)
            let offset = shift * Double(round + 1)
            if phase < spinnerStroke {
                // The start is moving on: that finishes, and the draw that follows goes all the way.
                let start = now - phase + spinnerStroke
                result = SpinnerFinish(start: start, offset: offset, fromLength: spinnerShortest, continuesDrawing: false)
            } else {
                // The end is being drawn out again: it carries on from where it is.
                let length = spinnerShortest + shift * easeInOut((phase - spinnerStroke) / spinnerStroke)
                result = SpinnerFinish(start: now, offset: offset, fromLength: length, continuesDrawing: true)
            }
        }
        finish = result

        let checkStart = result.start + closeDuration * 0.7
        await sleep(until: checkStart)
        guard !Task.isCancelled else { return }
        withAnimation(.spring(response: checkDrawDuration, dampingFraction: StepTiming.damping)) { checkDrawn = 1 }
        celebration += 1

        // The circle is whole a moment later, which looks the same however far it has turned.
        await sleep(until: result.start + closeDuration)
        guard !Task.isCancelled else { return }
        var transaction = Transaction()
        transaction.disablesAnimations = true
        withTransaction(transaction) { spinnerFinished = true }
    }

    /// Waits until `time` seconds after the spinner began.
    private func sleep(until time: Double) async {
        let remaining = time - Date.now.timeIntervalSince(spinnerStart)
        if remaining > 0 { try? await Task.sleep(for: .seconds(remaining)) }
    }

    // MARK: Drawn from nothing

    /// The circle, then the check, as the screen comes in.
    private func drawCircleAndCheck() async {
        let checkStart = drawDelay + circleDrawDuration * 0.7
        withAnimation(.easeInOut(duration: circleDrawDuration).delay(drawDelay)) {
            circleDrawn = 1
        }
        withAnimation(.spring(response: checkDrawDuration, dampingFraction: StepTiming.damping).delay(checkStart)) {
            checkDrawn = 1
        }
        try? await Task.sleep(for: .seconds(checkStart))
        guard !Task.isCancelled else { return }
        celebration += 1
    }
}

/// The check from the design: the short stroke, then a gap, then the long one. Its points are in the design's 138pt
/// square, scaled to the size it is drawn at.
private struct CheckShape: Shape {
    func path(in rect: CGRect) -> Path {
        func point(_ x: Double, _ y: Double) -> CGPoint {
            CGPoint(x: rect.minX + x / 138 * rect.width, y: rect.minY + y / 138 * rect.height)
        }
        return Path { check in
            check.move(to: point(42, 67))
            check.addLine(to: point(58, 83))
            check.move(to: point(61, 87))
            check.addLine(to: point(96, 52))
        }
    }
}
