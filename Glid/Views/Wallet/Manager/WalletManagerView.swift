//
//  WalletManagerView.swift
//  Glid
//

import SwiftUI

/// The wallet manager: a sheet that rises over the wallet screen, opened by the wallets pill. It is the glass card of the
/// open transactions card, and moves like it: the wallet screen fades out behind it while the balance and actions follow it
/// up (see `WalletView.coverProgress`). It has more than one page, which slide past each other like the steps of the
/// wallet creation flow: the list of wallets, one wallet's settings, the display currency, and the flow that adds a wallet.
///
/// The sheet is positioned by `WalletView`, which also closes it with a swipe down.
struct WalletManagerView: View {
    let wallets: [Wallet]
    let isOpen: Bool
    /// The screen's bottom safe area, and how far the sheet reaches past the bottom of the screen. The buttons at the bottom
    /// sit above both.
    let bottomInset: CGFloat
    let bottomOverhang: CGFloat
    /// Set while something in the sheet needs a swipe down for itself (a wallet being dragged into a new place, a list
    /// scrolled away from its top), so it doesn't also close the sheet.
    @Binding var blocksSwipeDown: Bool
    /// Set by the screen to have the manager open on a wallet's iCloud backup (the reminder's button), which it takes and clears. Going
    /// back from there is the wallet, then the list.
    @Binding var backupRequest: Wallet.ID?
    /// Called with the new order after a wallet has been dragged to a new place.
    let onReorder: ([Wallet]) -> Void
    /// Called when the wallet is made or imported in the flow, which is the last page.
    let onFinishAddWallet: () -> Void
    /// Called with a wallet's id once it has been removed from the device, for the screen to let go of it.
    let onRemoveWallet: (Wallet.ID) -> Void
    /// Called to close the sheet, from the first screen of the flow when there is no wallet to go back to.
    let onClose: () -> Void
    /// Called when a wallet's theme is tapped: the theme switcher opens on it.
    let onChangeTheme: (Wallet) -> Void
    /// Called when Home screen is tapped.
    let onHomeScreen: () -> Void

    /// The pages of the manager.
    private enum Page: Hashable {
        case list
        case wallet(Wallet.ID)
        case currency
        /// The PIN and Face ID settings, and choosing a new PIN from them.
        case security
        case changePIN
        /// Removing iCloud backups, and wallets' keys left on this iPhone: from the security settings.
        case iCloudBackups
        case keptWallets
        /// The flow that adds a wallet, from the screen it opens on.
        case addWallet(OnboardingStep)
        /// A wallet's iCloud backup (its password, then the same typed again), and its recovery phrase (the intro, then the words):
        /// screens of the creation flow, which go back to the wallet when done.
        case iCloudBackup(Wallet.ID)
        case iCloudBackupConfirm(Wallet.ID)
        case secretPhraseIntro(Wallet.ID)
        case secretPhrase(Wallet.ID)

        /// How far in the page is, which decides whether going to it slides forward or back.
        var depth: Int {
            switch self {
            case .list: 0
            case .wallet, .currency, .security, .addWallet: 1
            case .iCloudBackup, .secretPhraseIntro, .changePIN, .iCloudBackups, .keptWallets: 2
            case .secretPhrase, .iCloudBackupConfirm: 3
            }
        }

        /// Whether the recovery phrase is on this page, and whether the iCloud backup's password is typed on it: what the manager holds
        /// only while they are.
        var showsPhrase: Bool {
            if case .secretPhrase = self { true } else { false }
        }

        var entersBackupPassword: Bool {
            switch self {
            case .iCloudBackup, .iCloudBackupConfirm: true
            default: false
            }
        }
    }

    @State private var page = Page.list
    /// How the page on show came in, which its content animates by.
    @State private var entrance = StepEntrance.none
    /// Whether the sheet with the ways to add a wallet is up.
    @State private var isAddOptionsOpen = false
    /// The wallet whose removal is being asked about, in a sheet, and where the person asked to go from it to back the wallet up first,
    /// which happens once the sheet has gone.
    @State private var removingWallet: Wallet?
    @State private var removalNext: RemovalNext?

    private enum RemovalNext {
        case iCloudBackup
        case secretPhrase
    }
    /// The recovery phrase on show, read after the person is approved, and the iCloud backup's password while it is being chosen and
    /// typed again: each is let go of once its pages have gone.
    @State private var shownPhrase: RecoveryPhrase?
    @State private var backupPassword = ""
    /// Whether the iCloud backup has been made: there is no going back to type its password again.
    @State private var backupIsDone = false
    @Environment(\.themeVariant) private var variant
    @Environment(\.isShortScreen) private var isShort
    /// How long the sheet takes to go once closed, before it goes back to the list.
    private let closeDelay = 0.6

