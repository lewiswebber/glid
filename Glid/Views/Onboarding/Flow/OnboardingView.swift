//
//  OnboardingView.swift
//  Glid
//

import SwiftUI

/// The wallet creation flow, from Get Started to the last step, and the import flow that branches off Get Started: the
/// choice of where to import from, then either the recovery phrase and a name, or the iCloud backups and the password of
/// the one picked. The import screens have no steps to count. The gradient is shared by the screens and morphs between
/// their looks. Get Started blurs into the first step. After that the old step's content is gone at once and
/// the new one's slides in from the side, with its buttons, and the keypad scales in (see `StepEntrance`), under a
/// header that stays put. See `OnboardingTiming` for all the numbers.
///
/// It is the same flow in two places. At launch it covers the screen, with its own gradient and the logo, in white. Embedded,
/// it is a page of the wallet manager (`WalletManagerFlowPage`): no gradient or logo, in the sheet's own text colour, and it
/// opens on the first screen of what was chosen (`startingAt`), not on Get Started.
/// The PIN and Face ID (or Touch ID) steps come first on both the creation and the import path, before anything is made or typed
/// in, but only when `security` asks for them: the first time the app is used. The path, and so the step numbers, follow that
/// (see `OnboardingPlan`).
struct OnboardingView: View {
    /// Whether this is a page of the wallet manager, instead of covering the screen.
    let isEmbedded: Bool
    /// The names of the wallets there are, which the name offered for a new one has to be different from.
    let existingWalletNames: [String]
    let onFinish: () -> Void
    /// Called when the back arrow is tapped on the first screen, when the flow didn't open on Get Started.
    let onClose: (() -> Void)?
    /// Whether the flow opens on Get Started. Opened on a later screen (from the wallet manager, where the choice was made
    /// already), the back arrow on the first screen goes back with `onClose`.
    private let startsAtGetStarted: Bool

    /// Which of the PIN and Face ID steps to ask for, which is only the first time the app is used. Looked at again each time
    /// Get Started is left, as a PIN made on an earlier try is there already.
    @State private var security: SecuritySetup
    @State private var step: OnboardingStep
    /// Which path the person is on: set by what they pick on Get Started, and the import choice.
    @State private var branch: OnboardingBranch
    /// Whether the gradient has Get Started's look. Changed on its own, so it has its own animation.
    @State private var hasGetStartedLook: Bool
    /// How the step on show came in, which its content, buttons and keypad animate by.
    @State private var entrance = StepEntrance.none
    /// Counts the times the numbered steps have been entered from Get Started. Each time is a fresh set of screens: if
    /// Create new wallet is tapped again while the steps are still blurring away, the old ones would otherwise be
    /// kept, without the keyboard coming up again.
    @State private var visit = 0
    @State private var walletName = ""
    /// How many words of the phrase to import have been entered, and how many times Clear all has been tapped in the
    /// top bar. The top bar is drawn here, above the screen that holds the words.
    @State private var importWordCount = 0
    @State private var importClearRequests = 0
    /// How far the look for an imported wallet's money has got, while one is under way: the screen is replaced by the wait.
    @State private var importLoading: LoadingProgress?
    /// True once the wait has gone on for `DevSettings.stillLoadingAfter`: its words then say it is still going.
    @State private var importIsTakingLong = false
    /// How the wallet is backed up, chosen on the backup step: it decides the screen after it.
    @State private var backupMethod = ICloudBackupManager.shared.isOn ? BackupMethod.alreadyOn : BackupMethod.iCloud
    /// The iCloud backup's password chosen on its step, held until it has been typed again, and let go of as the two screens are left.
    @State private var backupPassword = ""
    /// Whether the iCloud backup has been made (or the wallet put in it): there is no going back to type its password again.
    @State private var backupIsDone = false
    /// Whether a backup is in iCloud already, which the wallet joins with its password (asked once, not chosen), and whether that password has
    /// been accepted, which turned the backup on and leaves the wallet to be put in it.
    @State private var continuesExistingBackup = false
    @State private var existingPasswordAccepted = false
    /// The id the wallet being created will have, chosen at the start so the iCloud backup, made before the wallet is, holds it under the
    /// id it will keep.
    @State private var newWalletID = UUID().uuidString
    /// The phrase of the wallet being made. The mock shows the design's words, a real wallet its own new ones.
    /// The phrase being imported, its passphrase and where its money was found, held until the wallet is named and made.
    @State private var importedPhrase: RecoveryPhrase?
    @State private var importedPassphrase: String?
    @State private var importedScheme = AddressScheme.bip84
    @State private var recoveryPhrase = DevSettings.dataSource == .live ? RecoveryPhrase.generate() : RecoveryPhrase.placeholder
    /// The iCloud backups there are to import (looked for when their step is entered), and the one picked from them.
    @State private var backupsContent = ImportBackupsView.Content.loading
    @State private var selectedBackup: ImportBackupsView.Choice?
    /// Whether the list of backups was skipped, there being one to open: back from its password then goes to where the list was entered from.
    @State private var skipsBackupList = false
    /// The backup that holds all the wallets, once it is opened with its password, and the wallets picked from it to be brought back (made
    /// once the path is finished), with how each one's addresses are derived.
    @State private var openedBackup: ICloudBackupManager.Opened?
    @State private var restoringEntries: [BackupContents.Entry] = []
    @State private var restoringSchemes: [String: AddressScheme] = [:]
    /// The PIN chosen on its step, held until the next step has checked it.
    @State private var chosenPin = ""
    /// Whether the reminder that a PIN can't be recovered is showing, after it has been confirmed.
    @State private var showsPinReminder = false
    /// The wallets found on the phone from before, offered in a sheet on Get Started, and those chosen to be brought back, which are made
    /// once the security steps (a fresh install has no PIN) are done.
    @State private var foundOffer: FoundOffer?
    @State private var foundToRestore: [FoundWallet] = []
    /// Set by the sheet's button, so the flow begins once the sheet has gone.
    @State private var restoresAfterSheet = false
    /// Whether the phone is being asked to confirm the owner before wallets come back, so a second tap doesn't ask twice.
    @State private var isConfirmingOwner = false
    /// Whether the phone has been looked at for them: once for each time Get Started is up.
    @State private var hasLookedForFoundWallets = false

