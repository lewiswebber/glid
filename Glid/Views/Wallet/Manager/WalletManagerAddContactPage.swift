//
//  WalletManagerAddContactPage.swift
//  Glid
//

import SwiftUI

/// Adding a contact, as a page of the wallet manager laid out like the send flow: two steps under a `StepHeader`, the address (a field, with Scan,
/// Paste and Close above the keyboard; Scan becomes Next once the field holds an address) and then the name, ending in Done.
/// Opened from the contacts list, empty, or from the details of a transaction with the address already in, where Scan is Next from the start.
///
/// Both steps are typed in, so the keyboard stays up between them: focus rests on a hidden field for the moment one field is swapped for the other.
struct WalletManagerAddContactPage: View {
    /// The address to start with, from a transaction's details. Nil: it is typed, pasted or scanned.
    let initialAddress: String?
    /// The screen's bottom safe area and how far the sheet reaches past it: the buttons sit above both, or above the keyboard while that is up.
    let bottomInset: CGFloat
    let bottomOverhang: CGFloat
    /// Set for as long as the page is up: a swipe down mustn't close the sheet and throw away what has been typed.
    @Binding var blocksSwipeDown: Bool
    /// Called by Close on the first step: the page is left without adding anything.
    let onLeave: () -> Void
    /// Called with the contact once it is saved.
    let onAdded: (Contact) -> Void

    private enum Step: Int {
        case address = 1
        case name
    }

    @State private var step = Step.address
    /// How the step on show came in, which its content animates by (see `StepEntrance`). Nil until the first move between steps: the page itself came in
    /// the way the manager says, and the header and the first step come in with it.
    @State private var stepEntrance: StepEntrance?
    @Environment(\.stepEntrance) private var pageEntrance
    @State private var address: String
    @State private var name = ""
    /// True while the field holds an address: Scan is then Next, and Paste has gone.
    @State private var isAddressReady = false
    @FocusState private var addressIsFocused: Bool
    @FocusState private var nameIsFocused: Bool
    /// The hidden field that holds the keyboard up while the focus moves from one step's field to the other's.
    @FocusState private var holderIsFocused: Bool
    @State private var focusTask: Task<Void, Never>?
    /// Set once the contact is saved, so a second tap on Done (as the page goes) can't try to save it again.
    @State private var isSaved = false
    @Environment(\.isShortScreen) private var isShort

    /// The lines the address field grows to before it scrolls (a full address takes two or three), as in the send flow.
    private let maxAddressLines = 5
    /// Space between the buttons and the top of the keyboard, as in the send flow.
    private let keyboardSpacing = UISettings.spacingXS
    /// How long Scan waits to become Next when the address came with the page: the page has to be seen coming in first.
    private let readyDelay = Duration.milliseconds(600)

    init(
        initialAddress: String?,
        bottomInset: CGFloat,
        bottomOverhang: CGFloat,
        blocksSwipeDown: Binding<Bool>,
        onLeave: @escaping () -> Void,
        onAdded: @escaping (Contact) -> Void
    ) {
        self.initialAddress = initialAddress
        self.bottomInset = bottomInset
        self.bottomOverhang = bottomOverhang
        _blocksSwipeDown = blocksSwipeDown
        self.onLeave = onLeave
        self.onAdded = onAdded
        _address = State(initialValue: initialAddress ?? "")
    }

    private var fieldGap: CGFloat { StepLayout.fieldGap(isShort: isShort) }

    /// The space above the header: where the manager's other flow starts its own.
    private var headerTop: CGFloat {
        isShort ? UISettings.spacingXL : UISettings.spacingXL * 2 - UISettings.spacingMedium
    }

    /// How far the buttons reach past the content's inset, to line up with the cards of the manager's pages.
    private var buttonsReach: CGFloat { StepLayout.contentInset - WalletManagerLayout.cardInset }

    /// The address as it is saved: without a payment link's prefix and query.
    private var recipient: String { BitcoinAddress.extract(from: address) }

    private var trimmedName: String { Contact.cleaned(name) }

