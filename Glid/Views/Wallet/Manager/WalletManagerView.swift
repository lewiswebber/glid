//
//  WalletManagerView.swift
//  Glid
//

import SwiftUI

/// The wallet manager: a sheet that rises over the wallet screen, opened by the wallets pill. It is the glass card of the
/// open transactions card, and moves like it: the wallet screen fades out behind it while the balance and actions follow it
/// up (see `WalletView.coverProgress`). It has more than one page, which slide past each other like the steps of the
/// wallet creation flow: the list of wallets, one wallet's page, the settings (with the display currency), the iCloud backup, and the flow that adds a wallet.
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
    /// Set by the screen to have the manager open on the iCloud backup's password (the reminder's button), which it takes and clears. Going
    /// back from there is the iCloud backup page, then the list.
    @Binding var backupRequest: Wallet.ID?
    /// Set by the screen to have the manager open on a contact's page, or on adding one (from a transaction's details), which it takes and clears.
    /// Back from there closes the manager, to where the person was, not to the list of contacts.
    @Binding var contactRequest: ContactRequest?
    /// The display's corner radius, which a page whose panel runs to the screen's edge rounds its corners by (0 when unknown).
    let screenCornerRadius: CGFloat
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
        /// The contacts (from the settings), and one contact's page from there.
        case contacts
        case contact(Contact.ID)
        /// Adding a contact, from the contacts list or a transaction's details (`addContactAddress`).
        case addContact
        /// The settings (the PIN, Face ID, the display currency), and choosing a new PIN or a currency from them.
        case settings
        case changePIN
        /// The iCloud backup (from the list), and the older ones, one for each wallet, from there. The wallets' keys left on this iPhone are
        /// from the settings.
        case iCloudBackup
        case backupWallets
        case olderBackups
        /// Typing the iCloud backup's password: its new one, changed on another phone, or the one of the backup in iCloud that is continued
        /// from this phone when the backup is turned on.
        case newBackupPassword
        case existingBackupPassword
        case keptWallets
        /// The flow that adds a wallet, from the screen it opens on.
        case addWallet(OnboardingStep)
        /// The iCloud backup's password (then the same typed again), for turning it on or choosing a new one, and a wallet's recovery phrase
        /// (the intro, then the words): screens of the creation flow, which go back to where they were opened from when done.
        case backupPassword(BackupSetup)
        case backupPasswordConfirm(BackupSetup)
        case secretPhraseIntro(Wallet.ID)
        case secretPhrase(Wallet.ID)

        /// How far in the page is, which decides whether going to it slides forward or back.
        var depth: Int {
            switch self {
            case .list: 0
            case .wallet, .settings, .addWallet, .iCloudBackup: 1
            case .currency, .contacts, .backupPassword, .secretPhraseIntro, .changePIN, .olderBackups, .keptWallets, .backupWallets, .newBackupPassword, .existingBackupPassword: 2
            case .secretPhrase, .backupPasswordConfirm, .contact, .addContact: 3
            }
        }

        /// Whether the recovery phrase is on this page, and whether the iCloud backup's password is typed on it: what the manager holds
        /// only while they are.
        var showsPhrase: Bool {
            if case .secretPhrase = self { true } else { false }
        }

        var entersBackupPassword: Bool {
            switch self {
            case .backupPassword, .backupPasswordConfirm: true
            default: false
            }
        }
    }

    /// What the iCloud backup's password is chosen for.
    enum BackupSetup: Hashable {
        case turnOn
        case changePassword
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
    /// Whether the contact's page (or adding one) on show was asked for from outside (`contactRequest`), so back closes the sheet.
    @State private var contactBackCloses = false
    /// The address adding a contact starts with (from a transaction's details), and the contact just added, which the list animates in.
    @State private var addContactAddress: String?
    @State private var newContactID: Contact.ID?
    @Environment(\.themeVariant) private var variant
    @Environment(\.isShortScreen) private var isShort
    /// How long the sheet takes to go once closed, before it goes back to the list.
    private let closeDelay = 0.6
    /// How long after a change that needed the person's approval its toast waits, so its haptic is felt.
    private let toastDelayAfterApproval = 0.4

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
                    onOpenSettings: { go(to: .settings) },
                    onOpenICloudBackup: { go(to: .iCloudBackup) },
                    onAddWallet: { isAddOptionsOpen = true }
                )
                .transition(.identity)
            case .wallet(let id):
                if let wallet = wallets.first(where: { $0.id == id }) {
                    WalletManagerDetailPage(
                        wallet: wallet,
                        bottomInset: bottomInset + bottomOverhang,
                        topInset: contentTop,
                        onChangeTheme: { onChangeTheme(wallet) },
                        onICloudBackup: { go(to: .iCloudBackup) },
                        onShowSecretPhrase: { go(to: .secretPhraseIntro(id)) },
                        onRemove: { removingWallet = wallet },
                        onBack: { go(to: .list) }
                    )
                    .transition(.identity)
                }
            case .iCloudBackup:
                WalletManagerICloudBackupPage(
                    bottomInset: bottomInset + bottomOverhang,
                    topInset: contentTop,
                    blocksSwipeDown: $blocksSwipeDown,
                    onTurnOn: { startBackupPassword(.turnOn) },
                    onChangePassword: { startBackupPassword(.changePassword) },
                    onShowWallets: { go(to: .backupWallets) },
                    onOlderBackups: { go(to: .olderBackups) },
                    onNewPasswordNeeded: { go(to: .newBackupPassword) },
                    onBack: { go(to: .list) }
                )
                .transition(.identity)
            case .backupWallets:
                WalletManagerBackupWalletsPage(
                    wallets: wallets,
                    bottomInset: bottomInset + bottomOverhang,
                    topInset: contentTop,
                    blocksSwipeDown: $blocksSwipeDown,
                    onBack: { go(to: .iCloudBackup) }
                )
                .transition(.identity)
            case .newBackupPassword:
                stepPage("iCloud backup", back: .list) {
                    BackupPasswordEntryView(
                        title: "Enter your new backup password",
                        message: "The password of your iCloud backup was changed on another phone. Enter it to keep this phone's backup up to date.",
                        rejectedMessage: "That isn't the new password of this backup.",
                        onSubmit: { password in
                            try await ICloudBackupManager.shared.resumeBackup(password: password)
                            return true
                        },
                        onDone: {
                            go(to: .iCloudBackup)
                            ToastCenter.shared.show(ICloudBackupManager.upToDateMessage, kind: .success)
                        },
                        // Forgotten: a new password starts the backup again from the wallets on this phone.
                        onForgot: { startBackupPassword(.changePassword) }
                    )
                }
            case .existingBackupPassword:
                stepPage("iCloud backup", back: .iCloudBackup) {
                    BackupPasswordEntryView(
                        title: "Enter your backup password",
                        message: "There's already a backup in your iCloud. Enter its password to keep it up to date from this phone.",
                        rejectedMessage: "That isn't the password of this backup.",
                        onSubmit: { password in
                            // It reads this phone's recovery phrases to add them, so the person is approved first.
                            guard await AppLock.shared.authorize(reason: "Turn on iCloud backup") else { return false }
                            try await ICloudBackupManager.shared.turnOn(password: password)
                            return true
                        },
                        onDone: {
                            go(to: .iCloudBackup)
                            ToastCenter.shared.show("iCloud backup is on", kind: .success)
                        }
                    )
                }
            case .backupPassword(let setup):
                stepPage("iCloud backup", back: .iCloudBackup) {
                    BackupPasswordView(password: $backupPassword, onContinue: { go(to: .backupPasswordConfirm(setup)) })
                }
            case .backupPasswordConfirm(let setup):
                // Once the backup is made there is no way back but Continue.
                stepPage("iCloud backup", back: backupIsDone ? nil : .backupPassword(setup)) {
                    BackupPasswordConfirmView(
                        password: backupPassword,
                        isBackedUp: $backupIsDone,
                        onCreate: { await createBackup(setup) },
                        onContinue: { go(to: .iCloudBackup) },
                        buttonTitle: setup == .turnOn ? "Create backup" : "Change password",
                        workingTitle: setup == .turnOn ? "Creating backup..." : "Changing password...",
                        // Only for turning it on: a new password goes straight back to the iCloud page (see `createBackup`).
                        doneTitle: "Your wallets are backed up",
                        doneMessage: "If you lose this phone, you can get your wallets back from iCloud with your backup password."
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
            case .settings:
                WalletManagerSettingsPage(
                    bottomInset: bottomInset + bottomOverhang,
                    topInset: contentTop,
                    onChangePIN: askForOldPIN,
                    onManageKeptWallets: { go(to: .keptWallets) },
                    onOpenContacts: { go(to: .contacts) },
                    onOpenCurrency: { go(to: .currency) },
                    onLogOut: onHomeScreen,
                    blocksSwipeDown: $blocksSwipeDown,
                    onBack: { go(to: .list) }
                )
                .transition(.identity)
            case .olderBackups:
                WalletManagerBackupsPage(
                    bottomInset: bottomInset + bottomOverhang,
                    topInset: contentTop,
                    blocksSwipeDown: $blocksSwipeDown,
                    onBack: { go(to: .iCloudBackup) }
                )
                .transition(.identity)
            case .keptWallets:
                WalletManagerKeptWalletsPage(
                    wallets: wallets,
                    bottomInset: bottomInset + bottomOverhang,
                    topInset: contentTop,
                    blocksSwipeDown: $blocksSwipeDown,
                    onBack: { go(to: .settings) }
                )
                .transition(.identity)
            case .changePIN:
                stepPage(nil, back: .settings) {
                    WalletManagerChangePinPage(onDone: {
                        go(to: .settings)
                        ToastCenter.shared.show("PIN changed", kind: .success)
                    })
                }
            case .contacts:
                WalletManagerContactsPage(
                    bottomInset: bottomInset + bottomOverhang,
                    topInset: contentTop,
                    blocksSwipeDown: $blocksSwipeDown,
                    revealing: $newContactID,
                    onAdd: {
                        addContactAddress = nil
                        go(to: .addContact)
                    },
                    onSelect: { go(to: .contact($0.id)) },
                    onBack: { go(to: .settings) }
                )
                .transition(.identity)
            case .contact(let id):
                if let contact = ContactStore.shared.contact(id: id) {
                    WalletManagerContactPage(
                        contact: contact,
                        wallets: wallets,
                        bottomInset: bottomInset,
                        bottomOverhang: bottomOverhang,
                        screenCornerRadius: screenCornerRadius,
                        topInset: contentTop,
                        blocksSwipeDown: $blocksSwipeDown,
                        onBack: {
                            if contactBackCloses {
                                onClose()
                            } else {
                                go(to: .contacts)
                            }
                        }
                    )
                    .transition(.identity)
                }
            case .addContact:
                WalletManagerAddContactPage(
                    initialAddress: addContactAddress,
                    bottomInset: bottomInset,
                    bottomOverhang: bottomOverhang,
                    blocksSwipeDown: $blocksSwipeDown,
                    onLeave: leaveAddContact,
                    onAdded: contactAdded
                )
                .transition(.identity)
            case .currency:
                WalletManagerCurrencyPage(
                    bottomInset: bottomInset,
                    bottomOverhang: bottomOverhang,
                    topInset: contentTop,
                    blocksSwipeDown: $blocksSwipeDown,
                    onBack: { go(to: .settings) }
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
            guard id != nil else { return }
            backupRequest = nil
            startBackupPassword(.turnOn)
        }
        .onChange(of: contactRequest) { _, request in
            guard let request else { return }
            contactRequest = nil
            contactBackCloses = true
            switch request {
            case .open(let id):
                go(to: .contact(id))
            case .add(let address):
                addContactAddress = address
                go(to: .addContact)
            }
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
                contactBackCloses = false
                addContactAddress = nil
                newContactID = nil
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
        case .iCloudBackup: go(to: .iCloudBackup)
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
    private func startBackupPassword(_ setup: BackupSetup) {
        Task {
            if let problem = await ICloudBackups.problem() {
                ToastCenter.shared.show(problem.message, kind: problem.toastKind)
                return
            }
            // A backup already in iCloud is continued with its own password, not given a new one.
            if setup == .turnOn, await ICloudBackupManager.shared.backupDateInICloud() != nil {
                go(to: .existingBackupPassword)
                return
            }
            // A fresh start, whatever the last time left behind.
            backupPassword = ""
            backupIsDone = false
            go(to: .backupPassword(setup))
        }
    }

    /// Turns the iCloud backup on, or gives it a new password, with the password just chosen, once the person has been approved (it reads
    /// the recovery phrases). True when it is done and the password page shows that; what goes wrong is said on a toast.
    private func createBackup(_ setup: BackupSetup) async -> Bool {
        // The connection could have gone since the backup was chosen. (iCloud itself is asked in the save.)
        if let problem = await ICloudBackups.problem(checkingAccount: false) {
            ToastCenter.shared.show(problem.message, kind: problem.toastKind)
            return false
        }
        let reason = setup == .turnOn ? "Turn on iCloud backup" : "Change your backup password"
        guard await AppLock.shared.authorize(reason: reason) else { return false }
        do {
            switch setup {
            case .turnOn: try await ICloudBackupManager.shared.turnOn(password: backupPassword)
            case .changePassword:
                try await ICloudBackupManager.shared.changePassword(to: backupPassword)
                // No screen of its own: back to the iCloud page, which says so. False, so the password page doesn't go on to its own done screen.
                go(to: .iCloudBackup)
                // The toast, and the haptic that comes with it, once the page has come back: straight after the approval (Face ID or the PIN) the
                // haptic was not felt.
                try? await Task.sleep(for: .seconds(toastDelayAfterApproval))
                ToastCenter.shared.show("Your iCloud backup password has been changed", kind: .success)
                return false
            }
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

    /// Closing the add-contact page without adding: back to the contacts, or out of the sheet when it was opened from a transaction.
    private func leaveAddContact() {
        if contactBackCloses {
            onClose()
        } else {
            go(to: .contacts)
        }
    }

    /// A contact has been added: said on a toast, and the list it joins animates it in, or the sheet closes when it was opened from a transaction.
    private func contactAdded(_ contact: Contact) {
        ToastCenter.shared.show("Contact added: \(contact.displayName)", kind: .success)
        newContactID = contact.id
        leaveAddContact()
    }

    private func go(to newPage: Page) {
        // A second tap on the row that opened the page, as it comes in, would turn the way it comes in around: the page is
        // already the new one, so it would count as going back.
        guard newPage != page else { return }
        entrance = newPage.depth > page.depth ? .forward : .back
        withAnimation(StepTiming.step) { page = newPage }
    }
}

/// What the screen asks the wallet manager to open on, from outside it (a transaction's details).
enum ContactRequest: Equatable {
    /// One contact's page.
    case open(Contact.ID)
    /// Adding a contact for this address.
    case add(address: String)
}