    /// The wallets found, as the sheet that offers them is driven by them: it can't be up with none.
    private struct FoundOffer: Identifiable {
        let id = UUID()
        let wallets: [FoundWallet]
    }
    @Environment(\.isShortScreen) private var isShort
    private let variant = ThemeVariant.sky

    init(
        isEmbedded: Bool = false,
        security: SecuritySetup,
        startingAt firstStep: OnboardingStep = .getStarted,
        onFinish: @escaping () -> Void,
        onClose: (() -> Void)? = nil
    ) {
        _step = State(initialValue: firstStep)
        _branch = State(initialValue: firstStep.isImport ? .importPhrase : .create)
        _hasGetStartedLook = State(initialValue: firstStep == .getStarted)
        startsAtGetStarted = firstStep == .getStarted
        self.isEmbedded = isEmbedded
        _security = State(initialValue: security)
        self.existingWalletNames = WalletStore.shared.wallets.map(\.name)
        self.onFinish = onFinish
        self.onClose = onClose
    }

    /// The screens of the path the person is on, with the numbers of the steps.
    private var plan: OnboardingPlan {
        OnboardingPlan(
            branch: branch, backupMethod: backupMethod, security: security,
            restoresAllWallets: selectedBackupHoldsAllWallets, skipsBackupList: skipsBackupList
        )
    }

    /// Whether the backup picked holds all the wallets (an older one holds a single wallet).
    private var selectedBackupHoldsAllWallets: Bool {
        if case .wallets = selectedBackup { true } else { false }
    }

    /// The space above the header, and above the import screens' back arrow. In the wallet manager they sit where its other
    /// pages' do, from the top of the sheet.
    private var headerTop: CGFloat {
        guard isEmbedded else { return isShort ? UISettings.spacingMedium : UISettings.spacingXL }
        return isShort ? UISettings.spacingXL : UISettings.spacingXL * 2 - UISettings.spacingMedium
    }

    private var backButtonTop: CGFloat {
        guard isEmbedded else { return StepLayout.backButtonTop }
        return isShort ? UISettings.spacingXL + UISettings.spacingMedium : UISettings.spacingXL * 2
    }

    /// The colour of the text and lines: white on the launch gradient, and in the wallet manager the sheet's own.
    private var foreground: Color {
        isEmbedded ? .primary : .white
    }

