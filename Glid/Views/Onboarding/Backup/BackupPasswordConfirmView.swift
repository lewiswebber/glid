//
//  BackupPasswordConfirmView.swift
//  Glid
//

import SwiftUI

/// The second screen of the iCloud backup's password: typing it again, to be sure it is remembered. Its strength isn't looked at
/// again. Once it matches, "Create backup" makes the backup (`onCreate`, which takes a moment and says on a toast if it can't), and the
/// confirmation that the wallet is backed up rises in over this screen, like a notification, in place of a screen of its own.
struct BackupPasswordConfirmView: View {
    /// The password chosen on the screen before, which what is typed here has to match.
    let password: String
    /// Whether the backup has been made, which the screen around this one needs to know: with the wallet backed up there is nothing to
    /// go back to, so it leaves its back arrow out.
    @Binding var isBackedUp: Bool
    /// Makes the backup with the password. True when it is made; when it isn't, whatever the person has to know has been said.
    let onCreate: () async -> Bool
    let onContinue: () -> Void
    /// What the button and the confirmation say: a first backup (the default) or a new password for the one there is.
    var buttonTitle: LocalizedStringKey = "Create backup"
    var workingTitle: LocalizedStringKey = "Creating backup..."
    var doneTitle: LocalizedStringKey = "Your wallet is backed up"
    var doneMessage: LocalizedStringKey = "If you lose this phone, you can get your wallet back from iCloud with your backup password."

    @State private var confirmation = ""
    /// Whether the backup is being made, which takes a second or two: the key is slow to make, on purpose.
    @State private var isWorking = false
    /// Whether the password is shown as text.
    @State private var showsPassword = false
    /// Whether the field has the keyboard. It starts with it, which it takes as soon as it is on screen.
    @State private var isFocused = true
    @Environment(\.isShortScreen) private var isShort

    /// The gap between the heading and the field.
    private var fieldGap: CGFloat { StepLayout.fieldGap(isShort: isShort) }
    /// Bottom padding that lifts the checkmark above the middle of the room it is centred in, by half as much.
    private let checkmarkLift = UISettings.sizeXL

    private var matches: Bool { confirmation == password }
    /// Whether what is typed has reached the length of the password and still isn't it: only then is it said not to match, not
    /// while it is still being typed.
    private var isWrong: Bool { confirmation.count >= password.count && !matches }

    private var hint: LocalizedStringKey {
        isWrong ? "The passwords don't match." : "Type the same password again."
    }

    var body: some View {
        // The form is gone at once and the confirmation rises in, so the swap itself isn't animated.
        if isBackedUp {
            confirmationScreen
                .environment(\.stepEntrance, .rise)
        } else {
            form
        }
    }

    // MARK: Repeat the password

    private var form: some View {
        VStack(alignment: .leading, spacing: 0) {
            VStack(alignment: .leading, spacing: 0) {
                StepHeading(
                    title: "Repeat your password",
                    message: "Type it again to make sure you remember it. We can't reset it."
                )

                RevealablePasswordField(
                    title: "Repeat password",
                    text: $confirmation,
                    isRevealed: $showsPassword,
                    isFocused: $isFocused,
                    returnKey: .continue,
                    onSubmit: createBackup
                )
                .allowsHitTesting(!isWorking)
                .padding(.top, fieldGap)

                Text(hint)
                    .appFont(.tiny)
                    .stepText(0.5, isError: isWrong)
                    .padding(.top, isShort ? UISettings.spacingMedium : UISettings.spacingMedium * 2)
                    // Only once there is something to go by, so the form starts calm.
                    .opacity(confirmation.isEmpty ? 0 : 1)
                    .animation(.easeOut(duration: StepTiming.buttonEnableFade), value: confirmation.isEmpty)
            }
            .stepContent()

            Spacer(minLength: 0)
        }
        // The button rides on top of the keyboard.
        .safeAreaInset(edge: .bottom) {
            PillButton(isWorking ? workingTitle : buttonTitle, style: .black, size: .large, action: createBackup)
                .disabled(!matches || isWorking)
                .opacity(matches && !isWorking ? 1 : 0.5)
                .animation(.easeOut(duration: StepTiming.buttonEnableFade), value: matches && !isWorking)
                .stepContent()
                .padding(.bottom, StepLayout.keyboardGap(isShort: isShort))
        }
    }

    private func createBackup() {
        guard matches, !isWorking else { return }
        isFocused = false
        isWorking = true
        Task {
            let isMade = await onCreate()
            isWorking = false
            // Not made: the same screen, ready to try again.
            if isMade { isBackedUp = true } else { isFocused = true }
        }
    }

    // MARK: Confirmation

    private var confirmationScreen: some View {
        VStack(alignment: .leading, spacing: 0) {
            VStack(alignment: .leading, spacing: 0) {
                StepHeading(
                    title: doneTitle,
                    message: doneMessage
                )

                // Centred in the room between the heading and the button.
                Spacer(minLength: 0)
                SuccessCheckmark()
                    .frame(maxWidth: .infinity)
                    .padding(.bottom, checkmarkLift)
                    .accessibilityHidden(true)
                Spacer(minLength: 0)
            }
            .stepContent()

            PillButton("Continue", style: .black, size: .large, action: onContinue)
                .stepContent()
                .padding(.bottom, StepLayout.bottomInset(isShort: isShort))
        }
    }
}
