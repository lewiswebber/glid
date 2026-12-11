//
//  TransactionDetailView.swift
//  Glid
//
//  Created by Lewis Webber on 15/11/2026.
//

import SwiftUI

/// The details of one transaction, in a sheet that rises from the bottom when its row is tapped: what it is and its
/// amount, centred, then the date, the two sides, the network fee and the transaction id.
struct TransactionDetailView: View {
    let transaction: WalletTransaction
    /// The wallet's name: the "From" of a payment sent, and the "To" of one received.
    let walletName: String
    /// The wallet's variant, for the glass tint (see `contentSizedSheet`).
    let variant: ThemeVariant
    /// Called with the contact when its name is tapped: the screen opens the contact's page in the wallet manager. Nil where the details are
    /// opened from that contact's own page, so the name isn't a link.
    var onOpenContact: ((Contact) -> Void)?
    /// Called with an address when "Add to contacts" is chosen for it: the screen opens the wallet manager on adding it. Nil where the details are opened
    /// from a contact's page, where the address already is one.
    var onAddContact: ((String) -> Void)?

    private let contacts = ContactStore.shared
    @Environment(\.colorScheme) private var colorScheme
    @AppStorage(Currency.storageKey) private var currencyCode = Currency.defaultCode
    @Environment(\.openURL) private var openURL
    /// Changes when something is copied, for the haptic.
    @State private var copyCount = 0
    /// The dividers' opacity. The sheet's glass is lighter than the cards', so the usual `RowDivider` is too faint here.
    private let dividerOpacity = 0.7

    var body: some View {
        VStack(spacing: UISettings.spacingXL) {
            header

            details

            // Side by side, or one over the other when the text is too large for them to fit across.
            ViewThatFits(in: .horizontal) {
                HStack(spacing: UISettings.spacingXS) {
                    blockExplorerButton
                    shareButton(width: UISettings.sizeXL * 1.75)
                }
                VStack(spacing: UISettings.spacingXS) {
                    blockExplorerButton
                    shareButton(width: nil)
                }
            }
            // The buttons reach closer to the sheet's edges than the content does.
            .padding(.horizontal, -(UISettings.spacingLarge - UISettings.spacingMedium))
        }
        .foregroundStyle(.primary)
        .padding(.horizontal, UISettings.spacingLarge)
        .padding(.top, UISettings.spacingXL * 2)
        .sensoryFeedback(.success, trigger: copyCount)
        .contentSizedSheet(variant: variant)
    }

    // MARK: - Header

    /// What it is, its amount, and the amount in bitcoin. A transaction that hasn't settled, or never did, is faded as in
    /// the list (the amount struck through when it failed), and the bitcoin, already softer, goes fainter with it.
    private var header: some View {
        VStack(spacing: UISettings.spacingXS) {
            Text(transaction.headline)
                .appFont(.small)
                .textCase(.uppercase)
                .opacity(transaction.displayOpacity)
                .padding(.bottom, UISettings.spacingLarge)

            HStack(spacing: UISettings.spacingSmall) {
                AppIcon(transaction.kind.largeIconName)
                amount
                    .appFont(.amount, weight: .light)
                    .tracking(UISettings.fontAmount * -0.03)
                    .strikethrough(transaction.status == .failed)
            }
            // The icon is light next to the digits, so the amount looks heavy to the right: nudged left to look centred.
            .offset(x: -UISettings.spacingMedium)
            .opacity(transaction.displayOpacity)

            Text(transaction.amountBTC.formattedBTC(decimals: 6))
                .appFont(.small)
                .foregroundStyle(.primary.opacity(0.5))
                .opacity(transaction.displayOpacity)

            // The amount is at today's price until the one from the day arrives.
            if transaction.isAwaitingPrice {
                Text("Updating...")
                    .appFont(.small)
                    .foregroundStyle(.primary.opacity(0.5))
                    .transition(.opacity)
            }
        }
        .padding(.bottom, UISettings.sizeMedium)
        .animation(.smooth, value: transaction.isAwaitingPrice)
    }

    private var money: DisplayMoney { DisplayMoney(code: currencyCode) }

    /// The amount, with the currency's sign softer than the digits.
    private var amount: Text {
        let symbol = Text(money.currency.symbol)
            .foregroundStyle(.primary.opacity(colorScheme.amountSymbolOpacity))
        let digits = Text(money.amount(of: transaction).formatted(.number.locale(.enUS).precision(.fractionLength(money.currency.fractionDigits))))
        return Text("\(symbol)\(digits)")
    }

    // MARK: - Details

