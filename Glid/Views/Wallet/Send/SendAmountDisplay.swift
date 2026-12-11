//
//  SendAmountDisplay.swift
//  Glid
//

import SwiftUI

/// The amount being sent, big, with the other currency under it and a button to switch between them. It is the top of both
/// the amount and the review steps, and the same on both, so the flow draws it once, above the steps, and it doesn't move
/// as one gives way to the other. It is centred in the room between the header and the lower part of the step, which is as
/// tall on both steps (see `SendAmountView.height(isShort:)`). The switch is only there on the amount step: it fades out for the
/// review, keeping its room.
struct SendAmountDisplay: View {
    let quote: SendQuote
    /// Whether the amount can be switched to the other currency, as while it is being typed.
    let showsSwitch: Bool
    let onSwitchCurrency: () -> Void
    /// Fills in everything the wallet can send.
    let onMax: () -> Void

    @Environment(\.colorScheme) private var colorScheme

    /// How long the digits take to roll to the amount in the other currency.
    private let currencySwitchDuration = 0.4

    /// How far the amount moves and how much it blurs as it gives way to the other currency's (a distance and a blur, not layout sizes).
    private let currencySwitchShift: CGFloat = 16
    private let currencySwitchBlur: CGFloat = 10

    var body: some View {
        VStack(spacing: UISettings.spacingMedium) {
            // Switching currency lifts the old amount away, blurred and fading, and brings the new one up from below.
            ZStack {
                amount(quote)
                    .id(quote.currency)
                    .transition(.asymmetric(
                        insertion: .modifier(active: BlurShift(y: currencySwitchShift, blur: currencySwitchBlur), identity: BlurShift()),
                        removal: .modifier(active: BlurShift(y: -currencySwitchShift, blur: currencySwitchBlur), identity: BlurShift())
                    ))
            }
            // Only a change of currency is animated. Nothing else is: the text fitting itself to the width as the
            // step comes in showed as the amount scaling, and moved what is under it.
            .animation(.smooth(duration: currencySwitchDuration), value: quote.currency)

            // And fades the old equivalent out and the new one in, like the wallet's name on the home screen. Typing
            // doesn't fade: it changes the amount, not its currency.
            FadingContent(value: quote, key: quote.currency) { quote in
                equivalent(quote)
                    .lineLimit(1)
            }

            HStack(spacing: UISettings.spacingXS) {
                switchButton
                maxButton
            }
                .padding(.top, UISettings.spacingSmall)
                .opacity(showsSwitch ? 1 : 0)
                .allowsHitTesting(showsSwitch)
                .accessibilityHidden(!showsSwitch)
        }
        .frame(maxWidth: .infinity)
        .foregroundStyle(.white)
    }

    private func amount(_ quote: SendQuote) -> some View {
        HStack(alignment: .lastTextBaseline, spacing: 2) {
            amountText(quote)
                .appFont(.amount, weight: .light)
                .tracking(UISettings.fontAmount * -0.03)
                .lineLimit(1)
                .minimumScaleFactor(0.4)
            if quote.currency == .btc {
                Text("BTC")
                    .appFont(.large, weight: .medium)
                    .opacity(0.5)
            }
        }
        .accessibilityElement(children: .combine)
        // Dim until something is typed.
        .opacity(quote.text.isEmpty ? 0.3 : 1)
    }

    /// The typed amount, with the currency's sign softer than the digits.
    private func amountText(_ quote: SendQuote) -> Text {
        let digits = Text(SendQuote.display(quote.text)).foregroundStyle(.white.opacity(colorScheme.amountDigitsOpacity))
        guard quote.currency == .fiat else { return digits }
        let symbol = Text(quote.fiat.symbol).foregroundStyle(.white.opacity(colorScheme.amountSymbolOpacity))
        return Text("\(symbol)\(digits)")
    }

    /// The amount in the other currency, or that it is more than the balance.
    @ViewBuilder
    private func equivalent(_ quote: SendQuote) -> some View {
        if quote.exceedsBalance && quote.amountBTC > 0 {
            // Like the paragraphs of the steps.
            Text("Not enough balance")
                .appFont(.small)
                .tracking(UISettings.fontSmall * StepLayout.paragraphTracking)
                .foregroundStyle(.red)
        } else if quote.currency == .fiat {
            Text(quote.amountBTC.formattedBTC(decimals: 8))
                .appFont(.regular)
                .opacity(0.7)
        } else {
            Text("≈\(quote.fiat.format(quote.amountFiat))")
                .appFont(.regular)
                .opacity(0.7)
        }
    }

    /// Switches between the display currency and bitcoin: the icon in a small flat pill under the amount.
    private var switchButton: some View {
        Button(action: onSwitchCurrency) {
            AppIcon("swap")
                .padding(.horizontal, UISettings.spacingLarge)
                .padding(.vertical, UISettings.spacingSmall)
                .background { FlatBackground(shape: Capsule()) }
                .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(quote.currency == .fiat ? "Enter in bitcoin" : "Enter in \(quote.fiat.name)")
    }

    /// Fills in everything the wallet can send, less the fee: a text in a small flat pill beside the switch.
    private var maxButton: some View {
        Button(action: onMax) {
            Text("Max")
                .appFont(.small)
                .padding(.horizontal, UISettings.spacingLarge)
                .padding(.vertical, UISettings.spacingSmall)
                .background { FlatBackground(shape: Capsule()) }
                .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Send everything")
    }
}

/// The change of an amount as it comes in or goes out: shifted, blurred and faded. The identity is the amount as it rests.
private struct BlurShift: ViewModifier {
    var y: CGFloat = 0
    var blur: CGFloat = 0

    func body(content: Content) -> some View {
        content
            .offset(y: y)
            .blur(radius: blur)
            .opacity(blur > 0 ? 0 : 1)
    }
}
