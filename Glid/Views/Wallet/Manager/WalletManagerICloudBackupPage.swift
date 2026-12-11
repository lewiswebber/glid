//
//  WalletManagerICloudBackupPage.swift
//  Glid
//

import SwiftUI

/// The iCloud backup page of the wallet manager: one backup for all the wallets, laid out the same off and on (a cloud in a circle, a line, the
/// buttons at the bottom). Off, it says what it is and turns it on (the password pages, or the password of the backup in iCloud already, which
/// a card says is there and can delete). On, it says when the last backup was, with two rows that open a page each: Change password, and
/// Wallets in iCloud (what is saved, and the wallets removed from this phone that can be deleted from it); at the bottom it backs up now, with
/// a red link under it to turn the backup off and delete it. The backup keeps itself up to date: this page is only to look at it. The older
/// backups, one for each wallet, are reached from here too. When it opens it looks at the backup (`ICloudBackupManager.checkBackup`): one
/// that has another password now takes the person to type it (`onNewPasswordNeeded`).
struct WalletManagerICloudBackupPage: View {
    /// The screen's bottom safe area and how far the sheet reaches past it.
    let bottomInset: CGFloat
    /// The space above the header.
    let topInset: CGFloat
    /// Set while the page is scrolled away from its top, so a swipe down scrolls it instead of closing the sheet.
    @Binding var blocksSwipeDown: Bool
    let onTurnOn: () -> Void
    let onChangePassword: () -> Void
    let onShowWallets: () -> Void
    let onOlderBackups: () -> Void
    /// The backup got another password on another phone: the page for typing it is opened in place of this one.
    let onNewPasswordNeeded: () -> Void
    let onBack: () -> Void

    private let manager = ICloudBackupManager.shared
    @State private var isBackingUp = false
    /// Whether the sheet that asks before the backup is turned off and deleted is up.
    @State private var isTurningOff = false
    /// Whether there are older backups, one for each wallet, to look at; and when a backup is in iCloud that this phone doesn't keep up.
    @State private var hasOlderBackups = false
    @State private var backupDateInICloud: Date?
    @Environment(\.themeVariant) private var variant

    var body: some View {
        Group {
            if manager.isOn { onPage } else { offPage }
        }
        .task(id: manager.isOn) { await load() }
        .sheet(isPresented: $isTurningOff) {
            RemovalSheet(
                variant: variant,
                title: "Turn off iCloud backup",
                message: "This deletes your backup from iCloud, including every wallet and contact in it, and you can't undo it. The wallets and contacts on this phone stay. First, check that you have each recovery phrase.",
                buttonTitle: "Turn off and delete",
                onRemove: turnOff
            )
        }
        .onChange(of: PrivacyCover.shared.sheetCloseCount) { isTurningOff = false }
    }

    // MARK: Off

    /// The page when the backup is off, laid out like the one when it is on: a cloud in a circle, a short line, and at the bottom the button
    /// that turns it on (inside a card in the page, under the older backups, when a backup is in iCloud already).
    private var offPage: some View {
        page {
            VStack(spacing: UISettings.spacingMedium) {
                Text(manager.statusText)
                    .appFont(.small)
                    .multilineTextAlignment(.center)
                Text("Save a copy of your wallets in your iCloud, protected by a password only you know.")
                    .appFont(.small, weight: .light)
                    .foregroundStyle(.primary.opacity(0.5))
                    .multilineTextAlignment(.center)
            }

            olderBackupsRow

            // A backup this phone doesn't keep up: made before, or on another phone. Turning on with its password goes on with it; the
            // red link under the button is the way to start again when that password is forgotten. Both are part of the card that says so,
            // which takes the button's place at the bottom.
            if let date = backupDateInICloud {
                VStack(spacing: UISettings.spacingXL) {
                    Text("There's already a backup in your iCloud, from \(date.backupStamp).")
                        .appFont(.small)
                        .foregroundStyle(.primary.opacity(0.5))
                        .multilineTextAlignment(.center)
                        .fixedSize(horizontal: false, vertical: true)
                        .frame(maxWidth: .infinity)
                    VStack(spacing: 0) {
                        PillButton("Turn on iCloud backup", style: .black, size: .large, action: onTurnOn)
                        WalletManagerRedLink("Delete the backup in iCloud") { isTurningOff = true }
                    }
                }
                .managerCard(widerThanText: true)
                .revealsWhenAppearing()
            }
        } bottom: {
            if backupDateInICloud == nil {
                PillButton("Turn on iCloud backup", style: .black, size: .large, action: onTurnOn)
            }
        }
    }

    // MARK: On

