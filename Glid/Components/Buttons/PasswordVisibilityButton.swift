//
//  PasswordVisibilityButton.swift
//  Glid
//

import SwiftUI

/// The eye at the right end of a `PasswordTextField`, which shows or hides what is typed. It has a wider area to hit than
/// the icon, and the field is padded by `width` so its text stays clear of it.
struct PasswordVisibilityButton: View {
    @Binding var isShown: Bool

    /// Width of the button's area, as the clear button's in `ClearableTextField`.
    static let width = UISettings.spacingXL * 1.5

    var body: some View {
        Button {
            isShown.toggle()
        } label: {
            AppIcon(isShown ? "hide" : "show")
                .stepText(0.5)
                .frame(width: Self.width, height: UISettings.sizeMedium, alignment: .trailing)
                .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(isShown ? "Hide password" : "Show password")
    }
}
