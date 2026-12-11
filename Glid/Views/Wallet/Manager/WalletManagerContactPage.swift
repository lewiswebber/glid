//
//  WalletManagerContactPage.swift
//  Glid
//

import SwiftUI

/// One contact's page of the wallet manager, built like a wallet's: its initials in a circle at the top, its name (edited where it is, with the
/// Edit button or a tap on the name), a card with its address to edit or copy, and under it a panel that fills the rest of the page, whose
/// payments scroll inside it, each opening the transaction's details. The panel's bottom corners are concentric with the display's. The menu at
/// the end of the header removes the contact, after asking. One of the person's own wallets (`Contact.isOwnWallet`) has no menu, no Edit and no
/// pencil: its payments and its address, which copies, are all there is.
struct WalletManagerContactPage: View {
    let contact: Contact
    /// The wallets whose payments to the contact are listed.
    let wallets: [Wallet]
    /// The screen's bottom safe area and how far the sheet reaches past it: the history panel runs down to the screen's edge.
    let bottomInset: CGFloat
    let bottomOverhang: CGFloat
    /// The display's corner radius, for the panel's corners (0 when it isn't known).
    let screenCornerRadius: CGFloat
    /// The space above the header.
    let topInset: CGFloat
    /// Set while the page is scrolled away from its top, so a swipe down scrolls it instead of closing the sheet.
    @Binding var blocksSwipeDown: Bool
    let onBack: () -> Void

    private let store = ContactStore.shared
    @AppStorage(Currency.storageKey) private var currencyCode = Currency.defaultCode
    @Environment(\.themeVariant) private var variant

    /// Whether the name is being edited in place, and what has been typed so far; the same for the address.
    @State private var isRenaming = false
    @State private var draftName = ""
    @FocusState private var nameIsFocused: Bool
    @State private var isEditingAddress = false
    @State private var draftAddress = ""
    @FocusState private var addressIsFocused: Bool
    /// Says for a moment that the address was copied.
    @State private var copied = CopyConfirmation()
    @State private var isConfirmingRemoval = false
    @State private var selectedPayment: ContactPayment?
    /// How tall the history's payments and its title are, which the panel is as tall as, up to the room it has.
    @State private var rowsHeight: CGFloat = 0
    @State private var chromeHeight: CGFloat = 0

    /// The payments with the contact, worked out once and again when the contact's address or the number of transactions changes: they are not worked out
    /// at each change of what is typed on the page (every transaction is looked up among the wallets' addresses).
    @State private var loadedPayments: [ContactPayment]?

    private var payments: [ContactPayment] {
        loadedPayments ?? ContactPayment.with(contact, in: wallets)
    }

    private var paymentsKey: [String] {
        [contact.id, contact.address] + wallets.map { "\($0.id):\($0.transactions.count)" }
    }

    /// How far the panel is from the screen's edges, which its bottom corners are concentric from.
    private let panelInset = WalletManagerLayout.cardInset

    private var panelShape: UnevenRoundedRectangle {
        let bottom = TransactionsView.concentricRadius(screenRadius: screenCornerRadius, edgeDistance: panelInset)
        return UnevenRoundedRectangle(
            topLeadingRadius: UISettings.cornerRadiusM,
            bottomLeadingRadius: bottom,
            bottomTrailingRadius: bottom,
            topTrailingRadius: UISettings.cornerRadiusM
        )
    }

