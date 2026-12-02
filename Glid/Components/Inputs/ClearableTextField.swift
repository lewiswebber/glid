//
//  ClearableTextField.swift
//  Glid
//

import SwiftUI

/// The app's big text input: large light text on a gradient, growing to a few lines, with a clear button at the
/// right once it holds something. Used for the send address and the wallet name.
///
/// It sets its own look only. Keyboard options (`submitLabel`, `onSubmit`, autocapitalisation) and `disabled` go on
/// it from outside. With the default line limit of 1 it is a single-line field and Return submits it; a field that
/// may grow takes Return as a new line, so one that wants no newlines removes them as they come in.
struct ClearableTextField: View {
    private let title: LocalizedStringKey
    @Binding private var text: String
    private let prompt: LocalizedStringKey
    private let lineLimit: ClosedRange<Int>
    private var isFocused: FocusState<Bool>.Binding
    @Environment(\.stepForeground) private var foreground

    /// Width of the clear button's area at the right end of the field.
    private let clearButtonSpace = UISettings.spacingXL * 1.5

    /// - Parameters:
    ///   - title: What VoiceOver calls the field.
    ///   - lineLimit: One line to start with; a longer text wraps onto more, up to the upper bound, then scrolls.
    init(
        _ title: LocalizedStringKey,
        text: Binding<String>,
        prompt: LocalizedStringKey,
        lineLimit: ClosedRange<Int> = 1...1,
        isFocused: FocusState<Bool>.Binding
    ) {
        self.title = title
        _text = text
        self.prompt = prompt
        self.lineLimit = lineLimit
        self.isFocused = isFocused
    }

    var body: some View {
        TextField(
            title,
            text: $text,
            prompt: Text(prompt).foregroundStyle(foreground.opacity(UISettings.placeholderOpacity)),
            // A field of one line stays a plain single-line field: Return submits it. One that may grow takes Return
            // as a new line.
            axis: lineLimit.upperBound > 1 ? .vertical : .horizontal
        )
        // One line to start with; a longer text wraps onto more, so all of it shows.
        .lineLimit(lineLimit)
        // Moves the text down without taking up room, so the field can grow from one line.
        .offset(y: UISettings.sizeSmall / 2)
        .appFont(UISettings.inputFont, weight: UISettings.inputWeight)
        .tracking(UISettings.inputFont.size * UISettings.inputTracking)
        .foregroundStyle(foreground)
        .tint(foreground)
        .focused(isFocused)
        // Keeps the text clear of the clear button. Always, so the text doesn't shift when the button appears.
        .padding(.trailing, clearButtonSpace)
        .frame(minHeight: UISettings.spacingXL)
        // Always there, and only invisible while the field is empty: adding it after a paste made the text jump.
        .overlay(alignment: .topTrailing) {
            clearButton
                .opacity(text.isEmpty ? 0 : 1)
                .allowsHitTesting(!text.isEmpty)
                .accessibilityHidden(text.isEmpty)
                .animation(.smooth(duration: 0.2), value: text.isEmpty)
        }
        .padding(.top, -UISettings.spacingXS)
        .padding(.bottom, UISettings.spacingMedium)
        .accessibilityLabel(title)
    }

    /// The standard clear button: a filled circle with a cross, which empties the field and keeps the keyboard up.
    private var clearButton: some View {
        Button {
            text = ""
            isFocused.wrappedValue = true
        } label: {
            Image(systemName: "xmark.circle.fill")
                .font(.system(size: UISettings.fontLarge))
                .foregroundStyle(foreground.opacity(0.5))
                // A bigger area to hit than the icon itself.
                .frame(width: clearButtonSpace, height: UISettings.sizeMedium, alignment: .trailing)
                .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Clear")
    }
}