    var body: some View {
        ZStack {
            if !isEmbedded {
                // The logo is centred on the whole screen, safe areas included, like on the launch screen. It sits in
                // the same layer as the background, which is always there, so the safe areas (which differ top and
                // bottom, and change with the keyboard) never shift it. It fades with the Get Started content.
                ZStack {
                    OnboardingBackground(variant: variant, isGetStarted: hasGetStartedLook)
                    getStartedGraphic
                        .fadesForPrivacy()
                        .accessibilityHidden(step != .getStarted)
                        .opacity(step == .getStarted ? 1 : 0)
                        .blur(radius: step == .getStarted ? 0 : OnboardingTiming.logoBlur)
                }
                .ignoresSafeArea()
            }

            if step == .getStarted {
                GetStartedView(
                    onCreateWallet: { begin(.create) },
                    onImportWallet: { begin(.importPhrase) }
                )
                .fadesForPrivacy()
                .transition(.blurReplace)
            } else {
                steps
                    // The launch screens are no wider than a flow is. The wallet manager's page already is.
                    .flowWidth(isEnabled: !isEmbedded)
                    // The gradient stays and the steps go while the app is hidden for privacy.
                    .fadesForPrivacy()
                    .id(visit)
                    .transition(.blurReplace)
            }
        }
        .environment(\.themeVariant, variant)
        .stepFlow(entrance: entrance, foreground: foreground)
        .pinReminderSheet(isPresented: $showsPinReminder, variant: variant, onAcknowledge: goNext)
        .sheet(item: $foundOffer, onDismiss: foundWalletsClosed) { offer in
            FoundWalletsSheet(
                found: offer.wallets,
                variant: variant,
                onImport: bringBack,
                onStartFresh: { foundOffer = nil }
            )
        }
        // Closed, at once, when the app goes to the background: see `PrivacyCover`.
        .onChange(of: PrivacyCover.shared.sheetCloseCount) { foundOffer = nil }
        .task { await offerFoundWallets() }
    }

    /// On a fresh install at launch, looks for wallets whose keys are still on the phone and offers them, once Get Started has come up.
    private func offerFoundWallets() async {
        guard !isEmbedded, startsAtGetStarted, !hasLookedForFoundWallets else { return }
        hasLookedForFoundWallets = true
        let found = WalletStore.shared.foundWallets()
        #if DEBUG
        print("Found \(found.count) wallets from before: \(found.map(\.name))")
        #endif
        guard !found.isEmpty else { return }
        try? await Task.sleep(for: .seconds(0.6))
        guard !Task.isCancelled, step == .getStarted else { return }
        foundOffer = FoundOffer(wallets: found)
    }

    /// "Import selected": the phone confirms the owner first (Face ID or the passcode), as the PIN went with the app and whoever has the
    /// unlocked phone could otherwise bring the wallets back under a PIN of their own. If it isn't confirmed the sheet stays, and nothing happens.
    private func bringBack(_ chosen: [FoundWallet]) {
        guard !isConfirmingOwner else { return }
        isConfirmingOwner = true
        Task {
            let confirmed = await AppLock.shared.verifyOwner(reason: "Bring back your wallets")
            isConfirmingOwner = false
            guard confirmed else {
                ToastCenter.shared.show("Couldn't confirm it's you. Your wallets are still on this phone.", kind: .warning)
                return
            }
            foundToRestore = chosen
            restoresAfterSheet = true
            foundOffer = nil
        }
    }

    /// The sheet has gone: if "Import selected" closed it, the flow begins (the security steps that are still asked for, then the wallets).
    private func foundWalletsClosed() {
        guard restoresAfterSheet else { return }
        restoresAfterSheet = false
        begin(.restoreFound)
    }

    /// The glid logo, centred on Get Started.
    private var getStartedGraphic: some View {
        // Has a light and a dark version in the asset catalog.
        Image("GlidLogo")
            .accessibilityLabel("Glid")
    }

    /// The name shown as an example in the empty name field: one the wallets don't have yet.
    private var exampleWalletName: String {
        WalletNameBank.suggestion(excluding: existingWalletNames)
    }

