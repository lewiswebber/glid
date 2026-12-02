//
//  SendView.swift
//  Glid
//
//  Created by Lewis Webber on 29/10/2026.
//

import SwiftUI

/// The send flow, in three steps under a `StepHeader`: the address to send to (a field, with the Paste,
/// Scan and Close buttons above the keyboard), the amount (on a keypad, in the display currency or bitcoin), and a review with a slide
/// to send, then the wait while the payment is signed and sent, which becomes the confirmation. Like the receive screen, it is a
/// layer over the wallet screen, which blurs its own content while this is open. The field is focused as it opens, so the keyboard comes up with it. A tap anywhere else, or
/// the Close button, closes it. A swipe down doesn't.
/// Sending is approved with Face ID, Touch ID or the PIN (`AppLock.authorize`) before anything is broadcast. Done reports the
/// send through `onSent`.
struct SendView: View {
    /// The wallet to send from, or nil when there is none.
    let wallet: Wallet?
    let isOpen: Bool
    /// Space kept clear at the top of the screen.
    let topInset: CGFloat
    /// The screen's bottom safe area. The buttons sit above it, or above the keyboard while that is up.
    let bottomInset: CGFloat
    /// Space kept clear at each side. See `RevealOverlay`.
    var leadingInset: CGFloat = 0
    var trailingInset: CGFloat = 0
    /// Whether this is a folding iPhone, where the keyboard's reported height is more than what is drawn, so the
    /// buttons are kept clear of its top edge instead. Other iPhones keep using the height.
    var measuresKeyboardFromTop = false
    /// A copy the keyboard listener reads: it started with the view, before this was known, and keeps its first copy
    /// of the properties above.
    @State private var measuresFromTop = false
    /// An address scanned on the wallet screen, which fills the field as the flow opens, with Next ready.
    var scannedAddress: String?
    let onClose: () -> Void
    /// Called with the address and the amount in dollars when Done is tapped on the confirmation, as the screen closes.
    var onSent: (_ address: String, _ amountUSD: Decimal) -> Void = { _, _ in }
    /// Called with true as the payment starts to be signed and sent, and false when it has gone or failed: the wallet screen
    /// shows its glow and ripples for as long as it takes, like a refresh.
    var onSendingChange: (_ isSending: Bool) -> Void = { _ in }

    @State private var step = SendStep.address
    /// How the step on show came in, which its content and keys animate by (see `StepEntrance`).
    @State private var entrance = StepEntrance.none
    @State private var address = ""
    /// The amount as typed on the keypad, and what it is typed in.
    @State private var amountText = ""
    /// The currency chosen in the wallet manager, which the amount is typed in (or bitcoin).
    @AppStorage(Currency.storageKey) private var fiatCode = Currency.defaultCode
    @State private var currency = SendCurrency.fiat
    /// Whether the amount is "everything": set by Max, cleared by typing. It is sent as the whole balance less the fee.
    @State private var isMax = false
    /// The payment as built for the review (a real wallet's), whose amount and fee are the real ones.
    @State private var preview: SendPreview?
    /// Whether the payment has been sent, on the result screen: false while it is being signed and sent.
    @State private var isSent = false
    /// True while the payment is being built or sent, so the button can't be tapped twice.
    @State private var isWorking = false
    /// Counts the times a payment wasn't approved, which put the slide back at the start.
    @State private var slideResets = 0
    /// What works out the network fee while the amount is typed, from the rates and the wallet's coins. A real wallet looks it up as
    /// the screen opens; until then, and for the mock, the fee is a fixed one.
    @State private var feeEstimator: FeeEstimator?
    @FocusState private var isFieldFocused: Bool
    /// How far the keyboard rises from the bottom of the screen, or 0 while it is down. The wallet screen ignores
    /// the safe area, keyboard included, so this view keeps clear of the keyboard itself.
    @State private var keyboardHeight: CGFloat = 0
    /// Where the bottom of this screen is, in the same coordinates as the keyboard's frame.
    @State private var bottomEdge: CGFloat = 0
    /// Where the keyboard's top edge is, or `.infinity` while it is down. Only used when `measuresFromTop`, where the
    /// distance up from the bottom of this screen is worked out from it as the screen settles.
    @State private var keyboardTop: CGFloat = .infinity
    /// True while the field holds an address: Paste is then just its icon, and Scan has become Next.
    @State private var isAddressReady = false
    @State private var isScanning = false
    @Environment(\.isScreenMasked) private var isScreenMasked
    /// Counts pastes, to trigger the haptic.
    @State private var pasteCount = 0
    @Namespace private var namespace
    @Environment(\.isShortScreen) private var isShort

