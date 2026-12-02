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
    /// (`WalletManagerDetailPage.cardInset`).
    private let cardInset = UISettings.spacingSmall

    @State private var asksToConfirm = false
    @Environment(\.dismiss) private var dismiss
    @AppStorage(Currency.storageKey) private var currencyCode = Currency.defaultCode

    var body: some View {
        PinNoticeSheet(
            variant: wallet.variant,
            icon: .warning,
            title: "Remove wallet: \(wallet.name)",
            message: "This removes this wallet from this phone, and it can't be undone. To get it back later, you need its iCloud backup or its recovery phrase, so back it up first. An iCloud backup you already have stays in iCloud.",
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

    /// The two ways to back the wallet up, in a card as they are on its page in the manager.
    private var rows: some View {
        VStack(spacing: UISettings.spacingMedium) {
            WalletManagerRow("Backup with iCloud", wallet.backupSummary, action: onICloudBackup)
            RowDivider()
            WalletManagerRow("Show Secret Phrase", "Password or biometric required", action: onShowSecretPhrase)
        }
        .padding(.horizontal, UISettings.spacingLarge)
        .padding(.vertical, UISettings.spacingXL)
        .background { FlatBackground(shape: RoundedRectangle(cornerRadius: UISettings.cornerRadiusM)) }
    }

    /// What the alert says. A wallet that holds money and has no iCloud backup says so first: the phrase may be all that is left of it.
    private var confirmation: String {
        let plain = String(localized: "This can't be undone. This wallet will be deleted from this phone.")
        guard wallet.hasSynced, wallet.balanceBTC > 0, wallet.backupDate == nil else { return plain }
        let amount = DisplayMoney(code: currencyCode).format(wallet.balanceUSD)
        let warning = String(localized: "\(wallet.name) holds \(amount) and has no iCloud backup. If you haven't saved its recovery phrase, that money will be lost for good.")
        return warning + "\n\n" + plain
    }
}
