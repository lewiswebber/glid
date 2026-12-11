//
//  ImportBackupPasswordView.swift
//  Glid
//

import SwiftUI

/// Asking for the password of the iCloud backup that was picked, on `BackupPasswordEntryView`: the backup is opened with it, which takes a
/// moment. The backup that holds all the wallets gives what it held to `onOpenedWallets`; an older one (a single wallet) gives its secret to
/// `onOpenedOlder`.
struct ImportBackupPasswordView: View {
    let choice: ImportBackupsView.Choice
    let onOpenedWallets: (ICloudBackupManager.Opened) -> Void
    let onOpenedOlder: (RecoverySecret) -> Void

    /// What is said under the heading: when the backup was made, and for an older one whose wallet it is.
    private var detail: String {
        switch choice {
        case .wallets(let backup):
            String(localized: "Backed up on \(backup.date.backupStamp)")
        case .older(let backup):
            String(localized: "Wallet: \(backup.name)\nBacked up on \(backup.dateText)")
        }
    }

    var body: some View {
        BackupPasswordEntryView(
            title: "Enter backup password",
            message: LocalizedStringKey(detail),
            rejectedMessage: "That isn't the password of this backup.",
            buttonTitle: "Open backup",
            onSubmit: open
        )
    }

    /// Opens the backup with the password, which takes a moment, and gives what it held to the screen's `onOpened...`. What goes wrong is
    /// said by the entry screen: the wrong password and a damaged backup can't be told apart.
    private func open(_ password: String) async throws -> Bool {
        switch choice {
        case .wallets:
            // The backup is looked at again, as it may have changed since the list.
            guard let opened = try await ICloudBackupManager.shared.open(password: password) else {
                ToastCenter.shared.show("We couldn't find your backup. Try again.", kind: .warning)
                return false
            }
            onOpenedWallets(opened)
        case .older(let backup):
            onOpenedOlder(try await BackupService.open(backup, password: password))
        }
        return true
    }
}