    /// The numbered steps: the header, with the current step's screen under it.
    private var steps: some View {
        VStack(spacing: 0) {
            if step.isImport {
                importTopBar
            } else {
                StepHeader(
                    step: step,
                    plan: plan,
                    onBack: goBack,
                    horizontalInset: StepLayout.contentInset,
                    topPadding: headerTop,
                    showsBack: !(backupIsDone && (step == .backup || step == .backupPassword || step == .backupPasswordConfirm))
                )
                .animation(.easeOut(duration: StepTiming.buttonEnableFade), value: backupIsDone)
            }

            ZStack {
                stepScreen
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                    // The screens animate their own parts, so one is simply swapped for the next.
                    .transition(.identity)
            }
            .padding(.horizontal, StepLayout.contentInset)
        }
        // While the wallet is looked for, the screen (kept as it is, so a failure finds the words still there) gives way to the wait.
        .opacity(importLoading == nil ? 1 : 0)
        .allowsHitTesting(importLoading == nil)
        .accessibilityHidden(importLoading != nil)
        .overlay(alignment: .top) {
            if let importLoading {
                LoadingProgressView(
                    progress: importLoading.fraction,
                    message: "Looking for your wallet. This can take a minute.",
                    longMessage: "Still looking for your wallet...",
                    isTakingLong: importIsTakingLong
                )
                    .padding(.horizontal, StepLayout.contentInset)
                    .padding(.top, headerTop)
                    .transition(.opacity)
            }
        }
        .animation(LoadingProgressView.fade, value: importLoading == nil)
        // A wait that sits at 0% for a while says it is still going. Started again for each wait, and cancelled when it ends.
        .task(id: importLoading.map(ObjectIdentifier.init)) {
            importIsTakingLong = false
            guard importLoading != nil else { return }
            try? await Task.sleep(for: .seconds(DevSettings.stillLoadingAfter))
            guard !Task.isCancelled else { return }
            importIsTakingLong = true
        }
    }

    /// The import screens have no steps to count: just the back arrow, where the header has it.
    private var importTopBar: some View {
        HStack {
            BackButton(action: goBack)
            Spacer()
            if step == .importPhrase && importWordCount > 0 {
                Button("Clear all") { importClearRequests += 1 }
                    .appFont(.tiny)
                    .textCase(.uppercase)
                    .stepText(0.5)
                    .buttonStyle(.plain)
                    // A bigger area to hit than the text itself.
                    .padding(UISettings.spacingMedium)
                    .contentShape(Rectangle())
                    .padding(-UISettings.spacingMedium)
                    .transition(.opacity)
            }
        }
        .stepText()
        .overlay {
            // The list of backups has a title; the other screens have their own heading.
            if step == .importBackups, case .loaded(let found) = backupsContent, !found.isEmpty {
                Text("iCloud backup")
                    .appFont(.tiny)
                    .textCase(.uppercase)
                    .stepText(0.5)
                    .stepContent()
            }
        }
        .padding(.horizontal, StepLayout.contentInset)
        .padding(.top, backButtonTop)
        .animation(.easeOut(duration: StepTiming.buttonEnableFade), value: importWordCount > 0)
    }

