//
//  PinNoticeSheet.swift
//  Glid
//

import SwiftUI

/// A notice as a sheet from the bottom, like the one Add new wallet opens, with a padlock where that has a plus: the PIN's, the
/// reminder after a PIN is chosen that it can't be recovered (`pinReminderSheet`), and what to do when it has been forgotten. With
/// another `icon` it is about something else (the receive screen's "Your address"). Its button, if it has one, closes it. It can't
/// be dragged away unless `canDragAway`, which gives it its handle.
struct PinNoticeSheet: View {
    /// The wallet's variant, for the glass tint (see `contentSizedSheet`).
    let variant: ThemeVariant
    var icon: PillIcon = .lock
    /// A picture in the place of the icon, in a circle of the same size (a wallet's look, on the sheets about a wallet).
    var iconView: AnyView?
    let title: LocalizedStringKey
    let message: LocalizedStringKey
    /// How solid the message is: full by default, softer where it is only to read (the sheets about a wallet).
    var messageOpacity: Double = 1
    /// Anything under the message, above the checkbox and the button.
    var extra: AnyView?
    /// How far `extra` and the button reach out past the sheet's usual inset on each side: wider than the text.
    var widenedBy: CGFloat = 0
    /// A checkbox under the message, with what it says and what it sets.
    var checkbox: (title: LocalizedStringKey, isOn: Binding<Bool>)?
    /// The button that closes it, if it is to have one.
    var buttonTitle: LocalizedStringKey?
    var onButton: () -> Void = {}
    /// Whether the button can be tapped: dimmed and still when it can't.
    var buttonIsEnabled = true
    /// A second choice under the button, as just its title, like the creation flow's two buttons.
    var secondaryTitle: LocalizedStringKey?
    var onSecondary: () -> Void = {}
    /// Whether it can also be closed by dragging it down by its handle.
    var canDragAway = false
    /// Whether it is meant to be seen over the PIN screen, which hides everything else.
    var staysOverLock = false
    /// Half the usual space under the button, so it sits lower (none under a second button, which has room of its own).
    var hasTightBottom = false

    @Environment(\.colorScheme) private var colorScheme

    /// Tinted glass the opposite of the sheet's (light on dark, dark on light), like the plus of Add new wallet.
    private var iconStyle: GlassStyle {
        colorScheme == .dark ? .lightTint : .darkTint
    }

    var body: some View {
        VStack(spacing: 0) {
            if let iconView {
                iconView
                    .frame(width: UISettings.sizeLarge, height: UISettings.sizeLarge)
                    .clipShape(Circle())
                    .accessibilityHidden(true)
            } else {
                icon
                    .glassColorScheme(iconStyle)
                    .frame(width: UISettings.sizeLarge, height: UISettings.sizeLarge)
                    .background { GlassBackground(shape: Circle(), style: iconStyle).environment(\.themeVariant, variant) }
            }

            Text(title)
                .appFont(.small)
                .textCase(.uppercase)
                .foregroundStyle(.primary.opacity(0.5))
                .lineLimit(1)
                .padding(.top, UISettings.spacingMedium)

            Text(message)
                .appFont(.small)
                .tracking(UISettings.fontSmall * StepLayout.paragraphTracking)
                .foregroundStyle(.primary.opacity(messageOpacity))
                .multilineTextAlignment(.center)
                .padding(.top, UISettings.spacingXL)

            if let extra {
                extra
                    .padding(.horizontal, -widenedBy)
                    .padding(.top, UISettings.spacingXL)
            }

            if let checkbox {
                CheckboxToggle(checkbox.title, isOn: checkbox.isOn)
                    // As wide as it is, so it sits in the middle under the centred message and not at the start of the row.
                    .fixedSize(horizontal: true, vertical: false)
                    .padding(.top, UISettings.spacingXL)
            }

            if let buttonTitle {
                PillButton(buttonTitle, style: .black, size: .large, action: onButton)
                    .disabled(!buttonIsEnabled)
                    .opacity(buttonIsEnabled ? 1 : 0.4)
                    .animation(.easeOut(duration: StepTiming.buttonEnableFade), value: buttonIsEnabled)
                    .padding(.horizontal, -widenedBy)
                    .padding(.top, UISettings.spacingXL * (checkbox == nil && extra == nil ? 2 : 1))

                if let secondaryTitle {
                    TextButton(secondaryTitle, action: onSecondary)
                        .padding(.horizontal, -widenedBy)
                }
            }
        }
        .foregroundStyle(.primary)
        .padding(.horizontal, WalletManagerLayout.inset)
        .padding(.top, UISettings.spacingXL * 2)
        // The text button under the pill has room of its own around its title, so with one the bottom has none.
        .padding(.bottom, hasTightBottom ? (secondaryTitle == nil ? UISettings.spacingXL / 2 : 0) : UISettings.spacingXL)
        .contentSizedSheet(variant: variant, isDismissable: canDragAway, staysOverLock: staysOverLock)
    }
}

extension View {
    /// Shows the PIN reminder as a sheet while `isPresented`. `onAcknowledge` is called once its button has been tapped and the sheet
    /// has slid away: what it does next (a screen going, say) would take the sheet with it before it had gone.
    /// The variant is the wallet's, for the sheet's glass, passed in as a sheet doesn't get it from the environment.
    func pinReminderSheet(isPresented: Binding<Bool>, variant: ThemeVariant, onAcknowledge: @escaping () -> Void) -> some View {
        modifier(PinReminderSheetModifier(isPresented: isPresented, variant: variant, onAcknowledge: onAcknowledge))
    }
}

private struct PinReminderSheetModifier: ViewModifier {
    @Binding var isPresented: Bool
    let variant: ThemeVariant
    let onAcknowledge: () -> Void
    /// Set by the button, so a sheet closed any other way (for privacy) doesn't go on.
    @State private var isAcknowledged = false

    func body(content: Content) -> some View {
        content
            .sheet(isPresented: $isPresented, onDismiss: finish) {
                PinNoticeSheet(
                    variant: variant,
                    title: "Remember your PIN",
                    message: "A PIN can't be recovered. If you forget it, you'd have to install Glid again and bring your wallets back from your iCloud backup or your recovery phrases, so keep those safe.",
                    buttonTitle: "I understand"
                ) {
                    isAcknowledged = true
                    isPresented = false
                }
            }
            .closesForPrivacy($isPresented)
    }

    /// Called once the sheet has gone.
    private func finish() {
        guard isAcknowledged else { return }
        isAcknowledged = false
        onAcknowledge()
    }
}
