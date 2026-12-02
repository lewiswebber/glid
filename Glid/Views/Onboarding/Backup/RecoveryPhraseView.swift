//
//  RecoveryPhraseView.swift
//  Glid
//

import SwiftUI

/// Shows the wallet's recovery phrase as numbered words, as many to a row as fit, so none are cut off.
struct RecoveryPhraseView: View {
    let phrase: RecoveryPhrase
    /// The wallet the phrase belongs to, shown in the title so a person can write it down beside the words.
    let walletName: String
    let onContinue: () -> Void

    @State private var hasBackedUp = false
    /// The warning about a screenshot of the phrase: whether it is up, how many screenshots have been taken here, and whether it is
    /// waiting for the phone's screenshot editor to be out of the way (see `presentWarningIfDue`).
    @State private var showsScreenshotWarning = false
    @State private var screenshotCount = 0
    @State private var warningIsDue = false
    /// How long the app is given after a screenshot to go inactive. The system opens its full-screen screenshot editor over the app a
    /// moment after the notification, which makes the app inactive until it is closed, and nothing else says it has been. If the app
    /// has gone inactive by then, the warning waits for it to be active again; if not, it comes at once.
    private let screenshotEditorGrace = 1.0
    /// A moment after coming back to the app, so the sheet is seen to rise.
    private let warningDelayAfterReturn = 0.4
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.isShortScreen) private var isShort
    /// The wallet's variant, for the sheet's glass (a sheet doesn't get it from the environment).
    @Environment(\.themeVariant) private var variant

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            VStack(alignment: .leading, spacing: 0) {
                StepHeading(
                    title: "Recovery phrase for:",
                    message: "Keep them in order and offline. Anyone with this phrase can take your funds, and we can't recover it for you.",
                    emphasis: walletName
                )

                FlowLayout(spacing: UISettings.spacingXS) {
                    ForEach(Array(phrase.words.enumerated()), id: \.offset) { index, word in
                        PhrasePill(word: word, number: index + 1)
                    }
                }
                .padding(.top, StepLayout.headingGap(isShort: isShort))
            }
            .stepContent()

            // Never closer than this to the checkbox, however full the screen is.
            Spacer(minLength: UISettings.spacingLarge)

            VStack(spacing: UISettings.spacingLarge) {
                CheckboxToggle("I have backed up my recovery phrase", isOn: $hasBackedUp)
                    .stepText()
                    .stepContent()

                PillButton("Continue", style: .black, size: .large, action: onContinue)
                    .disabled(!hasBackedUp)
                    .opacity(hasBackedUp ? 1 : 0.5)
                    .animation(.easeOut(duration: StepTiming.buttonEnableFade), value: hasBackedUp)
                    .stepContent()
            }
            .padding(.bottom, StepLayout.bottomInset(isShort: isShort))
        }
        // A screenshot of the phrase is never blocked, only warned about, every time one is taken. This listens for as long as the
        // screen is up.
        .task {
            for await _ in NotificationCenter.default.notifications(named: UIApplication.userDidTakeScreenshotNotification) {
                screenshotCount += 1
            }
        }
        // A new screenshot starts the wait again.
        .task(id: screenshotCount) {
            guard screenshotCount > 0 else { return }
            try? await Task.sleep(for: .seconds(screenshotEditorGrace))
            guard !Task.isCancelled else { return }
            warningIsDue = true
        }
        .onChange(of: warningIsDue) { presentWarningIfDue() }
        .onChange(of: scenePhase) { presentWarningIfDue() }
        .sheet(isPresented: $showsScreenshotWarning) {
            PinNoticeSheet(
                variant: variant,
                icon: .warning,
                title: "Screenshot taken",
                message: "Anyone who sees this screenshot can take all the money in this wallet. Delete it soon, and don't share it with anyone.\n\nWe highly recommend keeping your recovery phrase offline: write it down on paper and keep that somewhere safe.",
                buttonTitle: "I understand",
                onButton: { showsScreenshotWarning = false },
                canDragAway: true,
                hasTightBottom: true
            )
        }
        .closesForPrivacy($showsScreenshotWarning)
    }

    /// Brings the warning up once it is due and the app is active: while the screenshot editor is open over the app, it waits for it
    /// to be closed.
    private func presentWarningIfDue() {
        guard warningIsDue, scenePhase == .active else { return }
        warningIsDue = false
        Task {
            try? await Task.sleep(for: .seconds(warningDelayAfterReturn))
            showsScreenshotWarning = true
        }
    }
}