    /// The gap between the heading and the field, as on the other steps with a form.
    private var fieldGap: CGFloat { StepLayout.fieldGap(isShort: isShort) }
    /// How many lines the field grows to before it scrolls. A full address takes two or three.
    private let maxAddressLines = 5
    /// Space between the buttons and the top of the keyboard, on top of the overlay's own bottom padding.
    private let keyboardSpacing = UISettings.spacingXS
    /// The creation flow's inset from the screen edge, less the overlay's own horizontal padding.
    private let contentInset = StepLayout.contentInset - UISettings.spacingXS
    /// The header's space above its line: the creation flow's, less what the overlay keeps clear at the top already.
    private let headerTop = UISettings.spacingXL - UISettings.spacingMedium
    /// How long after closing the flow is put back to its first step, once it has faded out.
    private let resetDelay = 0.5
    /// The least time the wait for a real payment takes, so a quick one still shows the spinner and the ripple going out.
    private let minimumSendDuration = Duration.seconds(1.5)

    var body: some View {
        RevealOverlay(
            isOpen: isOpen,
            topInset: topInset,
            bottomInset: keyboardRise > 0 ? keyboardRise + keyboardSpacing : bottomInset,
            leadingInset: leadingInset,
            trailingInset: trailingInset,
            // Only a tap anywhere else, or the Close button, closes it: a swipe down would leave the keyboard behind.
            swipeToClose: false,
            // Blurs in, like the screens of the wallet creation flow.
            revealStyle: .blur,
            onClose: close
        ) { reveal in
            flow
                .frame(maxHeight: .infinity)
                .reveal(reveal, index: 0)
        }
        .background { SendReviewShade(isShown: isOpen && step >= .review) }
        .onGeometryChange(for: CGFloat.self) { $0.frame(in: .global).maxY } action: { bottomEdge = $0 }
        .onChange(of: measuresKeyboardFromTop, initial: true) { _, measures in measuresFromTop = measures }
        // Focus follows the screen: the keyboard comes up as it opens and goes down as it closes.
        // The field is only enabled once this update has been applied, so focus is asked for on the next turn:
        // asked for in the same update, it races the field's enabling and the keyboard can come up, go and come up
        // again. That is no later than the next frame, so the keyboard still rises with the screen.
        .task(id: isOpen) {
            if isOpen {
                if let scannedAddress { address = scannedAddress }
                await Task.yield()
                guard !Task.isCancelled else { return }
                // With an address already there is nothing to type, so the keyboard stays down.
                isFieldFocused = step == .address && !BitcoinAddress.isValid(address)
            } else {
                dismissKeyboard()
                // Once it has faded out, the next opening starts from the first step.
                try? await Task.sleep(for: .seconds(resetDelay))
                guard !Task.isCancelled else { return }
                resetFlow()
            }
        }
        // A real wallet's fee estimate, for the amount step, from the network's current rates and its coins. The mock has none, and keeps
        // its own.
        .task(id: isOpen) {
            guard isOpen, let wallet, let estimator = await WalletStore.shared.feeEstimator(for: wallet) else { return }
            feeEstimator = estimator
        }
        // Back on the address step, the keyboard returns.
        .task(id: step) {
            guard step == .address, isOpen else { return }
            await Task.yield()
            guard !Task.isCancelled else { return }
            isFieldFocused = true
        }
        // A closed screen never holds the keyboard: if anything gives the field focus then, it is taken back.
        .onChange(of: isFieldFocused) { _, isFocused in
            if isFocused && !isOpen { dismissKeyboard() }
        }
        .onChange(of: address) { updateAddressReady() }
        // Back from the scanner, the keyboard returns, unless an address was scanned and there is nothing left to type.
        .onChange(of: isScanning) { _, isScanning in
            if !isScanning && isOpen && step == .address && !BitcoinAddress.isValid(address) { isFieldFocused = true }
        }
        // The screen is square again once the scanner has zoomed back. The cover's `onDismiss` can't be used here: it
        // fires as the zoom starts, which showed the square corners for a moment.
        .task(id: isScanning) {
            guard !isScanning else { return }
            try? await Task.sleep(for: .seconds(scannerCloseDuration))
            guard !Task.isCancelled else { return }
            isScreenMasked.wrappedValue = false
        }
        .task {
            for await notification in NotificationCenter.default.notifications(named: UIResponder.keyboardWillShowNotification) {
                let frame = keyboardFrame(in: notification)
                moveKeyboard(height: frame?.height ?? 0, top: frame?.minY ?? .infinity, notification: notification)
            }
        }
        .task {
            for await notification in NotificationCenter.default.notifications(named: UIResponder.keyboardWillHideNotification) {
                moveKeyboard(height: 0, top: .infinity, notification: notification)
            }
        }
    }