    @ViewBuilder
    private var stepScreen: some View {
        switch step {
        case .getStarted:
            EmptyView()
        case .name:
            WalletNameView(name: $walletName, exampleName: exampleWalletName, onContinue: goNext)
        case .backup:
            if ICloudBackupManager.shared.isOn {
                // The backup is on: the wallet goes into it, with no password to choose.
                BackupAddedView(
                    onAdd: addToBackup,
                    isDone: $backupIsDone,
                    onContinue: {
                        backupMethod = .alreadyOn
                        goNext()
                    },
                    onWriteDown: {
                        backupMethod = .manual
                        goNext()
                    }
                )
            } else {
                BackupChoiceView(
                    onICloud: { chooseBackup(.iCloud) },
                    onManual: { chooseBackup(.manual) }
                )
            }
        case .recoveryPhraseIntro:
            RecoveryPhraseIntroView(onShow: goNext)
        case .recoveryPhrase:
            RecoveryPhraseView(
                phrase: recoveryPhrase,
                walletName: walletName.trimmingCharacters(in: .whitespacesAndNewlines),
                onContinue: goNext
            )
        case .backupPassword:
            if continuesExistingBackup {
                if existingPasswordAccepted {
                    // The backup is on with the password: the wallet goes into it, as when it was on already.
                    BackupAddedView(
                        onAdd: addToBackup,
                        isDone: $backupIsDone,
                        onContinue: {
                            // The backup is on now: nothing comes after it, so the wallet is made.
                            backupMethod = .alreadyOn
                            goNext()
                        }
                    )
                } else {
                    BackupPasswordEntryView(
                        title: "Enter your backup password",
                        message: "There's already a backup in your iCloud. Enter its password to add this wallet to it.",
                        rejectedMessage: "That isn't the password of this backup.",
                        onSubmit: { password in
                            try await ICloudBackupManager.shared.turnOn(password: password)
                            return true
                        },
                        onDone: { existingPasswordAccepted = true }
                    )
                }
            } else {
                BackupPasswordView(password: $backupPassword, onContinue: goNext)
            }
        case .backupPasswordConfirm:
            BackupPasswordConfirmView(
                password: backupPassword,
                isBackedUp: $backupIsDone,
                onCreate: turnOnBackup,
                onContinue: goNext
            )
        case .pin, .pinConfirm:
            // One screen for both, so the keypad stays as it is between choosing the PIN and confirming it.
            PinView(
                isConfirming: step == .pinConfirm,
                expectedPin: step == .pinConfirm ? chosenPin : nil,
                onComplete: { pin in
                    if step == .pin {
                        chosenPin = pin
                        goNext()
                    } else {
                        // Confirmed twice: it is kept now, and the person is told what losing it means.
                        AppLock.shared.setPIN(pin)
                        showsPinReminder = true
                    }
                }
            )
        case .faceID:
            FaceIDView(
                onEnable: {
                    // The phone asks once, to show it works. If it isn't recognised or is cancelled the person stays here, and can
                    // try again or go on without.
                    Task { if await AppLock.shared.enableBiometrics() { goNext() } }
                },
                onSkip: {
                    AppLock.shared.skipBiometrics()
                    goNext()
                }
            )
        case .importChoice:
            ImportChoiceView(
                onICloud: { go(to: .importBackups) },
                onPhrase: { go(to: .importPhrase) }
            )
        case .importPhrase:
            ImportPhraseView(
                wordCount: $importWordCount,
                clearRequests: importClearRequests,
                onImport: importPhrase
            )
        case .importBackups:
            ImportBackupsView(
                content: backupsContent,
                onSelect: { choice in
                    selectedBackup = choice
                    go(to: .importBackupPassword)
                },
                onRetry: loadBackups,
                onDismiss: goBack
            )
        case .importBackupPassword:
            if let selectedBackup {
                ImportBackupPasswordView(
                    choice: selectedBackup,
                    onOpenedWallets: { opened in
                        openedBackup = opened
                        go(to: .importChooseWallets)
                    },
                    onOpenedOlder: restoreOlderBackup
                )
            }
        case .importChooseWallets:
            if let openedBackup {
                ImportWalletsView(entries: openedBackup.contents.wallets, onRestore: restoreWallets)
            }
        case .importName:
            WalletNameView(name: $walletName, exampleName: exampleWalletName, onContinue: goNext)
        }
    }

    private func goNext() {
        if let next = plan.next(after: step) {
            go(to: next)
        } else if makeWallet() {
            chosenPin = ""
            backupPassword = ""
            backupIsDone = false
            continuesExistingBackup = false
            existingPasswordAccepted = false
            openedBackup = nil
            onFinish()
        }
    }

    /// Looks for where an imported phrase's money is, with the wait on screen, then goes on to the name. What goes wrong is said on
    /// a toast.
    private func importPhrase(words: [String], passphrase: String?) async {
        // The mock looks for nothing on the network.
        if DevSettings.dataSource == .live,
           !NetworkMonitor.shared.requireConnection("You're offline. Connect to find your wallet.") {
            return
        }
        let phrase = RecoveryPhrase(words: words)
        let loading = LoadingProgress()
        importLoading = loading
        do {
            let match = try await WalletStore.shared.findMatch(for: phrase, passphrase: passphrase, progress: loading.reporter)
            // At 100% for a moment, so it is seen to be done.
            loading.report(1)
            try? await Task.sleep(for: LoadingProgressView.doneHold)
            importedPhrase = phrase
            importedPassphrase = passphrase
            importedScheme = match.scheme
            go(to: .importName)
            importLoading = nil
        } catch {
            importLoading = nil
            let failure = error as? ImportError ?? .failed
            ToastCenter.shared.show(failure.message, kind: failure.toastKind)
        }
    }

