//
//  TransactionsView.swift
//  Glid
//
//  Created by Lewis Webber on 25/10/2026.
//

import SwiftUI

/// The frosted card listing the wallet's transactions, with an empty state when there are none. Open, the rows are
/// grouped by month under headers, newest first.
struct TransactionsView: View {
    let transactions: [WalletTransaction]
    /// Wraps the rows in a scroll view that fills the card. When false the card hugs its content.
    var isScrollable = false
    /// Whether the rows can currently scroll. Only used when `isScrollable` is true.
    var isScrollEnabled = true
    /// Whether the card is open. The month headers and the footnote only show then, so while it is closed the last
    /// transactions can be read at a glance, and in light mode the open card gets a light grey layer for readability.
    /// Only used when `isScrollable` is true.
    var isExpanded = false
    /// Opacity of the drag indicator at the top of the card. 0 hides it, e.g. while the card is collapsed.
    var handleOpacity: CGFloat = 0
    /// How many rows tall the card is at least, so it is the same height with fewer transactions (or none) than a
    /// full one. Only used when `isScrollable` is false.
    var minimumRows = 0
    /// Space below the last row.
    var bottomInset: CGFloat = UISettings.spacingSmall
    /// Called when the rows scroll to or away from the top. Only used when `isScrollable` is true.
    var onScrolledToTopChange: (Bool) -> Void = { _ in }
    /// Called with how tall the top of the card is: the handle and the title, which sit outside the rows. A drag that
    /// starts there is for the card, not the list, however far the list has scrolled.
    var onHeaderHeightChange: (CGFloat) -> Void = { _ in }
    /// The radius of the top leading corner, when it isn't the usual one: for the card that sits in the left corner of the open
    /// display of a folding iPhone, whose screen corners are rounder (see `concentricRadius`).
    var topLeadingRadius: CGFloat?
    /// The wallet's page on a block explorer, which the footnote links to. Without one the words are plain.
    var explorerURL: URL?
    /// Called with the transaction whose row is tapped.
    var onSelect: (WalletTransaction) -> Void = { _ in }
    /// Called when the closed card is tapped, anywhere on it (a row too), to open it. Only used when `isScrollable` is
    /// true. While it is open, a tap on a row calls `onSelect`.
    var onOpen: (() -> Void)?
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @AppStorage(Currency.storageKey) private var currencyCode = Currency.defaultCode
    private let contacts = ContactStore.shared
    @State private var scrollPosition = ScrollPosition()
    /// How many of the transactions have rows. Building a row for every one of a long history made swiping to the wallet and
    /// opening and closing the card heavy, so there is a page of them, and the next page is added as the list is scrolled near
    /// its end. Closing the card goes back to the first page.
    @State private var shownCount = TransactionsView.pageSize
    private static let pageSize = 15
    /// How close to the end of the rows, in points, the list is scrolled when the next page is added: about three rows before it.
    /// Kept short enough that the open card, which shows about ten rows, isn't already that close with the first page.
    private let loadMoreDistance: CGFloat = 200
    /// How faint the footnote is, and the link in it.
    private let footnoteOpacity = 0.4

