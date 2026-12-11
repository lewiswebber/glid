//
//  SearchBar.swift
//  Glid
//

import SwiftUI

/// The search bar of a list that is filtered as it is typed in, like the system's: a capsule of Liquid Glass with a magnifying glass, the text,
/// and a clear button once there is some. The list keeps clear of it, and it sits above the keyboard: that is the screen's to arrange.
struct SearchBar: View {
    @Binding var text: String
    var isFocused: FocusState<Bool>.Binding

    var body: some View {
        HStack(spacing: UISettings.spacingSmall) {
            Image(systemName: "magnifyingglass")
                .font(.system(size: UISettings.fontMedium))
                .stepText(0.5)
                .accessibilityHidden(true)

            TextField("Search", text: $text)
                .appFont(.regular)
                .focused(isFocused)
                .submitLabel(.search)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()

            if !text.isEmpty {
                Button {
                    text = ""
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .font(.system(size: UISettings.fontMedium))
                        .stepText(0.5)
                        .contentShape(.rect)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Clear search")
            }
        }
        .padding(.horizontal, UISettings.spacingLarge)
        .frame(height: UISettings.sizeMedium)
        // The system's Liquid Glass, as its own search bars.
        .glassEffect(.regular, in: Capsule())
    }
}

/// Brings the keyboard up as a screen with a search comes in. Asked for before the field is on screen, the request can be lost, so it waits a
/// moment, and asks again if the field still hasn't taken focus. Run it from the screen's `.task`.
func focusWhenReady(_ focus: FocusState<Bool>.Binding) async {
    for _ in 0..<3 {
        try? await Task.sleep(for: .milliseconds(50))
        guard !Task.isCancelled else { return }
        focus.wrappedValue = true
        try? await Task.sleep(for: .milliseconds(150))
        guard !Task.isCancelled else { return }
        if focus.wrappedValue { return }
    }
}