    var body: some View {
        VStack(spacing: 0) {
            StepHeader(
                number: step.rawValue,
                count: 2,
                onBack: goBack,
                horizontalInset: StepLayout.contentInset,
                topPadding: headerTop,
                title: step == .name ? StepTitle(prefix: "FOR: ", value: recipient.abbreviated(prefix: 4, suffix: 4)) : nil
            )
            // The header stays as the steps change: it only comes in once, with the page, like the content does.
            .stepContent()

            ZStack {
                switch step {
                case .address: addressStep.transition(.identity)
                case .name: nameStep.transition(.identity)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .padding(.horizontal, StepLayout.contentInset)
            .environment(\.stepEntrance, stepEntrance ?? pageEntrance)
        }
        .background(alignment: .topLeading) { KeyboardHolder(isFocused: $holderIsFocused) }
        .keepsClearOfBottom(inset: bottomInset, overhang: bottomOverhang)
        .syncsAddressReady(address: $address, isReady: $isAddressReady, onSubmit: goToName)
        .onAppear { blocksSwipeDown = true }
        .onDisappear {
            blocksSwipeDown = false
            focusTask?.cancel()
        }
        // The screens animate a lot, one after another, over a sheet that is itself a still picture.
        .holdsFrameRate(true)
        .task {
            if initialAddress == nil {
                await focusWhenReady($addressIsFocused)
            } else {
                // Nothing to type: Scan becomes Next on its own, and the keyboard comes up with the name.
                try? await Task.sleep(for: readyDelay)
                guard !Task.isCancelled else { return }
                withAnimation(.smooth(duration: 0.45)) { isAddressReady = BitcoinAddress.isValid(address) }
            }
        }
    }

    // MARK: Steps

    private var addressStep: some View {
        VStack(alignment: .leading, spacing: 0) {
            VStack(alignment: .leading, spacing: 0) {
                StepHeading(
                    title: "Add a contact",
                    message: "Paste or scan the Bitcoin address of the person you want to save, or type it."
                )

                ClearableTextField(
                    "Bitcoin address",
                    text: $address,
                    prompt: "Paste or type an address",
                    lineLimit: 1...maxAddressLines,
                    isFocused: $addressIsFocused
                )
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .submitLabel(.next)
                .onSubmit(goToName)
                .padding(.top, fieldGap)
            }
            .stepContent()

            Spacer(minLength: 0)

            AddressEntryButtons(
                address: $address,
                isReady: isAddressReady,
                onNext: goToName,
                onClose: leave,
                onScannerOpen: dismissKeyboard,
                // The keyboard returns, unless an address was scanned and there is nothing left to type.
                onScannerClose: {
                    if step == .address && !BitcoinAddress.isValid(address) { addressIsFocused = true }
                }
            )
            .padding(.horizontal, -buttonsReach)
            .padding(.bottom, keyboardSpacing)
            .stepContent()
        }
    }

    private var nameStep: some View {
        ContactNameStep(name: $name, isFocused: $nameIsFocused, buttonTitle: "Done", onContinue: save)
    }

    // MARK: Moving between steps

    /// To the name, once the address is one that can be saved: a contact or one of the person's wallets can't be given it twice.
    private func goToName() {
        guard step == .address, BitcoinAddress.isValid(address) else { return }
        if let owner = ContactStore.shared.recipient(forAddress: recipient) {
            ToastCenter.shared.show(ContactError.addressTaken(by: owner.displayName).localizedDescription, kind: .error)
            return
        }
        go(to: .name)
    }

    /// From the name, to the address; from the address, out of the page, as Close does.
    private func goBack() {
        if step == .name { go(to: .address) } else { leave() }
    }

    /// Moves to the other step, its content coming in from the side it is on. The field the keyboard was typing in is swapped for the next step's: with
    /// the keyboard up, focus rests on the hidden field in between, so the keyboard doesn't go down and come back.
    private func go(to newStep: Step) {
        focusTask?.cancel()
        if addressIsFocused || nameIsFocused { holderIsFocused = true }
        stepEntrance = newStep.rawValue > step.rawValue ? .forward : .back
        withAnimation(StepTiming.step) { step = newStep }
        focusTask = Task {
            if newStep == .name { await focusWhenReady($nameIsFocused) } else { await focusWhenReady($addressIsFocused) }
        }
    }

    private func dismissKeyboard() {
        addressIsFocused = false
        nameIsFocused = false
        holderIsFocused = false
        UIApplication.shared.dismissKeyboard()
    }

    private func leave() {
        dismissKeyboard()
        onLeave()
    }

    private func save() {
        guard !trimmedName.isEmpty, !isSaved else { return }
        do {
            let contact = try ContactStore.shared.add(name: name, address: recipient)
            isSaved = true
            dismissKeyboard()
            onAdded(contact)
        } catch {
            ToastCenter.shared.show(error.localizedDescription, kind: .error)
        }
    }
}
