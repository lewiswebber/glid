//
//  WalletUnavailableView.swift
//  Glid
//
//  Created by Lewis Webber on 15/11/2026.
//

import SwiftUI

/// Stands in for the balance when there is no wallet to show, whether none was made or its data didn't load.
struct WalletUnavailableView: View {
    var body: some View {
        VStack(spacing: UISettings.spacingMedium) {
            EmptyStateImage()

            Text("Couldn't load your wallet")
                .appFont(.small)
                .textCase(.uppercase)
                .padding(.top, UISettings.sizeSmall)
                .foregroundStyle(.white.opacity(0.5))
                .multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity)
    }
}
