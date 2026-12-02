//
//  WalletManagerInfoPage.swift
//  Glid
//

import SwiftUI

/// What the manager's pages about what is kept share (the iCloud backups, the wallets on this phone): the header, a short paragraph, and
/// a list under it in a scroll view. The scroll view tells the manager when it is scrolled away from its top, so a swipe down scrolls it
/// instead of closing the sheet.
struct WalletManagerInfoPage<Content: View>: View {
    let title: LocalizedStringResource
    let paragraph: LocalizedStringKey
    /// The screen's bottom safe area and how far the sheet reaches past it.
    let bottomInset: CGFloat
    /// The space above the header.
    let topInset: CGFloat
    @Binding var blocksSwipeDown: Bool
    let onBack: () -> Void
    @ViewBuilder let content: Content

    var body: some View {
        VStack(spacing: 0) {
            WalletManagerPageHeader(title: title, onBack: onBack)
                .stepContent()

            ScrollView {
                VStack(alignment: .leading, spacing: UISettings.spacingXL) {
                    WalletManagerParagraph(text: paragraph)
                    content
                }
                .padding(.horizontal, WalletManagerLayout.inset)
                .padding(.top, UISettings.spacingXL)
            }
            .scrollIndicators(.hidden)
            .contentMargins(.bottom, UISettings.spacingXL, for: .scrollContent)
            .onScrollGeometryChange(for: Bool.self) { geometry in
                geometry.contentOffset.y <= -geometry.contentInsets.top + 1
            } action: { _, isAtTop in
                blocksSwipeDown = !isAtTop
            }
            .stepContent()
        }
        .padding(.top, topInset)
        .padding(.bottom, bottomInset)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .onDisappear { blocksSwipeDown = false }
    }
}

/// A line in the place of a list that has nothing in it, or is still being looked for.
struct WalletManagerNote: View {
    let text: LocalizedStringKey

    var body: some View {
        Text(text)
            .appFont(.small, weight: .light)
            .foregroundStyle(.primary.opacity(0.5))
            .multilineTextAlignment(.center)
            .frame(maxWidth: .infinity)
    }
}