    /// Looks in iCloud for the backups, with the wait on screen (`backupsContent`), and what is found or why not there when it is done.
    private func loadBackups() {
        backupsContent = .loading
        Task {
            do {
                let store = ICloudBackups.store
                let found = ImportBackupsView.Found(wallets: try await store.walletsBackup(), older: try await store.backups())
                backupsContent = .loaded(found)
                // The one backup of all the wallets, with no older ones: there is nothing to pick, so it goes straight to its password.
                skipsBackupList = found.onlyChoice != nil
                if let only = found.onlyChoice, step == .importBackups {
                    selectedBackup = only
                    go(to: .importBackupPassword)
                }
            } catch {
                backupsContent = .failed(BackupStoreError(error))
            }
        }
    }

    /// Brings back the wallets picked from the backup that holds all of them: each is looked for on the chain like any imported one, unless the
    /// backup knows its address type (it does), when there is nothing to wait for. One that is here already is left out. The wallets are made
    /// when the path is finished, with the names, looks and ids they have in the backup, and the backup goes on being kept up to date from
    /// this phone. The mock plays the wait a real one has.
    private func restoreWallets(_ picked: [BackupContents.Entry]) {
        guard importLoading == nil, let opened = openedBackup else { return }
        UIApplication.shared.dismissKeyboard()
        if DevSettings.dataSource == .live,
           !NetworkMonitor.shared.requireConnection("You're offline. Connect to find your wallets.") {
            return
        }
        let loading = LoadingProgress()
        let report = loading.reporter
        importLoading = loading
        Task {
            var entries: [BackupContents.Entry] = []
            var schemes: [String: AddressScheme] = [:]
            var hereAlready = 0
            do {
                for (index, entry) in picked.enumerated() {
                    // Each wallet's share of the wait.
                    let share = 1 / Double(picked.count)
                    let base = Double(index) * share
                    do {
                        let secret = entry.secret
                        let match = try await WalletStore.shared.findMatch(
                            for: DevSettings.dataSource == .mock ? RecoveryPhrase.placeholder : secret.phrase,
                            passphrase: secret.passphrase,
                            knownScheme: secret.scheme,
                            progress: { value in report(base + value * share) }
                        )
                        entries.append(entry)
                        schemes[entry.id] = match.scheme
                    } catch ImportError.alreadyImported {
                        hereAlready += 1
                    }
                }
            } catch {
                importLoading = nil
                let failure = error as? ImportError ?? .failed
                ToastCenter.shared.show(failure.message, kind: failure.toastKind)
                return
            }
            guard !entries.isEmpty else {
                importLoading = nil
                ToastCenter.shared.show("Those wallets are on this phone already.", kind: .warning)
                return
            }
            loading.report(1)
            try? await Task.sleep(for: LoadingProgressView.doneHold)
            do {
                try ICloudBackupManager.shared.continueBackup(with: opened.key)
            } catch {
                #if DEBUG
                print("Couldn't keep the backup's key: \(error)")
                #endif
            }
            ICloudBackupManager.applyDisplayCurrency(opened.contents.currencyCode)
            restoringEntries = entries
            restoringSchemes = schemes
            if hereAlready > 0 { ToastCenter.shared.show("Some wallets were on this phone already.", kind: .warning) }
            goNext()
            importLoading = nil
        }
    }

    /// Restores the wallet of an older backup (one for each wallet, only in a real iCloud) that was opened, given what was in it: the wallet
    /// is looked for like any imported one (the same address types, the same wait) unless the backup knows which it is (those made since
    /// it was kept do), when there is nothing to wait for; it is made with the backup's name and its own passphrase. A wallet that is here
    /// already is said on a toast, and the person is back at the list.
    private func restoreOlderBackup(_ secret: RecoverySecret) {
        guard importLoading == nil else { return }
        UIApplication.shared.dismissKeyboard()
        // Nothing left from an earlier phrase that was imported and given up on.
        importedPhrase = nil
        importedPassphrase = nil
        let loading = LoadingProgress()

        if DevSettings.dataSource == .live,
           !NetworkMonitor.shared.requireConnection("You're offline. Connect to find your wallet.") {
            return
        }
        // A backup that knows its wallet's address type has nothing to look for: no wait, and no network.
        let hasToLook = secret.scheme == nil
        if hasToLook { importLoading = loading }
        Task {
            do {
                let match = try await WalletStore.shared.findMatch(
                    for: secret.phrase, passphrase: secret.passphrase, knownScheme: secret.scheme, progress: loading.reporter
                )
                if hasToLook {
                    loading.report(1)
                    try? await Task.sleep(for: LoadingProgressView.doneHold)
                }
                importedPhrase = secret.phrase
                importedPassphrase = secret.passphrase
                importedScheme = match.scheme
                if case .older(let backup) = selectedBackup { walletName = backup.name }
                goNext()
                importLoading = nil
            } catch {
                importLoading = nil
                let failure = error as? ImportError ?? .failed
                ToastCenter.shared.show(failure.message, kind: failure.toastKind)
                // Nothing more to do with this backup's password: back to the backups, to pick another.
                if case .alreadyImported = failure { go(to: .importBackups) }
            }
        }
    }

