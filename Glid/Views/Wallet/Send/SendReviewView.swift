//
//  SendReviewView.swift
//  Glid
//

import SwiftUI

/// The review step: where the money goes, the fee and the total, and a slide to send it. The amount is above it, drawn by
/// the flow (see `SendAmountDisplay`), as the amount step has it too.
struct SendReviewView: View {
    let walletName: String
    let address: String
    let quote: SendQuote
    let onSend: () -> Void
    @Environment(\.isShortScreen) private var isShort

    /// The most room a value takes at the right, so a long address wraps rather than reaching far to the left.
    /// It grows with the text size, so the address still fits its two lines and the fee's note its one.
    @ScaledMetric private var valueMaxWidth = UISettings.sizeXL * 2.5

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            VStack(alignment: .leading, spacing: UISettings.spacingMedium) {
                row("From", walletName)
                RowDivider()
                recipientRow
                RowDivider()
                row(
                    "Network fee", quote.fiat.format(quote.feeFiat), secondary: quote.feeBTC.formattedBTC(decimals: 8),
                    // A warning, not a refusal: it is the person's to send (a fee over the whole amount is refused before this).
                    note: quote.feeIsLargeShare ? "\(quote.feeSharePercent)% of total amount" : nil
                )
                RowDivider()
                row("Total", quote.fiat.format(quote.totalFiat), secondary: quote.totalBTC.formattedBTC(decimals: 8))
                RowDivider()
            }
            .foregroundStyle(.white)
            .accessibilityElement(children: .contain)
            .stepContent()

            Spacer(minLength: 0)

            SlideToSend(title: "Slide to send", onComplete: onSend)
                .stepContent()
        }
        // As tall as the amount step's keypad, so the amount above is in the same place.
        .frame(height: SendAmountView.height(isShort: isShort))
    }

    /// Where it goes. A saved contact is shown by name with its address shortened under it, so an address that was swapped is seen; any other
    /// address is shown whole, with a menu to save it as a contact or copy it.
    @ViewBuilder
    private var recipientRow: some View {
        if let contact = ContactStore.shared.recipient(forAddress: address) {
            row("To", contact.displayName, secondary: address.abbreviated(prefix: 4, suffix: 4), truncatesValue: true)
        } else {
            row("To", address) { AddressMenu(address: address) }
        }
    }

    /// A row: its name at the left, and its value at the right, with the bitcoin under it where there is one, and under that a small
    /// note with a warning icon (the fee's share of the total).
    private func row<Accessory: View>(
        _ label: LocalizedStringKey,
        _ value: String,
        secondary: String? = nil,
        note: String? = nil,
        truncatesValue: Bool = false,
        @ViewBuilder accessory: () -> Accessory = { EmptyView() }
    ) -> some View {
        // The accessory (a button) is level with the middle of the row, whatever the lines of its value: an address takes two.
        HStack(alignment: .center, spacing: UISettings.spacingMedium) {
            // The words are read as one; the accessory is its own.
            HStack(alignment: .firstTextBaseline, spacing: UISettings.spacingMedium) {
                Text(label)
                    .foregroundStyle(.white.opacity(0.6))
                Spacer(minLength: 0)
                VStack(alignment: .trailing, spacing: 0) {
                    // A name is cut off with dots on one line; an address is shown whole, over as many as it needs.
                    Text(value)
                        .lineLimit(truncatesValue ? 1 : nil)
                    if let secondary {
                        Text(secondary)
                            .foregroundStyle(.white.opacity(0.6))
                    }
                    if let note {
                        HStack(spacing: UISettings.spacingXS) {
                            // Sized to the line of text beside it, not the set's usual 24.
                            AppIcon("warning", size: UISettings.fontRegular)
                                .foregroundStyle(UISettings.warningColor)
                            Text(note)
                                .appFont(.tiny)
                                .foregroundStyle(.white.opacity(0.6))
                        }
                    }
                }
                .multilineTextAlignment(.trailing)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: valueMaxWidth, alignment: .trailing)
            }
            .accessibilityElement(children: .combine)
            accessory()
        }
        .appFont(.small)
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}
