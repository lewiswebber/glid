//
//  GetStartedView.swift
//  Glid
//

import SwiftUI

/// The first screen after the launch screen: a Create new wallet and an Import wallet button at the bottom. The
/// gradient and the glid logo are drawn by `OnboardingView`, so they stay put as this comes and goes; it looks like
/// the launch screen so the two blend together.
struct GetStartedView: View {
    let onCreateWallet: () -> Void
    let onImportWallet: () -> Void
    @Environment(\.isShortScreen) private var isShort

    var body: some View {
        VStack(spacing: 0) {
            PillButton("Create new wallet", style: .black, size: .large, action: onCreateWallet)

            TextButton("Import wallet", action: onImportWallet)
        }
        // Narrower than the screen, as in the design; less so on a short screen, where the buttons are small enough already.
        .padding(.horizontal, isShort ? UISettings.spacingLarge : UISettings.sizeMedium)
        .padding(.bottom, UISettings.spacingSmall)
        // The buttons sit at the bottom of the screen, over the logo that `OnboardingView` centres behind them.
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom)
        // No wider than a flow is, and centred on the display like the logo: the safe area keeps the buttons clear of a side
        // status bar (on a folding iPhone), and the same space on the other side keeps them centred. 0 on other iPhones.
        .flowWidth(isSymmetric: true)
        // The screen doesn't move with the keyboard. Coming back from the wallet name, the keyboard is still going
        // down as this fades in, and the logo would slide down with the room it leaves.
        .ignoresSafeArea(.keyboard)
    }
}