    /// The header and the step's screen. The screens animate their own parts, so one is simply swapped for the next.
    private var flow: some View {
        VStack(spacing: 0) {
            StepHeader(
                number: step.number,
                count: SendStep.count,
                onBack: goBack,
                horizontalInset: contentInset,
                topPadding: headerTop,
                // The first step has nowhere to go back to: the Close button is there for leaving.
                showsBack: step != .address,
                title: headerTitle
            )
            // The result is the end: nothing to go back to.
            .opacity(step == .result ? 0 : 1)
            .allowsHitTesting(step != .result)
            .accessibilityHidden(step == .result)

            // The amount is the top of both the amount and the review steps, so it is here, above them, and stays put
            // as one gives way to the other. It comes in with the amount step, and goes with it.
            if showsAmount {
                SendAmountDisplay(
                    quote: quote,
                    showsSwitch: step == .amount,
                    onSwitchCurrency: switchCurrency,
                    onMax: useMax
                )
                .stepContent()
                .frame(maxHeight: .infinity)
                .padding(.horizontal, contentInset)
                .transition(.identity)
            }

            ZStack {
                stepScreen
                    // The amount and review steps are as tall as their content, so the amount above is centred in the rest.
                    .frame(maxWidth: .infinity, maxHeight: showsAmount ? nil : .infinity, alignment: .topLeading)
                    .transition(.identity)
            }
            .padding(.horizontal, contentInset)
        }
        .stepFlow(entrance: entrance)
        // A tap on the flow itself is not a tap "anywhere else": only the back arrow and Close close it.
        .contentShape(.rect)
        .onTapGesture {}
    }

    /// Whether the amount is on show above the step: on the amount and the review.
    private var showsAmount: Bool { step == .amount || step == .review }

    /// What is in the middle of the header: the address on the amount step, and what the step is on the review.
    private var headerTitle: StepTitle? {
        switch step {
        case .amount:
            StepTitle(prefix: "TO: ", value: recipient.abbreviated(prefix: 4, suffix: 4))
        case .review:
            StepTitle(value: "REVIEW", valueOpacity: 0.5)
        case .address, .result:
            nil
        }
    }

    @ViewBuilder
    private var stepScreen: some View {
        switch step {
        case .address:
            addressScreen
        case .amount:
            SendAmountView(
                text: amountText,
                quote: quote,
                onKey: { typed in
                    edit { amountText = quote.typing(typed) }
                },
                onDelete: { edit { if !amountText.isEmpty { amountText.removeLast() } } },
                onReview: review
            )
        case .review:
            SendReviewView(walletName: wallet?.name ?? "", address: recipient, quote: quote, onSend: send)
                // A new slide, back at the start, after a payment that wasn't approved.
                .id(slideResets)
        case .result:
            SendResultView(isSent: isSent, onDone: {
                onSent(recipient, WalletStore.shared.usd(from: quote.amountFiat, in: fiat))
                close()
            })
        }
    }

    private var addressScreen: some View {
        VStack(alignment: .leading, spacing: 0) {
            VStack(alignment: .leading, spacing: 0) {
                StepHeading(
                    title: "Enter address",
                    message: "Paste or scan the Bitcoin address you want to send to, or type it."
                )

                addressField
                    .padding(.top, fieldGap)
            }
            .stepContent()

            Spacer(minLength: 0)

            // Closer to the screen edge than the rest of the content, like the receive screen's buttons.
            buttons
                .padding(.horizontal, -contentInset)
                .stepContent()
        }
    }

