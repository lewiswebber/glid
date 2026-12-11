//
//  LockView.swift
//  Glid
//

import SwiftUI

/// The PIN screen that stands in front of the app until the PIN is entered: when the app opens, after it has been away for a while,
/// and to approve a payment before it is sent. It is the onboarding's PIN keypad (`PinView`, with the same `Keypad`) and nothing
/// else: no background of its own. `LockWindow` puts it over the app, whose content is faded out meanwhile (`PrivacyCover`), so what
/// it is over is the background of whichever screen the person is on.
///
/// At the top, like the wallet's name on the home screen, is "Enter PIN" at half strength, which says what is wrong while something
/// is (a wrong PIN, the wait after too many). A round Face ID or Touch ID button is at the top right, like the home screen's stats
/// button, and a back arrow at the top left when there is something to turn down.
///
/// Where Face ID or Touch ID is on, the phone is asked first and the keypad isn't there at all: it comes in only if that didn't work.
struct LockView: View {
    enum Mode: Equatable {
        /// Opening the app.
        case unlock
        /// Approving something that moves money. It can be turned down with the back arrow.
        case approve(reason: String)
    }

    let mode: Mode
    private let lock = AppLock.shared

    /// What is wrong with the PIN just entered, shown at the top where the title is, or nil.
    @State private var problem: PinProblem?
    /// The seconds the wait has left, kept as it was while the words fade out after it.
    @State private var waitingSeconds = 0
    /// Whether the keypad is there. Not while the phone is being asked for Face ID or Touch ID, so there is no keypad for a moment
    /// before it: only once that has been tried and didn't work.
    @State private var showsPIN: Bool
    /// Whether the sheet about a forgotten PIN is up, and whether it has come up already: it comes once, as the wait starts, not
    /// again for each wrong PIN after.
    @State private var showsForgottenPin = false
    @State private var hasShownForgottenPin = false
    /// Whether the sheet is there because of a wait (too many wrong PINs), and so says to try again when it is over, or was asked for
    /// with the link, with no wait.
    @State private var forgottenPinFollowsWait = false
    @Environment(\.themeVariant) private var variant

    init(mode: Mode) {
        self.mode = mode
        let asksPhoneFirst = mode == .unlock && AppLock.shared.biometricsEnabled
        _showsPIN = State(initialValue: !asksPhoneFirst)
    }

    var body: some View {
        VStack(spacing: 0) {
            topRow

            if showsPIN {
                PinView(
                    isConfirming: false,
                    showsHeading: false,
                    // The keys come in as the send amount's do.
                    keypadStartScale: KeypadTiming.amountStartScale,
                    status: $problem,
                    check: check,
                    onComplete: { _ in }
                )
                .padding(.horizontal, StepLayout.contentInset)
            } else {
                Spacer(minLength: 0)
            }
        }
        .flowWidth()
        // The window is clear, and a clear view lets touches through to the app: this one doesn't.
        .background { Color.black.opacity(0.001).ignoresSafeArea() }
        // The keys scale in one after another, as everywhere else the keypad is.
        .stepFlow(entrance: .rise)
        .task { await askPhoneFirst() }
        // After too many wrong PINs, with the wait counting down at the top, a sheet says what can be done if it is forgotten.
        .onChange(of: problem) { _, problem in
            if case .waiting(let seconds) = problem { waitingSeconds = seconds }
        }
        .onChange(of: problem?.kind) { _, kind in
            guard kind == .waiting, !hasShownForgottenPin else { return }
            hasShownForgottenPin = true
            forgottenPinFollowsWait = true
            showsForgottenPin = true
        }
        .sheet(isPresented: $showsForgottenPin) {
            PinNoticeSheet(
                variant: variant,
                title: "Forgot your PIN?",
                message: forgottenPinMessage,
                buttonTitle: "Dismiss",
                onButton: { showsForgottenPin = false },
                canDragAway: true,
                // The app is locked, which hides every screen's content: this is the one thing meant to be seen.
                staysOverLock: true
            )
        }
        .closesForPrivacy($showsForgottenPin)
        // The keypad needs the screen to itself: no keyboard over it, no sheet in the way.
        .onChange(of: showsPIN, initial: true) { _, showsPIN in
            if showsPIN { PrivacyCover.shared.prepareForPIN() }
        }
    }

