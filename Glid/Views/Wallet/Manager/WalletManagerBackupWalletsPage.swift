//
//  WalletManagerBackupWalletsPage.swift
//  Glid
//

import SwiftUI

/// The wallets saved in the iCloud backup (from the iCloud backup page): each with its name and look, and whether it is on this phone,
/// only in the backup (it was made on another phone), or was removed from this phone. A wallet removed from the phone stays in the backup
/// until the person deletes it here, which only the bin of its row does, after a sheet that asks first and Face ID, Touch ID or the PIN.
/// A tap anywhere else on a row shows the wallet's details in a sheet: where it is, and what that means.
struct WalletManagerBackupWalletsPage: View {
    let wallets: [Wallet]
    /// The screen's bottom safe area and how far the sheet reaches past it.
    let bottomInset: CGFloat
    /// The space above the header.
    let topInset: CGFloat
    /// Set while the list is scrolled away from its top, so a swipe down scrolls it instead of closing the sheet.
    @Binding var blocksSwipeDown: Bool
    let onBack: () -> Void

    private enum Content {
        case loading
        case loaded(BackupContents?)
        case failed(BackupStoreError)
    }

    private let manager = ICloudBackupManager.shared
    @State private var content = Content.loading
    /// The wallet being deleted from the backup, which a sheet asks about first, and the wallet whose details a tap on its row shows.
    @State private var deleting: BackupContents.Entry?
    @State private var viewing: WalletInfo?
    @Environment(\.themeVariant) private var variant

    var body: some View {
        WalletManagerInfoPage(
            title: "Wallets in iCloud",
            paragraph: "These are the wallets saved in your iCloud backup. A wallet you remove from this phone stays here until you delete it, so you can always get it back.",
            bottomInset: bottomInset,
            topInset: topInset,
            blocksSwipeDown: $blocksSwipeDown,
            onBack: onBack
        ) {
            switch content {
            case .loading:
                // Nothing while it opens: it is quick, and a word would flash.
                EmptyView()
            case .failed(let problem):
                VStack(spacing: UISettings.spacingMedium) {
                    WalletManagerNote(text: LocalizedStringKey(problem.message))
                    TextButton("Try again") { Task { await load() } }
                }
                .frame(maxWidth: .infinity)
                .revealsWhenAppearing()
            case .loaded(let contents):
                if let contents, !contents.wallets.isEmpty {
                    list(contents)
                        .revealsWhenAppearing()
                } else {
                    WalletManagerNote(text: "There are no wallets in iCloud yet.")
                        .revealsWhenAppearing()
                }
            }
        }
        .task { await load() }
        .sheet(item: $deleting) { entry in
            RemovalSheet(
                variant: variant,
                title: "Delete \(entry.name) from iCloud",
                message: "You won't be able to get this wallet back from your backup. First, check that you have its recovery phrase, or that it's empty. Its money doesn't move.",
                buttonTitle: "Delete from backup",
                onRemove: { delete(entry) }
            )
        }
        .walletInfoSheet($viewing, variant: variant)
        .onChange(of: PrivacyCover.shared.sheetCloseCount) {
            deleting = nil
            viewing = nil
        }
    }

    // MARK: The list

    /// The wallets in two groups: the active ones (on this phone and in Glid), then the other ones in iCloud (saved from another phone, or
    /// removed from this one). A group with none is left out.
    private func list(_ contents: BackupContents) -> some View {
        let active = contents.wallets.filter { isActive($0) }
        let others = contents.wallets.filter { !isActive($0) }
        return VStack(alignment: .leading, spacing: UISettings.spacingXL) {
            if !active.isEmpty {
                WalletManagerSection(title: "Active wallets") {
                    WalletManagerCardList(items: active) { row($0) }
                }
            }
            if !others.isEmpty {
                WalletManagerSection(title: "Other wallets in iCloud") {
                    WalletManagerCardList(items: others) { row($0) }
                }
            }
        }
    }

    /// Whether the wallet is active in Glid on this phone: it is here, and wasn't removed.
    private func isActive(_ entry: BackupContents.Entry) -> Bool {
        !entry.isRemoved && wallets.contains { $0.id == entry.id }
    }

    /// A wallet of the backup. The bin of a removed one deletes it; a tap on the rest of the row shows its details.
    private func row(_ entry: BackupContents.Entry) -> some View {
        let look = entry.appearance.resolved
        return WalletManagerRow(
            verbatim: entry.name,
            subtitle(of: entry),
            accessory: entry.isRemoved ? .remove : .none,
            action: { if entry.isRemoved { deleting = entry } else { viewing = info(of: entry) } }
        ) {
            WalletThumbnail(name: entry.name, theme: look.theme, variant: look.variant)
                .frame(width: WalletManagerLayout.circleSize, height: WalletManagerLayout.circleSize)
                .accessibilityHidden(true)
        }
        .onRowTap { viewing = info(of: entry) }
    }

    /// What the sheet about a wallet says: a short paragraph on where it is and what that means for it, then a list: its status, when the backup
    /// was last made and, for a removed wallet, when it was removed.
    private func info(of entry: BackupContents.Entry) -> WalletInfo {
        let message: String
        let status: String
        if entry.isRemoved {
            message = String(localized: "Removed from this phone, but still saved here. Import the wallet to bring it back.")
            status = String(localized: "Removed")
        } else if isActive(entry) {
            message = String(localized: "This wallet is active in Glid, and its backup is kept up to date.")
            status = String(localized: "Active")
        } else {
            message = String(localized: "Saved from another phone. Import the wallet to bring it here.")
            status = String(localized: "Not on this phone")
        }
        var fields = [WalletInfo.Field(label: String(localized: "Status"), value: status)]
        if let lastBackup = manager.lastBackup {
            fields.append(WalletInfo.Field(label: String(localized: "Last backup"), value: lastBackup.backupStamp))
        }
        if let removedAt = entry.removedAt {
            fields.append(WalletInfo.Field(label: String(localized: "Removed on"), value: removedAt.formatted(date: .abbreviated, time: .omitted)))
        }
        return WalletInfo(id: entry.id, name: entry.name, appearance: entry.appearance, message: message, fields: fields)
    }

    /// Under the name: whether the wallet is active, was removed from this phone, or is only in the backup.
    private func subtitle(of entry: BackupContents.Entry) -> String {
        if let removedAt = entry.removedAt {
            return String(localized: "Removed \(removedAt.formatted(date: .abbreviated, time: .omitted))")
        }
        return isActive(entry) ? String(localized: "Active") : String(localized: "Not on this phone")
    }

    // MARK: Doing things

    private func load() async {
        content = .loading
        do {
            content = .loaded(try await manager.currentContents())
        } catch {
            content = .failed(BackupStoreError(error))
        }
    }

    /// Deletes a removed wallet from the backup once the person has been approved. What can't be done is said on a toast, with it still there.
    private func delete(_ entry: BackupContents.Entry) {
        Task {
            if let problem = await ICloudBackups.problem(checkingAccount: false) {
                ToastCenter.shared.show(problem.message, kind: problem.toastKind)
                return
            }
            guard await AppLock.shared.authorize(reason: "Delete \(entry.name) from your backup") else { return }
            do {
                try await manager.deleteFromBackup([entry.id])
            } catch {
                let failure = BackupStoreError(error)
                ToastCenter.shared.show(failure.message, kind: failure.toastKind)
                return
            }
            deleting = nil
            await load()
            ToastCenter.shared.show("Deleted from your backup: \(entry.name)", kind: .success)
        }
    }
}
