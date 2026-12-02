//
//  WalletManagerListPage.swift
//  Glid
//

import SwiftUI

/// The first page of the wallet manager: the wallets with their balances, which can be held and dragged into a new order, the
/// security settings, the display currency, and the buttons to add a wallet and to go to the home screen. A tap on a wallet opens
/// its page. The wallets scroll when there are more than fit; the heading above them and everything below stay where they are.
struct WalletManagerListPage: View {
    let wallets: [Wallet]
    let bottomInset: CGFloat
    /// The space above the title.
    let topInset: CGFloat
    @Binding var blocksSwipeDown: Bool
    /// Called when a wallet is tapped, anywhere but its circle.
    let onSelect: (Wallet) -> Void
    /// Called when a wallet's circle is tapped: its theme is opened.
    let onChangeTheme: (Wallet) -> Void
    let onReorder: ([Wallet]) -> Void
    let onOpenSecurity: () -> Void
    let onOpenCurrency: () -> Void
    let onAddWallet: () -> Void
    let onHomeScreen: () -> Void

    // Dragging a row to a new place. The row stays as it is under the finger and the others slide aside.
    /// The wallet being dragged, and how far the finger has moved it up or down.
    @State private var draggedID: Wallet.ID?
    @State private var dragTranslation: CGFloat = 0
    /// True while the dragged row settles into its place after the finger has lifted.
    @State private var isDropping = false
    /// How far the finger has moved since the hold, and where it is in the list's frame (for the edges).
    @State private var fingerTranslation: CGFloat = 0
    @State private var fingerY: CGFloat = 0
    /// How far the list was scrolled when the row was lifted: the row moves with the finger, and with what the list has scrolled since.
    @State private var dragStartOffset: CGFloat = 0
    /// Where the finger was when the row lifted, which the row's movement is measured from.
    @State private var liftY: CGFloat = 0
    @State private var scrollPosition = ScrollPosition()
    @State private var scroll = ScrollMetrics()
    /// When the last drag ended. A tap that lifts straight after one is the drag ending, not a tap to open the wallet.
    @State private var lastDragEnd: Date?
    /// How long a row has to be held before it lifts.
    private let liftDelay = 0.3
    /// How soon after a drag ends a tap on a row still counts as that drag ending.
    private let dropTapGrace = 0.3

    /// How the list is scrolled: how far, how tall it is, and how tall the room for it is.
    private struct ScrollMetrics: Equatable {
        var offset: CGFloat = 0
        var contentHeight: CGFloat = 0
        var viewportHeight: CGFloat = 0
    }

    /// How close to the top or bottom of the list a dragged row's finger has to be for the list to scroll, and how fast it goes at the
    /// very edge, in points a second.
    private let autoScrollZone = UISettings.sizeMedium
    private let autoScrollSpeed: CGFloat = 600

    @AppStorage(Currency.storageKey) private var currencyCode = Currency.defaultCode
    private let lock = AppLock.shared

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            heading
                .padding(.horizontal, WalletManagerLayout.inset)
                .stepContent()

            // The wallets scroll in the room between the heading and what is fixed at the bottom. With few, they just sit there.
            ScrollView {
                rows
                    .padding(.horizontal, WalletManagerLayout.inset)
                    .padding(.bottom, UISettings.spacingMedium)
            }
            .scrollIndicators(.hidden)
            .scrollBounceBehavior(.basedOnSize)
            // A dragged row is moved by the finger, and by the list at its edges (`autoScroll`), not by a scroll of the finger's.
            .scrollDisabled(draggedID != nil)
            .scrollPosition($scrollPosition)
            .background(
                HoldAndDragRecognizer(
                    isEnabled: wallets.count > 1,
                    minimumDuration: liftDelay,
                    onBegan: lift(at:),
                    onMoved: moveDraggedRow(to:),
                    onEnded: { if draggedID != nil { dropDraggedRow() } }
                )
            )
            .onScrollGeometryChange(for: ScrollMetrics.self) { geometry in
                ScrollMetrics(
                    offset: geometry.contentOffset.y,
                    contentHeight: geometry.contentSize.height,
                    viewportHeight: geometry.containerSize.height
                )
            } action: { _, metrics in
                scroll = metrics
                updateBlocksSwipeDown()
                if draggedID != nil, !isDropping { updateDragTranslation() }
            }
            .padding(.top, UISettings.spacingXL)
            .stepContent()

