//
//  PasswordTextField.swift
//  Glid
//

import SwiftUI
import UIKit

/// The app's big input for a password: large text, like `ClearableTextField` (the same look, see "Text inputs" in `UISettings`), that can show or hide
/// what is typed. It is one UIKit field whose secure entry is switched on and off, rather than a `SecureField` and a
/// `TextField` swapped for each other: with two fields the keyboard drops and comes back as focus moves between them,
/// and the layout jumps with it.
///
/// Focus is a binding rather than a `FocusState`, which UIKit's field can't take part in. A field that starts out with
/// `isFocused` true takes the keyboard as soon as it is on screen. The binding is only written when the field's
/// state differs from it, and then a moment later: the field reports having the keyboard at once when it is asked for it in
/// `updateUIView`, and state can't be changed while the screen is being updated.
struct PasswordTextField: UIViewRepresentable {
    let title: String
    @Binding var text: String
    /// Whether the text shows instead of dots.
    let isRevealed: Bool
    @Binding var isFocused: Bool
    var returnKey: UIReturnKeyType = .default
    /// The text's colour, which follows the flow's (see `stepForeground`), and the colour scheme it is resolved in.
    @Environment(\.stepForeground) private var foreground
    @Environment(\.colorScheme) private var colorScheme
    var onSubmit: () -> Void = {}

    @ScaledMetric(relativeTo: UISettings.inputFont.textStyle) private var fontSize = UISettings.inputFont.size

    private var font: UIFont {
        AppUIFont.font(size: fontSize, weight: UISettings.inputWeight)
    }

    /// What the field is drawn with, to know when it has to be drawn again.
    fileprivate struct Look: Equatable {
        let foreground: Color
        let colorScheme: ColorScheme
        let fontSize: CGFloat
    }

    private var look: Look { Look(foreground: foreground, colorScheme: colorScheme, fontSize: fontSize) }

    /// Gives the field its font, letter spacing and colours, which follow the colour scheme it is in. Done when it is made
    /// and whenever the look changes, not on every update: setting the attributes while the text is being typed would
    /// redraw it.
    private func applyLook(to field: FocusableTextField) {
        // The colour is dynamic, so the field has to be in the scheme the flow is in, not the device's.
        field.overrideUserInterfaceStyle = colorScheme == .dark ? .dark : .light
        let color = UIColor(foreground)
        let kern = fontSize * UISettings.inputTracking
        field.defaultTextAttributes = field.defaultTextAttributes.merging([
            .font: font,
            .foregroundColor: color,
            .kern: kern
        ]) { _, new in new }
        field.tintColor = color
        // The placeholder has the field's font, or it is laid out in a different one from the text.
        field.attributedPlaceholder = NSAttributedString(
            string: title,
            attributes: [
                .foregroundColor: color.withAlphaComponent(UISettings.placeholderOpacity),
                .font: font,
                .kern: kern
            ]
        )
    }

    /// One line of text high whatever it holds, so the field doesn't change height between its placeholder and typed
    /// text, or with the keyboard, and what is laid out around it stays put. It takes the width it is offered.
    func sizeThatFits(_ proposal: ProposedViewSize, uiView: FocusableTextField, context: Context) -> CGSize? {
        CGSize(width: proposal.width ?? 0, height: ceil(font.lineHeight))
    }

    func makeUIView(context: Context) -> FocusableTextField {
        let field = FocusableTextField()
        field.delegate = context.coordinator
        field.addTarget(context.coordinator, action: #selector(Coordinator.textChanged(_:)), for: .editingChanged)
        applyLook(to: field)
        context.coordinator.look = look
        // No password AutoFill: it is a passphrase for a backup, not a login, and the Passwords bar above the keyboard
        // comes and goes as the focus moves or the field switches between secure and plain, changing the keyboard's
        // height and making what rides on it jump. A secure field gets that bar unless it has the one-time code content
        // type, which is the way to keep it off (an empty or no content type doesn't).
        field.textContentType = .oneTimeCode
        field.autocapitalizationType = .none
        field.autocorrectionType = .no
        field.spellCheckingType = .no
        field.accessibilityLabel = title
        return field
    }

    func updateUIView(_ field: FocusableTextField, context: Context) {
        context.coordinator.parent = self

        if context.coordinator.look != look {
            applyLook(to: field)
            context.coordinator.look = look
        }
        field.returnKeyType = returnKey
        if field.text != text { field.text = text }

        if field.isSecureTextEntry == isRevealed {
            // Switching secure entry on the field that has the keyboard would clear what is typed next, and reset the
            // font and colour, so the text and the caret are put back.
            let caret = field.selectedTextRange
            let current = field.text
            field.isSecureTextEntry = !isRevealed
            field.text = nil
            field.text = current
            applyLook(to: field)
            field.selectedTextRange = caret
        }

        // Only ever asks for the keyboard, never takes it back: when focus moves from one field to the next, the first
        // letting go while the second takes it would drop the keyboard and bring it up again. The keyboard goes down
        // with the screen.
        field.wantsFocus = isFocused
        if isFocused && field.window != nil && !field.isFirstResponder {
            field.becomeFirstResponder()
        }
    }

    func makeCoordinator() -> Coordinator {
        Coordinator(self)
    }

    final class Coordinator: NSObject, UITextFieldDelegate {
        var parent: PasswordTextField
        /// What the field was last drawn with.
        fileprivate var look: Look?

        init(_ parent: PasswordTextField) {
            self.parent = parent
        }

        @objc func textChanged(_ field: UITextField) {
            parent.text = field.text ?? ""
        }

        func textFieldDidBeginEditing(_ field: UITextField) {
            setFocus(true)
        }

        func textFieldDidEndEditing(_ field: UITextField) {
            setFocus(false)
        }

        /// Tells the screen whether the field has the keyboard. Asking the field for the keyboard (in `updateUIView`) reports back
        /// at once, while the screen is being updated, and state can't be changed then: it is already what it is asked to be, so there
        /// is nothing to write. When it isn't (the person tapped the field, or the keyboard went away), it is written a moment later.
        private func setFocus(_ isFocused: Bool) {
            guard parent.isFocused != isFocused else { return }
            Task { parent.isFocused = isFocused }
        }

        func textFieldShouldReturn(_ field: UITextField) -> Bool {
            parent.onSubmit()
            return false
        }
    }
}

/// A text field that takes the keyboard when it gets to a window, if it was asked to: asked for before that, the
/// request is lost.
final class FocusableTextField: UITextField {
    var wantsFocus = false

    override func didMoveToWindow() {
        super.didMoveToWindow()
        if window != nil && wantsFocus && !isFirstResponder {
            becomeFirstResponder()
        }
    }
}
