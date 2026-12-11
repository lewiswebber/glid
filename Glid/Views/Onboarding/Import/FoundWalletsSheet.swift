//
//  FoundWalletsSheet.swift
//  Glid
//

import SwiftUI

/// What Get Started offers on a fresh install that finds wallets from before: the keys of wallets the phone still holds (the Keychain
/// outlives the app), listed with a tick each. "Import selected" brings the ticked ones back, and is dimmed with none ticked; "Start fresh"
/// closes the sheet and leaves them where they are. Nothing is brought back by itself.
struct FoundWalletsSheet: View {
    let found: [FoundWallet]
    let variant: ThemeVariant
    let onImport: ([FoundWallet]) -> Void
    let onStartFresh: () -> Void

    /// The ones ticked: all of them to begin with, as they are the wallets that were there.
    @State private var selected: Set<FoundWallet.ID>
    @State private var rowsHeight: CGFloat = 0

    /// The card of rows, and the buttons under it, are as wide as the sheet less this at each side, as in the remove sheet.
    private let cardInset = UISettings.spacingSmall
    /// How many rows show before the list scrolls: the last one is cut a little, so it is seen to go on. Few enough that the sheet stays
    /// well short of the top of the screen: a sheet that reaches it is turned opaque white by the system once it is open, and its glass
    /// is lost. (Fewer on a short screen, where the rest of the sheet takes more of it.)
    private var visibleRows: Double { isShort ? 2.5 : 3.5 }
    @Environment(\.isShortScreen) private var isShort

    init(found: [FoundWallet], variant: ThemeVariant, onImport: @escaping ([FoundWallet]) -> Void, onStartFresh: @escaping () -> Void) {
        self.found = found
        self.variant = variant
        self.onImport = onImport
        self.onStartFresh = onStartFresh
        _selected = State(initialValue: Set(found.map(\.id)))
    }

    var body: some View {
        PinNoticeSheet(
            variant: variant,
            icon: .plus,
            title: "Wallets from before",
            message: found.count == 1
                ? "We found a wallet from before on this iPhone. Choose it to bring it back, or start fresh."
                : "We found \(found.count) wallets from before on this iPhone. Choose the ones to bring back, or start fresh.",
            extra: AnyView(rows),
            widenedBy: WalletManagerLayout.inset - cardInset,
            buttonTitle: "Import selected",
            onButton: { onImport(found.filter { selected.contains($0.id) }) },
            buttonIsEnabled: !selected.isEmpty,
            secondaryTitle: "Start fresh",
            onSecondary: onStartFresh,
            canDragAway: true,
            hasTightBottom: true
        )
    }

    /// The wallets, each with its circle, its name, its address and a tick. A long list scrolls.
    private var rows: some View {
        ScrollView {
            VStack(spacing: UISettings.spacingMedium) {
                ForEach(Array(found.enumerated()), id: \.element.id) { index, wallet in
                    if index > 0 { RowDivider() }
                    row(wallet)
                }
            }
            .padding(.horizontal, UISettings.spacingLarge)
            .padding(.vertical, UISettings.spacingXL)
            .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { rowsHeight = $0 }
        }
        .scrollBounceBehavior(.basedOnSize)
        .scrollIndicators(.hidden)
        .frame(height: min(rowsHeight, maxRowsHeight))
        .background { FlatBackground(shape: RoundedRectangle(cornerRadius: UISettings.cornerRadiusM)) }
        .clipShape(RoundedRectangle(cornerRadius: UISettings.cornerRadiusM))
    }

    private var maxRowsHeight: CGFloat {
        let pitch = WalletManagerLayout.circleSize + UISettings.spacingMedium * 2 + 1
        return pitch * visibleRows + UISettings.spacingXL
    }

    private func row(_ wallet: FoundWallet) -> some View {
        let look = wallet.appearance.resolved
        return WalletManagerRow(
            verbatim: wallet.name,
            wallet.detail,
            accessory: .checkmark(isOn: selected.contains(wallet.id)),
            action: { toggle(wallet) }
        ) {
            WalletThumbnail(name: wallet.name, theme: look.theme, variant: look.variant)
                .frame(width: WalletManagerLayout.circleSize, height: WalletManagerLayout.circleSize)
                .accessibilityHidden(true)
        }
        .sensoryFeedback(.selection, trigger: selected.contains(wallet.id))
    }

    private func toggle(_ wallet: FoundWallet) {
        if selected.contains(wallet.id) {
            selected.remove(wallet.id)
        } else {
            selected.insert(wallet.id)
        }
    }
}