            VStack(spacing: 0) {
                VStack(spacing: UISettings.spacingMedium) {
                    securityRow
                    currencyRow
                }
                .padding(.bottom, UISettings.spacingXL)

                // Log out is only a way to the Get Started screen, to design it with the mock. Real wallets have none.
                let showsLogOut = DevSettings.dataSource == .mock
                PillButton("Add new wallet", icon: .plus, style: .black, size: .large, action: onAddWallet)
                    .padding(.bottom, showsLogOut ? UISettings.spacingLarge : 0)

                if showsLogOut {
                    TextButton("Log out", size: .small, action: onHomeScreen)
                }
            }
            .padding(.horizontal, WalletManagerLayout.inset)
            .padding(.top, UISettings.spacingXL)
            .stepContent()
        }
        .padding(.top, topInset)
        .padding(.bottom, bottomInset + UISettings.spacingXL)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .onChange(of: draggedID) { updateBlocksSwipeDown() }
        .onDisappear { blocksSwipeDown = false }
        // While a row is held, the list scrolls if the finger is at its top or bottom edge, so a row can be taken further than shows.
        .task(id: draggedID) {
            guard draggedID != nil else { return }
            while !Task.isCancelled, draggedID != nil, !isDropping {
                autoScroll()
                try? await Task.sleep(for: .milliseconds(16))
            }
        }
    }

    /// A swipe down is for the list while a wallet is dragged or the list is scrolled away from its top, not for closing the sheet.
    private func updateBlocksSwipeDown() {
        blocksSwipeDown = draggedID != nil || scroll.offset > 1
    }

    /// Scrolls the list a little towards the edge the held row's finger is at, faster the closer it is.
    private func autoScroll() {
        let nearTop = autoScrollZone - max(fingerY, 0)
        let nearBottom = autoScrollZone - max(scroll.viewportHeight - fingerY, 0)
        let direction: CGFloat
        if nearTop > 0 {
            direction = -nearTop / autoScrollZone
        } else if nearBottom > 0 {
            direction = nearBottom / autoScrollZone
        } else {
            return
        }
        let farthest = max(scroll.contentHeight - scroll.viewportHeight, 0)
        let target = min(max(scroll.offset + direction * autoScrollSpeed * 0.016, 0), farthest)
        guard target != scroll.offset else { return }
        scrollPosition.scrollTo(y: target)
    }

    /// The dragged row follows the finger, and the scrolling that has happened since it was lifted.
    private func updateDragTranslation() {
        dragTranslation = fingerTranslation + (scroll.offset - dragStartOffset)
    }

    private var heading: some View {
        VStack(alignment: .leading, spacing: UISettings.spacingSmall) {
            Text("Wallets")
                .appFont(.small)
                .textCase(.uppercase)

            // With one wallet there is nothing to put in order, and the rows can't be dragged (see `rows`).
            Text(wallets.count > 1
                 ? "Hold and drag to move a wallet up or down to your preferred order."
                 : "Add another wallet to keep your funds apart, like personal and business.")
                .appFont(.small)
                .tracking(UISettings.fontSmall * StepLayout.paragraphTracking)
                .foregroundStyle(.primary.opacity(0.5))
                // Wraps a little before the edge, like the rest of the app's paragraphs.
                .padding(.trailing, UISettings.spacingXL)
        }
    }

    // MARK: Rows

    private var rows: some View {
        // Worked out once, rather than by every row.
        let from = draggedIndex
        let to = targetIndex
        return VStack(spacing: UISettings.spacingMedium) {
            ForEach(Array(wallets.enumerated()), id: \.element.id) { index, wallet in
                let isDragged = wallet.id == draggedID
                VStack(spacing: UISettings.spacingMedium) {
                    if index > 0 { RowDivider() }
                    row(wallet)
                        // Reordering: the dragged row follows the finger, the others slide out of its way.
                        .scaleEffect(isDragged && !isDropping ? 1.03 : 1)
                        .offset(y: shift(ofIndex: index, from: from, to: to))
                        .animation(isDragged ? nil : .smooth(duration: 0.25), value: targetIndex)
                        .animation(.smooth(duration: 0.2), value: isDropping)
                }
                .zIndex(isDragged ? 1 : 0)
            }
        }
        .sensoryFeedback(.impact(flexibility: .soft), trigger: draggedID) { _, id in id != nil }
        .sensoryFeedback(.selection, trigger: targetIndex)
    }

    /// A wallet: its circle, which opens its theme, and the rest of the row, which opens the wallet.
    private func row(_ wallet: Wallet) -> some View {
        HStack(spacing: UISettings.spacingMedium) {
            Button {
                if !isJustDropped { onChangeTheme(wallet) }
            } label: {
                ThemeThumbnail(theme: wallet.theme, variant: wallet.variant)
                    .frame(width: WalletManagerLayout.circleSize, height: WalletManagerLayout.circleSize)
                    .contentShape(Circle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Theme of \(wallet.name)")

            Button {
                if !isJustDropped { onSelect(wallet) }
            } label: {
                HStack(spacing: UISettings.spacingMedium) {
                    // The rows keep one height (a dragged row is worked out from it), so at large text sizes the words get smaller
                    // before they are cut.
                    Text(wallet.name)
                        .appFont(.small)
                        .lineLimit(1)
                        .minimumScaleFactor(0.6)

                    Spacer(minLength: UISettings.spacingMedium)

                    VStack(alignment: .trailing, spacing: 0) {
                        Text(DisplayMoney(code: currencyCode).format(wallet.balanceUSD))
                            .appFont(.small)
                        Text(wallet.formattedBTC)
                            .appFont(.tiny)
                            .foregroundStyle(.primary.opacity(0.5))
                    }
                    .lineLimit(1)
                    .minimumScaleFactor(0.5)

                    AppIcon("chevron_right").accessibilityHidden(true)
                }
                .contentShape(.rect)
            }
            .buttonStyle(.plain)
        }
    }

    /// Letting go of a dragged row also lifts the finger off its buttons, which isn't a tap.
    private var isJustDropped: Bool {
        guard let lastDragEnd else { return false }
        return Date().timeIntervalSince(lastDragEnd) < dropTapGrace
    }

    // MARK: Security settings

    /// The security settings, with a line above them.
    private var securityRow: some View {
        VStack(spacing: UISettings.spacingMedium) {
            RowDivider()

            WalletManagerRow("Security settings", lock.biometricsEnabled ? "PIN and \(lock.biometricName)" : "PIN", action: onOpenSecurity) {
                WalletManagerSymbol(systemName: "lock")
            }
        }
    }

    // MARK: Display currency

    /// The display currency, with a line above it.
    private var currencyRow: some View {
        let currency = Currency.named(currencyCode)
        return VStack(spacing: UISettings.spacingMedium) {
            RowDivider()

            WalletManagerRow("Display Currency", currency.name, action: onOpenCurrency) {
                CurrencyFlag(currency: currency)
                    .frame(width: WalletManagerLayout.circleSize, height: WalletManagerLayout.circleSize)
            }
        }
    }

    // MARK: Reordering

    /// The gap between neighbouring rows, with a line in it.
    private var rowGap: CGFloat { UISettings.spacingMedium * 2 + 1 }

    /// Distance between the tops of neighbouring rows: a row, and the gap.
    private var rowPitch: CGFloat { WalletManagerLayout.circleSize + rowGap }

    private var draggedIndex: Int? {
        guard let draggedID else { return nil }
        return wallets.firstIndex { $0.id == draggedID }
    }

    /// Where the dragged row would land if let go now.
    private var targetIndex: Int? {
        guard let from = draggedIndex else { return nil }
        let moved = Int((dragTranslation / rowPitch).rounded())
        return min(max(from + moved, 0), wallets.count - 1)
    }

    /// How far a row is moved from its place: the dragged one follows the finger, those it has passed make room.
    private func shift(ofIndex index: Int, from: Int?, to: Int?) -> CGFloat {
        guard let from, let to else { return 0 }
        if index == from { return dragTranslation }
        if from < to, index > from, index <= to { return -rowPitch }
        if from > to, index < from, index >= to { return rowPitch }
        return 0
    }

    /// The hold is over: the row under the finger lifts.
    private func lift(at point: CGPoint) {
        guard draggedID == nil, wallets.count > 1 else { return }
        // Row `i` starts `i * rowPitch` down the list's content, with half a gap above it.
        let content = point.y + scroll.offset + rowGap / 2
        let index = min(max(Int(content / rowPitch), 0), wallets.count - 1)
        isDropping = false
        dragStartOffset = scroll.offset
        liftY = point.y
        fingerY = point.y
        fingerTranslation = 0
        draggedID = wallets[index].id
        updateDragTranslation()
    }

    /// The finger moves: the lifted row follows it.
    private func moveDraggedRow(to point: CGPoint) {
        guard draggedID != nil, !isDropping else { return }
        fingerTranslation = point.y - liftY
        fingerY = point.y
        updateDragTranslation()
    }

    /// Puts the dragged wallet at its new place. The row keeps the spot it was let go at, then settles into its place.
    private func dropDraggedRow() {
        guard let from = draggedIndex, let to = targetIndex else {
            draggedID = nil
            dragTranslation = 0
            return
        }
        lastDragEnd = Date()
        isDropping = true
        if to != from {
            var reordered = wallets
            reordered.insert(reordered.remove(at: from), at: to)
            // The new order and the row's offset change together, so it doesn't jump from where it was let go.
            dragTranslation -= CGFloat(to - from) * rowPitch
            onReorder(reordered)
        }
        withAnimation(.spring(duration: 0.35, bounce: 0.1), completionCriteria: .logicallyComplete) {
            dragTranslation = 0
        } completion: {
            draggedID = nil
            isDropping = false
        }
    }
}
