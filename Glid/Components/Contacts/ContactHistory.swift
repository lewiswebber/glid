//
//  ContactHistory.swift
//  Glid
//

import SwiftUI

/// A payment with a contact, and the name of the wallet it is in (for its details).
struct ContactPayment: Identifiable {
    let transaction: WalletTransaction
    let walletName: String
    let walletID: String
    /// A payment between two of the person's wallets is in both, under the same transaction id, so the wallet is part of the id.
    var id: String { "\(walletID):\(transaction.id)" }

    /// The payments of every wallet that are with `contact`, newest first. Each transaction is judged where it is: a payment received has no
    /// address, so only the wallet that sent a payment to the contact has it.
    static func with(_ contact: Contact, in wallets: [Wallet], contacts: ContactStore = .shared) -> [ContactPayment] {
        wallets
            .flatMap { wallet in
                wallet.transactions
                    .filter { contacts.contact(for: $0)?.id == contact.id }
                    .map { ContactPayment(transaction: $0, walletName: wallet.name, walletID: wallet.id) }
            }
            .sorted { $0.transaction.date > $1.transaction.date }
    }
}

/// The payments with a contact as rows with a line between, each opening that transaction's details. Lazy: the history may be long.
struct ContactHistoryRows: View {
    let payments: [ContactPayment]
    let onSelect: (ContactPayment) -> Void
    @AppStorage(Currency.storageKey) private var currencyCode = Currency.defaultCode

    var body: some View {
        LazyVStack(spacing: UISettings.spacingMedium) {
            ForEach(Array(payments.enumerated()), id: \.element.id) { index, payment in
                if index > 0 { RowDivider() }
                row(payment)
            }
        }
    }

    private func row(_ payment: ContactPayment) -> some View {
        let transaction = payment.transaction
        return Button {
            onSelect(payment)
        } label: {
            HStack(spacing: 0) {
                VStack(alignment: .leading, spacing: 0) {
                    Text(transaction.label)
                    Text("\(transaction.date.formatted(.dateTime.day().month(.abbreviated))), \(transaction.date.formatted(.dateTime.hour().minute()))")
                        .appFont(.small, weight: .light)
                        .stepText(0.5)
                }
                Spacer(minLength: UISettings.spacingMedium)
                AppIcon(transaction.kind.iconName)
                Text(DisplayMoney(code: currencyCode).format(of: transaction))
                    .strikethrough(transaction.status == .failed)
            }
            .lineLimit(1)
            .appFont(.small)
            .opacity(transaction.displayOpacity)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
    }
}