    /// The page when the backup is on, as designed: a cloud in a circle, when the last backup was, a line on what it does, the two rows in a
    /// card, and at the bottom Back up now with the red link to turn it off under it.
    private var onPage: some View {
        page {
            VStack(spacing: UISettings.spacingMedium) {
                Text(manager.statusText)
                    .appFont(.small)
                    .multilineTextAlignment(.center)
                Text("Your wallets and contacts are saved in your iCloud, and the backup updates automatically.")
                    .appFont(.small, weight: .light)
                    .foregroundStyle(.primary.opacity(0.5))
                    .multilineTextAlignment(.center)
                // Only what the person has to do something about (iCloud unavailable or full), in its own words.
                if let attention = manager.needsAttention {
                    WalletManagerNote(text: LocalizedStringKey(attention.message))
                }
            }

            VStack(spacing: UISettings.spacingMedium) {
                WalletManagerRow("Change password", "Choose a new password", action: onChangePassword) {
                    WalletManagerSymbol(systemName: "lock")
                }
                RowDivider()
                WalletManagerRow("Wallets in iCloud", "Manage saved backups", action: onShowWallets) {
                    WalletManagerSymbol(systemName: "list.bullet")
                }
            }
            .managerCard(widerThanText: true)

            olderBackupsRow
        } bottom: {
            PillButton(isBackingUp ? "Backing up..." : "Back up now", style: .black, size: .large, action: backUpNow)
                .disabled(isBackingUp)
                .opacity(isBackingUp ? 0.5 : 1)
            WalletManagerRedLink("Turn off iCloud") { isTurningOff = true }
        }
    }

    // MARK: The layout

    /// What both states share: the header, the cloud in a circle above `content` in a scroll view, and `bottom` fixed under it.
    private func page<Content: View, Bottom: View>(
        @ViewBuilder content: () -> Content,
        @ViewBuilder bottom: () -> Bottom
    ) -> some View {
        VStack(spacing: 0) {
            WalletManagerPageHeader(title: "iCloud backup", onBack: onBack)
                .padding(.bottom, WalletManagerLayout.headerGap)
                .stepContent()

            ScrollView {
                VStack(spacing: UISettings.spacingXL) {
                    Image(systemName: "icloud")
                        .font(.system(size: UISettings.sizeSmall))
                        .frame(width: UISettings.sizeXL, height: UISettings.sizeXL)
                        .background { FlatBackground(shape: Circle()) }
                        .accessibilityHidden(true)

                    content()
                }
                .padding(.horizontal, WalletManagerLayout.inset)
                .padding(.top, UISettings.spacingXL - WalletManagerLayout.headerGap)
            }
            .scrollIndicators(.hidden)
            .scrollBounceBehavior(.basedOnSize)
            .contentMargins(.bottom, WalletManagerLayout.headerGap, for: .scrollContent)
            .fadesAtScrollEdges()
            .blocksSwipeDownWhenScrolled($blocksSwipeDown)
            .stepContent()

            VStack(spacing: 0) {
                bottom()
            }
            .padding(.horizontal, WalletManagerLayout.cardInset)
            .stepContent()
        }
        .padding(.top, topInset)
        // As far from the bottom as the wallet list's Add new wallet button.
        .padding(.bottom, bottomInset + UISettings.spacingXL)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .onDisappear { blocksSwipeDown = false }
    }

    // MARK: Older backups

    @ViewBuilder
    private var olderBackupsRow: some View {
        if hasOlderBackups {
            WalletManagerRow("Older backups", "Made before, one for each wallet", action: onOlderBackups) {
                WalletManagerSymbol(systemName: "clock.arrow.circlepath")
            }
            .wrapsText()
            .managerCard(widerThanText: true)
            .revealsWhenAppearing()
        }
    }

    // MARK: Doing things

    private func load() async {
        hasOlderBackups = ((try? await ICloudBackups.store.backups()) ?? []).isEmpty == false
        backupDateInICloud = manager.isOn ? nil : await manager.backupDateInICloud()
        if manager.isOn {
            await manager.checkBackup()
            if manager.needsNewPassword { onNewPasswordNeeded() }
        }
    }

    private func backUpNow() {
        guard !isBackingUp else { return }
        isBackingUp = true
        Task {
            defer { isBackingUp = false }
            do {
                try await manager.backUpNow()
                ToastCenter.shared.show(ICloudBackupManager.upToDateMessage, kind: .success)
            } catch {
                let failure = BackupStoreError(error)
                ToastCenter.shared.show(failure.message, kind: failure.toastKind)
            }
        }
    }

    /// Turns the backup off and deletes it, once the person has been approved.
    private func turnOff() {
        Task {
            if let problem = await ICloudBackups.problem(checkingAccount: false) {
                ToastCenter.shared.show(problem.message, kind: problem.toastKind)
                return
            }
            guard await AppLock.shared.authorize(reason: "Turn off iCloud backup") else { return }
            do {
                try await manager.turnOff()
            } catch {
                let failure = BackupStoreError(error)
                ToastCenter.shared.show(failure.message, kind: failure.toastKind)
                return
            }
            isTurningOff = false
            backupDateInICloud = nil
            ToastCenter.shared.show("iCloud backup turned off", kind: .success)
        }
    }
}
