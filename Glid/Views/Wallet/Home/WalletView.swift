//
//  WalletView.swift
//  Glid
//
//  Created by Lewis Webber on 25/10/2026.
//

import SwiftUI

/// The wallet screen. It owns the state and gestures (card, pull to refresh, wallet swipe) and lays out the
/// pieces; the pieces themselves live in the views next to it.
struct WalletView: View {
    
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    
    @State private var wallets: [Wallet]
    @State private var selectedIndex = 0
    /// Which of `LoadingStages.settingUpWallet` a wallet's setup is at: its words change as it goes on.
    @State private var setupStage = 0
    /// The transaction whose details are showing in a sheet, if any.
    @State private var selectedTransaction: WalletTransaction?
    /// The wallet whose theme is showing, which trails `selectedIndex` until a swipe has settled.
    /// `previousThemeIndex` is the theme underneath while the new one fades in.
    @State private var themeIndex = 0
    @State private var previousThemeIndex = 0
    /// Counts theme fades, so one that is cut short by the next doesn't take away the theme the next fades from.
    @State private var themeFadeCount = 0

    // Horizontal swipe between wallets. Only the balance moves; the rest of the screen stays put.
    /// Horizontal distance the balance has been dragged, with resistance at the first and last wallet.
    /// Nothing in this view's body may read `swipe.distance`: it changes every frame, and the whole screen
    /// would update with it. The balance pager reads it.
    @State private var swipe = WalletSwipe()
    /// The drag's horizontal translation when it was recognised as a swipe. The drag only starts after the
    /// minimum distance, so subtracting this makes the balance start moving from the finger's position, not jump.
    @State private var swipeOrigin: CGFloat = 0
    /// Where the balance was when the swipe began: not 0 if the last swipe was still settling.
    @State private var swipeStartDistance: CGFloat = 0
    /// True while the current drag is a horizontal swipe between wallets (decided when the drag starts).
    @State private var dragSwipesWallets = false
    /// True from the start of a swipe until it has settled. The wallets pill shows pagination dots meanwhile.
    @State private var isSwipingWallets = false
    /// Waits for `dotsHideDelay` after a swipe ends, then turns the dots back into the pill text.
    @State private var dotsHideTask: Task<Void, Never>?
    /// How long the pagination dots stay after the last swipe. Longer than the swipe's own settle animation,
    /// since the wallet name is already showing at the top.
    private let dotsHideDelay = 0.8
    /// How long the dots show when the wallet screen is entered, long enough to be seen as a hint that the wallets can
    /// be swiped, before the pill turns into its text.
    private let dotsIntroDuration = 1.5
    /// Width of one balance page, i.e. how far a full swipe travels.
    @State private var pageWidth: CGFloat = 400

    /// How many transactions the collapsed card is sized to show.
    private let collapsedTransactionCount = 2

    /// The transactions card hangs off the bottom edge of the screen in the design.
    private let cardBottomOverhang: CGFloat = 60

    /// Where the collapsed card's top edge sits, measured from the top of the screen.
    @State private var collapsedCardTop: CGFloat?
    @State private var isCardExpanded = false
    /// Where the expanded card's top edge sits: right below the Dynamic Island / status bar.
    @State private var expandedCardTop: CGFloat = 0

    // Two sections, on the open display of a folding iPhone in landscape: the transactions on the left of the fold,
    // always in full, and everything else on the right. Other iPhones have no fold, and keep the usual layout.
    /// The fold, in the coordinates of the screen's safe area (which is also where the card drag measures), or nil.
    @State private var fold: CGRect?
    /// Gap between the left section's card and the screen's edges, as on the collapsed card.
    private let splitCardInset = UISettings.spacingXS

    /// The fold the screen is split at, or nil for the usual layout. With no wallets there is nothing to split.
    private var splitFold: CGRect? {
        hasNoWallet ? nil : fold
    }

    /// Whether the card is expanded. When split, the card always shows in full in its own section, and the rest
    /// of the screen behaves as if it were collapsed. Rotating back brings back whatever it was.
    private var cardIsExpanded: Bool {
        isCardExpanded && splitFold == nil
    }

    // Vertical drag that moves the card.
    @State private var dragHeight: CGFloat = 0
    @State private var dragIsVertical: Bool?
    @State private var dragIsBlocked = false
    /// True while a finger is down on `cardDrag`. A `GestureState` goes back to false by itself when the system takes the touch away
    /// (a swipe up from the bottom to go home or to the app switcher, Control Center), which `onEnded` never hears of.
    @GestureState private var cardDragHasFinger = false
    @State private var isListAtTop = true
    /// How tall the top of the expanded card is (its handle and title), measured by `TransactionsView`.
    @State private var cardHeaderHeight: CGFloat = 0

    // Pull to refresh.
    @State private var isRefreshing = false
    /// True once a refresh has taken longer than `DevSettings.stillLoadingAfter`: the title then says so.
    @State private var isStillLoading = false
    /// True while the entrance waits for the wallets (not while a wallet is being set up, which has its own words): the title says it is
    /// loading, as it does for a refresh.
    @State private var entranceIsLoading = false
    /// Counts completed refreshes, to trigger the haptic as the balance updates.
    @State private var refreshCount = 0
    /// Counts refresh releases, to start the ripple from the glow.
    @State private var rippleCount = 0
    /// Counts finished refreshes, to send the ripple back in to the glow.
    @State private var rippleInCount = 0
    /// Raw drag distance needed on release to start a refresh.
    private let refreshThreshold: CGFloat = 200
    /// How far (after resistance) the content rests while refreshing.
    private let refreshHoldDistance: CGFloat = 80
    /// True once the pull has stayed past the threshold for `releaseHintDelay`. Anyone who releases straight
    /// away never sees the "Release to refresh" text.
    @State private var showsReleaseHint = false
    private let releaseHintDelay = 0.2
    /// How much of the pull each layer follows. The balance sits furthest back, the transactions card is closest.
    private let balanceParallax: CGFloat = 0.25
    private let actionsParallax: CGFloat = 0.6
    private let transactionsParallax: CGFloat = 1.0
    /// How much of the card's rise the action buttons and balance follow (on top of their own speeds).
    private let cardRiseParallax: CGFloat = 0.2
    @State private var glowPulse = false

    // Entering the wallet. It plays a finished refresh's ending, from a start where everything is hidden:
    // only the gradient, with the balance at zero.
    /// True until the entrance has played. Hides the balance, top bar, actions and transactions, and holds them
    /// down where a refresh holds them.
    @State private var isEntering = true
    /// Brings the glow up at the start of the entrance, the way a refresh does, so the ending has one to shrink.
    @State private var entranceGlow = false
    /// True while a payment is being signed and sent: the glow shows, like it does while refreshing.
    @State private var sendGlow = false
    /// Counts entrances, to trigger the haptic as the balance animates in.
    @State private var entranceCount = 0
    /// How long the gradient is on its own before the entrance starts.
    private let entranceDelay = 0.15
    /// Whether the wallet is on screen, as opposed to covered by the onboarding. The entrance plays each
    /// time this becomes true.
    private let isRevealed: Bool

    // Overlays: the receive screen and the send screen show over the wallet screen. While one
    // is open the top bar's buttons, wallets pill, balance, actions and transactions blur and fade. The title doesn't:
    // `walletName` shows the overlay's own.
    /// How blurred those are while an overlay is open.
    private let overlayBlurRadius: CGFloat = 10
    /// How visible the wallet screen's content is while an overlay is open (0 hides it, 1 leaves it as it is).
    private let overlayContentOpacityWhenOpen: Double = 0.0
    /// How long the balance, top bar, actions and transactions take to blur and unblur.
    private let overlayBlurDuration = 0.4
    @State private var isReceiveOpen = false
    @State private var isSendOpen = false
    /// The address scanned on this screen, which Send opens with. Cleared when Send closes.
    @State private var scannedAddress: String?

    // Wallet manager. A sheet that rises over the screen like the open transactions card, and covers it the same way.
    @State private var isManagerOpen = false
    /// The wallet the manager is asked to open on the iCloud backup of (the reminder's button).
    @State private var backupRequest: Wallet.ID?
    /// The contact's page, or adding one, that the manager is asked to open on (from a transaction's details), which it takes and clears. Back from there
    /// closes the manager, to the transactions.
    @State private var contactRequest: ContactRequest?
    /// What was chosen in the details, kept while that sheet goes away: the manager opens once it has gone.
    @State private var contactAfterDetails: ContactRequest?
    // The reminder to back a wallet up to iCloud, a sheet that comes up when money arrives in a wallet that has no backup.
    /// The wallet it is up for, if it is up.
    @State private var backupReminderWallet: Wallet?
    /// What "Don't remind me again" in it is set to.
    @State private var reminderOptOut = false
    /// What the money that brought it up is doing, which its first words say.
    @State private var reminderArrival = ReminderArrival.received

    /// How the money that brought the reminder up arrived: still on its way, in a block just now, or a while ago (the wallet wasn't on
    /// screen to be reminded about until now).
    private enum ReminderArrival {
        case arriving, justReceived, received

        /// "Just" for ten minutes.
        static let recently: TimeInterval = 10 * 60
    }
    /// The wallet whose backup its button was tapped for, taken up once the sheet has slid away.
    @State private var reminderBackupWalletID: Wallet.ID?
    /// How far a swipe down has pulled the manager from where it rests.
    @State private var managerDrag: CGFloat = 0
    /// True while something in the manager needs a swipe down for itself: a wallet being dragged into a new place, a list
    /// scrolled away from its top. It mustn't close the manager then.
    @State private var managerBlocksSwipeDown = false
    /// How far the manager has to be pulled down to close when let go, or how far a flick is predicted to carry it.
    private let managerCloseDistance: CGFloat = 100
    private let managerClosePredictedDistance: CGFloat = 300
    /// Called when the profile button is tapped.
    private let onProfile: () -> Void

    /// Pass custom wallets to preview other states, e.g. a wallet with `transactions: []` for none.
    init(
        wallets: [Wallet] = WalletStore.shared.wallets,
        isRevealed: Bool = true,
        onProfile: @escaping () -> Void = {}
    ) {
        _wallets = State(initialValue: wallets)
        self.isRevealed = isRevealed
        self.onProfile = onProfile
    }

    /// True while the current wallet is new, which has a single Add money button in place of the actions and the
    /// transactions card. See `Wallet.isNew`.
    private var isNewWallet: Bool {
        currentWallet?.isNew ?? false
    }

    /// True when there is no wallet at all, whether none was made or its data didn't load. The balance is replaced by
    /// a message with a button back to onboarding, and everything else is hidden.
    private var hasNoWallet: Bool {
        wallets.isEmpty
    }

    /// The wallet on screen, or nil when there are no wallets.
    private var currentWallet: Wallet? {
        wallets.indices.contains(selectedIndex) ? wallets[selectedIndex] : nil
    }

    /// The variant showing: the wallet's, or sky when there are no wallets. While the theme switcher is open this
    /// screen is hidden behind pictures of itself (`themePager`), which show each wallet in its own variant.
    private var activeVariant: ThemeVariant {
        wallets.indices.contains(themeIndex) ? wallets[themeIndex].variant : .sky
    }