    /// Makes the wallet the path was for, with the name chosen: from the phrase shown (creating), or from the one imported.
    /// True when it is made, or when there is nothing to make (the mock, and the iCloud import, which doesn't make a wallet
    /// yet).
    /// When it can't be made the flow stays on its last step, with a toast saying so.
    private func makeWallet() -> Bool {
        let name = walletName.trimmingCharacters(in: .whitespacesAndNewlines)
        do {
            switch branch {
            case .create:
                try WalletStore.shared.addWallet(name: name, phrase: recoveryPhrase, scheme: DevSettings.newWalletScheme, id: newWalletID)
            case .importPhrase:
                guard let importedPhrase else { return true }
                try WalletStore.shared.addWallet(
                    name: name,
                    phrase: importedPhrase,
                    passphrase: importedPassphrase,
                    scheme: importedScheme,
                    isImported: true
                )
            case .restoreFound:
                try WalletStore.shared.restoreFoundWallets(foundToRestore)
                foundToRestore = []
                return true
            case .importBackups:
                // The wallets of the backup that holds them all.
                if !restoringEntries.isEmpty {
                    try WalletStore.shared.addWallets(from: restoringEntries, schemes: restoringSchemes)
                    restoringEntries = []
                    restoringSchemes = [:]
                    return true
                }
                guard let importedPhrase else {
                    // A sample of the mock holds nothing: its first wallet is set up, for the wait on the home screen.
                    if DevSettings.dataSource == .mock {
                        try WalletStore.shared.addWallet(name: name, phrase: .placeholder, isImported: true)
                    }
                    return true
                }
                try WalletStore.shared.addWallet(
                    name: name,
                    phrase: importedPhrase,
                    passphrase: importedPassphrase,
                    scheme: importedScheme,
                    isImported: true,
                    // Looking as it did when it was backed up (a backup that doesn't have it gives the usual look).
                    appearance: olderBackup?.appearance
                )
                return true
            }
            return true
        } catch {
            #if DEBUG
            print("Couldn't make the wallet: \(error)")
            #endif
            ToastCenter.shared.show("Couldn't create your wallet. Try again.")
            return false
        }
    }

    /// Starts the path picked on Get Started: the security steps that are still needed, then the path's own first screen.
    private func begin(_ newBranch: OnboardingBranch) {
        // Setting a wallet up needs the network (the first look at its addresses), and with none there is nothing to do but wait: say so
        // now, not after the PIN and the name have been asked for. The mock has nothing to fetch.
        if DevSettings.dataSource == .live,
           !NetworkMonitor.shared.requireConnection("You're offline. Connect to set up a wallet.") {
            return
        }
        // At launch it is looked at afresh (a PIN made on an earlier try is kept). In the wallet manager nothing is asked for.
        if !isEmbedded { security = SecuritySetup.detect() }
        branch = newBranch
        // With nothing to ask first (the PIN is there already), what was chosen is done at once.
        if let first = plan.next(after: .getStarted) { go(to: first) } else { goNext() }
    }

    /// The wallet being created, as it goes into the iCloud backup before it is on the phone: the words shown to nobody else, its name, the
    /// usual look (which the person changes later, and the backup follows).
    private var newWalletEntry: BackupContents.Entry {
        BackupContents.Entry(
            id: newWalletID,
            name: walletName.trimmingCharacters(in: .whitespacesAndNewlines),
            phrase: recoveryPhrase.words.joined(separator: " "),
            passphrase: nil,
            scheme: DevSettings.newWalletScheme,
            themeID: WalletAppearance.newWallet.themeID,
            variantID: WalletAppearance.newWallet.variantID
        )
    }

