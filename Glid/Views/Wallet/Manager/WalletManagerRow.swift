//
//  WalletManagerRow.swift
//  Glid
//

import SwiftUI

/// What the wallet manager's pages share.
enum WalletManagerLayout {
    /// The content's inset from the sheet's edge, as the creation flow's.
    static let inset = StepLayout.contentInset
    /// The circle of a wallet's theme, or of a currency's flag. One-off: the design's row is 44pt tall, between the
    /// tokens `sizeSmall` and `sizeMedium`.
    static let circleSize: CGFloat = 44
    /// How far a card of rows, and the button under one, is from the sheet's edges: closer than the text and the wallets, which keep `inset`.
    static let cardInset = UISettings.spacingSmall
    /// The room under a page's header when what is under it scrolls: the content is cut off this far below the header, not right at it. The
    /// page's own top padding is `spacingXL` less this, so where the content starts doesn't change.
    static let headerGap = UISettings.spacingMedium
    /// The red of what can't be undone.
    static let destructiveColor = Color(hex: 0xD71C2B)
}

extension View {
    /// Sets `flag` while a scroll view is scrolled away from its top, so a swipe down scrolls it instead of closing the manager's sheet.
    func blocksSwipeDownWhenScrolled(_ flag: Binding<Bool>) -> some View {
        onScrollGeometryChange(for: Bool.self) { geometry in
            geometry.contentOffset.y <= -geometry.contentInsets.top + 1
        } action: { _, isAtTop in
            flag.wrappedValue = !isAtTop
        }
    }

    /// Fades a scroll view's content away at its top and bottom edges, over `WalletManagerLayout.headerGap`, instead of cutting it off. The
    /// edges are where the cut was, so the fade is added to the clear room there (nothing is visible at the very edge). The content has to
    /// start, and end, at least this far in from the edges (the pages' top and bottom padding do), or it is faded at rest.
    func fadesAtScrollEdges() -> some View {
        mask {
            VStack(spacing: 0) {
                LinearGradient(colors: [.clear, .black], startPoint: .top, endPoint: .bottom)
                    .frame(height: WalletManagerLayout.headerGap)
                Color.black
                LinearGradient(colors: [.black, .clear], startPoint: .top, endPoint: .bottom)
                    .frame(height: WalletManagerLayout.headerGap)
            }
        }
    }

    /// A group of rows in a rounded card, like the one on a wallet's page. The rows keep the usual margin inside it. With `widerThanText` the
    /// card itself reaches out to `cardInset` from the sheet's edges (for a card in a page whose text and rows have the usual margin).
    func managerCard(verticalPadding: CGFloat = UISettings.spacingLarge, widerThanText: Bool = false) -> some View {
        padding(.horizontal, UISettings.spacingLarge)
            .padding(.vertical, verticalPadding)
            .background { FlatBackground(shape: RoundedRectangle(cornerRadius: UISettings.cornerRadiusM)) }
            .padding(.horizontal, widerThanText ? -(WalletManagerLayout.inset - WalletManagerLayout.cardInset) : 0)
    }
}

/// An SF Symbol in a circle of the size of a row's, on a flat fill.
/// (An SF Symbol for now: the set's own icons, once they are designed.)
struct WalletManagerSymbol: View {
    let systemName: String

    var body: some View {
        Image(systemName: systemName)
            .font(.system(size: UISettings.fontRegular))
            .frame(width: WalletManagerLayout.circleSize, height: WalletManagerLayout.circleSize)
            .background { FlatBackground(shape: Circle()) }
            .accessibilityHidden(true)
    }
}

/// A row of the wallet manager and its sheets: what is at the start of it (a circle, if it has one), a title with a
/// fainter line under it, and what is at the end.
struct WalletManagerRow<Leading: View>: View {
    /// What is at the end of the row.
    enum Accessory {
        /// An arrow: the row opens something.
        case chevron
        /// A tick when `isOn`: the row is one of a choice.
        case checkmark(isOn: Bool)
        /// A copy icon: the row copies what it shows.
        case copy
        /// Nothing: the row is only to read.
        case none
        /// A bin: the row removes what it shows (after asking). An SF Symbol for now, as the set has no bin.
        case remove
    }

    let title: Text
    let subtitle: String
    var accessory = Accessory.chevron
    /// How many lines the text may take before it is cut: one, unless the row is asked to wrap (`wrapsText()`).
    private var lineLimit: Int? = 1
    /// What a tap on a row that is only a bin's (`Accessory.remove`) does, anywhere but on the bin.
    private var rowTap: (() -> Void)?
    let action: () -> Void
    @ViewBuilder let leading: () -> Leading
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    init(
        _ title: LocalizedStringResource,
        _ subtitle: String,
        accessory: Accessory = .chevron,
        action: @escaping () -> Void,
        @ViewBuilder leading: @escaping () -> Leading
    ) {
        self.init(title: Text(title), subtitle, accessory: accessory, action: action, leading: leading)
    }

    /// A row whose title is not translated, like a currency's code.
    init(
        verbatim title: String,
        _ subtitle: String,
        accessory: Accessory = .chevron,
        action: @escaping () -> Void,
        @ViewBuilder leading: @escaping () -> Leading
    ) {
        self.init(title: Text(verbatim: title), subtitle, accessory: accessory, action: action, leading: leading)
    }

