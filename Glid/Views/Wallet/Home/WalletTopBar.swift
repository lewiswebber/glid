//
//  WalletTopBar.swift
//  Glid
//
//  Created by Lewis Webber on 26/10/2026.
//

import SwiftUI

/// The profile button (the stats button is commented out for now). The wallet's name between them is drawn by `WalletView`, outside the screen
/// that the theme switcher scales, so it doesn't move or change size when the switcher opens.
struct WalletTopBar: View {
    /// Opacity of the profile and stats buttons.
    var buttonsOpacity: CGFloat = 1
    /// Blur radius of the profile and stats buttons, which grows as they fade.
    var buttonsBlur: CGFloat = 0
    /// Called when the profile button is tapped.
    var onProfile: () -> Void = {}

    var body: some View {
        HStack {
            /// Please do not delete the commented buttons below, I might change it back to those later
//            Button(action: onProfile) {
//                Image("ProfilePhoto")
//                    .resizable()
//                    .scaledToFill()
//                    .frame(width: UISettings.sizeLarge, height: UISettings.sizeLarge)
//                    .clipShape(.circle)
//            }
//            .accessibilityLabel("Profile")
//            .opacity(buttonsOpacity)
//            .blur(radius: buttonsBlur)
//            // Gone, shape and all, in the zoomed-out theme switcher.
//            .fadesInSkeleton()

            Spacer()

//            if showsStats {
//                PillButton(icon: .stats, accessibilityLabel: "Stats", size: .large) {
//                    // TODO: Show stats
//                }
//                .opacity(buttonsOpacity)
//                .blur(radius: buttonsBlur)
//                .fadesInSkeleton()
//            }
        }
        .frame(height: UISettings.sizeLarge)
        .padding(.leading, UISettings.spacingLarge)
        .padding(.trailing, UISettings.spacingMedium)
    }
}
