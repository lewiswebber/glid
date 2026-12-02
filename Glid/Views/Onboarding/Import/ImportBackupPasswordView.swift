//
//  ImportBackupPasswordView.swift
//  Glid
//

import SwiftUI

/// Asking for the password of the iCloud backup that was picked, to restore the wallet from it: the backup is opened with it, which
/// takes a moment, and `onRestore` is given what was in it. A sample of the mock holds nothing, so it is given nil.
struct ImportBackupPasswordView: View {
    let backup: ICloudBackup
    let onRestore: (RecoverySecret?) -> Void

    @State private var password = ""
    @State private var showsPassword = false
    @State private var isFocused = true
    /// Whether the last password tried was wrong. Typing again clears it.
    @State private var isRejected = false
    /// Whether the backup is being opened, which takes a second or two: the key is slow to make, on purpose.
    @State private var isWorking = false
    @Environment(\.isShortScreen) private var isShort

    /// The gap between the heading and the field.
    private var fieldGap: CGFloat { StepLayout.headingGap(isShort: isShort) * 2 }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            VStack(alignment: .leading, spacing: 0) {
                StepHeading(
                    title: "Enter backup password",
                    message: "Backup name: \(backup.name)\nBacked up on: \(backup.dateText)"
                )

                PasswordTextField(
                    title: "Backup Password",
                    text: $password,
                    isRevealed: showsPassword,
                    isFocused: $isFocused,
                    returnKey: .go,
                    onSubmit: restore
                )
                .padding(.trailing, PasswordVisibilityButton.width)
                .overlay(alignment: .trailing) { PasswordVisibilityButton(isShown: $showsPassword) }
                .padding(.top, fieldGap)

                Text("That isn't the password of this backup.")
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
            PillButton(isWorking ? "Opening backup..." : "Restore wallet", style: .black, size: .large, action: restore)
                .disabled(password.isEmpty || isWorking)
                .opacity(password.isEmpty || isWorking ? 0.5 : 1)
                .animation(.easeOut(duration: StepTiming.buttonEnableFade), value: password.isEmpty || isWorking)
                .stepContent()
                .padding(.bottom, UISettings.spacingMedium)
        }
        .onChange(of: password) { isRejected = false }
    }

    private func restore() {
        guard !password.isEmpty, !isWorking else { return }
        // A sample has nothing in it to open.
        guard backup.payload != nil else {
            if backup.opens(with: password) { onRestore(nil) } else { isRejected = true }
            return
        }
        isWorking = true
        Task {
            defer { isWorking = false }
            do {
                onRestore(try await BackupService.open(backup, password: password))
            } catch BackupCrypto.Failure.wrongPasswordOrDamaged {
                // The wrong password and a damaged backup can't be told apart.
                isRejected = true
            } catch BackupCrypto.Failure.unsupported {
                ToastCenter.shared.show("This backup was made by a newer version of Glid. Update Glid to open it.", kind: .warning)
            } catch {
                ToastCenter.shared.show("This backup is damaged and can't be opened.", kind: .error)
            }
        }
    }
}