    /// The address field.
    private var addressField: some View {
        ClearableTextField(
            "Bitcoin address",
            text: $address,
            prompt: "BTC address here",
            lineLimit: 1...maxAddressLines,
            isFocused: $isFieldFocused
        )
        // The closed screen stays in the hierarchy, invisible. A disabled field can't take focus, so nothing
        // can bring the keyboard back up once it has closed.
        .disabled(!isOpen)
        .textInputAutocapitalization(.never)
        .autocorrectionDisabled()
        .submitLabel(.next)
        .onSubmit(goToAmount)
        .foregroundStyle(.white)
    }

    /// Scan, Paste and Close, with Scan on the left like the wallet screen's. Once the field holds an address, Paste
    /// collapses away and Scan, now Next, grows into the space. Widths are set explicitly, since a fill can't animate
    /// into a fixed size.
    private var buttons: some View {
        GeometryReader { proxy in
            let circle = UISettings.sizeXL
            // The gap after Paste goes with it, but the one before Close stays.
            let gaps = (isAddressReady ? 1 : 2) * UISettings.spacingXS
            let free = proxy.size.width - circle - gaps
            let pasteWidth = isAddressReady ? 0 : free / 2

            HStack(spacing: 0) {
                mainButton
                    .sized(width: free - pasteWidth)
                    // The scanner grows out of this button and shrinks back into it, whatever its width.
                    .matchedTransitionSource(id: Self.scanTransitionID, in: namespace) { source in
                        source.clipShape(.rect(cornerRadius: UISettings.sizeXL / 2))
                    }
                    .padding(.trailing, UISettings.spacingXS)

                PillButton("Paste", icon: .paste, style: .flat, action: pasteAddress)
                    .sized(width: pasteWidth, showsTitle: !isAddressReady)
                    .opacity(isAddressReady ? 0 : 1)
                    .allowsHitTesting(!isAddressReady)
                    .accessibilityHidden(isAddressReady)
                    .padding(.trailing, isAddressReady ? 0 : UISettings.spacingXS)

                CloseButton(style: .flat, action: close)
            }
        }
        .frame(height: UISettings.sizeXL)
        .fullScreenCover(isPresented: $isScanning) {
            ScanView(onAddress: scanned)
                .presentationBackground(.black)
                .navigationTransition(.zoom(sourceID: Self.scanTransitionID, in: namespace))
        }
        .closesForPrivacy($isScanning)
        .sensoryFeedback(.impact(flexibility: .soft), trigger: isAddressReady)
        .sensoryFeedback(.impact(weight: .light), trigger: pasteCount)
    }

    /// Scan, which becomes Next once the field holds an address.
    private var mainButton: PillButton {
        if isAddressReady {
            PillButton("Next", icon: .next, iconIsTrailing: true, style: .black, action: goToAmount)
        } else {
            PillButton("Scan", icon: .scan, style: .black, action: openScanner)
        }
    }

    private static let scanTransitionID = "scan"

    /// How long the scanner takes to zoom back into its button, tuned by eye to the system's transition.
    private let scannerCloseDuration = 0.7

    /// Whether the field holds something that looks like a Bitcoin address. Set in an animation, so the buttons morph.
    private func updateAddressReady() {
        // A multi-line field takes Return as a new line, and an address has none: it submits instead.
        if address.contains(where: \.isNewline) {
            address.removeAll(where: \.isNewline)
            goToAmount()
        }
        let isReady = BitcoinAddress.isValid(address)
        guard isReady != isAddressReady else { return }
        withAnimation(.smooth(duration: 0.45)) { isAddressReady = isReady }
    }

    private func openScanner() {
        dismissKeyboard()
        isScreenMasked.wrappedValue = true
        isScanning = true
    }

    /// An address the scanner read (it says itself when a code isn't one, and keeps looking). It fills the field, and the
    /// scanner closes on the Next button that appears with it.
    private func scanned(_ found: String) {
        address = found
        isScanning = false
    }

    /// The address as it is sent to: without a payment link's prefix and query.
    private var recipient: String { BitcoinAddress.extract(from: address) }

    /// What the wallet holds in bitcoin. The mock's is worked out from its balance in dollars at the mock price, as the mock BTC
    /// balances in `wallets.json` don't match their dollar ones.
    private var balanceBTC: Decimal {
        guard let wallet else { return 0 }
        return DevSettings.dataSource == .live ? wallet.balanceBTC : wallet.balanceUSD / SendQuote.mockUSDPerBTC
    }