    /// The older backup that was picked, if it was one.
    private var olderBackup: ICloudBackup? {
        if case .older(let backup) = selectedBackup { backup } else { nil }
    }

    /// Turns the iCloud backup on, with the password just chosen, with the wallet being created in it. True when it is on; what goes wrong
    /// is said on a toast.
    private func turnOnBackup() async -> Bool {
        // The connection could have gone since the backup was chosen. (iCloud itself is asked in the save.)
        if let problem = await ICloudBackups.problem(checkingAccount: false) {
            ToastCenter.shared.show(problem.message, kind: problem.toastKind)
            return false
        }
        do {
            try await ICloudBackupManager.shared.turnOn(password: backupPassword, extra: [newWalletEntry])
            return true
        } catch {
            let failure = BackupStoreError(error)
            ToastCenter.shared.show(failure.message, kind: failure.toastKind)
            return false
        }
    }

    /// Puts the wallet being created into the iCloud backup that is on. True when it is in; what goes wrong is said on a toast.
    private func addToBackup() async -> Bool {
        if let problem = await ICloudBackups.problem(checkingAccount: false) {
            ToastCenter.shared.show(problem.message, kind: problem.toastKind)
            return false
        }
        do {
            try await ICloudBackupManager.shared.backUpNow(including: [newWalletEntry])
            return true
        } catch {
            let failure = BackupStoreError(error)
            ToastCenter.shared.show(failure.message, kind: failure.toastKind)
            return false
        }
    }

    private func chooseBackup(_ method: BackupMethod) {
        guard method == .iCloud else {
            backupMethod = method
            return goNext()
        }
        // Said here, not after a password has been typed.
        Task {
            if let problem = await ICloudBackups.problem() {
                ToastCenter.shared.show(problem.message, kind: problem.toastKind)
                return
            }
            // A backup in iCloud already is joined with its password, not given a new one.
            continuesExistingBackup = await ICloudBackupManager.shared.backupDateInICloud() != nil
            existingPasswordAccepted = false
            backupMethod = method
            goNext()
        }
    }

    private func goBack() {
        guard let previous = plan.previous(of: step) else { return }
        if previous == .getStarted && !startsAtGetStarted {
            UIApplication.shared.dismissKeyboard()
            onClose?()
            return
        }
        go(to: previous)
    }

    /// The path was chosen on Get Started (`begin`), and for the import ones what is picked after it says which: the recovery
    /// phrase or the iCloud backups. Set before the move, so the order it is judged by already has the new screen in it.
    private func updateBranch(for newStep: OnboardingStep) {
        switch newStep {
        case .importPhrase: branch = .importPhrase
        case .importBackups: branch = .importBackups
        default: break
        }
    }

    private func go(to newStep: OnboardingStep) {
        UIApplication.shared.dismissKeyboard()
        // The chosen PIN is only kept while it is being confirmed.
        if newStep != .pinConfirm { chosenPin = "" }
        // The backup password is only kept while the two screens that ask for it are in use.
        if newStep != .backupPassword && newStep != .backupPasswordConfirm { backupPassword = "" }
        updateBranch(for: newStep)
        // What a backup held, and the key it gives, are only kept while the wallets are being picked from it.
        if newStep == .getStarted || newStep == .importChoice || newStep == .importBackups { openedBackup = nil }
        // The backups are looked for each time their step is entered, but not again on the way back from the password: they are there.
        if newStep == .importBackups, !(step == .importBackupPassword && backupsContent.isLoaded) { loadBackups() }
        let crossesGetStarted = step == .getStarted || newStep == .getStarted
        if step == .getStarted { visit += 1 }
        entrance = crossesGetStarted ? .none : (plan.isForward(from: step, to: newStep) ? .forward : .back)
        if crossesGetStarted {
            // The gradient only changes between Get Started and the steps: the steps share one.
            withAnimation(OnboardingTiming.gradient) {
                hasGetStartedLook = newStep == .getStarted
            }
        }
        withAnimation(crossesGetStarted ? OnboardingTiming.content : StepTiming.step) {
            step = newStep
        }
    }
}
