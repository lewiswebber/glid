//
//  WalletManagerBackupsPage.swift
//  Glid
//

import SwiftUI

/// The older iCloud backups page of the wallet manager (from the iCloud backup page): the backups made before there was one for all the
/// wallets, one for each wallet, each with its wallet's name and look, to be removed. They still open when a wallet is brought back from
/// iCloud. Removing one asks first, in a sheet, then Face ID, Touch ID or the PIN. The wallets keep their keys.
struct WalletManagerBackupsPage: View {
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
    /// Whether the sheet that asks before every older backup is deleted is up.
    @State private var isDeletingAll = false
    @Environment(\.themeVariant) private var variant

    var body: some View {
        WalletManagerInfoPage(
            title: "Older backups",
            paragraph: "Made before, one for each wallet. They still work. Deleting one can't be undone, and your wallet and its money aren't touched.",
            bottomInset: bottomInset,
            topInset: topInset,
            blocksSwipeDown: $blocksSwipeDown,
            onBack: onBack
        ) {
            switch content {
            case .loading:
                // Nothing while it looks: it is quick, and a word would flash.
                EmptyView()
            case .backups(let backups):
                if backups.isEmpty {
                    WalletManagerNote(text: "No older backups found")
                        .revealsWhenAppearing()
                } else {
                    list(backups)
                        .revealsWhenAppearing()
                }
            case .failed(let problem):
                failure(problem)
                    .revealsWhenAppearing()
            }
        }
        .task { await load() }
        .sheet(item: $removing) { backup in
            RemovalSheet(
                variant: variant,
                title: "Delete \(backup.name) from iCloud",
                message: "This deletes the backup from your iCloud, and you can't undo it. You won't be able to restore the wallet from it. First, check that you have its recovery phrase, or that the wallet is empty. The money in the wallet doesn't move.",
                buttonTitle: "Delete backup",
                onRemove: { remove(backup) }
            )
        }
        .sheet(isPresented: $isDeletingAll) {
            RemovalSheet(
                variant: variant,
                title: "Delete all older backups",
                message: "This deletes every older backup from your iCloud, and you can't undo it. You won't be able to restore those wallets from them. First, check that you have each recovery phrase, or that the wallets are empty. The money in the wallets doesn't move.",
                buttonTitle: "Delete all backups",
                onRemove: removeAll
            )
        }
        .onChange(of: PrivacyCover.shared.sheetCloseCount) {
            removing = nil
            isDeletingAll = false
        }
    }

    // MARK: The list

    /// The backups in a rounded card, with a red link under it that deletes them all.
    private func list(_ backups: [ICloudBackup]) -> some View {
        VStack(spacing: UISettings.spacingMedium) {
            WalletManagerCardList(items: backups) { row($0) }
            WalletManagerRedLink("Delete all older backups") { isDeletingAll = true }
        }
    }

    private func row(_ backup: ICloudBackup) -> some View {
        let look = (backup.appearance ?? .newWallet).resolved
        return WalletManagerRow(verbatim: backup.name, detail(of: backup), accessory: .remove, action: { removing = backup }) {
            WalletThumbnail(name: backup.name, theme: look.theme, variant: look.variant)
                .frame(width: WalletManagerLayout.circleSize, height: WalletManagerLayout.circleSize)
                .accessibilityHidden(true)
        }
    }

    /// Under the name: when it was made.
    private func detail(of backup: ICloudBackup) -> String {
        backup.date.formatted(date: .abbreviated, time: .omitted)
    }

    private func failure(_ problem: BackupStoreError) -> some View {
        VStack(spacing: UISettings.spacingMedium) {
            WalletManagerNote(text: LocalizedStringKey(problem.message))
            TextButton("Try again") { Task { await load() } }
        }
        .frame(maxWidth: .infinity)
    }

    // MARK: Removing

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
            guard await AppLock.shared.authorize(reason: "Delete \(backup.name) from iCloud") else { return }
            do {
                try await ICloudBackups.store.delete(id: backup.id)
            } catch {
                let failure = BackupStoreError(error)
                ToastCenter.shared.show(failure.message, kind: failure.toastKind)
                return
            }
            removing = nil
            withAnimation(.smooth) {
                if case .backups(let backups) = content { content = .backups(backups.filter { $0.id != backup.id }) }
            }
            ToastCenter.shared.show("Backup deleted: \(backup.name)", kind: .success)
        }
    }

    /// Deletes every older backup once the person has been approved. If one fails, the ones before it are gone, the list shows what is
    /// left, and the failure is said on a toast.
    private func removeAll() {
        guard case .backups(let backups) = content, !backups.isEmpty else { return }
        Task {
            if let problem = await ICloudBackups.problem(checkingAccount: false) {
                ToastCenter.shared.show(problem.message, kind: problem.toastKind)
                return
            }
            guard await AppLock.shared.authorize(reason: "Delete all older backups from iCloud") else { return }
            var deleted = Set<String>()
            var failure: BackupStoreError?
            for backup in backups {
                do {
                    try await ICloudBackups.store.delete(id: backup.id)
                    deleted.insert(backup.id)
                } catch {
                    failure = BackupStoreError(error)
                    break
                }
            }
            isDeletingAll = false
            withAnimation(.smooth) {
                content = .backups(backups.filter { !deleted.contains($0.id) })
            }
            if let failure {
                ToastCenter.shared.show(failure.message, kind: failure.toastKind)
            } else {
                ToastCenter.shared.show("Older backups deleted", kind: .success)
            }
        }
    }
}