    /// The fee expected for sending `amountBTC` (everything the wallet holds when nil).
    private func estimatedFee(forAmountBTC amountBTC: Decimal?) -> Decimal {
        feeEstimator?.feeBTC(forAmountBTC: amountBTC) ?? SendQuote.networkFeeBTC
    }

    /// What Max sends: everything the wallet holds less the estimated fee.
    private var maxBTC: Decimal {
        max(balanceBTC - estimatedFee(forAmountBTC: nil), 0)
    }

    /// The currency amounts are shown in.
    private var fiat: Currency { WalletStore.shared.displayCurrency(code: fiatCode) }

    /// The amount typed, in both currencies, with the fee: the estimate while typing, the real one once the payment is built.
    private var quote: SendQuote {
        var quote = SendQuote(
            text: amountText,
            currency: currency,
            fiat: fiat,
            fiatPerBTC: WalletStore.shared.price(in: fiat),
            balanceBTC: balanceBTC,
            exactAmountBTC: preview?.amountBTC ?? (isMax ? maxBTC : nil)
        )
        // The amount doesn't depend on the fee, so it is read first, to work out the fee for it.
        quote.feeBTC = preview?.feeBTC ?? estimatedFee(forAmountBTC: isMax ? nil : quote.amountBTC)
        return quote
    }

    /// Runs a change to the amount typed, which also clears Max: the amount is no longer "everything".
    private func edit(_ change: () -> Void) {
        change()
        isMax = false
    }

    /// Fills in everything the wallet can send, less the fee.
    private func useMax() {
        let price = WalletStore.shared.price(in: fiat)
        isMax = true
        guard maxBTC > 0 else {
            amountText = ""
            return
        }
        // Rounded down in the currency, so the typed amount never comes to more than there is.
        amountText = currency == .btc ? "\(maxBTC)" : "\(SendQuote.rounded(maxBTC * price, places: fiat.fractionDigits, mode: .down))"
    }

    /// To the review. A real wallet builds the payment first, which is where an address or amount the network wouldn't take,
    /// or a balance that isn't enough once the fee is added, is found: it stays on the amount, with a toast saying why.
    private func review() {
        guard DevSettings.dataSource == .live, let wallet else {
            go(to: .review)
            return
        }
        guard NetworkMonitor.shared.requireConnection("You need a connection to send.") else { return }
        guard !isWorking else { return }
        isWorking = true
        Task {
            defer { isWorking = false }
            do {
                preview = try await WalletStore.shared.prepareSend(
                    from: wallet,
                    to: recipient,
                    amountBTC: isMax ? nil : quote.amountBTC
                )
                go(to: .review)
            } catch {
                showFailure(error)
            }
        }
    }

    /// Sends the payment once it is approved with Face ID, Touch ID or the PIN: a person holding the unlocked phone can't send
    /// money without it. If it isn't approved the review stays, with the slide back at the start. Once it is, the result screen
    /// takes over at once, waiting while the payment is signed and sent, and then confirming it. If it can't be sent the amount
    /// step is back, with a toast saying why. The mock has nothing to approve or send, and only waits (`DevSettings.mockSendDuration`).
    private func send() {
        guard !isWorking else { return }
        isWorking = true
        Task {
            defer { isWorking = false }
            if let wallet, let preview {
                guard NetworkMonitor.shared.requireConnection("You need a connection to send.") else {
                    slideResets += 1
                    return
                }
                guard await AppLock.shared.authorize(reason: "Approve this payment") else {
                    slideResets += 1
                    return
                }
                startWaiting()
                let started = ContinuousClock.now
                do {
                    try await WalletStore.shared.send(preview, from: wallet)
                } catch {
                    self.preview = nil
                    showFailure(error)
                    onSendingChange(false)
                    go(to: .amount)
                    return
                }
                let elapsed = ContinuousClock.now - started
                if elapsed < minimumSendDuration { try? await Task.sleep(for: minimumSendDuration - elapsed) }
            } else {
                startWaiting()
                try? await Task.sleep(for: .seconds(DevSettings.mockSendDuration))
            }
            confirmSent()
        }
    }

    /// The result screen, as a spinner, and the wallet screen's glow behind it.
    private func startWaiting() {
        isSent = false
        go(to: .result)
        onSendingChange(true)
    }

