//
//  ThemePreviewScreen.swift
//  Glid
//
//  Created by Lewis Webber on 31/10/2026.
//

import SwiftUI

/// A wallet's screen as a still picture in its theme, for the previews of the wallets in the theme switcher. It is
/// laid out like the real screen, from the same pieces, but nothing on it moves or responds; it is shown as a
/// skeleton, with just the balance in full.
struct ThemePreviewScreen: View {
    let theme: Theme
    let variant: ThemeVariant
    /// The theme and variant the background was just changed from, which fade out under the new ones. A nil theme
    /// means the theme didn't change.
    var previousTheme: Theme?
    var previousVariant: ThemeVariant?
    /// How far `variant` has faded in over `previousVariant`, from 0 to 1.
    var blend: Double = 1
    /// The wallet whose balance and transactions show.
    let wallet: Wallet
    /// Whether the background moves.
    let animatesBackground: Bool
    /// The same measurements the real screen is laid out with.
    let safeTop: CGFloat
    let leadingInset: CGFloat
    let trailingInset: CGFloat
    /// The bottom of the screen's safe area, which a new wallet's button sits above.
    let safeBottom: CGFloat
    /// How far the transactions card reaches below the bottom of the screen.
    let cardBottomOverhang: CGFloat
    /// How many transactions the card shows.
    let transactionCount: Int
    /// The fold, in the same coordinates as the insets, when the real screen is split in two (the open display of a folding
    /// iPhone in landscape): the transactions in full on its left, and everything else on its right, as on the real screen.
    var splitFold: CGRect?
    /// The screen's own leading and top safe area, which the split card keeps clear of. `leadingInset` is where the right
    /// section starts, when split.
    var safeLeading: CGFloat = 0
    var cardTop: CGFloat = 0
    /// The display's corner radius, so the split card's corner is concentric with it, as on the real screen. 0 when unknown.
    var screenCornerRadius: CGFloat = 0
    /// How many transactions the split card shows: all it has room for.
    private let splitTransactionCount = 12

    var body: some View {
        background
            .overlay { content }
            .overlay(alignment: .topLeading) { splitCard }
            .environment(\.themeVariant, variant)
            .environment(\.isSkeleton, true)
            .environment(\.animatesBackground, animatesBackground)
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }

    /// A new variant fades in over the last, which stays solid under it: if the last faded out at the same time, what
    /// is behind would show through the middle. The fade is driven by `blend` and is the same for every theme.
    private var background: some View {
        ZStack {
            // Only there during a fade, so a Glow background doesn't run twice the rest of the time.
            if let previousVariant {
                ThemeBackground(theme: previousTheme ?? theme, variant: previousVariant)
            }
            ThemeBackground(theme: theme, variant: variant)
                .opacity(blend)
        }
    }

    /// The same order and spacing as the real screen's column.
    private var content: some View {
        VStack(spacing: 0) {
            WalletTopBar()

            WalletsPill(walletCount: 0, selectedIndex: 0, isSwiping: false, onOpen: {})

            Spacer(minLength: 0).frame(maxHeight: UISettings.sizeXL)

            BalanceView(wallet: wallet)

            Spacer(minLength: UISettings.sizeSmall)

            if wallet.isNew {
                // As on the real screen: just the Add money button, no actions and no card.
                PillButton("Add money to wallet", icon: .plus, style: .black) {}
                    .padding(.horizontal, UISettings.sizeSmall)
                    // The real screen's column pads by this as well.
                    .padding(.horizontal, UISettings.spacingXS)
                    .padding(.bottom, safeBottom + UISettings.spacingXS)
            } else if splitFold != nil {
                // The card has its own section, so the actions sit at the bottom.
                WalletActionBar(isSendEnabled: wallet.canSend, onSend: {}, onReceive: {}, onScanned: { _ in })
                    .padding(.horizontal, UISettings.spacingXS)
                    .padding(.bottom, safeBottom + UISettings.spacingXS)
            } else {
                VStack(spacing: UISettings.spacingXS) {
                    WalletActionBar(isSendEnabled: wallet.canSend, onSend: {}, onReceive: {}, onScanned: { _ in })

                    TransactionsView(
                        transactions: Array(wallet.transactions.prefix(transactionCount)),
                        minimumRows: transactionCount
                    )
                }
                .padding(.horizontal, UISettings.spacingXS)
                .padding(.bottom, -cardBottomOverhang)
            }
        }
        .padding(.top, safeTop)
        .padding(.leading, leadingInset)
        .padding(.trailing, trailingInset)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    /// The transactions in full, left of the fold, when the screen is split.
    @ViewBuilder
    private var splitCard: some View {
        if let splitFold, !wallet.isNew {
            TransactionsView(
                transactions: Array(wallet.transactions.prefix(splitTransactionCount)),
                isScrollable: true,
                isScrollEnabled: false,
                isExpanded: true,
                topLeadingRadius: TransactionsView.concentricRadius(
                    screenRadius: screenCornerRadius,
                    edgeDistance: min(safeLeading + UISettings.spacingXS, cardTop)
                )
            )
            .frame(width: max(splitFold.minX - safeLeading - 2 * UISettings.spacingXS, 0))
            .frame(maxHeight: .infinity, alignment: .top)
            .padding(.bottom, -cardBottomOverhang)
            .padding(.leading, safeLeading + UISettings.spacingXS)
            .padding(.top, cardTop)
        }
    }
}
