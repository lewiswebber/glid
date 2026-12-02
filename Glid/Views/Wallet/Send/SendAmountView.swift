//
//  SendAmountView.swift
//  Glid
//

import SwiftUI

/// The amount step: the keypad, and a Review button that is enabled once there is an amount the wallet can cover. The
/// amount itself is above it, drawn by the flow (see `SendAmountDisplay`), as the review step has it too.
struct SendAmountView: View {
    let text: String
    let quote: SendQuote
    let onKey: (String) -> Void
    let onDelete: () -> Void
    let onReview: () -> Void

    /// How tall the keypad and the Review button are together. The review step's rows and slide are as tall, so the amount
    /// above them, centred in what is left, is in the same place on both.
    static func height(isShort: Bool) -> CGFloat {
        PillSize.keypadKey(isShort: isShort).height * 4 + UISettings.spacingSmall * 5 + PillSize.xl.height
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Keypad(
                leadingKey: ".",
                canDelete: !text.isEmpty,
                isFlat: true,
                hasPlainDelete: true,
                startScale: KeypadTiming.amountStartScale,
                onKey: onKey,
                onDelete: onDelete
            )

            reviewButton
                .stepContent()
                .padding(.top, UISettings.spacingSmall * 2)
        }
        .sensoryFeedback(.impact(weight: .light), trigger: text)
    }

    /// Review, as wide as the two right columns of the keypad above it, and as tall as the Next button of the address step.
    private var reviewButton: some View {
        GeometryReader { proxy in
            let column = (proxy.size.width - UISettings.spacingSmall * 2) / 3
            PillButton("Review", icon: .next, iconIsTrailing: true, style: .black, size: .xl, action: onReview)
                .disabled(!quote.canReview)
                .opacity(quote.canReview ? 1 : 0.5)
                .animation(.easeOut(duration: StepTiming.buttonEnableFade), value: quote.canReview)
                .frame(width: column * 2 + UISettings.spacingSmall)
                .frame(maxWidth: .infinity, alignment: .trailing)
        }
        .frame(height: PillSize.xl.height)
    }
}
