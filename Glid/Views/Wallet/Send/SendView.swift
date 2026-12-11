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
    /// The name step's field, and the hidden one that holds the keyboard while focus moves between the address field and it.
    @FocusState private var nameIsFocused: Bool
    @FocusState private var holderIsFocused: Bool
    /// Whether the address is to be saved as a contact, once the payment has gone: ticked on the address step, it asks for the name before the amount.
    @State private var savesContact = false
    @State private var newContactName = ""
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
    /// Set when an address comes from the list of contacts, which has nothing left to type: the keyboard stays down on the way back.
    @State private var keepsKeyboardDown = false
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
            if keepsKeyboardDown {
                keepsKeyboardDown = false
                return
            }
            isFieldFocused = true
        }
        // The name step brings the keyboard back to the field it has.
        .task(id: step) {
            guard step == .name, isOpen else { return }
            await focusWhenReady($nameIsFocused)
        }
        // A closed screen never holds the keyboard: if anything gives the field focus then, it is taken back.
        .onChange(of: isFieldFocused) { _, isFocused in
            if isFocused && !isOpen { dismissKeyboard() }
        }
        .syncsAddressReady(address: $address, isReady: $isAddressReady, onSubmit: goToAmount)
        // An address that stops being one, or that is a contact's already, has nothing to save.
        .onChange(of: address) {
            if savesContact && (!BitcoinAddress.isValid(address) || contact != nil) { savesContact = false }
        }
        .background(alignment: .topLeading) { KeyboardHolder(isFocused: $holderIsFocused) }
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
                number: step.number(savesContact: savesContact),
                count: SendStep.count(savesContact: savesContact),
                onBack: goBack,
                horizontalInset: contentInset,
                topPadding: headerTop,
                // The first step has nowhere to go back to: the Close button is there for leaving.
                showsBack: step != .address,
                title: headerTitle,
                detail: step == .amount ? quote.balanceTitle : nil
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
            // A saved contact's name, the address (checked at the review, where the name has its address under it) otherwise.
            StepTitle(prefix: "TO: ", value: contact?.displayName ?? recipient.abbreviated(prefix: 4, suffix: 4))
        case .review:
            StepTitle(value: "REVIEW", valueOpacity: 0.5)
        case .contacts:
            StepTitle(value: "CHOOSE A CONTACT", valueOpacity: 0.5)
        case .name:
            StepTitle(prefix: "FOR: ", value: recipient.abbreviated(prefix: 4, suffix: 4))
        case .address, .result:
            nil
        }
    }

    @ViewBuilder
    private var stepScreen: some View {
        switch step {
        case .address:
            addressScreen
        case .contacts:
            SendContactsView(ownWallets: ownWalletContacts, onPick: pick)
        case .name:
            ContactNameStep(name: $newContactName, isFocused: $nameIsFocused, buttonTitle: "Next") { go(to: .amount) }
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

                contactPill
                    .padding(.top, UISettings.spacingMedium)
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
            prompt: "Paste or type an address",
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

    /// The contact the address is of, if a saved one or one of the person's wallets has it.
    private var contact: Contact? { ContactStore.shared.recipient(forAddress: recipient) }

    /// The person's other wallets, to send to like a contact (the one the payment is from is left out).
    private var ownWalletContacts: [Contact] {
        ContactStore.shared.ownWalletContacts.filter { $0.ownWalletID != wallet?.id }
    }

    /// What is under the address field: the contacts to choose from, in a small flat pill ("Choose a contact", or the name once the address is a contact's
    /// or one of the wallets', to choose another), or, for a valid address that is nobody's, a box to tick to save it as a contact, with no pill.
    private enum PillKind: Hashable {
        case choose
        case contact(Contact.ID)
        case save
    }

    /// It changes with the address: the pill follows it (editing the address puts "Choose a contact" back), and "Save to contacts" comes in its place once
    /// the address is valid and nobody's. Ticked, the amount is asked for after a name.
    private var contactPill: some View {
        // Looked up once: it is asked of every wallet's addresses.
        let contact = contact
        let kind: PillKind = contact.map { .contact($0.id) } ?? (isAddressReady ? .save : .choose)
        let isPill = kind != .save
        return Button {
            if kind == .save {
                savesContact.toggle()
            } else {
                go(to: .contacts)
            }
        } label: {
            // The words blur in and out as the look changes, with what is beside them.
            ZStack {
                HStack(spacing: UISettings.spacingSmall) {
                    switch kind {
                    case .save:
                        CheckboxBox(isOn: savesContact)
                        Text("Save to contacts")
                            .appFont(.small)
                            .opacity(0.5)
                            .lineLimit(1)
                    case .contact:
                        Image(systemName: "person.crop.circle")
                            .font(.system(size: UISettings.fontRegular))
                        Text(verbatim: contact?.displayName ?? "")
                            .appFont(.small)
                            .lineLimit(1)
                        AppIcon("chevron_right")
                    case .choose:
                        Image(systemName: "person.crop.circle")
                            .font(.system(size: UISettings.fontRegular))
                        Text("Choose a contact")
                            .appFont(.small)
                            .lineLimit(1)
                        AppIcon("chevron_right")
                    }
                }
                // The box is at the field's edge, with no pill around it; the pill has room around its words.
                .padding(.leading, isPill ? UISettings.spacingMedium : 0)
                .padding(.trailing, isPill ? UISettings.spacingSmall : 0)
                .id(kind)
                .transition(.blurReplace)
            }
            .foregroundStyle(.white)
            .padding(.vertical, UISettings.spacingSmall)
            .background { FlatBackground(shape: Capsule()).opacity(isPill ? 1 : 0) }
            .contentShape(Capsule())
        }
        // The pill reaches a little past the field's edge (its words are in line with the field's); the box is in line with it.
        .offset(x: isPill ? -UISettings.spacingSmall : 0)
        .buttonStyle(.plain)
        .animation(.smooth(duration: 0.3), value: kind)
        .sensoryFeedback(.selection, trigger: savesContact)
        .accessibilityLabel(kind == .save ? "Save to contacts" : (contact.map { "Contact: \($0.displayName). Choose another" } ?? "Choose a contact"))
        .accessibilityValue(kind == .save ? (savesContact ? "On" : "Off") : "")
        .accessibilityAddTraits(kind == .save ? .isToggle : [])
    }

    /// A contact was picked: its address fills the field and the flow is back on the address, ready for Next.
    private func pick(_ picked: Contact) {
        address = picked.address
        keepsKeyboardDown = true
        go(to: .address)
    }

    /// Scan, Paste and Close, with Scan on the left like the wallet screen's, which becomes Next once the field holds an address.
    private var buttons: some View {
        AddressEntryButtons(
            address: $address,
            isReady: isAddressReady,
            onNext: goToAmount,
            onClose: close,
            onScannerOpen: dismissKeyboard,
            // The keyboard returns, unless an address was scanned and there is nothing left to type.
            onScannerClose: {
                if isOpen && step == .address && !BitcoinAddress.isValid(address) { isFieldFocused = true }
            }
        )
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
        saveNewContact()
    }

    /// The address that was ticked to be saved, with the name asked for, is a contact once the payment has gone: the history shows the name from then on.
    /// (Not before: a payment that fails leaves nothing saved.)
    private func saveNewContact() {
        guard savesContact else { return }
        do {
            try ContactStore.shared.add(name: newContactName, address: recipient)
        } catch {
            ToastCenter.shared.show(error.localizedDescription, kind: .error)
        }
    }

    /// Says on a toast why a payment couldn't be built or sent.
    private func showFailure(_ error: Error) {
        let failure = error as? SendError ?? .failed
        ToastCenter.shared.show(failure.message, kind: failure.toastKind)
    }

    /// Next on the address: to the name when the address is to be saved as a contact, else to the amount.
    private func goToAmount() {
        guard BitcoinAddress.isValid(address) else { return }
        go(to: savesContact ? .name : .amount)
    }

    /// Moves to another step, its content coming in from the side it is on, or rising for the confirmation.
    private func go(to newStep: SendStep) {
        // The address and the name are both typed in: the keyboard stays up between them, with focus resting on the hidden field while one field is
        // swapped for the other.
        let keepsKeyboard = (step == .address && newStep == .name) || (step == .name && newStep == .address)
        if keepsKeyboard {
            if isFieldFocused || nameIsFocused { holderIsFocused = true }
        } else {
            dismissKeyboard()
        }
        if newStep != .address && newStep != .name {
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
        case .contacts, .name: go(to: .address)
        case .amount: go(to: savesContact ? .name : .address)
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
            savesContact = false
            newContactName = ""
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
        nameIsFocused = false
        holderIsFocused = false
        UIApplication.shared.dismissKeyboard()
    }

    /// The keyboard's frame once it has finished moving, in screen coordinates.
    private func keyboardFrame(in notification: Notification) -> CGRect? {
        (notification.userInfo?[UIResponder.keyboardFrameEndUserInfoKey] as? NSValue)?.cgRectValue
    }

    /// Moves the buttons with the keyboard, over the time it takes.
    private func moveKeyboard(height: CGFloat, top: CGFloat, notification: Notification) {
        // Only where something is typed in the flow: a sheet's keyboard (adding a contact on the review) is not this screen's to rise for.
        guard height == 0 || step == .address || step == .contacts || step == .name else { return }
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