    /// Whether the Add wallet flow is up, which the sheet can't be swiped away from.
    private var isAddingWallet: Bool {
        if case .addWallet = page { return true }
        return false
    }

    /// The space above the first line of the page, from the top of the sheet.
    private var contentTop: CGFloat { isShort ? UISettings.spacingXL + UISettings.spacingMedium : UISettings.spacingXL * 2 }

    var body: some View {
        ZStack {
            switch page {
            case .list:
                WalletManagerListPage(
                    wallets: wallets,
                    bottomInset: bottomInset + bottomOverhang,
                    topInset: contentTop,
                    blocksSwipeDown: $blocksSwipeDown,
                    onSelect: { go(to: .wallet($0.id)) },
                    onChangeTheme: onChangeTheme,
                    onReorder: onReorder,
                    onOpenSecurity: { go(to: .security) },
                    onOpenCurrency: { go(to: .currency) },
                    onAddWallet: { isAddOptionsOpen = true },
                    onHomeScreen: onHomeScreen
                )
                .transition(.identity)
            case .wallet(let id):
                if let wallet = wallets.first(where: { $0.id == id }) {
                    WalletManagerDetailPage(
                        wallet: wallet,
                        bottomInset: bottomInset + bottomOverhang,
                        topInset: contentTop,
                        onChangeTheme: { onChangeTheme(wallet) },
                        onICloudBackup: { startICloudBackup(of: id) },
                        onShowSecretPhrase: { go(to: .secretPhraseIntro(id)) },
                        onRemove: { removingWallet = wallet },
                        onBack: { go(to: .list) }
                    )
                    .transition(.identity)
                }
            case .iCloudBackup(let id):
                stepPage("iCloud backup", back: .wallet(id)) {
                    BackupPasswordView(password: $backupPassword, onContinue: { go(to: .iCloudBackupConfirm(id)) })
                }
            case .iCloudBackupConfirm(let id):
                // Once the backup is made there is no way back but Continue.
                stepPage("iCloud backup", back: backupIsDone ? nil : .iCloudBackup(id)) {
                    BackupPasswordConfirmView(
                        password: backupPassword,
                        isBackedUp: $backupIsDone,
                        onCreate: { await backUp(walletID: id) },
                        onContinue: { go(to: .wallet(id)) }
                    )
                }
            case .secretPhraseIntro(let id):
                stepPage(nil, back: .wallet(id)) {
                    RecoveryPhraseIntroView(onShow: { showSecretPhrase(of: id) })
                }
            case .secretPhrase(let id):
                // No way back but the checkbox and Continue, which make sure the phrase is written down. A swipe down still
                // closes the sheet, for an emergency.
                stepPage(nil, back: nil) {
                    if let shownPhrase {
                        RecoveryPhraseView(
                            phrase: shownPhrase,
                            walletName: wallets.first(where: { $0.id == id })?.name ?? "",
                            onContinue: { go(to: .wallet(id)) }
                        )
                    }
                }
            case .addWallet(let start):
                WalletManagerFlowPage(
                    start: start,
                    bottomInset: bottomInset,
                    bottomOverhang: bottomOverhang,
                    blocksSwipeDown: $blocksSwipeDown,
                    onFinish: onFinishAddWallet,
                    // With no wallet the list has nothing to show, so going back closes the sheet.
                    onBack: { wallets.isEmpty ? onClose() : go(to: .list) }
                )
                .stepContent()
                .transition(.identity)
            case .security:
                WalletManagerSecurityPage(
                    bottomInset: bottomInset + bottomOverhang,
                    topInset: contentTop,
                    onChangePIN: askForOldPIN,
                    onManageBackups: { go(to: .iCloudBackups) },
                    onManageKeptWallets: { go(to: .keptWallets) },
                    onBack: { go(to: .list) }
                )
                .transition(.identity)
            case .iCloudBackups:
                WalletManagerBackupsPage(
                    wallets: wallets,
                    bottomInset: bottomInset + bottomOverhang,
                    topInset: contentTop,
                    blocksSwipeDown: $blocksSwipeDown,
                    onBack: { go(to: .security) }
                )
                .transition(.identity)
            case .keptWallets:
                WalletManagerKeptWalletsPage(
                    wallets: wallets,
                    bottomInset: bottomInset + bottomOverhang,
                    topInset: contentTop,
                    blocksSwipeDown: $blocksSwipeDown,
                    onBack: { go(to: .security) }
                )
                .transition(.identity)
            case .changePIN:
                stepPage(nil, back: .security) {
                    WalletManagerChangePinPage(onDone: {
                        go(to: .security)
                        ToastCenter.shared.show("PIN changed", kind: .success)
                    })
                }
            case .currency:
                WalletManagerCurrencyPage(
                    bottomInset: bottomInset,
                    bottomOverhang: bottomOverhang,
                    topInset: contentTop,
                    blocksSwipeDown: $blocksSwipeDown,
                    onBack: { go(to: .list) }
                )
                .transition(.identity)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .stepFlow(entrance: entrance, foreground: .primary)
        // Pages slide and blur in and out of the sheet's edges: what is outside them is cut off, not drawn over the screen.
        .clipShape(RoundedRectangle(cornerRadius: UISettings.cornerRadiusM))
        // The same glass as the open transactions card.
        .background { CardBackground(shape: RoundedRectangle(cornerRadius: UISettings.cornerRadiusM)) }
        .overlay(alignment: .top) {
            DragHandle()
                .padding(.top, UISettings.spacingSmall)
                // Gone while the sheet can't be swiped away (Add wallet), so nobody tries.
                .opacity(isAddingWallet ? 0 : 1)
                .animation(.easeOut(duration: StepTiming.buttonEnableFade), value: isAddingWallet)
        }
        .sheet(isPresented: $isAddOptionsOpen) {
            AddWalletSheet(variant: variant) { option in
                // The same as at the start: a wallet can't be set up with no connection, so it is said now. The sheet stays, to try again.
                if DevSettings.dataSource == .live,
                   !NetworkMonitor.shared.requireConnection("You're offline. Connect to set up a wallet.") {
                    return
                }
                // Gone at once, not slid down: the flow it opens is what animates.
                var transaction = Transaction()
                transaction.disablesAnimations = true
                withTransaction(transaction) { isAddOptionsOpen = false }
                go(to: .addWallet(option.firstStep))
            }
        }
        .closesForPrivacy($isAddOptionsOpen)
        .sheet(item: $removingWallet, onDismiss: removalSheetClosed) { wallet in
            RemoveWalletSheet(
                wallet: wallet,
                onICloudBackup: { closeRemovalSheet(thenGoTo: .iCloudBackup) },
                onShowSecretPhrase: { closeRemovalSheet(thenGoTo: .secretPhrase) },
                onRemove: { remove(wallet) }
            )
        }
        .onChange(of: PrivacyCover.shared.sheetCloseCount) { removingWallet = nil }
        .task(id: page) { await letGoOfSecrets(notOn: page) }
        .onChange(of: backupRequest) { _, id in
            guard let id else { return }
            backupRequest = nil
            startICloudBackup(of: id)
        }
        .allowsHitTesting(isOpen)
        .accessibilityHidden(!isOpen)
        .task(id: isOpen) {
            if isOpen {
                // With no wallet, the sheet is only a way to make one: the options come up as it does.
                guard wallets.isEmpty else { return }
                try? await Task.sleep(for: .seconds(0.4))
                guard !Task.isCancelled else { return }
                isAddOptionsOpen = true
                return
            }
            // Closed: a keyboard left up by a page (the iCloud password) goes down with it, and once the sheet has gone, the
            // next opening starts at the list.
            UIApplication.shared.dismissKeyboard()
            try? await Task.sleep(for: .seconds(closeDelay))
            guard !Task.isCancelled else { return }
            var transaction = Transaction()
            transaction.disablesAnimations = true
            withTransaction(transaction) {
                page = .list
                entrance = .none
            }
        }
    }

    /// A screen of the creation flow as a page of the manager, with the back arrow going to `back` (no arrow when it is nil).
    private func stepPage<Content: View>(
        _ title: LocalizedStringResource?,
        back: Page?,
        @ViewBuilder content: @escaping () -> Content
    ) -> some View {
        WalletManagerStepPage(
            title: title,
            topInset: contentTop,
            bottomInset: bottomInset,
            bottomOverhang: bottomOverhang,
            onBack: back.map { page in { go(to: page) } },
            content: content
        )
        .transition(.identity)
    }

    /// Asks for the old PIN, or Face ID or Touch ID if it is on, before the new one is chosen: a stranger with the unlocked phone
    /// can't lock the person out. The mock asks nothing.
    private func askForOldPIN() {
        Task {
            guard await AppLock.shared.authorize(reason: "Change your PIN") else { return }
            go(to: .changePIN)
        }
    }

    /// Asks for Face ID, Touch ID or the PIN, then reads the wallet's recovery phrase from where it is kept and shows it. The mock asks
    /// nothing and shows the placeholder.
    private func showSecretPhrase(of id: Wallet.ID) {
        guard let wallet = wallets.first(where: { $0.id == id }) else { return }
        Task {
            guard await AppLock.shared.authorize(reason: "Show your recovery phrase") else { return }
            guard let phrase = WalletStore.shared.recoverySecret(of: wallet)?.phrase else {
                ToastCenter.shared.show("Couldn't read your recovery phrase.", kind: .error)
                return
            }
            shownPhrase = phrase
            go(to: .secretPhrase(id))
        }
    }

    /// Closes the removal sheet to back the wallet up first: the page is opened once the sheet has gone, which is when its wallet is
    /// known to be the one it was for.
    private func closeRemovalSheet(thenGoTo next: RemovalNext) {
        removalNext = next
        removingWallet = nil
    }

    private func removalSheetClosed() {
        guard let next = removalNext, case .wallet(let id) = page else { return }
        removalNext = nil
        switch next {
        case .iCloudBackup: startICloudBackup(of: id)
        case .secretPhrase: go(to: .secretPhraseIntro(id))
        }
    }

    /// Removes the wallet from the device, once the person has been approved (the alert has asked them already), and goes back to the
    /// list. What can't be done is said on a toast, with the wallet still here.
    private func remove(_ wallet: Wallet) {
        Task {
            guard await AppLock.shared.authorize(reason: "Remove \(wallet.name)") else { return }
            do {
                try WalletStore.shared.removeWallet(wallet)
            } catch {
                ToastCenter.shared.show("Couldn't remove the wallet.", kind: .error)
                return
            }
            removingWallet = nil
            go(to: .list)
            onRemoveWallet(wallet.id)
            ToastCenter.shared.show("Wallet removed: \(wallet.name)", kind: .success)
        }
    }

    /// Opens the iCloud backup's password, if iCloud can be used: if not (no connection, no account) that is said now, not after a password
    /// has been typed.
    private func startICloudBackup(of id: Wallet.ID) {
        Task {
            if let problem = await ICloudBackups.problem() {
                ToastCenter.shared.show(problem.message, kind: problem.toastKind)
                return
            }
            // A fresh start, whatever the last time left behind.
            backupPassword = ""
            backupIsDone = false
            go(to: .iCloudBackup(id))
        }
    }

    /// Backs the wallet up to iCloud with the password just chosen, once the person has been approved (it reads the phrase). The wallet's
    /// last backup is taken away when the new one is made. True when it is made; what goes wrong is said on a toast.
    private func backUp(walletID: Wallet.ID) async -> Bool {
        guard let wallet = wallets.first(where: { $0.id == walletID }) else { return false }
        // The connection could have gone since the backup was chosen. (iCloud itself is asked in the save.)
        if let problem = await ICloudBackups.problem(checkingAccount: false) {
            ToastCenter.shared.show(problem.message, kind: problem.toastKind)
            return false
        }
        guard await AppLock.shared.authorize(reason: "Back up your wallet to iCloud") else { return false }
        guard let secret = WalletStore.shared.recoverySecret(of: wallet) else {
            ToastCenter.shared.show("Couldn't read your recovery phrase.", kind: .error)
            return false
        }
        do {
            let backup = try await BackupService.make(
                secret,
                walletName: wallet.name,
                appearance: WalletAppearance(of: wallet),
                password: backupPassword,
                replacing: wallet.backupRecordID
            )
            WalletStore.shared.recordBackup(backup, for: wallet)
            return true
        } catch {
            let failure = BackupStoreError(error)
            ToastCenter.shared.show(failure.message, kind: failure.toastKind)
            return false
        }
    }

    /// Lets go of the phrase and the backup password once the pages they belong to have slid away: they are only held while they are
    /// on screen. Moving to another page that holds them starts the wait again, so it never lets go of what is still wanted.
    private func letGoOfSecrets(notOn page: Page) async {
        try? await Task.sleep(for: .seconds(closeDelay))
        guard !Task.isCancelled else { return }
        if !page.showsPhrase { shownPhrase = nil }
        if !page.entersBackupPassword {
            backupPassword = ""
            backupIsDone = false
        }
    }

    private func go(to newPage: Page) {
        // A second tap on the row that opened the page, as it comes in, would turn the way it comes in around: the page is
        // already the new one, so it would count as going back.
        guard newPage != page else { return }
        entrance = newPage.depth > page.depth ? .forward : .back
        withAnimation(StepTiming.step) { page = newPage }
    }
}
