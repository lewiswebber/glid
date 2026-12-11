//
//  BackupPasswordView.swift
//  Glid
//

import SwiftUI

/// The first of the two screens of the iCloud backup's password: choosing it, with how strong it looks under the field. Weak can't
/// be used; okay and strong can, and go on to `BackupPasswordConfirmView`, where it is typed again. The password is held by the flow
/// (a binding), so going back from the second screen finds it still here.
struct BackupPasswordView: View {
    @Binding var password: String
    let onContinue: () -> Void

    /// Whether the password is shown as text.
    @State private var showsPassword = false
    /// Whether the field has the keyboard. It starts with it, which it takes as soon as it is on screen.
    @State private var isFocused = true
    @Environment(\.isShortScreen) private var isShort
    @Environment(\.stepForeground) private var stepForeground

    /// The gap between the heading and the field.
    private var fieldGap: CGFloat { StepLayout.fieldGap(isShort: isShort) }
    /// The strength bars' height: a thin line, like the progress line, not a size of the layout.
    private let strengthBarHeight: CGFloat = 4

    private var isLongEnough: Bool { password.count >= BackupPassword.minimumLength }
    private var isCommon: Bool { BackupPassword.isCommon(password) }
    private var strength: BackupPassword.Strength { BackupPassword.strength(of: password) }
    private var canContinue: Bool { BackupPassword.isAcceptable(password) }

    /// What is still missing, or what to know, shown under the field once something has been typed.
    private var hint: LocalizedStringKey {
        if !isLongEnough { return "Use at least \(BackupPassword.minimumLength) characters." }
        if isCommon { return "That password is too common. Choose another." }
        if strength == .weak { return "Too easy to guess. Make it longer, or mix in capitals, numbers and symbols." }
        if strength != .strong { return "Longer is stronger. A few random words works well." }
        return "We can't reset it. Write it down somewhere safe."
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            VStack(alignment: .leading, spacing: 0) {
                StepHeading(
                    title: "Create a backup password",
                    message: "This password protects your wallets and contacts in iCloud, so only you can open them. We never see or save it. Only a code made from it stays on this phone, so your backup can update itself."
                )

                RevealablePasswordField(
                    title: "Password",
                    text: $password,
                    isRevealed: $showsPassword,
                    isFocused: $isFocused,
                    returnKey: .continue,
                    onSubmit: continueIfAllowed
                )
                .padding(.top, fieldGap)

                VStack(alignment: .leading, spacing: UISettings.spacingMedium) {
                    strengthIndicator

                    Text(hint)
                        .appFont(.tiny)
                        // Room for two lines, so the hint changing doesn't move anything.
                        .lineLimit(2, reservesSpace: true)
                        .stepText(0.5)
                }
                .padding(.top, isShort ? UISettings.spacingMedium : UISettings.spacingMedium * 2)
                // Only once there is something to go by, so the form starts calm.
                .opacity(password.isEmpty ? 0 : 1)
                .animation(.easeOut(duration: StepTiming.buttonEnableFade), value: password.isEmpty)
            }
            .stepContent()

            Spacer(minLength: 0)
        }
        // The button rides on top of the keyboard.
        .safeAreaInset(edge: .bottom) {
            PillButton("Continue", style: .black, size: .large, action: continueIfAllowed)
                .disabled(!canContinue)
                .opacity(canContinue ? 1 : 0.5)
                .animation(.easeOut(duration: StepTiming.buttonEnableFade), value: canContinue)
                .stepContent()
                .padding(.bottom, StepLayout.keyboardGap(isShort: isShort))
        }
    }

    /// How strong the password looks: three bars that fill in as it gets stronger, and a word. Weak can't be used; okay can, with the
    /// bars showing there is more to get.
    private var strengthIndicator: some View {
        let look: (filledBars: Int, color: Color, word: LocalizedStringKey) = switch strength {
        case .weak: (1, UISettings.errorColor, "Weak")
        case .okay: (2, UISettings.warningColor, "Okay")
        case .strong: (3, UISettings.successColor, "Strong")
        }

        return HStack(spacing: UISettings.spacingMedium) {
            HStack(spacing: UISettings.spacingXS) {
                ForEach(0..<3, id: \.self) { bar in
                    Capsule()
                        .fill(bar < look.filledBars ? look.color : stepForeground.opacity(0.2))
                        .frame(height: strengthBarHeight)
                }
            }
            .animation(.easeOut(duration: StepTiming.buttonEnableFade), value: strength)

            Text(look.word)
                .appFont(.tiny)
                .stepText(0.5)
                // The width of the longest word, so the bars don't change length as the word does.
                .frame(minWidth: UISettings.sizeMedium, alignment: .trailing)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Password strength")
        .accessibilityValue(look.word)
    }

    private func continueIfAllowed() {
        guard canContinue else { return }
        isFocused = false
        onContinue()
    }
}
