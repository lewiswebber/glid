//
//  WalletManagerKeptWalletsPage.swift
//  Glid
//

import SwiftUI

/// The wallets on this phone, a page of the wallet manager (from Settings): the wallets that are in Glid, with no way to remove them
/// here (they have their own page), then those whose keys the phone still holds but that Glid has no record of, which is what a reinstall
/// leaves (the Keychain outlives the app). Those are the ones "Wallets from before" offers, each to be removed here, by its bin, asking first in a
/// sheet, then Face ID, Touch ID or the PIN. A tap on any other part of a row shows the wallet's details in a sheet.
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
    /// The wallet whose details a tap on its row shows.
    @State private var viewing: WalletInfo?
    @Environment(\.themeVariant) private var variant

    var body: some View {
        WalletManagerInfoPage(
            title: "Wallets on this phone",
            paragraph: "Wallets whose keys are kept on this phone. Removing one deletes its keys from this phone, and you can't undo it, so you need its iCloud backup or recovery phrase to use it again.",
            bottomInset: bottomInset,
            topInset: topInset,
            blocksSwipeDown: $blocksSwipeDown,
            onBack: onBack
        ) {
            if let found {
                VStack(alignment: .leading, spacing: UISettings.spacingXL) {
                    // The wallets that are in Glid, which can't be removed from here, then the ones left from before. A group with none is left out.
                    if !wallets.isEmpty {
                        WalletManagerSection(title: "Active wallets") {
                            WalletManagerCardList(items: wallets) { activeRow($0) }
                        }
                    }
                    if !found.isEmpty {
                        WalletManagerSection(title: "Other wallets on this phone") {
                            WalletManagerCardList(items: found) { row($0) }
                        }
                    }
                    if wallets.isEmpty && found.isEmpty {
                        WalletManagerNote(text: "No wallets found")
                    }
                }
            }
        }
        .task { found = WalletStore.shared.foundWallets() }
        .sheet(item: $removing) { wallet in
            RemovalSheet(
                variant: variant,
                title: "Remove \(wallet.name) from this phone",
                message: "This deletes this wallet's keys from this phone, and you can't undo it. Its money stays where it is, but to reach it again you need its iCloud backup or its recovery phrase, so make sure you have one.",
                buttonTitle: "Remove from this phone",
                onRemove: { remove(wallet) }
            )
        }
        .walletInfoSheet($viewing, variant: variant)
        .onChange(of: PrivacyCover.shared.sheetCloseCount) {
            removing = nil
            viewing = nil
        }
    }

    /// A wallet that is active in Glid: its name and look, and its address, with no bin. A tap shows its details.
    private func activeRow(_ wallet: Wallet) -> some View {
        WalletManagerRow(
            verbatim: wallet.name,
            wallet.address.abbreviated(prefix: 4, suffix: 4),
            accessory: .none,
            action: { viewing = info(of: wallet) }
        ) {
            WalletThumbnail(name: wallet.name, theme: wallet.theme, variant: wallet.variant)
                .frame(width: WalletManagerLayout.circleSize, height: WalletManagerLayout.circleSize)
                .accessibilityHidden(true)
        }
    }

    /// A wallet left from before. The bin removes it; a tap on the rest of the row shows its details.
    private func row(_ wallet: FoundWallet) -> some View {
        let look = wallet.appearance.resolved
        return WalletManagerRow(verbatim: wallet.name, wallet.detail, accessory: .remove, action: { removing = wallet }) {
            WalletThumbnail(name: wallet.name, theme: look.theme, variant: look.variant)
                .frame(width: WalletManagerLayout.circleSize, height: WalletManagerLayout.circleSize)
                .accessibilityHidden(true)
        }
        .onRowTap { viewing = info(of: wallet) }
    }

    /// What the sheet about a wallet in Glid says: that it is here, and a list of when it was added, its address, and when the iCloud backup
    /// last had it.
    private func info(of wallet: Wallet) -> WalletInfo {
        var fields: [WalletInfo.Field] = []
        if let createdAt = wallet.createdAt {
            fields.append(WalletInfo.Field(label: String(localized: "Added"), value: createdAt.formatted(date: .abbreviated, time: .omitted)))
        }
        fields.append(
            WalletInfo.Field(label: String(localized: "Address"), value: wallet.address.abbreviated(prefix: 4, suffix: 4), copyText: wallet.address)
        )
        fields.append(
            WalletInfo.Field(
                label: String(localized: "iCloud backup"),
                value: wallet.backupDate?.backupStamp ?? String(localized: "Not backed up")
            )
        )
        return WalletInfo(
            id: wallet.id,
            name: wallet.name,
            appearance: WalletAppearance(of: wallet),
            message: String(localized: "This wallet is active in Glid."),
            fields: fields
        )
    }

    /// What the sheet about a wallet left from before says: its keys are here, but it isn't active in Glid; then a list of its status, when it was
    /// added (if what was kept with its keys says) and its address, with a button to copy it.
    private func info(of wallet: FoundWallet) -> WalletInfo {
        var fields = [WalletInfo.Field(label: String(localized: "Status"), value: String(localized: "Not active"))]
        if let createdAt = wallet.createdAt {
            fields.append(WalletInfo.Field(label: String(localized: "Added"), value: createdAt.formatted(date: .abbreviated, time: .omitted)))
        }
        fields.append(WalletInfo.Field(label: String(localized: "Address"), value: wallet.detail, copyText: wallet.address))
        return WalletInfo(
            id: wallet.id,
            name: wallet.name,
            appearance: wallet.appearance,
            message: String(localized: "Its keys are still on this phone, but the wallet isn't active in Glid."),
            fields: fields
        )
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