    /// The transactions that have rows.
    private var shownTransactions: ArraySlice<WalletTransaction> { transactions.prefix(shownCount) }

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Text("Transactions")
                    .appFont(.small)
                    .textCase(.uppercase)
                Spacer()
            }
            .padding(.top, UISettings.spacingXL)
            .padding(.bottom, showsMonths ? UISettings.spacingXL : UISettings.spacingLarge)
            .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { onHeaderHeightChange($0) }

            if transactions.isEmpty {
                // When the card has a minimum height, the text sits in the middle of the rows it would have.
                ZStack {
                    if !isScrollable && minimumRows > 0 {
                        rows.hidden()
                    }
                    Text("No transactions recorded")
                        .appFont(.small, weight: .light)
                        .foregroundStyle(.primary.opacity(0.5))
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, UISettings.spacingLarge)
                }
                // Every row has a line above it, so only the empty card needs its own.
                .overlay(alignment: .top) { RowDivider() }
            } else if isScrollable {
                ScrollView {
                    VStack(spacing: UISettings.spacingXL) {
                        rows
                        footnote
                            .opacity(showsMonths ? 1 : 0)
                    }
                }
                .scrollPosition($scrollPosition)
                // The card can be closed from its top while the list is scrolled down, so it goes back to the top as it
                // closes, rather than showing the middle of the list when collapsed.
                .onChange(of: isExpanded) { _, isExpanded in
                    if !isExpanded {
                        scrollPosition.scrollTo(edge: .top)
                        shownCount = TransactionsView.pageSize
                    }
                }
                .scrollDisabled(!isScrollEnabled)
                .scrollIndicators(.hidden)
                // Rows scrolling up under the title fade away instead of being cut off. The first month's header starts this far in,
                // so nothing is faded at rest. Closed, the list isn't scrolled and has no fade.
                .mask {
                    VStack(spacing: 0) {
                        LinearGradient(colors: [.clear, .black], startPoint: .top, endPoint: .bottom)
                            .frame(height: showsMonths ? WalletManagerLayout.headerGap : 0)
                        Color.black
                    }
                }
                .contentMargins(.bottom, bottomInset, for: .scrollContent)
                .onScrollGeometryChange(for: Bool.self) { geometry in
                    geometry.contentOffset.y <= -geometry.contentInsets.top + 1
                } action: { _, isAtTop in
                    onScrolledToTopChange(isAtTop)
                }
                // Scrolling near the end of the rows adds the next page. (A view's `onAppear` in a plain stack fires when it is
                // built, not when it is scrolled to, so the position is what is watched.)
                .onScrollGeometryChange(for: Bool.self) { geometry in
                    geometry.contentOffset.y + geometry.containerSize.height > geometry.contentSize.height - loadMoreDistance
                } action: { _, isNearEnd in
                    if isNearEnd && isExpanded && shownCount < transactions.count { shownCount += TransactionsView.pageSize }
                }
            } else {
                rows
            }
        }
        // Black text on light glass, white on dark glass.
        .foregroundStyle(.primary)
        // The texts and lines fade out in the skeleton view, leaving the card's shape.
        .fadesInSkeleton()
        .padding(.horizontal, UISettings.spacingLarge)
        .padding(.bottom, isScrollable ? 0 : bottomInset)
        .frame(maxWidth: .infinity, maxHeight: isScrollable ? .infinity : nil, alignment: .top)
        .background {
            if let topLeadingRadius {
                CardBackground(
                    shape: UnevenRoundedRectangle(
                        cornerRadii: RectangleCornerRadii(
                            topLeading: topLeadingRadius,
                            bottomLeading: UISettings.cornerRadiusM,
                            bottomTrailing: UISettings.cornerRadiusM,
                            topTrailing: UISettings.cornerRadiusM
                        ),
                        style: .continuous
                    ),
                    isOpen: isExpanded
                )
            } else {
                CardBackground(shape: RoundedRectangle(cornerRadius: UISettings.cornerRadiusM), isOpen: isExpanded)
            }
        }
        .contentShape(.rect)
        .onTapGesture {
            if opensOnTap { onOpen?() }
        }
        .overlay(alignment: .top) {
            // The grabber that shows the card can be dragged back down.
            DragHandle()
                .padding(.top, UISettings.spacingSmall)
                .opacity(handleOpacity)
                .fadesInSkeleton()
        }
    }

    /// The radius of a card's corner that is concentric with the display's: the display's, less the card's distance from the
    /// edge, and never less round than the card's other corners. Worked out from the numbers, not read from the environment,
    /// so it is the same whatever the screen is doing (zoomed out, folding open or closed).
    static func concentricRadius(screenRadius: CGFloat, edgeDistance: CGFloat) -> CGFloat {
        max(screenRadius - edgeDistance, UISettings.cornerRadiusM)
    }

    /// Whether a tap opens the card: it is the scrollable one, and closed.
    private var opensOnTap: Bool { isScrollable && !isExpanded }

    /// Whether the rows are grouped under month headers.
    private var showsMonths: Bool { isScrollable && isExpanded }

    /// The transactions split into runs of the same month, in their given order.
    private var months: [(start: Date, transactions: [WalletTransaction])] {
        let calendar = Calendar.current
        var result: [(start: Date, transactions: [WalletTransaction])] = []
        for transaction in shownTransactions {
            let start = calendar.dateInterval(of: .month, for: transaction.date)?.start ?? transaction.date
            if let last = result.indices.last, result[last].start == start {
                result[last].transactions.append(transaction)
            } else {
                result.append((start, [transaction]))
            }
        }
        return result
    }

    private var rows: some View {
        VStack(spacing: 0) {
            ForEach(Array(months.enumerated()), id: \.element.start) { index, month in
                VStack(spacing: 0) {
                    if isScrollable {
                        monthHeader(month.start, isFirst: index == 0)
                    }

                    ForEach(month.transactions) { transaction in
                        VStack(spacing: 0) {
                            RowDivider()
                            Button {
                                // Closed, a tap on a row opens the card first.
                                if opensOnTap, let onOpen { onOpen() } else { onSelect(transaction) }
                            } label: {
                                transactionRow(transaction)
                                    .padding(.vertical, UISettings.spacingMedium)
                                    .contentShape(.rect)
                            }
                            .buttonStyle(.plain)
                        }
                        // A transaction added while the card is showing, like a payment just sent, comes in at the top.
                        .transition(.opacity.combined(with: .offset(y: -UISettings.spacingMedium)))
                    }
                }
            }
            // Empty rows make up the minimum height.
            ForEach(shownTransactions.count..<max(shownTransactions.count, minimumRows), id: \.self) { _ in
                RowDivider()
                placeholderRow
                    .padding(.vertical, UISettings.spacingMedium)
            }
        }
    }

    /// A month's header, always in the layout and opening from nothing to its full height when the card opens, so the rows
    /// below move down with it instead of the header appearing over them.
    private func monthHeader(_ start: Date, isFirst: Bool) -> some View {
        let isShown = showsMonths
        return Collapsible(progress: isShown ? 1 : 0) {
            Text(start.formatted(.dateTime.month(.wide).year()))
                .appFont(.small, weight: .semibold)
                .textCase(.uppercase)
                .foregroundStyle(.primary.opacity(0.8))
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.bottom, UISettings.spacingMedium)
                // The first sits under the title, the others a gap below the month before.
                .padding(.top, isFirst ? UISettings.spacingXL : UISettings.spacingXL * 2)
        }
        .clipped()
        .opacity(isShown ? 1 : 0)
        .accessibilityHidden(!isShown)
        .accessibilityAddTraits(.isHeader)
    }

    private var footnote: some View {
        Text(footnoteText)
            .appFont(.tiny)
            .foregroundStyle(.primary.opacity(footnoteOpacity))
            // A link takes the tint, not the text's colour.
            .tint(.primary.opacity(footnoteOpacity))
            .multilineTextAlignment(.center)
            .padding(.vertical, UISettings.spacingXL)
            .frame(maxWidth: .infinity)
            // Closed, the footnote is only faded out: a tap on it is the card's, to open it.
            .allowsHitTesting(showsMonths)
            .environment(\.openURL, OpenURLAction { url in
                // Needs a connection: say so rather than leave the person with a page that doesn't load.
                if NetworkMonitor.shared.requireConnection("You're offline. Connect to open the block explorer.") {
                    UIApplication.shared.open(url)
                }
                return .handled
            })
    }

    /// The two lines, with "blockchain explorer" underlined as a link to the wallet's page there, when there is one.
    private var footnoteText: AttributedString {
        let text = AttributedString("Showing the last 6 months.\nView full history on ")
        var explorer = AttributedString("blockchain explorer")
        if let explorerURL {
            explorer.link = explorerURL
            explorer.underlineStyle = .single
        }
        return text + explorer + AttributedString(".")
    }

    /// A row with nothing in it, as tall as a transaction's.
    private var placeholderRow: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(" ")
            Text(" ").appFont(.small, weight: .light)
        }
        .appFont(.small)
        .frame(maxWidth: .infinity, alignment: .leading)
        .hidden()
        .accessibilityHidden(true)
    }

    private func transactionRow(_ transaction: WalletTransaction) -> some View {
        let date = Text("\(transaction.date.formatted(.dateTime.day().month(.abbreviated))), \(transaction.date.formatted(.dateTime.hour().minute()))")
            .appFont(.small, weight: .light)
        let amount = Text(DisplayMoney(code: currencyCode).format(of: transaction))
            .strikethrough(transaction.status == .failed)
        return Group {
            if dynamicTypeSize.isAccessibilitySize {
                // At the largest text sizes the parts don't fit side by side, so each has a line of its own and may wrap.
                VStack(alignment: .leading, spacing: 0) {
                    Text(transaction.label)
                    Text(contacts.displayName(of: transaction))
                        .foregroundStyle(.primary.opacity(0.5))
                    date
                    HStack(spacing: 0) {
                        AppIcon(transaction.kind.iconName)
                        amount
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            } else {
                HStack(spacing: 0) {
                    VStack(alignment: .leading, spacing: 0) {
                        HStack(spacing: UISettings.spacingSmall) {
                            Text(transaction.label)
                            Text(contacts.displayName(of: transaction))
                                .foregroundStyle(.primary.opacity(0.5))
                        }
                        date
                    }
                    Spacer(minLength: UISettings.spacingMedium)
                    AppIcon(transaction.kind.iconName)
                    amount
                }
                .lineLimit(1)
            }
        }
        .appFont(.small)
        // A transaction that hasn't settled, or never did, is faded.
        .opacity(transaction.displayOpacity)
        .accessibilityElement(children: .combine)
    }
}

/// Lays out its one subview at full size, but takes up only `progress` of its height, from the bottom. Animating
/// `progress` opens and closes the space in the layout, which a view inserted with a transition doesn't: it is
/// placed at its final position at once, over whatever has yet to move out of the way.
private struct Collapsible: Layout {
    var progress: CGFloat

    var animatableData: CGFloat {
        get { progress }
        set { progress = newValue }
    }

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        guard let subview = subviews.first else { return .zero }
        let size = subview.sizeThatFits(proposal)
        return CGSize(width: size.width, height: size.height * progress)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        guard let subview = subviews.first else { return }
        let size = subview.sizeThatFits(ProposedViewSize(width: bounds.width, height: nil))
        subview.place(
            at: CGPoint(x: bounds.minX, y: bounds.maxY - size.height),
            anchor: .topLeading,
            proposal: ProposedViewSize(width: bounds.width, height: size.height)
        )
    }
}
