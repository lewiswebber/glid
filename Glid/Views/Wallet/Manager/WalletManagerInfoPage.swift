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
                .padding(.bottom, WalletManagerLayout.headerGap)
                .stepContent()

            ScrollView {
                VStack(alignment: .leading, spacing: UISettings.spacingXL) {
                    WalletManagerParagraph(text: paragraph)
                    content
                }
                .padding(.horizontal, WalletManagerLayout.inset)
                .padding(.top, UISettings.spacingXL - WalletManagerLayout.headerGap)
            }
            .scrollIndicators(.hidden)
            .contentMargins(.bottom, UISettings.spacingXL, for: .scrollContent)
            .fadesAtScrollEdges()
            .blocksSwipeDownWhenScrolled($blocksSwipeDown)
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

/// A line of text, in red, as tall as a pill and with no shape: for what can't be undone.
struct WalletManagerRedLink: View {
    let title: LocalizedStringKey
    let action: () -> Void

    init(_ title: LocalizedStringKey, action: @escaping () -> Void) {
        self.title = title
        self.action = action
    }

    var body: some View {
        Button(action: action) {
            Text(title)
                .appFont(.small)
                .textCase(.uppercase)
                .foregroundStyle(WalletManagerLayout.destructiveColor)
                .frame(maxWidth: .infinity)
                .frame(height: PillSize.large.height)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

/// A heading and what is under it: a group of rows in a page of the wallet manager (the active wallets, the other ones). Leave the whole
/// section out when it has nothing in it.
struct WalletManagerSection<Content: View>: View {
    let title: LocalizedStringKey
    @ViewBuilder let content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: UISettings.spacingMedium) {
            Text(title)
                .appFont(.small)
                .textCase(.uppercase)
                .foregroundStyle(.primary.opacity(0.5))
            content
        }
    }
}

/// Rows in a rounded card, wider than the text of the page, with a divider between them (none after the last).
struct WalletManagerCardList<Item: Identifiable, Row: View>: View {
    let items: [Item]
    @ViewBuilder let row: (Item) -> Row

    var body: some View {
        VStack(spacing: UISettings.spacingMedium) {
            ForEach(Array(items.enumerated()), id: \.element.id) { index, item in
                if index > 0 { RowDivider() }
                row(item)
            }
        }
        .managerCard(widerThanText: true)
    }
}
