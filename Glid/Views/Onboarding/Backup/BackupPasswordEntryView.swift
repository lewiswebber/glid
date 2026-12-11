//
//  BackupPasswordEntryView.swift
//  Glid
//

import SwiftUI

/// Asking for the password of a backup that is in iCloud already, on one screen: to open it when wallets are brought back (the restore, from Get
/// Started or Add wallet), and in the manager and the creation flow, when its password was changed on another phone (so this phone can't
/// update it until it has the new one) and when the backup is turned on here and there is one already, which is continued from this phone with
/// its password (not a new one made). `onSubmit` does the work with what was typed; wrong passwords are said under the field. `onForgot`, if
/// given, is a link under the button for a password that is forgotten.
struct BackupPasswordEntryView: View {
    let title: LocalizedStringKey
    let message: LocalizedStringKey
    let rejectedMessage: LocalizedStringKey
    var buttonTitle: LocalizedStringKey = "Continue"
    /// Does the work with the password: true when it is done (which goes on to `onDone`), false when it wasn't (the person wasn't approved, or
    /// there was nothing to open: nothing more is said). Throws what goes wrong.
    let onSubmit: (String) async throws -> Bool
    var onDone: () -> Void = {}
    var onForgot: (() -> Void)?

    @State private var password = ""
    @State private var showsPassword = false
    @State private var isFocused = true
    /// Whether the last password tried was wrong. Typing again clears it.
    @State private var isRejected = false
    /// Whether the backup is being opened, which takes a second or two: the key is slow to make, on purpose.
    @State private var isWorking = false
    @Environment(\.isShortScreen) private var isShort

    /// The gap between the heading and the field.
    private var fieldGap: CGFloat { StepLayout.fieldGap(isShort: isShort) }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            VStack(alignment: .leading, spacing: 0) {
                StepHeading(title: title, message: message)

                RevealablePasswordField(
                    title: "Backup Password",
                    text: $password,
                    isRevealed: $showsPassword,
                    isFocused: $isFocused,
                    returnKey: .go,
                    onSubmit: submit
                )
                .padding(.top, fieldGap)

                Text(rejectedMessage)
                    .appFont(.tiny)
                    .foregroundStyle(.red)
                    .padding(.top, UISettings.spacingMedium * 2)
                    .opacity(isRejected ? 1 : 0)
                    .animation(.easeOut(duration: StepTiming.buttonEnableFade), value: isRejected)
                    .accessibilityHidden(!isRejected)
            }
            .stepContent()

            Spacer(minLength: 0)
        }
        // The button rides on top of the keyboard.
        .safeAreaInset(edge: .bottom) {
            VStack(spacing: 0) {
                PillButton(isWorking ? "Opening backup..." : buttonTitle, style: .black, size: .large, action: submit)
                    .disabled(password.isEmpty || isWorking)
                    .opacity(password.isEmpty || isWorking ? 0.5 : 1)
                    .animation(.easeOut(duration: StepTiming.buttonEnableFade), value: password.isEmpty || isWorking)
                    .stepContent()
                if let onForgot {
                    TextButton("I forgot the password", action: onForgot)
                        .stepContent()
                }
            }
            .padding(.bottom, StepLayout.keyboardGap(isShort: isShort))
        }
        .onChange(of: password) { isRejected = false }
    }

    private func submit() {
        guard !password.isEmpty, !isWorking else { return }
        isWorking = true
        Task {
            defer { isWorking = false }
            do {
                if try await onSubmit(password) { onDone() }
            } catch BackupCrypto.Failure.wrongPasswordOrDamaged, BackupStoreError.otherPassword {
                // The wrong password and a damaged backup can't be told apart.
                isRejected = true
            } catch BackupCrypto.Failure.unsupported {
                ToastCenter.shared.show("This backup was made by a newer version of Glid. Update Glid to open it.", kind: .warning)
            } catch let failure as BackupStoreError {
                ToastCenter.shared.show(failure.message, kind: failure.toastKind)
            } catch {
                ToastCenter.shared.show("This backup is damaged and can't be opened.", kind: .error)
            }
        }
    }
}