    var body: some View {
        let payments = payments
        return VStack(spacing: 0) {
            WalletManagerPageHeader(title: contact.isOwnWallet ? "Your wallet" : "Manage contact", onBack: onBack) {
                // One of the person's own wallets is removed and renamed in the wallet manager's own pages, not here.
                if !contact.isOwnWallet { menu }
            }
            .padding(.bottom, WalletManagerLayout.headerGap)
            .stepContent()

            VStack(spacing: UISettings.spacingXL) {
                ContactAvatar(contact: contact, size: UISettings.sizeXL)

                nameBlock
                    .padding(.horizontal, WalletManagerLayout.inset)
            }
            .padding(.top, UISettings.spacingXL - WalletManagerLayout.headerGap)
            .stepContent()

            addressCard
                .padding(.horizontal, WalletManagerLayout.cardInset)
                .padding(.top, UISettings.spacingXL)
                .stepContent()

            if payments.isEmpty {
                // No panel to fill with nothing: a line under the address card.
                Text("No recorded transaction history for this contact yet.")
                    .appFont(.small, weight: .light)
                    .stepText(0.5)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, WalletManagerLayout.inset)
                    .padding(.top, UISettings.spacingXL)
                    .stepContent()
                Spacer(minLength: 0)
            } else {
                historyPanel(payments)
                    .padding(.horizontal, panelInset)
                    .padding(.top, UISettings.spacingMedium)
                    // To the screen's edge, not the sheet's: the sheet reaches past the bottom of the screen.
                    .padding(.bottom, bottomOverhang + panelInset)
                    .stepContent()
            }
        }
        .padding(.top, topInset)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .sensoryFeedback(.success, trigger: copied.count)
        .alert("Remove \(contact.displayName)?", isPresented: $isConfirmingRemoval) {
            Button("Cancel", role: .cancel) {}
            Button("Remove", role: .destructive, action: remove)
        } message: {
            Text("Their payments stay in your history, shown by address.")
        }
        .sheet(item: $selectedPayment) { payment in
            TransactionDetailView(
                transaction: payment.transaction,
                walletName: payment.walletName,
                variant: variant
            )
        }
        .onChange(of: PrivacyCover.shared.sheetCloseCount) { selectedPayment = nil }
        .task(id: paymentsKey) { loadedPayments = ContactPayment.with(contact, in: wallets) }
        .onDisappear { blocksSwipeDown = false }
    }

    // MARK: Header menu

    private var menu: some View {
        Menu {
            Button(role: .destructive) {
                isConfirmingRemoval = true
            } label: {
                Label("Remove contact", systemImage: "trash")
            }
        } label: {
            Image(systemName: "ellipsis")
                .font(.system(size: UISettings.fontMedium))
                .frame(width: UISettings.sizeSmall, height: UISettings.sizeSmall)
                .padding(UISettings.spacingMedium)
                .contentShape(Rectangle())
        }
        .tint(.primary)
        .accessibilityLabel("More")
        // The same reach as the back arrow's, at the other end.
        .padding(-UISettings.spacingMedium)
    }

    // MARK: Name

    /// The name, which is edited where it is: Edit turns it into a field, and the button into Done.
    private var nameBlock: some View {
        VStack(spacing: UISettings.spacingMedium) {
            TextField("Contact Name", text: $draftName)
                .focused($nameIsFocused)
                .submitLabel(.done)
                .onSubmit(finishRenaming)
                .textInputAutocapitalization(.words)
                .autocorrectionDisabled()
                // Not editing, it reads as the contact's name: the field is only there to be typed in.
                .allowsHitTesting(isRenaming)
                // A tap on the name starts editing it too, as the button does.
                .overlay {
                    if !isRenaming && !contact.isOwnWallet {
                        Color.clear
                            .contentShape(.rect)
                            .onTapGesture(perform: startRenaming)
                            .accessibilityHidden(true)
                    }
                }
                .appFont(.large)
                .multilineTextAlignment(.center)
                .lineLimit(1)
                .minimumScaleFactor(0.5)
                .onAppear { draftName = contact.name }
                .onChange(of: draftName) {
                    if !contact.isOwnWallet, draftName.count > Contact.maxNameLength { draftName = String(draftName.prefix(Contact.maxNameLength)) }
                }
                .onChange(of: contact.name) { _, name in
                    if !isRenaming { draftName = name }
                }

            if !contact.isOwnWallet {
                renameButton
            }
        }
    }

    private var renameButton: some View {
        Button(action: isRenaming ? finishRenaming : startRenaming) {
            ZStack {
                Text(isRenaming ? "Done" : "Edit")
                    .id(isRenaming)
                    .transition(.blurReplace)
            }
            .appFont(.small)
            .textCase(.uppercase)
            .padding(.horizontal, UISettings.spacingLarge)
            .padding(.vertical, UISettings.spacingMedium)
            .background { FlatBackground(shape: Capsule()) }
            .contentShape(Capsule())
            .animation(.smooth(duration: 0.3), value: isRenaming)
        }
        .buttonStyle(.plain)
    }

    private func startRenaming() {
        draftName = contact.name
        isRenaming = true
        nameIsFocused = true
    }

    /// Keeps the name that was typed, unless it is empty.
    private func finishRenaming() {
        let name = Contact.cleaned(draftName)
        if !name.isEmpty, name != contact.name {
            do {
                try store.rename(contact, to: name)
            } catch {
                ToastCenter.shared.show(error.localizedDescription, kind: .error)
            }
        }
        draftName = contact.name
        isRenaming = false
        nameIsFocused = false
    }

    // MARK: Address

    /// The address under its title at the left, and the two small round buttons at the end: edit, which becomes a tick while typing, and copy.
    private var addressCard: some View {
        HStack(spacing: UISettings.spacingMedium) {
            VStack(alignment: .leading, spacing: UISettings.spacingXS) {
                Text(copied.didCopy ? "Copied" : "Address")
                    .appFont(.small)
                    .textCase(.uppercase)
                    .stepText(0.5)

                if isEditingAddress {
                    TextField("Bitcoin address", text: $draftAddress, axis: .vertical)
                        .focused($addressIsFocused)
                        .submitLabel(.done)
                        .onSubmit(finishEditingAddress)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .onChange(of: draftAddress) {
                            // An address has no newline: Return saves it.
                            if draftAddress.contains(where: \.isNewline) {
                                draftAddress.removeAll(where: \.isNewline)
                                finishEditingAddress()
                            }
                        }
                } else {
                    Text(verbatim: contact.address)
                }
            }
            .appFont(.small)
            .multilineTextAlignment(.leading)
            .frame(maxWidth: .infinity, alignment: .leading)

            if !contact.isOwnWallet {
                ContactIconButton(
                    name: isEditingAddress ? "checkmark" : "pencil",
                    label: isEditingAddress ? "Save address" : "Edit address"
                ) {
                    isEditingAddress ? finishEditingAddress() : startEditingAddress()
                }
            }
            ContactIconButton(name: "copy", label: "Copy address") { copied.copy(contact.address) }
        }
        .managerCard()
    }

    private func startEditingAddress() {
        draftAddress = contact.address
        isEditingAddress = true
        addressIsFocused = true
    }

    /// Keeps the address that was typed if it is valid and no other contact has it; says why if not, and stays to be put right.
    private func finishEditingAddress() {
        let typed = BitcoinAddress.extract(from: draftAddress)
        if typed != contact.address {
            do {
                try store.setAddress(of: contact, to: typed)
            } catch {
                ToastCenter.shared.show(error.localizedDescription, kind: .error)
                return
            }
        }
        isEditingAddress = false
        addressIsFocused = false
    }

    // MARK: History

    /// The panel under the address card: its title stays, and the payments, newest first, scroll inside it. It is as tall as its payments, up to what is left
    /// of the page (which runs to the screen's edge); only at that height are its bottom corners concentric with the display's, and its corners
    /// are the same all round while it is shorter. With no payments there is no panel, only a line (see `body`).
    private func historyPanel(_ payments: [ContactPayment]) -> some View {
        GeometryReader { proxy in
            let room = proxy.size.height
            // Full once its content and the room the home indicator needs don't fit in what is left.
            let isFull = rowsHeight + chromeHeight + bottomInset >= room
            let shape = isFull ? AnyShape(panelShape) : AnyShape(RoundedRectangle(cornerRadius: UISettings.cornerRadiusM))
            VStack(alignment: .leading, spacing: 0) {
                Text("History")
                    .appFont(.small)
                    .textCase(.uppercase)
                    .stepText(0.5)
                    .padding(.horizontal, UISettings.spacingLarge)
                    .padding(.top, UISettings.spacingLarge)
                    .onGeometryChange(for: CGFloat.self) { $0.size.height.rounded() } action: { chromeHeight = $0 }

                ScrollView {
                    ContactHistoryRows(payments: payments) { selectedPayment = $0 }
                        .padding(.horizontal, UISettings.spacingLarge)
                        // The rows start and end this far in from the edges, where they fade away.
                        .padding(.vertical, WalletManagerLayout.headerGap)
                        .onGeometryChange(for: CGFloat.self) { $0.size.height.rounded() } action: { rowsHeight = $0 }
                }
                .scrollIndicators(.hidden)
                .scrollBounceBehavior(.basedOnSize)
                // The last payment scrolls clear of the home indicator, once the panel reaches it.
                .contentMargins(.bottom, isFull ? bottomInset : 0, for: .scrollContent)
                .fadesAtScrollEdges()
                .blocksSwipeDownWhenScrolled($blocksSwipeDown)
            }
            .frame(maxWidth: .infinity)
            .frame(height: isFull ? room : rowsHeight + chromeHeight, alignment: .topLeading)
            // What scrolls is cut off by the corners, not drawn past them.
            .clipShape(shape)
            .background { FlatBackground(shape: shape) }
            // Not drawn until the payments have been measured, so it doesn't start full and shrink.
            .opacity(rowsHeight > 0 ? 1 : 0)
        }
    }

    // MARK: Removing

    private func remove() {
        do {
            let name = contact.displayName
            try store.remove(contact)
            onBack()
            ToastCenter.shared.show("Contact removed: \(name)", kind: .success)
        } catch {
            ToastCenter.shared.show(error.localizedDescription, kind: .error)
        }
    }
}
