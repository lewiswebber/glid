//
//  PhrasePill.swift
//  Glid
//

import SwiftUI

/// A recovery phrase word on a flat fill, with its number in front, half as strong as the word. With `onRemove` it has a
/// cross at its right end that takes the word out.
struct PhrasePill: View {
    let word: String
    /// The word's place in the phrase. Left out for a word that isn't in the phrase yet, like a suggestion.
    var number: Int?
    var onRemove: (() -> Void)?
    @Environment(\.stepForeground) private var foreground

    private var label: AttributedString {
        guard let number else { return AttributedString(word) }
        var numberText = AttributedString(String(format: "%02d", number))
        numberText.foregroundColor = foreground.opacity(0.5)
        return numberText + AttributedString(" \(word)")
    }

    var body: some View {
        HStack(spacing: 0) {
            Text(label)
                .appFont(.small)
                .lineLimit(1)

            if let onRemove {
                Button(action: onRemove) {
                    AppIcon("cross_s")
                        .opacity(0.5)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Remove \(word)")
            }
        }
        .padding(.leading, UISettings.spacingLarge)
        .padding(.trailing, onRemove == nil ? UISettings.spacingLarge : UISettings.spacingLarge - UISettings.spacingSmall)
        .frame(height: UISettings.sizeMedium)
        .background { FlatBackground(shape: Capsule()) }
    }
}
