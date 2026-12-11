//
//  AddWalletSheet.swift
//  Glid
//

import SwiftUI

/// The sheet that Add new wallet opens, as the transaction details do: Create a new wallet, or Import wallet. Either
/// closes it at once, and the wallet manager goes on to that flow.
struct AddWalletSheet: View {
    /// The wallet's variant, for the glass tint (see `contentSizedSheet`).
    let variant: ThemeVariant
    let onChoose: (AddWalletOption) -> Void

    @Environment(\.colorScheme) private var colorScheme

    private var plusStyle: GlassStyle {
        colorScheme == .dark ? .lightTint : .darkTint
    }

    var body: some View {
        VStack(spacing: 0) {
            // A plus on tinted glass, the opposite of the sheet's (light on dark, dark on light), with what the sheet is for
            // under it.
            PillIcon.plus
                .glassColorScheme(plusStyle)
                .frame(width: UISettings.sizeLarge, height: UISettings.sizeLarge)
                .background { GlassBackground(shape: Circle(), style: plusStyle).environment(\.themeVariant, variant) }

            Text("Add new wallet")
                .appFont(.small)
                .textCase(.uppercase)
                .foregroundStyle(.primary.opacity(0.5))
                .padding(.top, UISettings.spacingMedium)

            VStack(spacing: UISettings.spacingMedium) {
                WalletManagerRow(
                    "Create a new wallet",
                    "Make a brand new wallet with its own recovery phrase"
                ) { onChoose(.create) }
                .wrapsText()

                RowDivider()

                WalletManagerRow(
                    "Import wallet",
                    "Restore one from a phrase or iCloud backup"
                ) { onChoose(.importWallet) }
                .wrapsText()
            }
            .padding(.top, UISettings.spacingXL * 2)
        }
        .foregroundStyle(.primary)
        .padding(.horizontal, WalletManagerLayout.inset)
        .padding(.top, UISettings.spacingXL * 2)
        .padding(.bottom, UISettings.spacingXL)
        .contentSizedSheet(variant: variant)
    }
}

/// What can be added from the wallet manager, which decides the screen the flow opens on.
enum AddWalletOption {
    case create
    case importWallet

    var firstStep: OnboardingStep {
        switch self {
        case .create: .name
        case .importWallet: .importChoice
        }
    }
}
