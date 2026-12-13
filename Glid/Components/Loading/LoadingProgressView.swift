//
//  LoadingProgressView.swift
//  Glid
//

import SwiftUI

/// A wait with a progress line, the percentage done in big thin digits, and a line of words under it. It has no background and
/// no insets: it is drawn on whatever it is put on (the onboarding's gradient, a wallet's background) in the step flow's colour
/// (`stepForeground`), and the screen it is on places it. The line sits where a `StepHeader`'s does.
///
/// What the percentage counts is up to the work: it is only what is done, never what is being done. The digits roll from one
/// number to the next, so the progress should come in jumps: work that reports finely groups it (`LoadingProgress(step:)`).
struct LoadingProgressView: View {
    /// How long a finished wait stays at 100% before the screen moves on, so it is seen to be done.
    static let doneHold = Duration.milliseconds(500)
    /// How long the screen takes to fade in and out, in seconds.
    static let fadeDuration = 0.3
    static let fade = Animation.easeOut(duration: fadeDuration)

    /// How much is done, 0 to 1.
    let progress: Double
    /// The words under the digits. Where the wait is long they change as it goes on (`LoadingStages`), and `stage` says which one it
    /// is, so a change of words fades.
    let message: LocalizedStringKey
    var stage = 0
    @Environment(\.isShortScreen) private var isShort

    /// The percentage as it is shown, a whole number.
    private var percent: Int {
        Int((min(max(progress, 0), 1) * 100).rounded())
    }

    /// How the dots go, over and over: none, one, two, three (each a short beat), then the three held for a pause.
    private static let dotsSteps: [(dots: Int, seconds: Double)] = [(0, 0.3), (1, 0.3), (2, 0.3), (3, 1.2)]

    /// The words; every stage after the first has the dots coming in one by one at its end.
    @ViewBuilder private var wording: some View {
        if stage > 0 {
            DotsText(message: message, steps: Self.dotsSteps)
        } else {
            Text(message)
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            ProgressLine(fraction: progress)

            Text(String(format: "%03d%%", percent))
                .appFont(.xl, weight: .thin)
                .tracking(UISettings.fontXL * StepLayout.paragraphTracking)
                .contentTransition(.numericText(value: progress))
                .stepText()
                .padding(.top, StepLayout.progressGap(isShort: isShort))

            wording
                // A change of words fades.
                .id(stage)
                .transition(.opacity)
                .appFont(.small)
                .tracking(UISettings.fontSmall * StepLayout.paragraphTracking)
                .stepText(0.5)
                // Wraps before the end of the line, as the design's does.
                .padding(.trailing, StepLayout.progressMessageTrailing)
                .frame(maxWidth: .infinity, alignment: .leading)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.top, UISettings.spacingMedium)
        }
        // The line and the digits ease to each new number.
        .animation(.smooth, value: progress)
        .animation(Self.fade, value: stage)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(stage > 0 ? Text("\(Text(message))...") : Text(message))
        .accessibilityValue("\(percent) percent")
    }
}

/// Words followed by three dots that appear one by one, as `steps` say (how many are shown, for how long), over and over from when
/// it first appears. The dots not yet shown are clear, not left out, so the words don't move.
private struct DotsText: View {
    let message: LocalizedStringKey
    let steps: [(dots: Int, seconds: Double)]
    @State private var start = Date()

    /// The dots shown `elapsed` seconds into the cycle.
    private func dots(at elapsed: Double) -> Int {
        var left = elapsed.truncatingRemainder(dividingBy: steps.reduce(0) { $0 + $1.seconds })
        for step in steps {
            if left < step.seconds { return step.dots }
            left -= step.seconds
        }
        return steps.last?.dots ?? 0
    }

    var body: some View {
        TimelineView(.periodic(from: start, by: 0.1)) { context in
            let shown = dots(at: context.date.timeIntervalSince(start))
            let hidden = Text(String(repeating: ".", count: 3 - shown)).foregroundStyle(.clear)
            Text("\(Text(message))\(String(repeating: ".", count: shown))\(hidden)")
        }
    }
}