    private init(
        title: Text,
        _ subtitle: String,
        accessory: Accessory,
        action: @escaping () -> Void,
        @ViewBuilder leading: @escaping () -> Leading
    ) {
        self.title = title
        self.subtitle = subtitle
        self.accessory = accessory
        self.action = action
        self.leading = leading
    }

    /// The same row, with its text wrapping onto as many lines as it needs, for text that is long.
    func wrapsText() -> Self {
        var row = self
        row.lineLimit = nil
        return row
    }

    /// The same row, where a tap anywhere but on its bin does this. Without it only the bin does anything, so a tap on the rest of the row
    /// can't remove anything by mistake.
    func onRowTap(_ action: @escaping () -> Void) -> Self {
        var row = self
        row.rowTap = action
        return row
    }

    var body: some View {
        if accessory.isRemove {
            // Only the bin is a button, so a tap on the rest of the row can't remove anything by mistake.
            if let rowTap {
                content
                    .contentShape(.rect)
                    .onTapGesture(perform: rowTap)
            } else {
                content
            }
        } else {
            Button(action: action) {
                content
                    .contentShape(.rect)
            }
            .buttonStyle(.plain)
        }
    }

    private var content: some View {
        HStack(spacing: UISettings.spacingMedium) {
            leading()

            VStack(alignment: .leading, spacing: 0) {
                title
                Text(subtitle)
                    .stepText(0.5)
            }
            .appFont(.small)
            // Past the default text size a row's words wrap rather than being cut short (the manager's pages are a step flow, so this
            // sees at most the extra-extra-large size, never an accessibility one).
            .lineLimit(dynamicTypeSize > .large ? nil : lineLimit)
            // Takes the height its lines need: in a card with a set height the text was cut short to fit it.
            .fixedSize(horizontal: false, vertical: true)
            .multilineTextAlignment(.leading)

            Spacer(minLength: 0)

            switch accessory {
            case .chevron:
                AppIcon("chevron_right").accessibilityHidden(true)
            case .checkmark(let isOn):
                AppIcon("checkmark").accessibilityHidden(true)
                    .opacity(isOn ? 1 : 0)
            case .copy:
                AppIcon("copy").accessibilityHidden(true)
            case .none:
                EmptyView()
            case .remove:
                Button(action: action) {
                    Image(systemName: "trash")
                        .font(.system(size: UISettings.fontRegular))
                        .frame(width: UISettings.sizeSmall, height: UISettings.sizeSmall)
                        // A tap area around the bin that takes no room in the layout.
                        .contentShape(Rectangle().inset(by: -UISettings.spacingSmall))
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Remove")
            }
        }
    }
}

private extension WalletManagerRow.Accessory {
    var isRemove: Bool {
        if case .remove = self { true } else { false }
    }
}

extension WalletManagerRow where Leading == EmptyView {
    /// A row with nothing at its start.
    init(
        _ title: LocalizedStringResource,
        _ subtitle: String,
        accessory: Accessory = .chevron,
        action: @escaping () -> Void
    ) {
        self.init(title, subtitle, accessory: accessory, action: action) { EmptyView() }
    }
}

/// The short paragraph that opens a page of the wallet manager that is about what is kept. Faint in dark mode; in light mode black at 80%,
/// as the faint grey is too weak there to be read.
struct WalletManagerParagraph: View {
    let text: LocalizedStringKey
    @Environment(\.colorScheme) private var colorScheme

    /// How solid the black is in light mode.
    private let lightOpacity = 0.8

    var body: some View {
        Text(text)
            .appFont(.small)
            .tracking(UISettings.fontSmall * StepLayout.paragraphTracking)
            .foregroundStyle(colorScheme == .light ? Color.black.opacity(lightOpacity) : Color.primary.opacity(0.5))
            .fixedSize(horizontal: false, vertical: true)
    }
}

/// The top of a page that is not the list: the back arrow, and the page's title in the middle, and what a page may have at the end (a menu).
struct WalletManagerPageHeader<Trailing: View>: View {
    /// Left out where the screen under the header has its own heading.
    let title: LocalizedStringResource?
    /// Nil leaves the back arrow out (its space stays, so the page is laid out the same): the page can only be left by what is on it.
    let onBack: (() -> Void)?
    @ViewBuilder let trailing: () -> Trailing

    init(title: LocalizedStringResource?, onBack: (() -> Void)?, @ViewBuilder trailing: @escaping () -> Trailing) {
        self.title = title
        self.onBack = onBack
        self.trailing = trailing
    }

    var body: some View {
        ZStack {
            if let title {
                Text(title)
                    .appFont(.small)
                    .textCase(.uppercase)
                    .foregroundStyle(.primary.opacity(0.5))
            }

            HStack {
                BackButton(action: onBack ?? {})
                    .opacity(onBack == nil ? 0 : 1)
                    .allowsHitTesting(onBack != nil)
                    .accessibilityHidden(onBack == nil)
                Spacer()
                trailing()
            }
        }
        .padding(.horizontal, WalletManagerLayout.inset)
    }
}

extension WalletManagerPageHeader where Trailing == EmptyView {
    /// A header with nothing at its end.
    init(title: LocalizedStringResource?, onBack: (() -> Void)?) {
        self.init(title: title, onBack: onBack) { EmptyView() }
    }
}
