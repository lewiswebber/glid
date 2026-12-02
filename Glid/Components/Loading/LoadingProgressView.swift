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
    let message: LocalizedStringKey
    /// What the words become once the wait has gone on longer than it should (`isTakingLong`), so nobody thinks it has stopped: a wait
    /// that sits at 0% for a while looks like it has. Without one the words stay.
    var longMessage: LocalizedStringKey?
    var isTakingLong = false
    @Environment(\.isShortScreen) private var isShort

    /// The percentage as it is shown, a whole number.
    private var percent: Int {
        Int((min(max(progress, 0), 1) * 100).rounded())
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

            Text(isTakingLong ? longMessage ?? message : message)
                // A change of words fades.
                .id(isTakingLong)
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
        .animation(Self.fade, value: isTakingLong)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(message)
        .accessibilityValue("\(percent) percent")
    }
}
