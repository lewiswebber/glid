//
//  RemoveWalletSheet.swift
//  Glid
//

import SwiftUI

/// What opens when Remove wallet is tapped: what removing means and how to get the wallet back, the two ways to back it up first (which
/// take the person to those pages of the wallet manager), and the button that removes it. The button asks once more, in an alert, and
/// only then does `onRemove` (which asks for Face ID, Touch ID or the PIN before anything is deleted).
struct RemoveWalletSheet: View {
    let wallet: Wallet
    let onICloudBackup: () -> Void
    let onShowSecretPhrase: () -> Void
    let onRemove: () -> Void

    /// The card of rows, and the button under it, are as wide as the sheet less this at each side, as on the wallet's page
    /// (`WalletManagerLayout.cardInset`).
    private let cardInset = WalletManagerLayout.cardInset

    @State private var asksToConfirm = false
    @Environment(\.dismiss) private var dismiss
    @AppStorage(Currency.storageKey) private var currencyCode = Currency.defaultCode

    var body: some View {
        PinNoticeSheet(
            variant: wallet.variant,
            icon: .warning,
            title: "Remove wallet: \(wallet.name)",
            message: LocalizedStringKey(removalMessage),
            extra: AnyView(rows),
            widenedBy: WalletManagerLayout.inset - cardInset,
            buttonTitle: "Remove Wallet",
            onButton: { asksToConfirm = true },
            secondaryTitle: "Cancel",
            onSecondary: { dismiss() },
            canDragAway: true,
            hasTightBottom: true
        )
        .alert("Remove \u{201C}\(wallet.name)\u{201D}?", isPresented: $asksToConfirm) {
            Button("Cancel", role: .cancel) {}
            Button("Remove Wallet", role: .destructive, action: onRemove)
        } message: {
            Text(confirmation)
        }
    }

    /// The two ways to get the wallet back, in a card as they are on its page in the manager.
    private var rows: some View {
        VStack(spacing: UISettings.spacingMedium) {
            // Says whether the wallet is in the iCloud backup; one that isn't opens the backup page.
            WalletManagerRow("iCloud backup", wallet.backupSummary, accessory: wallet.backupDate == nil ? .chevron : .none) {
                if wallet.backupDate == nil { onICloudBackup() }
            }
            RowDivider()
            WalletManagerRow("Show recovery phrase", AppLock.shared.approvalRequirement, action: onShowSecretPhrase)
        }
        .managerCard(verticalPadding: UISettings.spacingXL)
    }

    /// What the sheet says: what removing means, and whether the iCloud backup keeps the wallet.
    private var removalMessage: String {
        let plain = String(localized: "This removes this wallet from this phone, and you can't undo it. To get it back, you need your iCloud backup or its recovery phrase.")
        let backup = wallet.backupDate == nil
            ? String(localized: "Back it up first.")
            : String(localized: "Your iCloud backup keeps it until you delete it there.")
        return plain + " " + backup
    }

    /// What the alert says. A wallet that holds money and has no iCloud backup says so first: the phrase may be all that is left of it.
    private var confirmation: String {
        let plain = String(localized: "This can't be undone. This wallet will be deleted from this phone.")
        guard wallet.hasSynced, wallet.balanceBTC > 0, wallet.backupDate == nil else { return plain }
        let amount = DisplayMoney(code: currencyCode).format(wallet.balanceUSD)
        let warning = String(localized: "\(wallet.name) holds \(amount) and has no iCloud backup. If you haven't saved its recovery phrase, that money can't be recovered.")
        return warning + "\n\n" + plain
    }
}