    /// The spinner becomes the checkmark and the glow settles away, together.
    private func confirmSent() {
        isSent = true
        onSendingChange(false)
    }

    /// Says on a toast why a payment couldn't be built or sent.
    private func showFailure(_ error: Error) {
        let failure = error as? SendError ?? .failed
        ToastCenter.shared.show(failure.message, kind: failure.toastKind)
    }

    private func goToAmount() {
        guard BitcoinAddress.isValid(address) else { return }
        go(to: .amount)
    }

    /// Moves to another step, its content coming in from the side it is on, or rising for the confirmation.
    private func go(to newStep: SendStep) {
        dismissKeyboard()
        if newStep != .address {
            // The keyboard is on its way down, and the room it took is the flow's at once: following it down would move
            // the whole step as it comes in.
            var transaction = Transaction()
            transaction.disablesAnimations = true
            withTransaction(transaction) {
                keyboardHeight = 0
                keyboardTop = .infinity
            }
        }
        entrance = newStep == .result ? .rise : (newStep > step ? .forward : .back)
        withAnimation(StepTiming.step) { step = newStep }
    }

    private func goBack() {
        switch step {
        case .amount: go(to: .address)
        case .review:
            // The payment is built again from the amount on the way to the review.
            preview = nil
            go(to: .amount)
        // The address step hides its back arrow and the result is the end, so there is nothing to go back to.
        case .address, .result: break
        }
    }

    /// Swaps the amount to the other currency, keeping its value: the typed number becomes the equivalent.
    private func switchCurrency() {
        let current = quote
        let newCurrency: SendCurrency = currency == .fiat ? .btc : .fiat
        let converted = newCurrency == .btc ? current.amountBTC : current.amountFiat
        // The amount display animates the change itself.
        currency = newCurrency
        amountText = converted > 0 ? "\(converted)" : ""
    }

    /// Puts the flow back to an empty first step, unseen: it is only called once the screen has closed.
    private func resetFlow() {
        var transaction = Transaction()
        transaction.disablesAnimations = true
        withTransaction(transaction) {
            entrance = .none
            step = .address
            address = ""
            amountText = ""
            currency = .fiat
            isMax = false
            preview = nil
            isSent = false
            // Set here with the rest: left to follow the empty address it would change under the address step's haptic,
            // which would tap as the wallet comes into view.
            isAddressReady = false
        }
    }

    /// Closes the screen. The keyboard goes down first, while the field is still enabled: once the screen has closed
    /// the field is disabled, and a disabled field that is still focused can bring the keyboard back for a moment.
    private func close() {
        // Not while the payment is on its way: there is nothing to close until it has gone.
        guard step != .result || isSent else { return }
        dismissKeyboard()
        onClose()
    }

    /// Puts the keyboard down. The focus is cleared too, so the field can take it again when reopened. Asking the
    /// app to resign the first responder as well makes sure it goes, whichever view holds it.
    private func dismissKeyboard() {
        isFieldFocused = false
        UIApplication.shared.dismissKeyboard()
    }

    private func pasteAddress() {
        guard let pasted = UIPasteboard.general.string else {
            ToastCenter.shared.show("Nothing to paste.", kind: .warning)
            return
        }
        address = BitcoinAddress.extract(from: pasted)
        pasteCount += 1
    }

    /// The keyboard's frame once it has finished moving, in screen coordinates.
    private func keyboardFrame(in notification: Notification) -> CGRect? {
        (notification.userInfo?[UIResponder.keyboardFrameEndUserInfoKey] as? NSValue)?.cgRectValue
    }

    /// Moves the buttons with the keyboard, over the time it takes.
    private func moveKeyboard(height: CGFloat, top: CGFloat, notification: Notification) {
        let duration = notification.userInfo?[UIResponder.keyboardAnimationDurationUserInfoKey] as? Double ?? 0.25
        withAnimation(.smooth(duration: duration)) {
            keyboardHeight = height
            keyboardTop = top
        }
    }

    /// How far the keyboard rises from the bottom of this screen: its height, or on a folding iPhone the distance
    /// from the screen's bottom to its top edge, which is what is drawn there.
    private var keyboardRise: CGFloat {
        guard measuresFromTop else { return keyboardHeight }
        return keyboardTop.isFinite ? max(bottomEdge - keyboardTop, 0) : 0
    }
}
