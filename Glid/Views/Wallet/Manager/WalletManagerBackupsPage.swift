//
//  WalletManagerBackupsPage.swift
//  Glid
//

import SwiftUI

/// The iCloud backups page of the wallet manager (from Security settings): what the backups are, and every one there is in the person's
/// iCloud, each with its wallet's name and look, to be removed. A backup of a wallet that is on this phone says so. Removing one asks
/// first, in a sheet, then Face ID, Touch ID or the PIN. The wallet keeps its keys: it only goes back to "Not backed up".
struct WalletManagerBackupsPage: View {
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
        case backups([ICloudBackup])
        case failed(BackupStoreError)
    }

    @State private var content = Content.loading
    @State private var removing: ICloudBackup?
    @Environment(\.themeVariant) private var variant
    @AppStorage(Currency.storageKey) private var currencyCode = Currency.defaultCode

    var body: some View {
        WalletManagerInfoPage(
            title: "iCloud backups",
            paragraph: "Encrypted copies of your wallets, kept in your iCloud. Removing one deletes it for good. Your wallet and its money aren't touched.",
            bottomInset: bottomInset,
            topInset: topInset,
            blocksSwipeDown: $blocksSwipeDown,
            onBack: onBack
        ) {
            switch content {
            case .loading:
                WalletManagerNote(text: "Looking in your iCloud...")
            case .backups(let backups):
                if backups.isEmpty {
                    WalletManagerNote(text: "No iCloud backups found")
                } else {
                    list(backups)
                }
            case .failed(let problem):
                failure(problem)
            }
        }
        .task { await load() }
        .sheet(item: $removing) { backup in
            RemovalSheet(
                variant: variant,
                title: "Remove \(backup.name) from iCloud",
                message: LocalizedStringKey(message(for: backup)),
                buttonTitle: "Remove from iCloud",
                onRemove: { remove(backup) }
            )
        }
        .onChange(of: PrivacyCover.shared.sheetCloseCount) { removing = nil }
    }

    // MARK: The list

    private func list(_ backups: [ICloudBackup]) -> some View {
        VStack(spacing: UISettings.spacingMedium) {
            ForEach(backups) { backup in
                row(backup)
                RowDivider()
            }
        }
    }

    private func row(_ backup: ICloudBackup) -> some View {
        let look = (backup.appearance ?? .newWallet).resolved
        return WalletManagerRow(verbatim: backup.name, detail(of: backup), accessory: .remove, action: { removing = backup }) {
            ThemeThumbnail(theme: look.theme, variant: look.variant)
                .frame(width: WalletManagerLayout.circleSize, height: WalletManagerLayout.circleSize)
                .accessibilityHidden(true)
        }
    }

    /// Under the name: when it was made, and that its wallet is on this phone, if it is.
    private func detail(of backup: ICloudBackup) -> String {
        let date = backup.date.formatted(date: .abbreviated, time: .omitted)
        return localWallet(of: backup) == nil ? date : String(localized: "On this iPhone, \(date)")
    }

    private func failure(_ problem: BackupStoreError) -> some View {
        VStack(spacing: UISettings.spacingMedium) {
            WalletManagerNote(text: LocalizedStringKey(problem.message))
            TextButton("Try again") { Task { await load() } }
        }
        .frame(maxWidth: .infinity)
    }

    // MARK: Removing

    /// The wallet on this phone that the backup is the backup of, if there is one.
    private func localWallet(of backup: ICloudBackup) -> Wallet? {
        wallets.first { $0.backupRecordID == backup.id }
    }

    private func message(for backup: ICloudBackup) -> String {
        var text = String(localized: "This removes this backup from your iCloud for good, so you can no longer restore the wallet from it. Make sure you still have its recovery phrase, or that the wallet is empty. The money in the wallet isn't touched.")
        if let wallet = localWallet(of: backup), wallet.hasSynced, wallet.balanceBTC > 0 {
            let amount = DisplayMoney(code: currencyCode).format(wallet.balanceUSD)
            text += " " + String(localized: "\(wallet.name) holds \(amount) on this phone.")
        }
        return text
    }

    private func load() async {
        content = .loading
        do {
            content = .backups(try await ICloudBackups.store.backups())
        } catch {
            content = .failed(BackupStoreError(error))
        }
    }

    /// Removes the backup once the person has been approved. What can't be done is said on a toast, with the backup still there.
    private func remove(_ backup: ICloudBackup) {
        Task {
            if let problem = await ICloudBackups.problem(checkingAccount: false) {
                ToastCenter.shared.show(problem.message, kind: problem.toastKind)
                return
            }
            guard await AppLock.shared.authorize(reason: "Remove \(backup.name) from iCloud") else { return }
            do {
                try await ICloudBackups.store.delete(id: backup.id)
            } catch {
                let failure = BackupStoreError(error)
                ToastCenter.shared.show(failure.message, kind: failure.toastKind)
                return
            }
            if let wallet = localWallet(of: backup) { WalletStore.shared.forgetBackup(of: wallet) }
            removing = nil
            withAnimation(.smooth) {
                if case .backups(let backups) = content { content = .backups(backups.filter { $0.id != backup.id }) }
            }
            ToastCenter.shared.show("Backup removed: \(backup.name)", kind: .success)
        }
    }
}
