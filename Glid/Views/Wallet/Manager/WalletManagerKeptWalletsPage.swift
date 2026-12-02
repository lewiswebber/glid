//
//  WalletManagerKeptWalletsPage.swift
//  Glid
//

import SwiftUI

/// The wallets on this phone, a page of the wallet manager (from Security settings): the wallets that are in Glid, with no way to remove them
/// here (they have their own page), then those whose keys the phone still holds but that Glid has no record of, which is what a reinstall
/// leaves (the Keychain outlives the app). Those are the ones "Wallets from before" offers, each to be removed here, asking first in a
/// sheet, then Face ID, Touch ID or the PIN.
struct WalletManagerKeptWalletsPage: View {
    /// The wallets that are in Glid, listed too, with no way to remove them here.
    let wallets: [Wallet]
    /// The screen's bottom safe area and how far the sheet reaches past it.
    let bottomInset: CGFloat
    /// The space above the header.
    let topInset: CGFloat
    /// Set while the list is scrolled away from its top, so a swipe down scrolls it instead of closing the sheet.
    @Binding var blocksSwipeDown: Bool
    let onBack: () -> Void

    /// Nil until they have been looked for.
    @State private var found: [FoundWallet]?
    @State private var removing: FoundWallet?
    @Environment(\.themeVariant) private var variant

    var body: some View {
        WalletManagerInfoPage(
            title: "Wallets on this Phone",
            paragraph: "Wallets whose keys are kept on this phone. Removing one deletes its keys for good, so you need its iCloud backup or recovery phrase to use it again.",
            bottomInset: bottomInset,
            topInset: topInset,
            blocksSwipeDown: $blocksSwipeDown,
            onBack: onBack
        ) {
            if let found {
                VStack(spacing: UISettings.spacingMedium) {
                    // The ones in Glid first, which can't be removed from here, then the ones left from before.
                    ForEach(wallets) { wallet in
                        activeRow(wallet)
                        RowDivider()
                    }
                    ForEach(found) { wallet in
                        row(wallet)
                        RowDivider()
                    }
                }
                if found.isEmpty {
                    WalletManagerNote(text: wallets.isEmpty ? "No wallets found" : "No other wallets found")
                }
            }
        }
        .task { found = WalletStore.shared.foundWallets() }
        .sheet(item: $removing) { wallet in
            RemovalSheet(
                variant: variant,
                title: "Remove \(wallet.name) from this phone",
                message: "This deletes this wallet's keys from this phone for good, and it can't be undone. Its money stays where it is, but to reach it again you need its iCloud backup or its recovery phrase, so make sure you have one.",
                buttonTitle: "Remove from this phone",
                onRemove: { remove(wallet) }
            )
        }
        .onChange(of: PrivacyCover.shared.sheetCloseCount) { removing = nil }
    }

    /// A wallet that is in Glid: its name and look, and where it is kept, with no bin and nothing to tap.
    private func activeRow(_ wallet: Wallet) -> some View {
        WalletManagerRow(
            verbatim: wallet.name,
            String(localized: "In Glid, \(wallet.address.abbreviated(prefix: 4, suffix: 4))"),
            accessory: .none,
            action: {}
        ) {
            ThemeThumbnail(theme: wallet.theme, variant: wallet.variant)
                .frame(width: WalletManagerLayout.circleSize, height: WalletManagerLayout.circleSize)
                .accessibilityHidden(true)
        }
        .allowsHitTesting(false)
    }

    private func row(_ wallet: FoundWallet) -> some View {
        let look = wallet.appearance.resolved
        return WalletManagerRow(verbatim: wallet.name, wallet.detail, accessory: .remove, action: { removing = wallet }) {
            ThemeThumbnail(theme: look.theme, variant: look.variant)
                .frame(width: WalletManagerLayout.circleSize, height: WalletManagerLayout.circleSize)
                .accessibilityHidden(true)
        }
    }

    /// Deletes the wallet's keys once the person has been approved. What can't be done is said on a toast, with the wallet still there.
    private func remove(_ wallet: FoundWallet) {
        Task {
            guard await AppLock.shared.authorize(reason: "Remove \(wallet.name) from this phone") else { return }
            do {
                try WalletStore.shared.removeFoundWallet(wallet)
            } catch {
                ToastCenter.shared.show("Couldn't remove the wallet.", kind: .error)
                return
            }
            removing = nil
            withAnimation(.smooth) { found = found?.filter { $0.id != wallet.id } }
            ToastCenter.shared.show("Wallet removed: \(wallet.name)", kind: .success)
        }
    }
}
