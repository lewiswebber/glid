//
//  SendResultView.swift
//  Glid
//

import SwiftUI

/// What follows the slide to send: the payment being signed and sent, then the confirmation that the money is on its way,
/// in the same screen. The circle is one object throughout: a spinner while the payment is sent, which closes into the
/// checkmark with confetti when it has gone, as the words change and Done comes in. Done closes the send screen.
struct SendResultView: View {
    /// False while the payment is being sent, true once it has gone.
    let isSent: Bool
    let onDone: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            VStack(alignment: .leading, spacing: 0) {
                // Centred in the room above the heading.
                Spacer(minLength: 0)
                SuccessCheckmark(isLoading: !isSent)
                    .frame(maxWidth: .infinity)
                    .accessibilityHidden(true)
                Spacer(minLength: 0)

                // At the bottom, above the button.
                FadingContent(value: isSent, key: isSent) { isSent in
                    if isSent {
                        StepHeading(
                            title: "Your payment is on its way",
                            message: "It is being confirmed on the Bitcoin network and can take a few minutes to arrive."
                        )
                    } else {
                        StepHeading(
                            title: "Sending your payment",
                            message: "Signing it and sending it to the Bitcoin network. This only takes a moment."
                        )
                    }
                }
            }
            .stepContent()

            // In its place from the start, so the screen doesn't change shape when it comes in.
            PillButton("Done", style: .black, size: .xl, action: onDone)
                .stepContent()
                .padding(.top, UISettings.spacingXL)
                .opacity(isSent ? 1 : 0)
                .blur(radius: isSent ? 0 : StepTiming.contentBlur)
                .allowsHitTesting(isSent)
                .accessibilityHidden(!isSent)
                .animation(.smooth, value: isSent)
        }
    }
}
