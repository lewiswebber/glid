//
//  ContactNameStep.swift
//  Glid
//

import SwiftUI

/// The step that asks for a contact's name, in a step flow with the keyboard up: the heading, the name field with the characters left, and a button
/// that rides on the keyboard. Shared by adding a contact in the wallet manager (Done) and by saving the address being sent to (Next).
struct ContactNameStep: View {
    @Binding var name: String
    var isFocused: FocusState<Bool>.Binding
    let buttonTitle: LocalizedStringKey
    /// Called by the button and by Return, once there is a name.
    let onContinue: () -> Void

    @Environment(\.isShortScreen) private var isShort

    private var trimmedName: String { Contact.cleaned(name) }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            VStack(alignment: .leading, spacing: 0) {
                StepHeading(
                    title: "Name your contact",
                    message: "Pick a name you will recognise. It stays on this phone, and you can change it any time."
                )

                ClearableTextField(
                    "Contact name",
                    text: $name,
                    prompt: "John Smith",
                    isFocused: isFocused
                )
                .textInputAutocapitalization(.words)
                .autocorrectionDisabled()
                .submitLabel(.done)
                .onSubmit(continueIfNamed)
                .padding(.top, StepLayout.fieldGap(isShort: isShort))
                // Cut off past the limit, as the wallet's name is. Done here rather than in a binding: a binding that hands back the old
                // value leaves the field showing the extra characters.
                .onChange(of: name) {
                    if name.count > Contact.maxNameLength { name = String(name.prefix(Contact.maxNameLength)) }
                }

                Text("^[\(max(Contact.maxNameLength - name.count, 0)) character](inflect: true) left")
                    .appFont(.tiny)
                    .stepText(0.5)
                    .padding(.top, UISettings.spacingMedium)
            }
            .stepContent()

            // Never closer to the button than this, whatever the keyboard leaves.
            Spacer(minLength: UISettings.spacingMedium)

            PillButton(buttonTitle, style: .black, size: .large, action: continueIfNamed)
                .disabled(trimmedName.isEmpty)
                .opacity(trimmedName.isEmpty ? 0.5 : 1)
                .stepContent()
                .padding(.bottom, StepLayout.keyboardGap(isShort: isShort))
        }
    }

    private func continueIfNamed() {
        guard !trimmedName.isEmpty else { return }
        onContinue()
    }
}