    var body: some View {
        // Behind the wallet screen, which is what shows around it once it has zoomed out: near black at the top, fading
        // to the colour of the wallet being edited at the bottom.
        ZStack {
            LinearGradient(
                colors: [backdropTop, (shownVariant ?? activeVariant).darkGradientColor.opacity(backdropTintOpacity), Color(hex: 0x7C7C7C )],
                startPoint: .bottom,
                endPoint: .top
            )
            .background(backdropTop)
            .ignoresSafeArea()

            // Measures the display's corner radius. It is never scaled or moved, so it always sits exactly on the display,
            // where the radius comes out as the device's own.
            GeometryReader { proxy in
                Color.clear
                    .onGeometryChange(for: CGFloat.self) { geometry in
                        // Only iOS 27 can read it. Before that a fixed radius stands in.
                        if #available(iOS 27, *) {
                            return geometry.concentricCornerRadii?.topLeading ?? 0
                        }
                        return Self.fallbackScreenCornerRadius
                    } action: { radius in
                        if radius > 0 { screenCornerRadius = radius }
                    }
            }
            .allowsHitTesting(false)

            // The screen's own frame is the whole display, so that what is masked and scaled is the whole display too.
            // Its insets are then read from the window instead (see `windowSafeInsets`).
            // From the start of the zoom to the end of the zoom back, so it costs nothing the rest of the time.
            if isPreviewMasked {
                // In an overlay, so the previews can't change the size of the screen's layout.
                Color.clear.overlay { themePager.fadesForPrivacy() }
            }

            homeScreen
                // While zoomed out the screen is a skeleton: only the balance keeps its content.
                .environment(\.isSkeleton, isThemeSwitcherOpen)
                .allowsHitTesting(!isThemeSwitcherOpen)
                // Rounded to the device's corners while zoomed out, and from the moment the zoom starts until it has
                // finished. At rest the screen is square, so a screen recording has no rounded edge. The mask is before
                // the scale, so the corners shrink with the screen.
                .mask { screenShape }
                .scaleEffect(previewScale, anchor: UnitPoint(x: 0.5, y: zoomAnchorY))
                // Hidden once the zoom out has finished: what shows then is the picture of it of each wallet, so nothing
                // has to be swapped for the real screen as the themes are swiped. It fades back in as the zoom closes.
                .opacity(isHomeHidden ? 0 : 1)

            // While zoomed out, swiping pages between the wallets, and a tap on the one in the middle closes the
            // switcher.
            if isThemeSwitcherOpen {
                themeSwipeLayer
            }

            walletName

            appearanceButton
                .fadesForPrivacy()
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                .padding(.leading, UISettings.spacingLarge)
                // Centred vertically on the wallet's name.
                .padding(.top, nameTop + UISettings.sizeSmall / 2 - UISettings.sizeMedium / 2)
                .opacity(isThemeSwitcherOpen ? 1 : 0)
                .allowsHitTesting(isThemeSwitcherOpen)
                .accessibilityHidden(!isThemeSwitcherOpen)

            // Up for as long as the switcher is open: it comes up as the screen zooms out and goes as it zooms back.
            if let wallet = editedWallet {
                ThemeEditSheet(
                    wallet: wallet,
                    height: $editSheetHeight,
                    tintColor: (shownVariant ?? wallet.variant).tintColor,
                    onPickTheme: { applyEdit(theme: $0, variant: $0.variant(id: wallet.variant.id)) },
                    onPickVariant: { applyEdit(theme: wallet.theme, variant: $0) },
                    selectedTheme: shownTheme ?? wallet.theme,
                    selectedVariantID: (shownVariant ?? wallet.variant).id,
                    onClose: closeThemeSwitcher
                )
                .fadesForPrivacy()
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom)
                .ignoresSafeArea()
                .offset(y: isThemeSwitcherOpen ? 0 : editSheetHeight)
                .allowsHitTesting(isThemeSwitcherOpen)
                .accessibilityHidden(!isThemeSwitcherOpen)
            }
        }
        .ignoresSafeArea()
    }

    /// The wallet screen itself, which the theme switcher zooms out.
    private var homeScreen: some View {
        // This reader covers the whole display, so the real insets come from the window.
        GeometryReader { proxy in
            let insets = windowSafeInsets
            let screenSize = proxy.size

            // The fold in the content's coordinates, which reach under the safe area.
            let splitFrame = splitFold.map { $0.offsetBy(dx: insets.leading, dy: 0) }
            // Where the content starts and ends across the screen: clear of the side status bar and camera of a
            // folding iPhone, and when split, in the right section. On other iPhones both are 0.
            let contentLeading = windowContentLeading
            let contentTrailing = insets.trailing
            // The sides of the wallet manager, the receive screen and the send screen: no wider than a flow is and centred on the
            // display when it is wider than that, otherwise just clear of the safe area.
            let flowSide = FlowWidth.margin(displayWidth: screenSize.width)
            let flowLeading = max(flowSide, insets.leading)
            let flowTrailing = max(flowSide, insets.trailing)
            // A folding iPhone: split on the open display, or a side status bar on the closed one. Other iPhones
            // have neither, so everything that depends on this is left as it was.
            let isFolding = isFoldingLayout

            mainContent(safeTop: topBarTop, safeBottom: insets.bottom, isFolding: isFolding)
                .padding(.leading, contentLeading)
                .padding(.trailing, contentTrailing)
                // Nothing to tap until the entrance has played, or while the wallet manager covers it.
                .allowsHitTesting(!isEntering && !isManagerOpen)
                // Fade the content out as the card covers it, so it doesn't show through the glass.
                .opacity(1 - coverProgress)
                .opacity(overlayContentOpacity)
                // An overlay doesn't affect the layout, so the expanding card can't push the content around.
                .overlay(alignment: .top) {
                    // A new wallet has no transactions to show, so no card.
                    if !isNewWallet && !hasNoWallet {
                        if let splitFrame {
                            splitTransactions(fold: splitFrame, size: screenSize, safeAreaInsets: insets)
                        } else if let collapsedCardTop {
                            transactionsOverlay(
                                collapsedTop: collapsedCardTop,
                                size: screenSize,
                                safeAreaInsets: insets
                            )
                        }
                    }
                }
                // A faint dim between the wallet screen and an overlay, while one is open: in light mode only, and
                // strongest at the bottom of the screen, fading out by halfway up.
                .overlay {
                    LinearGradient(
                        colors: [.black.opacity(0.1), .black.opacity(0)],
                        startPoint: .bottom,
                        endPoint: .center
                    )
                    .opacity(isOverlayOpen && colorScheme == .light ? 1 : 0)
                    .allowsHitTesting(false)
                }
                // Above the transactions card, so it also catches taps that would reach the card.
                .overlay(alignment: .top) {
                    walletManager(size: screenSize, safeAreaInsets: insets, leading: flowLeading, trailing: flowTrailing)
                }
                .overlay {
                    ReceiveView(
                        wallet: currentWallet,
                        isOpen: isReceiveOpen,
                        // Clear of the title in the top bar, with some room below it.
                        topInset: topBarTop + UISettings.sizeLarge + UISettings.sizeXS,
                        bottomInset: insets.bottom,
                        leadingInset: flowLeading,
                        trailingInset: flowTrailing,
                        onClose: { setReceiveOpen(false) }
                    )
                }
                .overlay {
                    SendView(
                        wallet: currentWallet,
                        isOpen: isSendOpen,
                        topInset: insets.top + UISettings.spacingMedium,
                        bottomInset: insets.bottom,
                        leadingInset: flowLeading,
                        trailingInset: flowTrailing,
                        measuresKeyboardFromTop: isFolding,
                        scannedAddress: scannedAddress,
                        onClose: { setSendOpen(false) },
                        onSent: sendCompleted,
                        onSendingChange: setSendWaiting
                    )
                }
                // A wallet that has just been made: its first sync, shown over the glow while the entrance waits for it. It sits where a
                // step's header does, and takes the white text of the entrance's gradient.
                .overlay(alignment: .topLeading) {
                    if isEntering, let setup = WalletStore.shared.setup {
                        LoadingProgressView(
                            progress: setup.progress.fraction,
                            message: LoadingStages.settingUpWallet.message(at: setupStage),
                            stage: setupStage
                        )
                        .padding(.leading, flowLeading + StepLayout.contentInset)
                        .padding(.trailing, flowTrailing + StepLayout.contentInset)
                        .padding(.top, insets.top + UISettings.spacingXL)
                        .allowsHitTesting(false)
                        .transition(.opacity)
                    }
                }
                .coordinateSpace(.named("wallet"))
                // Pressing and holding anywhere on the screen opens the theme switcher. It is on the screen as a whole, so
                // the buttons, which handle their own touches, don't trigger it; the balance and empty areas do.
                .contentShape(.rect)
                .gesture(
                    LongPressGesture(minimumDuration: switcherLongPressDuration)
                        .onEnded { _ in openThemeSwitcherFromLongPress() }
                )
                // A folding iPhone has no status bar across the top, so its cards would reach the edge of the display and lose
                // their rounded corners: they keep a little clear of it.
                .onChange(of: insets.top + (isFolding ? UISettings.spacingSmall : 0), initial: true) { _, top in
                    expandedCardTop = top
                }
                .onChange(of: screenSize, initial: true) { _, size in
                    fullScreenSize = size
                }
                .onChange(of: insets, initial: true) { _, newInsets in
                    safeInsets = newInsets
                }
                // Read here rather than on appear, where the fold can still be missing. The reader covers the whole
                // display, but the fold is kept in the safe area's coordinates.
                .onChange(of: DuoFold.verticalFold(in: proxy), initial: true) { _, newFold in
                    fold = newFold?.offsetBy(dx: -insets.leading, dy: 0)
                }
        }
        // While the app is hidden for privacy everything on the screen goes (the content, the cards, the wallet manager, the Receive
        // and Send screens) and the background below stays.
        .fadesForPrivacy()
        .background {
            ZStack {
                WalletBackground(
                    themes: hasNoWallet ? [.solid] : wallets.map(\.theme),
                    variants: hasNoWallet ? [.sky] : wallets.map(\.variant),
                    themeIndex: themeIndex,
                    previousThemeIndex: previousThemeIndex,
                    pullProgress: pullProgress,
                    isRefreshing: isRefreshing || entranceGlow || sendGlow,
                    glowPulse: glowPulse,
                    rippleCount: rippleCount,
                    rippleInCount: rippleInCount,
                    blurRadius: backgroundBlur
                )
                // The real screen is hidden once zoomed out, behind pictures of each wallet.
                .environment(\.animatesBackground, !isHomeHidden)
            }
        }
        .simultaneousGesture(cardDrag)
        .onChange(of: cardDragHasFinger) { _, hasFinger in
            if !hasFinger { settleInterruptedDrag() }
        }
        .environment(\.themeVariant, activeVariant)
        .sheet(item: $selectedTransaction, onDismiss: detailsClosed) { transaction in
            // The wallet's own copy, so the sheet shows what arrives while it is open (the price at the time).
            let current = currentWallet?.transactions.first { $0.id == transaction.id } ?? transaction
            TransactionDetailView(
                transaction: current,
                walletName: currentWallet?.name ?? "",
                variant: activeVariant,
                onOpenContact: { contact in
                    contactAfterDetails = .open(contact.id)
                    selectedTransaction = nil
                },
                onAddContact: { address in
                    contactAfterDetails = .add(address: address)
                    selectedTransaction = nil
                }
            )
        }
        .sheet(item: $backupReminderWallet, onDismiss: backupReminderClosed) { wallet in
            PinNoticeSheet(
                variant: wallet.variant,
                icon: .icloud,
                title: "Back up your wallets",
                message: backupReminderMessage(for: wallet),
                checkbox: ("Don't remind me again", $reminderOptOut),
                buttonTitle: "Back up to iCloud",
                onButton: {
                    reminderBackupWalletID = wallet.id
                    backupReminderWallet = nil
                },
                canDragAway: true,
                hasTightBottom: true
            )
        }
        // Closed, at once, when the app goes to the background: see `PrivacyCover`.
        .onChange(of: PrivacyCover.shared.sheetCloseCount) {
            selectedTransaction = nil
            contactAfterDetails = nil
            backupReminderWallet = nil
        }
        // Money arriving in a wallet with no backup, once the screen is calm enough to be asked about it.
        .onChange(of: wallets.contains { $0.hasUnseenReceipt }) { considerBackupReminder() }
        .onChange(of: isCalm) { considerBackupReminder() }
        // The reminder is for the wallet on screen: one that is brought up to date by a swipe to it has it then, not before.
        .onChange(of: currentWallet?.id) { considerBackupReminder() }
        .onChange(of: reminderOptOut) { _, isOn in
            guard let wallet = backupReminderWallet else { return }
            wallet.remindsToBackUp = !isOn
            WalletStore.shared.saveBackupReminder(of: wallet)
        }
        // The theme switcher's swipe is a drag over previews that may all be static, which the display would idle through.
        .holdsFrameRate(isThemeSwitcherOpen)
        // An overlay opening or closing over a static (Color) background is the same: nothing else is ticking to pace it.
        // Only for the animation, and a little longer, as the display takes a moment to wake. Not over an animated
        // background, which redraws every frame anyway.
        .holdsFrameRate(
            whenChanged: isOverlayOpen,
            for: .seconds(overlayBlurDuration + 0.2),
            isEnabled: !backgroundRedrawsEveryFrame
        )
        // The wallet manager has its own: it isn't an overlay, and opens and closes by its own state.
        .holdsFrameRate(
            whenChanged: isManagerOpen,
            for: .seconds(overlayBlurDuration + 0.2),
            isEnabled: !backgroundRedrawsEveryFrame
        )
        // The offline pill sits lower while a full-height sheet is up.
        .onChange(of: cardIsExpanded || isManagerOpen, initial: true) { _, isLowered in
            OfflineIndicator.shared.isLowered = isLowered
        }
        .onChange(of: pausesBackground, initial: true) { _, paused in
            BackgroundClock.shared.setPaused(paused)
        }
        // The refreshes look at the wallet on screen (and any not yet synced), and one that comes on screen gets its own.
        .onChange(of: currentWallet?.id, initial: true) { _, id in WalletStore.shared.focus(on: id) }
        // A wallet made by the onboarding while this screen is behind it.
        .onChange(of: WalletStore.shared.wallets.count) {
            guard adoptNewWallets() else { return }
            // The one being set up (the first of several brought back), else the last made.
            let settingUp = WalletStore.shared.setup.flatMap { setup in wallets.firstIndex { $0.id == setup.walletID } }
            showWalletAtStart(at: settingUp ?? wallets.count - 1)
        }
        .task(id: WalletStore.shared.setup?.walletID) {
            setupStage = 0
            guard WalletStore.shared.setup != nil else { return }
            await LoadingStages.settingUpWallet.advance($setupStage)
        }
        .task(id: isRevealed) {
            if isRevealed {
                await playEntrance()
            } else {
                // Once the onboarding has covered the wallet, put it back to its hidden start, so the entrance plays
                // again next time. (The wallet manager, with the Add wallet flow in it, is a sheet on the screen and doesn't come through
                // here, but it is put away too.)
                try? await Task.sleep(for: .seconds(0.6))
                guard !Task.isCancelled else { return }
                var transaction = Transaction()
                transaction.disablesAnimations = true
                withTransaction(transaction) {
                    isEntering = true
                    entranceGlow = false
                    isManagerOpen = false
                    managerDrag = 0
                }
            }
        }
        // A firm tap as a long press opens the switcher.
        .sensoryFeedback(.impact(flexibility: .soft, intensity: 0.7), trigger: longPressOpenCount)
        // A soft tap when the pull reaches the refresh threshold.
        .sensoryFeedback(.impact(flexibility: .soft), trigger: hasReachedThreshold) { _, reached in reached }
        .task(id: hasReachedThreshold) {
            guard hasReachedThreshold else {
                showsReleaseHint = false
                return
            }
            try? await Task.sleep(for: .seconds(releaseHintDelay))
            guard !Task.isCancelled else { return }
            showsReleaseHint = true
        }
        // A tap as the balance updates.
        // (Keyed on a refresh counter rather than the balance, so switching wallets doesn't trigger it.)
        .sensoryFeedback(.impact(flexibility: .solid, intensity: 0.7), trigger: refreshCount)
        // The same tap as the balance animates in on entering the wallet.
//        .sensoryFeedback(.impact(flexibility: .soft), trigger: entranceCount)
    }

    @ViewBuilder
    private func mainContent(safeTop: CGFloat, safeBottom: CGFloat, isFolding: Bool) -> some View {
        if hasNoWallet {
            unavailableContent
        } else {
            walletContent(safeTop: safeTop, safeBottom: safeBottom, isFolding: isFolding)
        }
    }

    /// With no wallet there is only the message, and a button back to onboarding to make or import one.
    private var unavailableContent: some View {
        VStack(spacing: 0) {
            Spacer(minLength: 0)
            WalletUnavailableView()
            Spacer(minLength: 0)

            PillButton("Set up a wallet", style: .black, size: .large) { setManagerOpen(true) }
                .padding(.horizontal, UISettings.spacingXL)
                .padding(.bottom, windowSafeBottom + UISettings.spacingXS)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .blur(radius: overlayBlur)
    }

    /// The window's bottom safe area. Unlike the one SwiftUI reports, it doesn't grow when the keyboard comes up, which
    /// would push the actions up and squeeze the balance while Send is open.
    private var windowSafeBottom: CGFloat {
        windowSafeInsets.bottom
    }

    /// The window's safe area, which is the device's: it doesn't change with the keyboard, and doesn't depend on the
    /// frame of the view that asks.
    private var windowSafeInsets: EdgeInsets {
        let insets = UIApplication.shared.connectedScenes
            .compactMap { $0 as? UIWindowScene }
            .flatMap(\.windows)
            .first(where: \.isKeyWindow)?
            .safeAreaInsets ?? .zero
        return EdgeInsets(top: insets.top, leading: insets.left, bottom: insets.bottom, trailing: insets.right)
    }

    // What the content is laid out by, from the window's safe area. The home screen and `walletName` read the same ones.

    /// Where the content starts across the screen: clear of a folding iPhone's side status bar and camera, and when
    /// split, in the right section. On other iPhones it is the safe area's leading inset, which is 0.
    private var windowContentLeading: CGFloat {
        splitFold.map { $0.offsetBy(dx: windowSafeInsets.leading, dy: 0).maxX } ?? windowSafeInsets.leading
    }

    /// A folding iPhone: split on the open display, or a side status bar on the closed one.
    private var isFoldingLayout: Bool {
        splitFold != nil || windowSafeInsets.leading != 0 || windowSafeInsets.trailing != 0
    }

    /// Where the top bar starts, from the top of the screen. A folding iPhone gets a gap, as the bar touches the top edge there.
    private var topBarTop: CGFloat {
        windowSafeInsets.top + (isFoldingLayout ? UISettings.spacingLarge : 0)
    }

    private func walletContent(safeTop: CGFloat, safeBottom: CGFloat, isFolding: Bool) -> some View {
        let isSplit = splitFold != nil
        return VStack(spacing: 0) {
            WalletTopBar(buttonsOpacity: 1 - pillFade, buttonsBlur: fadeBlur, onProfile: onProfile)
                .blur(radius: overlayBlur)

            WalletsPill(
                walletCount: wallets.count,
                selectedIndex: selectedIndex,
                isSwiping: isSwipingWallets,
                onOpen: { setManagerOpen(true) }
            )
            .opacity(1 - pillFade)
            .blur(radius: max(overlayBlur, fadeBlur))

            Spacer(minLength: 0).frame(maxHeight: UISettings.sizeXL)

            BalancePager(
                wallets: wallets,
                swipe: swipe,
                selectedIndex: selectedIndex,
                isRevealed: !isEntering,
                pageWidth: $pageWidth
            )
            // When split, the balances sliding out during a swipe stay in their section instead of crossing the fold.
            .clipped(isSplit)
            // The column is nearly full on a folding iPhone's short displays, and the balance would be the first to
            // give when the layout is squeezed (the keyboard coming up), shrinking its digits. Other spacing gives
            // way first instead. 0 is the default priority, so other iPhones are unchanged.
            .layoutPriority(isFolding ? 1 : 0)
            .offset(y: fingerShift * balanceParallax)
            .offset(y: holdOffset * balanceParallax)
            .blur(radius: overlayBlur)

            Spacer(minLength: UISettings.sizeSmall)

            VStack(spacing: UISettings.spacingXS) {
                Group {
                    if isNewWallet {
                        // Nothing to send or scan yet, so the one thing to do is add money.
                        PillButton("Add money to wallet", icon: .plus, style: .black) { setReceiveOpen(true) }
                            // The hint about themes hangs above the button, as an overlay so the balance doesn't move when it goes.
                            .themeHintAbove(isShown: !themeHintDone) {
                                withAnimation(.smooth) { themeHintDone = true }
                            }
                            // Narrower than the screen, like the Get Started buttons. The stack already pads by `spacingXS`.
//                            .padding(.horizontal, UISettings.sizeLarge - UISettings.spacingXS)
                            .padding(.horizontal, UISettings.sizeSmall)
                    } else {
                        WalletActionBar(
                            isSendEnabled: currentWallet?.canSend ?? false,
                            onSend: sendTapped,
                            onReceive: { setReceiveOpen(true) },
                            onScanned: addressScanned
                        )
                    }
                }
                    .opacity(1 - pillFade)
                    .blur(radius: max(overlayBlur, fadeBlur))
                    .offset(y: fingerShift * actionsParallax)
                    .offset(y: holdOffset * actionsParallax)

                // Reserves the collapsed card's space. The visible card is drawn on top in `transactionsOverlay`.
                // When split, the card has its own section, and the actions sit at the bottom instead.
                if !isSplit && !isNewWallet {
                    TransactionsView(
                        transactions: Array((currentWallet?.transactions ?? []).prefix(collapsedTransactionCount)),
                        minimumRows: collapsedTransactionCount
                    )
                        .hidden()
                        .onGeometryChange(for: CGFloat.self) { geometry in
                            geometry.frame(in: .named("wallet")).minY
                        } action: { collapsedCardTop = $0 }
                }
            }
            // The actions have their own section when split, and fill it.
            .padding(.horizontal, isSplit ? 0 : UISettings.spacingXS)
            .padding(.bottom, isSplit || isNewWallet ? windowSafeBottom + UISettings.spacingXS : -cardBottomOverhang)
        }
        .padding(.top, safeTop)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    // MARK: - Send without a balance

    /// Opens Send, or says why it can't be when the wallet has nothing to send.
    private func sendTapped() {
        guard currentWallet?.canSend == true else {
            ToastCenter.shared.show("Not enough balance to send", kind: .warning)
            return
        }
        setSendOpen(true)
    }

    /// Opens Send with the address that was scanned, or says why it can't be when the wallet has nothing to send.
    private func addressScanned(_ address: String) {
        guard currentWallet?.canSend == true else {
            ToastCenter.shared.show("Not enough balance to send", kind: .warning)
            return
        }
        scannedAddress = address
        setSendOpen(true)
    }

    // MARK: - Transactions card

    /// The card's current top edge: the collapsed position, the expanded position, or somewhere between while dragging.
    private func cardTop(collapsedTop: CGFloat) -> CGFloat {
        let base = cardIsExpanded ? expandedCardTop : collapsedTop
        return min(max(base + dragHeight, expandedCardTop), collapsedTop)
    }

    /// 0 when the card is collapsed, 1 when it has reached its expanded position. Always 0 when split, where the
    /// card has its own section and covers nothing.
    private var cardProgress: CGFloat {
        guard splitFold == nil, let collapsedCardTop, collapsedCardTop > expandedCardTop else { return 0 }
        return 1 - (cardTop(collapsedTop: collapsedCardTop) - expandedCardTop) / (collapsedCardTop - expandedCardTop)
    }

    /// 0 when the wallet screen is as it is at rest, 1 when it is covered: by the open transactions card, or by the wallet
    /// manager. What is behind fades out and the balance and actions follow the rise by it, the same for both.
    private var coverProgress: CGFloat {
        max(cardProgress, managerProgress)
    }

    /// How far the card has risen from its collapsed position, or the manager from the bottom of the screen: the same
    /// distance for both, so the balance and actions move the same.
    private var cardRise: CGFloat {
        ((collapsedCardTop ?? expandedCardTop) - expandedCardTop) * coverProgress
    }

    /// The finger-driven vertical movement the parallax layers follow: down while pulling, up while the card rises.
    private var fingerShift: CGFloat {
        fingerPull - cardRise * cardRiseParallax
    }

    /// How the card settles open or closed, after a swipe or a tap.
    private let cardSettleAnimation = Animation.spring(duration: 0.4, bounce: 0.1)

    /// Opens the card with a tap. Not while something else is going on.
    private func openCard() {
        guard !isCardExpanded, !isOverlayOpen, !isManagerOpen, !isEntering, !isRefreshing, !isThemeSwitcherOpen else { return }
        withAnimation(cardSettleAnimation) { isCardExpanded = true }
    }

    private func transactionsOverlay(collapsedTop: CGFloat, size: CGSize, safeAreaInsets: EdgeInsets) -> some View {
        let top = cardTop(collapsedTop: collapsedTop)
        let progress = cardProgress

        return TransactionsView(
            transactions: currentWallet?.transactions ?? [],
            isScrollable: true,
            // Not while the card is being pulled down: the list at its top would stretch down with the finger, on top of
            // the card's own movement.
            isScrollEnabled: isCardExpanded && dragHeight <= 0,
            isExpanded: isCardExpanded,
            handleOpacity: progress,
            bottomInset: cardBottomOverhang + safeAreaInsets.bottom + 16,
            onScrolledToTopChange: { isListAtTop = $0 },
            onHeaderHeightChange: { cardHeaderHeight = $0 },
            explorerURL: currentWallet.flatMap { BlockExplorer.addressURL($0.address) },
            onSelect: { selectedTransaction = $0 },
            onOpen: openCard
        )
        .padding(.horizontal, UISettings.spacingXS * (1 - progress))
        // Clear of the side status bar and camera of a folding iPhone, expanded too. 0 on other iPhones.
        .padding(.leading, safeAreaInsets.leading)
        .padding(.trailing, safeAreaInsets.trailing)
        .frame(height: max(size.height - top + cardBottomOverhang, 0), alignment: .top)
        .opacity(1 - pillFade)
        .opacity(overlayContentOpacity)
        // The wallet manager comes up over it.
        .opacity(1 - managerProgress)
        .blur(radius: max(overlayBlur, fadeBlur))
        .offset(y: top + fingerPull * transactionsParallax)
        .offset(y: holdOffset * transactionsParallax)
    }

    /// The card when split: in full in the left section, from the top of the screen down past the bottom, and always
    /// scrollable. It can't be dragged, and doesn't follow a pull to refresh in the right section, but enters with
    /// the rest of the screen.
    private func splitTransactions(fold: CGRect, size: CGSize, safeAreaInsets: EdgeInsets) -> some View {
        let top = safeAreaInsets.top + splitCardInset
        return TransactionsView(
            transactions: currentWallet?.transactions ?? [],
            isScrollable: true,
            isScrollEnabled: true,
            isExpanded: true,
            bottomInset: cardBottomOverhang + safeAreaInsets.bottom + 16,
            onScrolledToTopChange: { isListAtTop = $0 },
            topLeadingRadius: TransactionsView.concentricRadius(
                screenRadius: screenCornerRadius,
                edgeDistance: min(safeAreaInsets.leading, safeAreaInsets.top) + splitCardInset
            ),
            explorerURL: currentWallet.flatMap { BlockExplorer.addressURL($0.address) },
            onSelect: { selectedTransaction = $0 }
        )
        .frame(width: max(fold.minX - safeAreaInsets.leading - 2 * splitCardInset, 0))
        .frame(height: max(size.height - top + cardBottomOverhang, 0), alignment: .top)
        .padding(.leading, safeAreaInsets.leading + splitCardInset)
        // Placed with padding, not an offset, so the corner can tell how far it is from the screen's edge.
        .padding(.top, top)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .opacity(1 - pillFade)
        .opacity(overlayContentOpacity)
        // The wallet manager comes up over it, and the card goes, like the collapsed one.
        .opacity(1 - managerProgress)
        .blur(radius: max(overlayBlur, fadeBlur))
        .offset(y: holdOffset * transactionsParallax)
    }

    // MARK: - Wallet manager

    /// 1 when the wallet manager is fully up, 0 when it is down. A swipe down moves it back down, and what it covers with it.
    private var managerProgress: CGFloat {
        let travel = max(fullScreenSize.height - expandedCardTop, 1)
        return min(max((isManagerOpen ? 1 : 0) - managerDrag / travel, 0), 1)
    }

    /// The wallet manager: a sheet as tall as the open transactions card, from the top safe area down past the bottom of the
    /// screen. It rises from below the screen and sits where the open card does.
    private func walletManager(size: CGSize, safeAreaInsets: EdgeInsets, leading: CGFloat, trailing: CGFloat) -> some View {
        let travel = max(size.height - expandedCardTop, 0)
        return WalletManagerView(
            wallets: wallets,
            isOpen: isManagerOpen,
            // The sheet reaches `cardBottomOverhang` past the bottom of the screen, so the buttons sit above that too.
            bottomInset: safeAreaInsets.bottom,
            bottomOverhang: cardBottomOverhang,
            blocksSwipeDown: $managerBlocksSwipeDown,
            backupRequest: $backupRequest,
            contactRequest: $contactRequest,
            screenCornerRadius: screenCornerRadius,
            onReorder: reorderWallets,
            onFinishAddWallet: finishAddWallet,
            onRemoveWallet: walletRemoved,
            onClose: { setManagerOpen(false) },
            onChangeTheme: openThemeSwitcher(for:),
            // TODO: For now the way to the Get Started screen, as the profile button is.
            onHomeScreen: onProfile
        )
        // No wider than a flow is, and centred on the display.
        .padding(.leading, leading)
        .padding(.trailing, trailing)
        .frame(height: travel + cardBottomOverhang)
        .offset(y: expandedCardTop + travel * (1 - managerProgress))
    }

    /// A swipe down on the wallet manager: it follows the finger, and closes when let go far or fast enough. Not while a
    /// wallet is being dragged into a new place in it.
    private func dragManager(_ value: DragGesture.Value) {
        if dragIsVertical == nil {
            dragIsVertical = abs(value.translation.height) > abs(value.translation.width)
            dragIsBlocked = managerBlocksSwipeDown
        }
        guard dragIsVertical == true, !dragIsBlocked else { return }
        withAnimation(.interactiveSpring(response: 0.1, dampingFraction: 1)) {
            managerDrag = max(value.translation.height, 0)
        }
    }

    private func finishManagerDrag(_ value: DragGesture.Value) {
        guard dragIsVertical == true, !dragIsBlocked else { return }
        let height = max(value.translation.height, 0)
        let shouldClose = height > managerCloseDistance
            || (height > 0 && value.predictedEndTranslation.height > managerClosePredictedDistance)
        withAnimation(cardSettleAnimation) {
            if shouldClose { isManagerOpen = false }
            managerDrag = 0
        }
    }

    // MARK: - Pull to refresh

    // The content's pull is split in two offsets that are applied separately: the refresh hold and the finger.
    // Each is its own animated value, so a drag that starts while the hold is still animating back doesn't
    // take that animation over (which made the layers snap to their end positions).

    /// How far the content rests down while refreshing. Zero once the card is expanded, so the card doesn't sit low.
    private var holdOffset: CGFloat {
        (isRefreshing || isEntering) && !cardIsExpanded ? refreshHoldDistance : 0
    }

    /// How far the finger pulls the content down, on top of the hold: the drag with rubber-band resistance.
    private var fingerPull: CGFloat {
        isRefreshing ? max(dragPull - refreshHoldDistance, 0) : dragPull
    }

    /// The current drag with rubber-band resistance. Zero when the card is expanded or the drag isn't downwards.
    private var dragPull: CGFloat {
        guard !cardIsExpanded, dragHeight > 0 else { return 0 }
        let limit: CGFloat = 200
        return limit * (1 - exp(-dragHeight / limit))
    }

    /// 0 at rest, 1 once the drag reaches the refresh hold distance. Not capped, and based on the raw drag
    /// rather than the rubber-banded pull, so it keeps growing the further you pull.
    private var pullProgress: CGFloat {
        guard !cardIsExpanded, dragHeight > 0 else { return 0 }
        return dragHeight / refreshHoldDistance
    }

    /// True while the pull is past the point where releasing starts a refresh.
    private var hasReachedThreshold: Bool {
        !cardIsExpanded && !isRefreshing && dragHeight > refreshThreshold
    }

    /// How much faster the pull fades out the pill and top bar buttons than the threshold alone would.
    private let pullFadeSpeed: CGFloat = 2

    /// How blurred the faded-out items are once fully faded. They blur as they fade out and unblur as they fade in.
    private let fadeBlurRadius: CGFloat = 10

    /// The blur those get right now, following `pillFade`.
    private var fadeBlur: CGFloat {
        fadeBlurRadius * pillFade
    }

    /// 0 at rest, 1 once the pull reaches 1/1.5 of the refresh threshold (and while refreshing).
    /// Fades out the wallets pill and the top bar's profile and stats buttons.
    private var pillFade: CGFloat {
        if isRefreshing || isEntering { return 1 }
        guard !cardIsExpanded, dragHeight > 0 else { return 0 }
        return min(dragHeight / refreshThreshold * pullFadeSpeed, 1)
    }

    /// The status text `walletName` shows at rest: the current wallet's name, unless refreshing or the release hint is showing.
    private var title: String {
        if isEntering { return entranceIsLoading ? (isStillLoading ? "Still loading..." : "Loading...") : "" }
        if isRefreshing { return isStillLoading ? "Still loading..." : "Loading..." }
        return hasReachedThreshold && showsReleaseHint ? "Release to refresh" : currentWallet?.name ?? ""
    }

    /// The title between the profile and stats buttons, for the whole screen. It is drawn here, in front of everything,
    /// and not in the top bar, so it is the same view whatever is showing: it never moves, changes size, or gets blurred
    /// by an overlay, and a change of text fades out and in.
    ///
    /// It is the title of the overlay that is open (see `overlayTitle`), or at rest the status text. While the theme
    /// switcher is open it is the name of the wallet nearest the middle: it stays put while the previews slide, and fades
    /// to the next wallet's name as that preview passes halfway.
    private var walletName: some View {
        let text: String
        if isPreviewMasked {
            let nearest = themePitch > 0 ? editIndex - Int((themeDrag / themePitch).rounded()) : editIndex
            text = appearanceNotice ?? (wallets.indices.contains(nearest) ? wallets[nearest].name : "")
        } else {
            text = overlayTitle ?? title
        }
        return FadingText(text)
            .appFont(.small)
            .textCase(.uppercase)
            .lineLimit(1)
            .foregroundStyle(.white.opacity(0.5))
            .frame(maxWidth: .infinity)
            .frame(height: UISettings.sizeLarge)
            .padding(.leading, windowContentLeading)
            .padding(.trailing, windowSafeInsets.trailing)
            // Not blurred or faded with an overlay: it is the overlay's title too. Only a sheet over the screen (the open transactions card, the wallet manager) fades it.
            .opacity(1 - coverProgress)
            .fadesForPrivacy()
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
            .padding(.top, topBarTop)
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }

    /// The refresh always ends the same way, whether the fetch worked or not: the ring comes back in, and the
    /// glow, pill and title settle. `isRefreshing` can't stay true, or swiping and the switcher stay locked.
    /// A failed fetch leaves the balances as they were, and skips the success haptic.
    private func refresh() async {
        startGlowPulse()

        // With no connection there is nothing to wait for: the ring has its moment and the wallet keeps its last known balance.
        if DevSettings.dataSource == .live,
           !NetworkMonitor.shared.requireConnection("You're offline. Your balance will update when you're back.") {
            try? await Task.sleep(for: minimumRefreshDuration)
            await settleIntoPlace(priceChange: nil)
            return
        }

        let started = ContinuousClock.now
        // A refresh that takes a while says so, instead of looking stuck. Cancelled as soon as the fetch is done.
        let stillLoading = Task {
            try? await Task.sleep(for: .seconds(DevSettings.stillLoadingAfter))
            guard !Task.isCancelled else { return }
            isStillLoading = true
        }
        // Not waited for beyond 12 seconds: a slow server would hold the screen, so the numbers update when it is done. "Still
        // loading..." (`DevSettings.stillLoadingAfter`) covers the wait in between.
        async let synced: Void = WalletStore.shared.refresh(waitingAtMost: .seconds(12))
        // The mock's price moves at random. A real wallet's dollar balance comes from the real price, set by the refresh.
        let priceChange = DevSettings.dataSource == .mock ? try? await fetchPriceChange() : nil
        await synced

        // However quick the fetch is, the outgoing ring gets time to spread before the ring comes back in.
        let elapsed = ContinuousClock.now - started
        if elapsed < minimumRefreshDuration {
            try? await Task.sleep(for: minimumRefreshDuration - elapsed)
        }
        // Counted up to here, as it is how long "Loading..." has been on screen.
        stillLoading.cancel()
        // Slow is told apart from failed: a server that is slow to answer isn't an error, and the balance still updates when it does.
        // A server that says it has had too many requests is told apart from one that is slow: all there is to do is wait.
        if WalletStore.shared.lastRefreshWasSlow || WalletStore.shared.lastRefreshFailed, ChainServers.isBusyNow {
            ToastCenter.shared.show("The network is busy right now. Your balance will update when it isn't.", kind: .warning)
        } else if WalletStore.shared.lastRefreshWasSlow {
            ToastCenter.shared.show("The network is slow to answer. Your balance will update when it does.", kind: .warning)
        } else if WalletStore.shared.lastRefreshFailed {
            ToastCenter.shared.show("Couldn't refresh. Try again in a moment.")
        }

        await settleIntoPlace(priceChange: priceChange)

        // What the refresh found in the history comes in once the screen has settled, so the new row is seen sliding in
        // rather than being there already.
        try? await Task.sleep(for: .seconds(transactionsRevealDelay))
        withAnimation(.smooth) { WalletStore.shared.showLatestOfAll() }
    }

    /// How long, in seconds, after a refresh starts to settle (which takes 0.8) its new transactions slide in.
    private let transactionsRevealDelay = 0.7

    /// Makes the glow swell and shrink while a fetch is under way. `settleIntoPlace` stops it.
    private func startGlowPulse() {
        withAnimation(.easeInOut(duration: 0.8).repeatForever(autoreverses: true)) {
            glowPulse = true
        }
    }

    /// Returns once the app is not behind the PIN screen (at once, if it never was). The entrance starts at launch whatever the PIN
    /// screen, so the wait for the network goes on behind it; only what is seen of the wallet coming in is held until the PIN screen has gone.
    private func waitUntilUnlocked() async {
        while AppLock.shared.isLocked, !Task.isCancelled {
            try? await Task.sleep(for: .milliseconds(50))
        }
    }

    /// Plays the entrance: after a moment of just the gradient, the glow comes up while the balances are fetched,
    /// and then the ending of a refresh follows.
    /// The longest a wallet being set up is waited for: the first scan's own limit for a server (`WalletEngine.firstScanTimeLimit`). It was
    /// 30 seconds, and a wallet of 94 transactions took 83 on the public servers (2026-12-13), so the setup ended and the wallet came in empty.
    private static let setupWaitLimit = Duration.seconds(150)

    private func playEntrance() async {
        guard isEntering else { return }
        // With no wallet the error screen is shown as it is: no glow, and nothing to fetch or count up.
        if hasNoWallet {
            var transaction = Transaction()
            transaction.disablesAnimations = true
            withTransaction(transaction) { isEntering = false }
            return
        }
        try? await Task.sleep(for: .seconds(entranceDelay))
        guard !Task.isCancelled else { return }
        withAnimation(.smooth(duration: 0.3)) { entranceGlow = true }
        // The glow pulses while the balances are fetched, like it does while refreshing.
        startGlowPulse()

        // The balances come first. The hidden balance is made of zeros with as many digits as the real one, so it
        // keeps its width as it counts up. That means the real balance has to be in place before it is revealed.
        // It is set here, while everything is still hidden, so nothing shows the change.
        // A real wallet is brought up to date first, but not waited for beyond a few seconds: the numbers update on their own
        // when it finishes. (The mock has nothing to wait for.)
        // A wallet that was just imported isn't shown empty while its money is fetched, so it is waited for longer, with the glow
        // showing that something is happening.
        // A wallet that was just made is waited for just as long, with its setup on screen (`LoadingProgressView`).
        let isSettingUp = WalletStore.shared.setup != nil
        // The wait says it is loading, and "Still loading..." once it has gone on for a while, so nobody thinks it is stuck.
        entranceIsLoading = !isSettingUp
        let stillLoading = Task {
            try? await Task.sleep(for: .seconds(DevSettings.stillLoadingAfter))
            guard !Task.isCancelled else { return }
            isStillLoading = true
        }
        await WalletStore.shared.refresh(
            waitingAtMost: isSettingUp ? Self.setupWaitLimit : WalletStore.shared.hasUnsyncedWallets ? .seconds(30) : .seconds(4)
        )
        stillLoading.cancel()
        entranceIsLoading = false
        // Fetched behind the PIN screen if there is one, so there is no longer to wait once it has gone: but the wallet doesn't come in
        // behind it.
        await waitUntilUnlocked()
        guard !Task.isCancelled else { return }
        if let setup = WalletStore.shared.setup {
            // At 100% for a moment, so it is seen to be done, then the screen fades away before the entrance settles.
            setup.progress.report(1)
            try? await Task.sleep(for: LoadingProgressView.doneHold)
            guard !Task.isCancelled else { return }
            withAnimation(LoadingProgressView.fade) { WalletStore.shared.endSetup() }
            try? await Task.sleep(for: .seconds(LoadingProgressView.fadeDuration))
        }
        // Everything is still hidden, so what the sync found in the history is set without sliding in.
        WalletStore.shared.showLatestOfAll()
        // The real balances came with the refresh above (a failed or slow one is the note in the balance's place and the toast below). The mock has no network,
        // so it makes its own short wait, for the entrance to feel as it does with one.
        if DevSettings.dataSource == .mock, let balances = try? await fetchBalances() {
            guard !Task.isCancelled else { return }
            applyBalances(balances)
        }
        // A wallet that couldn't be synced (no connection, or a server that wouldn't answer) shows a note in place of its balance, as
        // the screen would otherwise be empty, and says so once it has settled.
        // A wallet that wasn't looked at (it waits until it is on screen) shows the note too, but is no failure to say anything about.
        for wallet in WalletStore.shared.wallets where !wallet.hasSynced { wallet.showsBalanceBeforeSync = true }
        let unsynced = WalletStore.shared.walletsToRefresh().filter { !$0.hasSynced }
        await settleIntoPlace(priceChange: nil)
        if !unsynced.isEmpty {
            ToastCenter.shared.show(
                NetworkMonitor.shared.isOffline
                    ? "You're offline. Your balance will show when you're back online."
                    : ChainServers.isBusyNow
                        ? "The network is busy right now. Your balance will show when it isn't."
                        : "Couldn't load your balance yet. Pull down to try again later.",
                kind: .warning
            )
        }
    }

    /// The ending a finished refresh and the entrance share: a ring comes back in to the glow, then the balances,
    /// glow, pill, title, actions and transactions all settle into place together.
    /// `priceChange` is the refresh's new price; the entrance has none, and its balance counts up from zero instead.
    private func settleIntoPlace(priceChange: Decimal?) async {
        // The ring starts back in a little before the balance updates, so it arrives with it.
        rippleInCount += 1
        try? await Task.sleep(for: .seconds(0.3))

        // Entering with several wallets: the pill appears as dots, a hint that they can be swiped between, and turns
        // into its text after a moment. A swipe in the meantime takes over (it cancels this task).
        if isEntering && wallets.count > 1 {
            dotsHideTask?.cancel()
            isSwipingWallets = true
            dotsHideTask = Task {
                try? await Task.sleep(for: .seconds(dotsIntroDuration))
                guard !Task.isCancelled, !dragSwipesWallets else { return }
                isSwipingWallets = false
            }
        }

        withAnimation(.smooth(duration: 0.8)) {
            if let priceChange {
                applyPriceChange(priceChange)
                refreshCount += 1
            }
            if isEntering { entranceCount += 1 }
            isRefreshing = false
            isStillLoading = false
            isEntering = false
            entranceGlow = false
            glowPulse = false
        }
    }

    /// The least time a refresh takes, so a fast fetch doesn't cut the ripple short or flash "Loading...".
    private let minimumRefreshDuration = Duration.seconds(0.9)

    /// How long, in seconds, the mock fetch takes. Anything under `minimumRefreshDuration` is padded to it.
    private let mockFetchDuration: ClosedRange<Double> = 0.3...3.0

    /// Fetches how much the BTC price has moved: new price divided by the price the balances were last worked out at.
    /// Mocked for now: a random move of up to 2% either way, after a random delay like a real network request.
    /// With a real fetch this becomes the BTC price itself, and `applyPriceChange` sets each wallet's
    /// `balanceUSD` to its `balanceBTC` times that price. (The mock balances in `wallets.json` don't match their
    /// BTC amounts at any real price, so they would need correcting first.)
    private func fetchPriceChange() async throws -> Decimal {
        try await Task.sleep(for: .seconds(Double.random(in: mockFetchDuration)))
        return Decimal(1 + Double.random(in: -0.02...0.02))
    }

    /// How long, in seconds, the mock balance fetch at launch takes.
    private let mockBalanceFetchDuration: ClosedRange<Double> = 0.01...1.0

    /// Every wallet's balance in US dollars, by wallet id, when the wallet is entered. Only for the mock: after a short delay like a network
    /// request it gives back the balances the wallets already have. The real ones come from `WalletStore.refresh` (a wallet that couldn't
    /// be synced shows a note and a toast says so).
    private func fetchBalances() async throws -> [String: Decimal] {
        try await Task.sleep(for: .seconds(Double.random(in: mockBalanceFetchDuration)))
        return Dictionary(uniqueKeysWithValues: wallets.map { ($0.id, $0.balanceUSD) })
    }

    /// Sets each wallet's balance to the fetched one. Wallets the fetch didn't mention keep theirs.
    private func applyBalances(_ balances: [String: Decimal]) {
        for wallet in wallets {
            if let balance = balances[wallet.id] {
                wallet.balanceUSD = balance
            }
        }
    }

    /// Moves every wallet's balance with the price, not only the one on screen, so switching wallets afterwards
    /// doesn't show a stale balance.
    private func applyPriceChange(_ change: Decimal) {
        for wallet in wallets {
            var newBalance = wallet.balanceUSD * change
            var roundedBalance = Decimal()
            NSDecimalRound(&roundedBalance, &newBalance, 2, .plain)
            wallet.balanceUSD = roundedBalance
        }
    }

    // MARK: - Overlays

    /// Whether the receive screen or the send screen is showing over the wallet screen. (The wallet manager isn't one of
    /// these: it covers the screen like the open transactions card, see `coverProgress`.)
    private var isOverlayOpen: Bool {
        isReceiveOpen || isSendOpen
    }

    /// Whether the animated background slows to a stop: while something covers most of it (an overlay, the open
    /// transactions card, or the wallet manager). Not in the theme switcher, whose previews move by the same clock.
    private var pausesBackground: Bool {
        (isOverlayOpen || cardIsExpanded || isManagerOpen) && !isThemeSwitcherOpen
    }

    /// The title the open overlay gives the screen, shown by `walletName`: nil when no overlay is open (the wallet's own
    /// status text shows), and an empty string for an overlay with no title, which fades the title out. A new overlay
    /// adds its case here.
    private var overlayTitle: String? {
        if isReceiveOpen { return "Receive" }
        if isSendOpen { return "" }
        return nil
    }

    /// The opacity the content gets right now. It fades along with the blur.
    private var overlayContentOpacity: Double {
        isOverlayOpen ? overlayContentOpacityWhenOpen : 1
    }

    /// The blur those get right now: none normally, `overlayBlurRadius` while an overlay is open.
    private var overlayBlur: CGFloat {
        isOverlayOpen ? overlayBlurRadius : 0
    }

    /// Whether the background on screen is redrawn every frame (an animated theme, unless Reduce Motion is on), which
    /// already keeps the display awake. While it fades into another theme, either one counts. The clock takes longer to
    /// settle after a pause (`BackgroundClock.settleDuration`) than an overlay takes to open or close, so the redraws
    /// last through the animation.
    private var backgroundRedrawsEveryFrame: Bool {
        guard !hasNoWallet, !reduceMotion else { return false }
        return wallets[themeIndex].theme.kind.isAnimated || wallets[previousThemeIndex].theme.kind.isAnimated
    }

    /// The blur the background gets right now: while an overlay is open, the one the theme asks for
    /// (`Theme.Kind.coveredBlurRadius`), the stronger of the two while one theme fades into another.
    private var backgroundBlur: CGFloat {
        guard isOverlayOpen, !hasNoWallet else { return 0 }
        return max(wallets[themeIndex].theme.kind.coveredBlurRadius, wallets[previousThemeIndex].theme.kind.coveredBlurRadius)
    }

    private func setReceiveOpen(_ isOpen: Bool) {
        withAnimation(.smooth(duration: overlayBlurDuration)) {
            isReceiveOpen = isOpen
        }
    }

    /// The glow and ripples for the wait while a payment is signed and sent, which end the way a refresh does: the ring comes
    /// back in to the glow, which then settles away.
    private func setSendWaiting(_ isWaiting: Bool) {
        if isWaiting {
            withAnimation(.smooth(duration: 0.3)) { sendGlow = true }
            rippleCount += 1
            startGlowPulse()
            return
        }
        Task {
            rippleInCount += 1
            try? await Task.sleep(for: .seconds(0.3))
            withAnimation(.smooth(duration: 0.8)) {
                sendGlow = false
                glowPulse = false
            }
        }
    }

    /// Shows the payment just sent in the wallet's transactions as pending, once the send screen has mostly closed so the new row
    /// is seen coming in, sliding in. A real wallet already knows of its payment (it was sent, and synced), so it only shows what
    /// it knows, and the balance moves with it. The mock makes a row up.
    private func sendCompleted(to address: String, amountUSD: Decimal) {
        guard let wallet = currentWallet else { return }
        if DevSettings.dataSource == .live {
            Task {
                try? await Task.sleep(for: .seconds(overlayBlurDuration))
                withAnimation(.smooth) { WalletStore.shared.showLatest(of: wallet) }
            }
            return
        }
        let transaction = WalletTransaction(
            id: UUID().uuidString,
            kind: .sent,
            address: address,
            date: .now,
            amountUSD: amountUSD,
            status: .pending
        )
        Task {
            try? await Task.sleep(for: .seconds(overlayBlurDuration))
            withAnimation(.smooth) { wallet.add(transaction) }
        }
    }

    // TODO: Closing the send screen while it is still opening makes the wallet content's opacity jump (from about 0.7
    // to 1) instead of fading back; the blur is smooth. Not caused by the scanner cover, the keyboard's safe area or
    // the focus timing (all tried). Not yet checked whether the receive screen does the same.
    private func setSendOpen(_ isOpen: Bool) {
        withAnimation(.smooth(duration: overlayBlurDuration)) {
            isSendOpen = isOpen
        }
        if !isOpen { scannedAddress = nil }
    }

    // MARK: - Opening the theme switcher by hand

    /// How long the screen has to be held before the theme switcher opens.
    private let switcherLongPressDuration = 0.4
    /// Counts openings by long press, to trigger the haptic.
    @State private var longPressOpenCount = 0

    // MARK: - Theme switcher

    // The timings are in `ThemeSwitcherTiming`.

    /// Whether the screen is zoomed out into previews of the wallets, to edit their themes. Opened by a long press.
    @State private var isThemeSwitcherOpen = false
    /// Whether the app follows the device's light or dark setting, or is always one of them. Picked with the button at
    /// the top left of the switcher; `ContentView` applies it.
    @AppStorage(AppAppearance.storageKey) private var appearance = AppAppearance.system
    /// True once the person has closed the hint about themes on a new wallet, or changed a theme: it is never shown again.
    @AppStorage(ThemeHint.storageKey) private var themeHintDone = false
    /// The variant whose colours the backdrop behind the zoomed-out screen and the edit sheet's tint show. It is set
    /// along with each change of the middle wallet or of its variant, in the same animation, so the colours fade as
    /// the new wallet slides in or the new variant fades in, and not after. Nil until the switcher has been opened.
    @State private var shownVariant: ThemeVariant?
    /// The theme the edit sheet's tabs and thumbnails show, set in the same places and animations as `shownVariant`.
    @State private var shownTheme: Theme?
    /// The backdrop's colour at the top, which the variant's colour at the bottom is laid over.
    private let backdropTop = Color(hex: 0x000000)
    /// How strong the backdrop's colour is over that.
    private let backdropTintOpacity = 0.8
    /// The wallet in the middle of the previews, whose theme and variant the sheet shows and changes. Starts as the
    /// wallet on screen, and swiping moves it. Choices are applied to the wallet as they are made, so they are saved.
    @State private var editIndex = 0
    /// The theme and variant the middle wallet had before the last choice, kept under the new ones while they fade in.
    @State private var previousPreviewTheme: Theme?
    @State private var previousPreviewVariant: ThemeVariant?
    /// How far a swipe has moved the previews sideways. They all move together, one wallet to a preview.
    @State private var themeDrag: CGFloat = 0
    /// True while a swipe settles on a wallet, when further swipes and taps are ignored.
    @State private var isPagingThemes = false
    /// True from the zoom out finishing until the zoom back starts: the real screen is hidden, as the pictures of
    /// it of each wallet are all that shows.
    @State private var isHomeHidden = false
    /// How far the new variant has faded in over the one it replaces: 0 when just tapped, 1 when done.
    @State private var variantBlend: Double = 1
    /// Whether the screen is rounded to the device's corners: from the zoom starting until it has finished.
    @State private var isPreviewMasked = false
    /// The appearance's name, shown in place of the wallet's name for a moment after the appearance button is tapped.
    @State private var appearanceNotice: String?
    @State private var appearanceNoticeTask: Task<Void, Never>?
    /// The save of each wallet's new look (by wallet id), waiting for the fade to end (`applyEdit`). One for each wallet, so a choice on one
    /// wallet never cancels the save of another's.
    @State private var appearanceSaveTasks: [String: Task<Void, Never>] = [:]
    /// How long after the fade the look is saved: a moment for the last frames to be drawn.
    private let appearanceSaveDelay = 0.1
    /// True from the moment the switcher starts closing until it has closed, so a second tap does nothing.
    @State private var isThemeSwitcherClosing = false
    /// How tall the sheet to change the theme and variant is, as measured from its content. The preview takes the room
    /// above it.
    @State private var editSheetHeight: CGFloat = 0
    /// The whole screen's size, safe areas included, and the safe areas themselves.
    @State private var fullScreenSize: CGSize = .zero
    @State private var safeInsets = EdgeInsets()
    /// The radius of the device's display corners, as the wallet screen (which covers it) resolves them.
    @State private var screenCornerRadius: CGFloat = 0
    /// The display's corner radius where it can't be measured (before iOS 27): that of an iPhone 16 Pro, so the zoomed-out
    /// screen is rounded, a little off on other phones.
    private static let fallbackScreenCornerRadius: CGFloat = 62

    private var screenHeight: CGFloat { fullScreenSize.height }

    /// The shape the screen is cut to: the device's corners while zoomed out, or all of it when at rest.
    @ViewBuilder
    private var screenShape: some View {
        if isPreviewMasked, screenCornerRadius > 0 {
            RoundedRectangle(cornerRadius: screenCornerRadius, style: .continuous)
        } else if isPreviewMasked {
            ConcentricRectangle()
        } else {
            Rectangle()
        }
    }

    /// The top of the wallet's name's text, from the top of the screen: centred in the top bar's height.
    private var nameTop: CGFloat {
        topBarTop + (UISettings.sizeLarge - UISettings.sizeSmall) / 2
    }

    /// Where the top of the preview is, from the top of the screen: a gap below the wallet's name.
    private var previewTop: CGFloat {
        nameTop + UISettings.sizeSmall + UISettings.spacingLarge
    }

    /// Goes to the next appearance, and shows its name where the wallet's name is for a moment.
    private func changeAppearance() {
        appearance = appearance.next
        appearanceNotice = "Appearance: \(appearance.title)"
        appearanceNoticeTask?.cancel()
        appearanceNoticeTask = Task { @MainActor in
            try? await Task.sleep(for: .seconds(ThemeSwitcherTiming.appearanceNoticeDuration))
            guard !Task.isCancelled else { return }
            appearanceNotice = nil
        }
    }

    /// A small circle at the top left that goes round the app's appearance (system, light, dark), with just its icon.
    private var appearanceButton: some View {
        PillButton(accessibilityLabel: "Appearance: \(appearance.title)", size: .medium, action: changeAppearance) {
            // The icon swaps with a blur when the appearance changes.
            ZStack {
                appearance.icon
                    .id(appearance)
                    .transition(.blurReplace)
            }
            .animation(.smooth(duration: ThemeSwitcherTiming.themeChangeDuration), value: appearance)
        }
        .sized(width: UISettings.sizeMedium)
        // Tinted by the variant that is showing.
        .environment(\.themeVariant, shownVariant ?? activeVariant)
    }

    /// The gap between the bottom of the zoomed-out screen and the top of the edit sheet. A larger gap gives a smaller
    /// screen.
    private let sheetGap = UISettings.spacingLarge

    /// How far the screen is scaled down once zoomed out: the preview fills the room between its top and the edit sheet,
    /// with a small gap above the sheet. A taller sheet means a smaller screen.
    private var zoomedOutScale: CGFloat {
        guard screenHeight > 0 else { return 1 }
        let room = screenHeight - previewTop - editSheetHeight - sheetGap
        return max(room / screenHeight, 0.3)
    }

    /// The scale now: 1 at rest, and `zoomedOutScale` while the switcher is open.
    private var previewScale: CGFloat {
        isThemeSwitcherOpen ? zoomedOutScale : 1
    }

    /// The point the zoom scales about, as a fraction of the screen's height. Scaling about this one point is all it
    /// takes: it is where the top of the screen has to end up, divided by how much it shrinks, so the screen's top
    /// edge lands on `previewTop` with no offset to move it. It doesn't change during the zoom, so a single scale
    /// animation carries the whole screen, which stays one flat picture of itself.
    private var zoomAnchorY: CGFloat {
        let shrink = 1 - zoomedOutScale
        guard screenHeight > 0, shrink > 0 else { return 0 }
        return previewTop / shrink / screenHeight
    }

    /// Opens the theme switcher with a tap of haptic feedback. Not while another overlay is open, while refreshing, or
    /// while the transactions card is expanded over the screen.
    private func openThemeSwitcherFromLongPress() {
        guard !hasNoWallet, !isOverlayOpen, !isManagerOpen, !isRefreshing, !isEntering, !isThemeSwitcherOpen,
              !cardIsExpanded else { return }
        longPressOpenCount += 1
        zoomOutToThemeSwitcher(at: selectedIndex)
    }

    /// Opens the theme switcher on a wallet picked in the wallet manager, which closes as the screen zooms out. The
    /// wallet becomes the one on screen, with its balance already in place and its theme fading in as the zoom plays.
    private func openThemeSwitcher(for wallet: Wallet) {
        guard let index = wallets.firstIndex(where: { $0.id == wallet.id }),
              !isRefreshing, !isEntering, !isThemeSwitcherOpen else { return }
        if index != selectedIndex {
            // Not animated, or the balances would slide across to the wallet.
            var transaction = Transaction()
            transaction.disablesAnimations = true
            withTransaction(transaction) { selectedIndex = index }
            fadeTheme(to: index)
        }
        setManagerOpen(false)
        zoomOutToThemeSwitcher(at: index)
    }

    /// Zooms the screen out into the previews of the wallets, with the one at `index` in the middle.
    private func zoomOutToThemeSwitcher(at index: Int) {
        // The previews start from that wallet before they are drawn or animated. Set inside the zoom
        // instead, the middle one is first placed by the wallet left over from last time, and then slides to the
        // wallet's as the zoom plays.
        editIndex = index
        // Straight to the wallet's colours: not a fade from those of the last wallet edited.
        var transaction = Transaction()
        transaction.disablesAnimations = true
        withTransaction(transaction) {
            shownVariant = wallets[index].variant
            shownTheme = wallets[index].theme
        }
        previousPreviewTheme = nil
        previousPreviewVariant = nil
        variantBlend = 1
        themeDrag = 0
        isPreviewMasked = true
        withAnimation(.smooth(duration: ThemeSwitcherTiming.openDuration)) {
            isThemeSwitcherOpen = true
        } completion: {
            // The picture of the screen underneath has been the same size all along, so taking the real screen away
            // now changes nothing on show.
            guard isThemeSwitcherOpen else { return }
            var transaction = Transaction()
            transaction.disablesAnimations = true
            withTransaction(transaction) { isHomeHidden = true }
        }
    }

    /// The wallet in the middle of the previews, or nil when there are none.
    private var editedWallet: Wallet? {
        wallets.indices.contains(editIndex) ? wallets[editIndex] : nil
    }

    /// How far apart the previews are on the full-size screen, so that once zoomed out the gap between them is
    /// `UISettings.spacingXL`.
    private var themeSpacing: CGFloat {
        fullScreenSize.width + UISettings.spacingXL / zoomedOutScale
    }

    /// How far apart the previews are once zoomed out: one preview's width and a gap.
    private var themePitch: CGFloat {
        fullScreenSize.width * zoomedOutScale + UISettings.spacingXL
    }

    /// How many previews each side of the middle one have their background moving, and how many are drawn.
    private let themePreviewsAnimated = 2
    private let themePreviewsDrawn = 3

    /// A picture of the wallet screen of each wallet, side by side, in the wallet's own theme. While the switcher is open
    /// these are all that shows; the real wallet screen is hidden over the one in the middle.
    private var themePager: some View {
        ZStack {
            // Only the wallets near the middle one are drawn, however many there are: one more each side than are
            // animated, so a wallet is already drawn when it comes into the range that is.
            ForEach(Array(wallets.enumerated()).filter { abs($0.offset - editIndex) <= themePreviewsDrawn }, id: \.element.id) { index, wallet in
                ThemePreviewScreen(
                    theme: wallet.theme,
                    variant: wallet.variant,
                    // What the last choice replaced fades out under the new one, on the wallet in the middle.
                    previousTheme: index == editIndex ? previousPreviewTheme : nil,
                    previousVariant: index == editIndex ? previousPreviewVariant : nil,
                    blend: index == editIndex ? variantBlend : 1,
                    wallet: wallet,
                    // The previews further off to the sides are too far away to see move. Two each side, so that after a
                    // swipe the next one along is already moving instead of starting as it comes in.
                    animatesBackground: abs(index - editIndex) <= themePreviewsAnimated,
                    safeTop: topBarTop,
                    leadingInset: windowContentLeading,
                    trailingInset: windowSafeInsets.trailing,
                    safeBottom: windowSafeBottom,
                    cardBottomOverhang: cardBottomOverhang,
                    transactionCount: collapsedTransactionCount,
                    splitFold: splitFold.map { $0.offsetBy(dx: windowSafeInsets.leading, dy: 0) },
                    safeLeading: windowSafeInsets.leading,
                    cardTop: windowSafeInsets.top + splitCardInset,
                    screenCornerRadius: screenCornerRadius
                )
                    .frame(width: fullScreenSize.width, height: fullScreenSize.height)
                    .mask { screenShape }
                    // Every one zooms with the wallet screen, and the row zooms as one: the distance between
                    // neighbours is scaled along with them. Fully zoomed in, a neighbour is a screen's width away,
                    // just off the display, so it never overlaps the middle one as it zooms out from there.
                    .scaleEffect(previewScale, anchor: UnitPoint(x: 0.5, y: zoomAnchorY))
                    .offset(x: CGFloat(index - editIndex) * themeSpacing * previewScale + themeDrag)
            }
        }
        .allowsHitTesting(false)
    }

    /// Swiping the previews left or right to the next or previous wallet; a tap on the middle one closes the switcher.
    private var themeSwipeLayer: some View {
        Color.clear
            .contentShape(.rect)
            .gesture(
                DragGesture(minimumDistance: 10)
                    .onChanged { value in
                        guard !isPagingThemes else { return }
                        themeDrag = resisted(value.translation.width)
                    }
                    .onEnded { value in
                        guard !isPagingThemes else { return }
                        settleThemeSwipe(translation: value.translation.width, predicted: value.predictedEndTranslation.width)
                    },
                // With a single wallet there is nothing to swipe to.
                isEnabled: wallets.count > 1
            )
            .onTapGesture { location in
                guard !isPagingThemes else { return }
                // Only the preview in the middle closes the switcher.
                if abs(location.x - fullScreenSize.width / 2) <= fullScreenSize.width * zoomedOutScale / 2 {
                    closeThemeSwitcher()
                }
            }
    }

    /// A drag past the first or last wallet gives way less, so it feels like the end.
    private func resisted(_ translation: CGFloat) -> CGFloat {
        let atStart = editIndex == 0 && translation > 0
        let atEnd = editIndex == wallets.count - 1 && translation < 0
        return atStart || atEnd ? translation * 0.3 : translation
    }

    /// Lands on the next or previous wallet if the swipe went far or fast enough, and springs back if not.
    private func settleThemeSwipe(translation: CGFloat, predicted: CGFloat) {
        let index = editIndex
        let far = themePitch / 3
        let fast = themePitch / 2
        let step: Int
        if (translation < -far || predicted < -fast), index < wallets.count - 1 {
            step = 1
        } else if (translation > far || predicted > fast), index > 0 {
            step = -1
        } else {
            step = 0
        }

        guard step != 0 else {
            withAnimation(.smooth(duration: ThemeSwitcherTiming.themeChangeDuration)) { themeDrag = 0 }
            return
        }

        isPagingThemes = true
        withAnimation(.smooth(duration: ThemeSwitcherTiming.themePageDuration)) {
            themeDrag = -CGFloat(step) * themePitch
            shownVariant = wallets[index + step].variant
            shownTheme = wallets[index + step].theme
        } completion: {
            // The previews are back in the middle with the new wallet there, at once: it is the picture that slid in.
            var transaction = Transaction()
            transaction.disablesAnimations = true
            withTransaction(transaction) {
                editIndex = index + step
                previousPreviewTheme = nil
                previousPreviewVariant = nil
                variantBlend = 1
                themeDrag = 0
            }
            isPagingThemes = false
        }
    }

    /// Gives the wallet in the middle a theme and variant, which the preview shows as the choice is made. The wallet
    /// keeps them, and they are saved at once (`WalletStore.saveAppearance`), so there is nothing to save when the switcher closes.
    private func applyEdit(theme: Theme, variant: ThemeVariant) {
        guard let wallet = editedWallet, theme.id != wallet.theme.id || variant.id != wallet.variant.id else { return }
        // They know how to change a theme now.
        themeHintDone = true
        previousPreviewTheme = wallet.theme
        previousPreviewVariant = wallet.variant
        // Starts the fade from nothing, then plays it a moment later, so the new colours are never on show
        // before it begins. The fade is the same for every theme.
        var transaction = Transaction()
        transaction.disablesAnimations = true
        withTransaction(transaction) { variantBlend = 0 }
        Task { @MainActor in
            withAnimation(.smooth(duration: Theme.variantFadeDuration)) {
                wallet.theme = theme
                wallet.variant = variant
                shownVariant = variant
                shownTheme = theme
                variantBlend = 1
            } completion: {
                // Done fading: the old background underneath is no longer needed. Not if another choice has started
                // a fade since.
                if variantBlend == 1 {
                    previousPreviewTheme = nil
                    previousPreviewVariant = nil
                }
            }
        }
        // Saved once the fade is over, a choice that follows quickly saving only the last: the save reads and writes the records file and
        // the Keychain's copies on the main thread, which in the middle of the fade drops its first frames and makes it look like a cut.
        appearanceSaveTasks[wallet.id]?.cancel()
        appearanceSaveTasks[wallet.id] = Task { @MainActor in
            try? await Task.sleep(for: .seconds(Theme.variantFadeDuration + appearanceSaveDelay))
            guard !Task.isCancelled else { return }
            appearanceSaveTasks[wallet.id] = nil
            // Reads the wallet's look as it is now, so the record and the iCloud backup get the last choice.
            WalletStore.shared.saveAppearance(of: wallet)
        }
    }

    /// Zooms back in to the wallet in the middle, which becomes the one on screen. The themes are already on the
    /// wallets. The mask stays until the screen is back to full size, so its corners don't turn square halfway.
    private func closeThemeSwitcher() {
        guard isThemeSwitcherOpen, !isThemeSwitcherClosing, !isPagingThemes else { return }
        isThemeSwitcherClosing = true
        appearanceNoticeTask?.cancel()
        appearanceNotice = nil
        Task { @MainActor in
            if editIndex != selectedIndex, wallets.indices.contains(editIndex) {
                // The screen takes the wallet while the preview still covers it, and the zoom back starts a moment
                // later. Changed in the same update as the preview going away, the screen can still be showing the
                // old wallet when the preview fades, and flashes it before the new one.
                var transaction = Transaction()
                transaction.disablesAnimations = true
                withTransaction(transaction) {
                    selectedIndex = editIndex
                    themeIndex = editIndex
                    previousThemeIndex = editIndex
                }
                try? await Task.sleep(for: .milliseconds(60))
            }
            withAnimation(.smooth(duration: ThemeSwitcherTiming.closeDuration)) {
                isThemeSwitcherOpen = false
                isHomeHidden = false
            } completion: {
                previousPreviewTheme = nil
                previousPreviewVariant = nil
                isThemeSwitcherClosing = false
                if !isThemeSwitcherOpen { isPreviewMasked = false }
            }
        }
    }

    /// Takes in the wallets made since this screen was built (see `WalletStore`), after the ones it has. True if there
    /// were any.
    private func adoptNewWallets() -> Bool {
        let known = Set(wallets.map(\.id))
        let added = WalletStore.shared.wallets.filter { !known.contains($0.id) }
        guard !added.isEmpty else { return false }
        wallets.append(contentsOf: added)
        return true
    }

    /// Goes to the wallet at `index`, with the entrance's hidden start in place, all without animation.
    private func showWalletAtStart(at index: Int) {
        var transaction = Transaction()
        transaction.disablesAnimations = true
        withTransaction(transaction) {
            selectedIndex = index
            themeIndex = index
            previousThemeIndex = index
            isEntering = true
            entranceGlow = false
        }
    }

    // MARK: - Backup reminder

    /// Whether nothing else is asking for the person's attention, so a reminder can come up: the entrance and any refresh are done, no
    /// overlay, card, manager, theme switcher or sheet is up, and the app is in use and unlocked.
    private var isCalm: Bool {
        !hasNoWallet && !isEntering && !isRefreshing && !isOverlayOpen && !isManagerOpen && !cardIsExpanded && !isThemeSwitcherOpen
            && selectedTransaction == nil && backupReminderWallet == nil && !PrivacyCover.shared.isFaded
    }

    /// Brings up the reminder for the wallet on screen if money has arrived in it, when it is due (see `Wallet.isDueBackupReminder`). A
    /// wallet that isn't on screen keeps its note until it is, so the reminder is never about a wallet the person isn't looking at. Money
    /// that arrives while the screen is busy waits for it to be calm. Only with real wallets: the mock never receives anything.
    private func considerBackupReminder() {
        guard isCalm, let wallet = currentWallet, wallet.hasUnseenReceipt else { return }
        let arrival: ReminderArrival
        if wallet.unseenReceiptIsPending {
            arrival = .arriving
        } else if let since = wallet.unseenReceiptSince, Date.now.timeIntervalSince(since) < ReminderArrival.recently {
            arrival = .justReceived
        } else {
            arrival = .received
        }
        wallet.takeReceipt()
        // Nothing to remind about once the iCloud backup is on: it takes the wallet in by itself.
        guard !ICloudBackupManager.shared.isOn, wallet.isDueBackupReminder() else { return }
        wallet.lastBackupReminder = .now
        WalletStore.shared.saveBackupReminder(of: wallet)
        reminderOptOut = false
        reminderArrival = arrival
        backupReminderWallet = wallet
    }

    /// What the reminder says: which wallet has had money, and what the backup is for.
    private func backupReminderMessage(for wallet: Wallet) -> LocalizedStringKey {
        switch reminderArrival {
        case .arriving:
            "\(wallet.name) is receiving bitcoin. Back up your wallets to iCloud, so you can get them back if you lose this phone."
        case .justReceived:
            "\(wallet.name) just received bitcoin. Back up your wallets to iCloud, so you can get them back if you lose this phone."
        case .received:
            "\(wallet.name) has received bitcoin. Back up your wallets to iCloud, so you can get them back if you lose this phone."
        }
    }

    /// The reminder has gone: if its button was tapped, the wallet manager opens on that wallet's iCloud backup.
    private func backupReminderClosed() {
        guard let id = reminderBackupWalletID else { return }
        reminderBackupWalletID = nil
        backupRequest = id
        setManagerOpen(true)
    }

    /// The transaction's details have gone: if a contact's name or "Add to contacts" was chosen in them, the manager opens on that.
    private func detailsClosed() {
        guard let request = contactAfterDetails else { return }
        contactAfterDetails = nil
        contactRequest = request
        setManagerOpen(true)
    }

    // MARK: - Remove wallet

    /// A wallet has been removed in the manager: this screen lets go of it. It stays on the wallet it was on, or goes to the one that
    /// took the removed one's place if that was it, with the entrance playing again. With none left the manager closes, and the app goes
    /// to Get Started (`ContentView`).
    private func walletRemoved(_ id: Wallet.ID) {
        guard let removedIndex = wallets.firstIndex(where: { $0.id == id }) else { return }
        let wasShown = removedIndex == selectedIndex
        var transaction = Transaction()
        transaction.disablesAnimations = true
        withTransaction(transaction) {
            wallets.remove(at: removedIndex)
            func moved(_ index: Int) -> Int {
                index > removedIndex ? index - 1 : max(min(index, wallets.count - 1), 0)
            }
            selectedIndex = moved(selectedIndex)
            themeIndex = moved(themeIndex)
            previousThemeIndex = moved(previousThemeIndex)
        }
        guard !wallets.isEmpty else {
            setManagerOpen(false)
            return
        }
        if wasShown {
            showWalletAtStart(at: selectedIndex)
            Task { await playEntrance() }
        }
    }

    // MARK: - Add wallet

    /// The wallet is made, in the flow in the wallet manager: the manager slides away, and the screen is at the new wallet's
    /// home, playing its entrance. (With the mock no wallet is made, so this is the first one's home.)
    private func finishAddWallet() {
        // The screen may have taken the new wallet in already, as it was made (the `onChange` of the wallets' count), so the one being
        // set up is looked for, not only what `adoptNewWallets` finds. With the mock it is the first wallet, which stands in for it.
        _ = adoptNewWallets()
        let settingUp = WalletStore.shared.setup.flatMap { setup in wallets.firstIndex { $0.id == setup.walletID } }
        showWalletAtStart(at: settingUp ?? 0)
        setManagerOpen(false)
        Task { await playEntrance() }
    }

    /// Opens or closes the wallet manager, the way the transactions card settles.
    private func setManagerOpen(_ isOpen: Bool) {
        withAnimation(cardSettleAnimation) {
            isManagerOpen = isOpen
            managerDrag = 0
        }
    }

    /// Puts the wallets in a new order. The selected wallet and the theme showing stay on the same wallets,
    /// whichever place they have moved to.
    private func reorderWallets(_ reordered: [Wallet]) {
        let selectedID = wallets[selectedIndex].id
        let themeID = wallets[themeIndex].id
        let previousThemeID = wallets[previousThemeIndex].id
        wallets = reordered
        WalletStore.shared.reorder(reordered)
        selectedIndex = reordered.firstIndex { $0.id == selectedID } ?? 0
        themeIndex = reordered.firstIndex { $0.id == themeID } ?? 0
        previousThemeIndex = reordered.firstIndex { $0.id == previousThemeID } ?? 0
    }

    /// Fades the theme to the wallet at `index`'s, over the one showing, and takes the one underneath away when it is
    /// done.
    private func fadeTheme(to index: Int) {
        previousThemeIndex = themeIndex
        themeFadeCount += 1
        let fade = themeFadeCount
        withAnimation(.smooth(duration: 0.5)) {
            themeIndex = index
        } completion: {
            // Not if another fade has begun since: it needs the one underneath.
            if fade == themeFadeCount { previousThemeIndex = themeIndex }
        }
    }

    // MARK: - Gestures

    /// Anywhere on screen: swiping up pulls the card to the top, swiping down returns it (or refreshes),
    /// and swiping left or right switches wallet.
    private var cardDrag: some Gesture {
        DragGesture(minimumDistance: 10)
            .updating($cardDragHasFinger) { _, hasFinger, _ in hasFinger = true }
            .onChanged { value in
                if isManagerOpen {
                    dragManager(value)
                    return
                }
                // No wallets, or an overlay is open: no pulling, swiping or refreshing.
                if hasNoWallet || isOverlayOpen || isEntering || isThemeSwitcherOpen { return }
                if dragIsVertical == nil {
                    dragIsVertical = abs(value.translation.height) > abs(value.translation.width)
                    // When split, a drag that starts in the transactions' section (or on the fold) only scrolls them.
                    let startsLeftOfFold = splitFold.map { value.startLocation.x - safeInsets.leading < $0.maxX } ?? false
                    // Let the list scroll instead when it isn't at its top, unless the drag starts on the card's handle or
                    // title, which are outside the list: that always moves the card, so a long list can be closed from
                    // wherever it is scrolled to.
                    let startsOnCardHeader = value.startLocation.y <= expandedCardTop + cardHeaderHeight
                    dragIsBlocked = (cardIsExpanded && !isListAtTop && !startsOnCardHeader) || startsLeftOfFold
                    dragSwipesWallets = dragIsVertical == false
                        && wallets.count > 1
                        && !cardIsExpanded
                        && !isRefreshing
                        && !startsLeftOfFold
                    if dragSwipesWallets {
                        // Take over from a settle still in progress, from wherever the balances are on screen.
                        swipe.stop()
                        swipeStartDistance = swipe.distance
                        swipeOrigin = value.translation.width
                        // Another swipe in quick succession keeps the dots showing.
                        dotsHideTask?.cancel()
                        isSwipingWallets = true
                    }
                }
                if dragSwipesWallets {
                    swipe.distance = resistedWalletDrag(swipeTranslation(value.translation.width))
                    return
                }
                guard dragIsVertical == true, !dragIsBlocked else { return }
                // A very stiff interactive spring, so a drag that starts during a return animation hands over
                // smoothly instead of snapping every layer to the finger.
                withAnimation(.interactiveSpring(response: 0.1, dampingFraction: 1)) {
                    // Without a card to pull up, a new wallet can only be pulled down, to refresh.
                    dragHeight = isNewWallet ? max(value.translation.height, 0) : value.translation.height
                }
            }
            .onEnded { value in
                defer {
                    dragIsVertical = nil
                    dragIsBlocked = false
                    dragSwipesWallets = false
                }
                if isManagerOpen {
                    finishManagerDrag(value)
                    return
                }
                if dragSwipesWallets {
                    finishWalletSwipe(value)
                    return
                }
                guard dragIsVertical == true, !dragIsBlocked else { return }

                let shouldRefresh = !cardIsExpanded && !isRefreshing && value.translation.height > refreshThreshold

                withAnimation(cardSettleAnimation) {
                    if shouldRefresh { isRefreshing = true }
                    // When split the card stays as it is, so rotating back brings it back the way it was left.
                    if splitFold == nil {
                        if value.translation.height < 0 {
                            isCardExpanded = !isNewWallet
                        } else if value.translation.height > 0 {
                            isCardExpanded = false
                        }
                    }
                    dragHeight = 0
                }

                if shouldRefresh {
                    rippleCount += 1
                    Task { await refresh() }
                }
            }
    }

    /// Settles a horizontal swipe: moves to the next or previous wallet if the drag was far or fast enough.
    private func finishWalletSwipe(_ value: DragGesture.Value) {
        // Swipe left for the next wallet, right for the previous one. A fast flick counts too.
        // (Measured like the drag itself.)
        let translation = swipeTranslation(value.translation.width)
        let predictedEnd = swipeTranslation(value.predictedEndTranslation.width)
        var step = 0
        if translation < -pageWidth * 0.3 || predictedEnd < -pageWidth * 0.6 {
            step = 1
        } else if translation > pageWidth * 0.3 || predictedEnd > pageWidth * 0.6 {
            step = -1
        }
        if !wallets.indices.contains(selectedIndex + step) { step = 0 }

        // Switch wallets straight away, and shift the drag by the same amount so nothing jumps.
        selectedIndex += step
        swipe.distance += CGFloat(step) * pageWidth

        // The theme fades to the new wallet's on release, together with the transactions.
        if themeIndex != selectedIndex {
            fadeTheme(to: selectedIndex)
        }

        // The balances spring into place. A swipe that carried on to the next wallet keeps the finger's speed.
        swipe.settle(velocity: step == 0 ? 0 : value.velocity.width)

        hideDotsSoon()
    }

    /// Keeps the dots for a moment, so swiping through several wallets in a row doesn't flick the pill
    /// back to the name in between. Another swipe cancels this.
    private func hideDotsSoon() {
        dotsHideTask?.cancel()
        dotsHideTask = Task {
            try? await Task.sleep(for: .seconds(dotsHideDelay))
            guard !Task.isCancelled, !dragSwipesWallets else { return }
            isSwipingWallets = false
        }
    }

    /// A drag the system took away (swiping up from the bottom to go home or to the app switcher, Control Center) never reaches
    /// `onEnded`, so the card, the manager or the balances would stay where the finger left them. Puts them back as a drag let
    /// go without moving would. Nothing to do when `onEnded` ran: it has cleared `dragIsVertical` already.
    private func settleInterruptedDrag() {
        guard dragIsVertical != nil else { return }
        let wasSwipingWallets = dragSwipesWallets
        dragIsVertical = nil
        dragIsBlocked = false
        dragSwipesWallets = false
        withAnimation(cardSettleAnimation) {
            dragHeight = 0
            managerDrag = 0
        }
        if wasSwipingWallets {
            swipe.settle(velocity: 0)
            hideDotsSoon()
        }
    }

    /// How far the finger has dragged the balance: its translation from where the swipe was recognised,
    /// on top of where the balance was then.
    private func swipeTranslation(_ translation: CGFloat) -> CGFloat {
        swipeStartDistance + translation - swipeOrigin
    }

    /// Limits a drag to one page, and makes it harder to drag past the first or last wallet.
    private func resistedWalletDrag(_ translation: CGFloat) -> CGFloat {
        let clamped = min(max(translation, -pageWidth), pageWidth)
        let isPastFirst = selectedIndex == 0 && clamped > 0
        let isPastLast = selectedIndex == wallets.count - 1 && clamped < 0
        return isPastFirst || isPastLast ? clamped * 0.3 : clamped
    }
}

private extension View {
    /// Clips to the view's bounds only when asked. Otherwise the view is left exactly as it is.
    @ViewBuilder
    func clipped(_ isClipped: Bool) -> some View {
        if isClipped {
            clipped()
        } else {
            self
        }
    }
}
