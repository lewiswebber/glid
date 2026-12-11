//
//  WalletInfoSheet.swift
//  Glid
//

import SwiftUI

/// What a sheet about one wallet says: its name and look, a short paragraph, and a list of what is known about it. For the lists of wallets
/// in the manager (the wallets in iCloud, and the ones on this phone), where a tap on a row, anywhere but its bin, shows this.
struct WalletInfo: Identifiable {
    /// One line of the list: what it is, and its value.
    struct Field: Identifiable {
        let label: String
        let value: String
        /// What a copy button beside the value copies (an address, whose value is shortened), if it has one.
        var copyText: String?
        var id: String { label }
    }

    let id: String
    let name: String
    let appearance: WalletAppearance
    /// The paragraph under the name.
    let message: String
    /// The list under it, like the transaction details'.
    let fields: [Field]
}

/// A wallet's details in a sheet like the one that asks before a wallet is deleted: its look in the circle at the top, its name for the title,
/// a short paragraph, and the list of what is known, with its lines named at the left and their values at the right, as in a transaction's
/// details. A button, or a swipe down, closes it.
struct WalletInfoSheet: View {
    let variant: ThemeVariant
    let info: WalletInfo

    @Environment(\.dismiss) private var dismiss
    /// Changes when something is copied, for the haptic.
    @State private var copyCount = 0
    /// The dividers' opacity. The sheet's glass is lighter than the cards', so the usual `RowDivider` is too faint here, as in the transaction details.
    private let dividerOpacity = 0.7
    /// How solid the paragraph is: softer than the list, which it explains.
    private let messageOpacity = 0.7

    var body: some View {
        let look = info.appearance.resolved
        PinNoticeSheet(
            variant: variant,
            iconView: AnyView(WalletThumbnail(name: info.name, theme: look.theme, variant: look.variant)),
            title: LocalizedStringKey(info.name),
            message: LocalizedStringKey(info.message),
            messageOpacity: messageOpacity,
            extra: info.fields.isEmpty ? nil : AnyView(list),
            buttonTitle: "Close",
            onButton: { dismiss() },
            canDragAway: true,
            hasTightBottom: true
        )
        .sensoryFeedback(.success, trigger: copyCount)
    }

    /// The lines with a divider between them, like the transaction details'.
    private var list: some View {
        VStack(spacing: UISettings.spacingSmall) {
            ForEach(Array(info.fields.enumerated()), id: \.element.id) { index, field in
                if index > 0 { divider }
                HStack(alignment: .center, spacing: UISettings.spacingMedium) {
                    Text(field.label)
                        .foregroundStyle(.primary.opacity(0.6))
                    Spacer(minLength: UISettings.spacingMedium)
                    Text(field.value)
                        .multilineTextAlignment(.trailing)
                    if let copyText = field.copyText {
                        Button {
                            UIPasteboard.general.string = copyText
                            copyCount += 1
                        } label: {
                            AppIcon("copy")
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("Copy \(field.label)")
                    }
                }
                .accessibilityElement(children: .combine)
            }
        }
        .appFont(.small)
    }

    private var divider: some View {
        Rectangle()
            .fill(.primary.opacity(dividerOpacity))
            .frame(height: 1)
    }
}

extension View {
    /// Shows `info` in a `WalletInfoSheet` when it is set, and clears it when the sheet is closed. A wallet tapped while the sheet before it is
    /// still going away waits until it has gone: a sheet presented in the middle of that came up full height instead of as tall as its content.
    func walletInfoSheet(_ info: Binding<WalletInfo?>, variant: ThemeVariant) -> some View {
        modifier(WalletInfoSheetModifier(requested: info, variant: variant))
    }
}

private struct WalletInfoSheetModifier: ViewModifier {
    /// What the page asks to show.
    @Binding var requested: WalletInfo?
    let variant: ThemeVariant
    /// What the sheet is showing.
    @State private var presented: WalletInfo?
    /// A wallet asked for while the sheet before it was going away, shown once that has gone.
    @State private var waiting: WalletInfo?
    @State private var isDismissing = false
    /// Longest a sheet is waited for to go (about as long as it takes), in case the system never says it has.
    private let dismissalLimit = Duration.seconds(1)

    func body(content: Content) -> some View {
        content
            .sheet(item: $presented, onDismiss: sheetDidDismiss) { info in
                WalletInfoSheet(variant: variant, info: info)
            }
            .onChange(of: requested?.id) {
                guard let requested else {
                    // Closed from outside (the app hiding for privacy).
                    presented = nil
                    waiting = nil
                    return
                }
                if isDismissing { waiting = requested } else if presented == nil { presented = requested }
            }
            .onChange(of: presented?.id) {
                guard presented == nil else { return }
                // The sheet is going away, by a button or a swipe: the page's request is over.
                requested = nil
                isDismissing = true
                Task {
                    try? await Task.sleep(for: dismissalLimit)
                    if isDismissing { sheetDidDismiss() }
                }
            }
    }

    private func sheetDidDismiss() {
        isDismissing = false
        if presented == nil, let next = waiting {
            waiting = nil
            presented = next
        }
    }
}
