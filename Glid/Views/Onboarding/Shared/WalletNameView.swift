//
//  WalletNameView.swift
//  Glid
//

import SwiftUI

/// The first step of creating a wallet: giving it a name.
struct WalletNameView: View {
    @Binding var name: String
    /// A name shown in the empty field as an example, like "e.g. Personal".
    let exampleName: String
    let onContinue: () -> Void

    @FocusState private var isFocused: Bool
    @Environment(\.isShortScreen) private var isShort

    /// How many characters a wallet name can have.
    private let maxNameLength = Wallet.maxNameLength
    /// The gap between the heading and the name field.
    private var fieldGap: CGFloat { isShort ? StepLayout.fieldGap(isShort: true) : UISettings.spacingXL * 3 }

    private var trimmedName: String {
        name.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            content
            // Never closer to the button than this, whatever the keyboard leaves.
            Spacer(minLength: UISettings.spacingMedium)
        }
        // The button rides on top of the keyboard.
        .safeAreaInset(edge: .bottom) {
            PillButton("Continue", style: .black, size: .large, action: continueIfNamed)
                .disabled(trimmedName.isEmpty)
                .opacity(trimmedName.isEmpty ? 0.5 : 1)
                .stepContent()
                .padding(.bottom, StepLayout.keyboardGap(isShort: isShort))
        }
        .task { await focusField() }
    }

    private var content: some View {
        VStack(alignment: .leading, spacing: 0) {
            StepHeading(
                title: "Give your wallet a name",
                message: "Pick a name you will recognise. It stays on this phone, and you can change it any time."
            )

            ClearableTextField(
                "Wallet name",
                text: $name,
                prompt: "e.g. \(exampleName)",
                isFocused: $isFocused
            )
            .submitLabel(.continue)
            .onSubmit(continueIfNamed)
            .padding(.top, fieldGap)
            // Cuts off what is typed or pasted past the limit. Done here rather than in a binding: a binding that
            // hands back the old value leaves the field showing the extra characters.
            .onChange(of: name) {
                if name.count > maxNameLength { name = String(name.prefix(maxNameLength)) }
            }

            Text("^[\(remainingCharacters) character](inflect: true) left")
                .appFont(.tiny)
                .stepText(0.5)
                .padding(.top, UISettings.spacingMedium)
        }
        .stepContent()
    }

    /// Brings the keyboard up once the field is on screen. Asked for as the screen is inserted, the request can be lost,
    /// so it waits a moment, and asks again if the field still hasn't taken focus.
    private func focusField() async {
        for _ in 0..<3 {
            try? await Task.sleep(for: .milliseconds(50))
            guard !Task.isCancelled else { return }
            isFocused = true
            try? await Task.sleep(for: .milliseconds(150))
            guard !Task.isCancelled else { return }
            if isFocused { return }
        }
    }

    private var remainingCharacters: Int {
        max(maxNameLength - name.count, 0)
    }

    private func continueIfNamed() {
        guard !trimmedName.isEmpty else { return }
        onContinue()
    }
}
