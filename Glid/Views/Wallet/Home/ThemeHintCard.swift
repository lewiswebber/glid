//
//  ThemeHintCard.swift
//  Glid
//

import SwiftUI

/// Where it is kept that the person needn't be told about themes again: they closed the hint, or they changed a theme
/// themselves. A preference of the app, not of a wallet, so a second new wallet doesn't bring it back.
enum ThemeHint {
    static let storageKey = "themeHintDone"
}

extension View {
    /// Hangs the theme hint above this view (the Add money button), over the layout, so nothing moves when it goes.
    func themeHintAbove(isShown: Bool, onClose: @escaping () -> Void) -> some View {
        modifier(ThemeHintAbove(isShown: isShown, onClose: onClose))
    }
}

private struct ThemeHintAbove: ViewModifier {
    let isShown: Bool
    let onClose: () -> Void
    /// The card's height, measured, so it can be lifted its own height clear of the view. Hidden until it is known.
    @State private var height: CGFloat = 0

    func body(content: Content) -> some View {
        content.overlay(alignment: .top) {
            if isShown {
                ThemeHintCard(onClose: onClose)
                    // Fades out as the theme switcher zooms the screen out, and back in as it closes (unless a theme was
                    // changed meanwhile: that sets `ThemeHint.storageKey`, and it is gone for good).
                    .fadesInSkeleton()
                    .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { height = $0 }
                    .offset(y: -(height + UISettings.spacingLarge))
                    .opacity(height > 0 ? 1 : 0)
                    .transition(.opacity)
            }
        }
    }
}

/// The hint on a new wallet's screen, above the Add money button, that a press and hold changes the wallet's theme. On
/// the same glass as the transactions card. Its cross closes it for good (`ThemeHint.storageKey`).
struct ThemeHintCard: View {
    let onClose: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: UISettings.spacingLarge) {
            // The cross is centred on the title's line, not on the top of the card.
            HStack(alignment: .center, spacing: UISettings.spacingSmall) {
                Text("Personalise your wallet")
                    .textCase(.uppercase)
                    .foregroundStyle(.primary)
                Spacer(minLength: 0)
                Button(action: onClose) {
                    AppIcon("cross_s")
                        // A tap area around the icon that takes no room in the layout.
                        .contentShape(Rectangle().inset(by: -UISettings.spacingSmall))
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Close")
            }
            Text("Press and hold your wallet screen to change your wallet’s theme")
                .foregroundStyle(.primary.opacity(0.5))
                // Clear of the cross's column, as the design has it.
                .padding(.trailing, UISettings.spacingSmall)
        }
        .appFont(.small)
        .multilineTextAlignment(.leading)
        .fixedSize(horizontal: false, vertical: true)
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.leading, UISettings.spacingLarge)
        .padding(.trailing, UISettings.spacingMedium)
        .padding(.top, UISettings.spacingLarge)
        .padding(.bottom, UISettings.spacingXL)
        .background { GlassBackground(shape: RoundedRectangle(cornerRadius: UISettings.cornerRadiusM)) }
    }
}
