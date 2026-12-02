//
//  RevealablePasswordField.swift
//  Glid
//

import SwiftUI

/// A `PasswordTextField` with the eye at its end that shows or hides what is typed, like the clear button of `ClearableTextField`:
/// always there, and only invisible while the field is empty.
struct RevealablePasswordField: View {
    let title: String
    @Binding var text: String
    @Binding var isRevealed: Bool
    @Binding var isFocused: Bool
    var returnKey: UIReturnKeyType = .default
    var onSubmit: () -> Void = {}

    var body: some View {
        PasswordTextField(
            title: title,
            text: $text,
            isRevealed: isRevealed,
            isFocused: $isFocused,
            returnKey: returnKey,
            onSubmit: onSubmit
        )
        // Keeps the text clear of the show button. Always, so the text doesn't shift when the button appears.
        .padding(.trailing, PasswordVisibilityButton.width)
        .overlay(alignment: .trailing) {
            PasswordVisibilityButton(isShown: $isRevealed)
                .opacity(text.isEmpty ? 0 : 1)
                .allowsHitTesting(!text.isEmpty)
                .accessibilityHidden(text.isEmpty)
                .animation(.smooth(duration: 0.2), value: text.isEmpty)
        }
    }
}