    private var details: some View {
        let isSent = transaction.kind == .sent
        let transactionID = transaction.transactionID

        return VStack(spacing: UISettings.spacingSmall) {
            row("Date", transaction.date.formatted(.dateTime.month(.abbreviated).day().year().hour().minute()))
            divider
            // The other side's row is left out, with its line, when it isn't known (a real payment received: the chain doesn't
            // say who sent it, unless it was one of the person's own wallets).
            let hasOtherSide = transaction.counterparty != nil || transaction.address != nil || contacts.contact(for: transaction) != nil
            if isSent {
                row("From", walletName)
                divider
                if hasOtherSide {
                    otherSideRow("To")
                    divider
                }
            } else {
                if hasOtherSide {
                    otherSideRow("From")
                    divider
                }
                row("To", walletName)
                divider
            }

            VStack(spacing: UISettings.spacingMedium) {
                if let fee = money.feeAmount(of: transaction), let feeBTC = transaction.feeBTC {
                    row(
                        "Network fee",
                        money.currency.format(fee),
                        secondary: feeBTC.formattedBTC(decimals: 6)
                    )
                    divider
                    // What left the wallet: the amount and the fee. A payment that failed never did.
                    if transaction.status != .failed, let total = money.totalAmount(of: transaction) {
                        row(
                            "Total",
                            money.currency.format(total),
                            secondary: (transaction.amountBTC + feeBTC).formattedBTC(decimals: 6)
                        )
                        divider
                    }
                }
                copyableRow("Transaction ID", transactionID.abbreviated(prefix: 6, suffix: 4), copying: transactionID)
            }
        }
        .appFont(.small)
        .padding(.bottom, UISettings.sizeMedium)
    }

    /// The row for who it was with. A saved contact is shown by name, which opens the contact's page (softer, to show it will); an address that
    /// isn't saved is shortened, with a menu to save it as a contact or copy it.
    @ViewBuilder
    private func otherSideRow(_ title: LocalizedStringResource) -> some View {
        if let contact = contacts.contact(for: transaction) {
            if let onOpenContact {
                Button {
                    onOpenContact(contact)
                } label: {
                    row(title, contact.displayName, valueOpacity: 0.5)
                        .contentShape(.rect)
                }
                .buttonStyle(.plain)
            } else {
                row(title, contact.displayName, valueOpacity: 0.5)
            }
        } else if let name = transaction.counterparty {
            row(title, name, valueOpacity: 0.5)
        } else if let address = transaction.address {
            HStack(spacing: UISettings.spacingMedium) {
                Text(title)
                    .foregroundStyle(.primary.opacity(0.6))
                Spacer(minLength: UISettings.spacingMedium)
                Text(address.abbreviated(prefix: 4, suffix: 4))
                AddressMenu(address: address, onAddContact: onAddContact)
            }
        }
    }

    private var divider: some View {
        Rectangle()
            .fill(.primary.opacity(dividerOpacity))
            .frame(height: 1)
    }

    /// A row: its name at the left and its value at the right, with a smaller line under the value where there is one.
    private func row(
        _ title: LocalizedStringResource,
        _ value: String,
        secondary: String? = nil,
        valueOpacity: Double = 1
    ) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: UISettings.spacingMedium) {
            Text(title)
                .foregroundStyle(.primary.opacity(0.6))
            Spacer(minLength: UISettings.spacingMedium)
            VStack(alignment: .trailing, spacing: 0) {
                Text(value)
                    .lineLimit(1)
                    .opacity(valueOpacity)
                if let secondary {
                    Text(secondary)
                        .appFont(.tiny)
                        .foregroundStyle(.primary.opacity(0.6))
                }
            }
            .multilineTextAlignment(.trailing)
        }
        .accessibilityElement(children: .combine)
    }

    /// A row whose value is shortened, with a button that copies the whole of it.
    private func copyableRow(
        _ title: LocalizedStringResource,
        _ shortValue: String,
        copying value: String
    ) -> some View {
        HStack(spacing: UISettings.spacingMedium) {
            Text(title)
                .foregroundStyle(.primary.opacity(0.6))
            Spacer(minLength: UISettings.spacingMedium)
            Text(shortValue)
            Button {
                UIPasteboard.general.string = value
                copyCount += 1
            } label: {
                AppIcon("copy")
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Copy \(title)")
        }
    }

    // MARK: - Block explorer

    /// Opens the transaction in a block explorer, in the opposite look to the sheet: light glass over the dark one and
    /// dark over the light, so it stands out.
    private var blockExplorerButton: some View {
        PillButton(
            "See on block explorer",
            style: colorScheme == .dark ? .lightTint : .darkTint,
            size: .xl
        ) {
            guard NetworkMonitor.shared.requireConnection("You're offline. Connect to open the block explorer.") else { return }
            if let url = explorerURL { openURL(url) }
        }
        .environment(\.themeVariant, variant)
    }

    private var explorerURL: URL? { BlockExplorer.transactionURL(transaction.transactionID) }

    /// A black pill, like the receive screen's, that opens the share sheet with the block explorer link.
    private func shareButton(width: CGFloat?) -> some View {
        PillButton("Share", icon: .share, style: .black, size: .xl) {
            if let explorerURL { UIApplication.shared.presentShareSheet(items: [explorerURL]) }
        }
        // Beside the other button, a fixed width, so the block explorer button keeps the rest of the row (its title has no padding of
        // its own); under it, the full width.
        .sized(width: width)
    }
}