    /// What the sheet says: to wait and try again first, then that a PIN can't be recovered, and the ways back in. Face ID or Touch ID,
    /// where it is on, opens the app and a new PIN is chosen from Settings; without it, the way back is to delete Glid and install it again,
    /// when the wallets still on the phone are offered, or can be restored from the iCloud backup or with their recovery phrases.
    private var forgottenPinMessage: LocalizedStringKey {
        let wait = forgottenPinFollowsWait ? "Try entering your PIN again when the timer has run out.\n\n" : ""
        if lock.biometricsEnabled {
            return "\(wait)A forgotten PIN can't be recovered. But you can open Glid with \(lock.biometricName) (the button at the top right) and choose a new PIN in Settings."
        }
        return "\(wait)A forgotten PIN can't be recovered. The way back in is to delete Glid and install it again. Glid then offers to bring your wallets back, or you can restore them from your iCloud backup or with each recovery phrase. Without one of these, the money can't be recovered."
    }

    /// The title, with the back arrow and the Face ID or Touch ID button on either side, in a row as tall as the home screen's.
    private var topRow: some View {
        ZStack {
            if showsPIN {
                // Fades when the words change (a wrong PIN, the wait), not as the countdown's number does. The number is the live one,
                // not what the fade holds, so it changes in the same frame as the screen's own clock.
                FadingContent(value: problem?.kind, key: problem?.kind) { kind in
                    titleText(for: kind)
                }
                .appFont(.small)
                .textCase(.uppercase)
                .lineLimit(1)
                // A fixed height, so nothing about the words or the rolling digits can move the row.
                .frame(maxWidth: .infinity)
                .frame(height: UISettings.sizeSmall)
                .accessibilityAddTraits(.isHeader)

                forgottenPinLink
            }

            HStack {
                if case .approve = mode {
                    BackButton { lock.cancelAuthorization() }
                        .padding(.leading, StepLayout.contentInset)
                }
                Spacer()
                if showsPIN && lock.biometricsEnabled {
                    PillButton(
                        icon: lock.usesTouchID ? .touchID : .faceID,
                        accessibilityLabel: "Use \(lock.biometricName)",
                        size: .large
                    ) { retryBiometrics() }
                    .padding(.trailing, UISettings.spacingMedium)
                }
            }
        }
        .frame(height: UISettings.sizeLarge)
    }

    /// "Forgot your PIN?", underlined under the title, there the whole time the keypad is: it brings up what can be done.
    private var forgottenPinLink: some View {
        Button {
            forgottenPinFollowsWait = false
            showsForgottenPin = true
        } label: {
            // The line is drawn, not the text's own underline, which sits too close to it.
            VStack(spacing: 0) {
                Text("Forgot your PIN?")
                    .appFont(.small)
                Rectangle()
                    .frame(height: 1)
            }
            .foregroundStyle(.white.opacity(0.5))
            .fixedSize()
        }
        .buttonStyle(.plain)
        // Under the title, which stays where it is: the row is centred on the title.
        .offset(y: UISettings.spacingXL)
    }

    /// "Enter PIN" at half strength, like the wallet's name on the home screen, or in red what is wrong. The wait counts down in seconds,
    /// and past a minute in minutes.
    @ViewBuilder
    private func titleText(for kind: PinProblem.Kind?) -> some View {
        switch kind {
        case nil:
            Text("Enter PIN")
                .foregroundStyle(.white.opacity(0.5))
        case .mismatch, .wrong:
            Text("Wrong PIN")
                .foregroundStyle(.red)
        case .waiting:
            let seconds = waitingSeconds
            let inMinutes = seconds > 60
            let number = inMinutes ? (seconds + 59) / 60 : seconds
            let unit = inMinutes ? (number == 1 ? "minute" : "minutes") : (number == 1 ? "second" : "seconds")
            // The number changes at once. Rolling it every second kept the digits moving for about half of each one, which read as a
            // shake.
            Text("Try again in \(number) \(unit)")
                .foregroundStyle(.red)
        }
    }

    private func check(_ pin: String) -> AppLock.PINResult {
        switch mode {
        case .unlock: lock.unlock(with: pin)
        case .approve: lock.approve(with: pin)
        }
    }

    /// Opening the app, the phone is asked first, if it is on: a glance is quicker than four digits. The keypad comes in if it
    /// doesn't recognise the person, or they put it away.
    private func askPhoneFirst() async {
        guard !showsPIN, lock.biometricsEnabled else { return }
        if await lock.unlockWithBiometrics() { return }
        withAnimation(.easeOut(duration: 0.25)) { showsPIN = true }
    }

    private func retryBiometrics() {
        Task {
            switch mode {
            case .unlock: _ = await lock.unlockWithBiometrics()
            case .approve: await lock.approveWithBiometrics()
            }
        }
    }
}
