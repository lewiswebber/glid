//
//  WalletsPill.swift
//  Glid
//
//  Created by Lewis Webber on 26/10/2026.
//

import SwiftUI

/// The button that opens the wallet manager, which turns into pagination dots while swiping between wallets.
struct WalletsPill: View {
    let walletCount: Int
    /// The wallet showing. Its dot lights up once the swipe has arrived there.
    let selectedIndex: Int
    let isSwiping: Bool
    let onOpen: () -> Void
    @Environment(\.themeVariant) private var variant

    /// The pill's content is at least this tall, so it keeps its height while the text and dots swap.
    private let contentMinHeight = UISettings.sizeXS

    /// The width the label (the text and icon, or the icon alone) takes at its natural size, measured as it is drawn.
    @State private var labelWidth: CGFloat = 0

    /// The width of the row of dots: one per wallet, with a gap between.
    private var dotsWidth: CGFloat {
        let count = CGFloat(max(walletCount, 1))
        return count * UISettings.sizeXS + (count - 1) * UISettings.spacingXS
    }

    var body: some View {
        Button(action: onOpen) {
            // Both are always there and cross-fade. The pill is as wide as the one showing (the label's own width, or the
            // dots'), so it grows or shrinks with them, and animates between the two widths.
            ZStack {
                HStack(spacing: UISettings.spacingXS) {
                    /// Please do not delete the commented text and image below, I might change it back to those later
                    Text("Wallets")
                        .appFont(.small, weight: .medium)
                        .textCase(.uppercase)
                    Image("chevron_down_bold")
                        .renderingMode(.template)
//                    Image("menu_bold")
//                        .renderingMode(.template)
                }
                // Its natural width, not squeezed to the pill's, which is worked out from it.
                .fixedSize()
                .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { labelWidth = $0 }
                .opacity(isSwiping ? 0 : 1)

                paginationDots
                    .opacity(isSwiping ? 1 : 0)
            }
            // The text, icon and dots fade out in the skeleton view, leaving the pill's shape.
            .fadesInSkeleton()
            .frame(width: isSwiping ? dotsWidth : labelWidth)
            .frame(minHeight: contentMinHeight)
            .foregroundStyle(variant.tintColor)
            .padding(.horizontal, UISettings.spacingLarge)
            .padding(.vertical, UISettings.spacingMedium)
            // Stays light glass in dark mode too.
            .background { GlassBackground(shape: Capsule(), style: .lightTint) }
        }
        .buttonStyle(.plain)
        .animation(.smooth(duration: 0.3), value: isSwiping)
        .animation(.smooth(duration: 0.3), value: walletCount)
        .accessibilityLabel("Wallets")
    }

    /// One dot per wallet. The selected wallet's dot is the strongest.
    private var paginationDots: some View {
        HStack(spacing: UISettings.spacingXS) {
            ForEach(0..<walletCount, id: \.self) { index in
                Circle()
                    .frame(width: UISettings.sizeXS, height: UISettings.sizeXS)
                    .opacity(index == selectedIndex ? 1 : 0.25)
            }
        }
        .animation(.smooth(duration: 0.25), value: selectedIndex)
        .accessibilityHidden(true)
    }
}
