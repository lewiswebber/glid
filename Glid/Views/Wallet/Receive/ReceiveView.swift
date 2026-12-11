//
//  ReceiveView.swift
//  Glid
//
//  Created by Lewis Webber on 28/10/2026.
//

import SwiftUI

/// The receive screen: the wallet's QR code, name and address on a light glass sheet, with a warning under them,
/// and the Share, Copy and Close buttons beneath it.
/// The sheet fills the height between the title and the buttons, with its content centred.
/// It is a layer over the wallet screen, which blurs its own content while this is
/// open. A tap anywhere else, or a swipe down, closes it.
struct ReceiveView: View {
    /// The wallet to receive into, or nil when there is none.
    let wallet: Wallet?
    let isOpen: Bool
    /// Space kept clear at the top of the screen.
    let topInset: CGFloat
    /// The screen's bottom safe area. The buttons sit above it.
    let bottomInset: CGFloat
    /// Space kept clear at each side. See `RevealOverlay`.
    var leadingInset: CGFloat = 0
    var trailingInset: CGFloat = 0
    let onClose: () -> Void

    /// True for a moment after the address is copied, while the button says so.
    @State private var didCopy = false
    /// The wait that turns the button back to "Copy".
    @State private var copyResetTask: Task<Void, Never>?
    /// How long the button says "Copied".
    private let copiedDuration = 1.5
    /// Whether the sheet that explains the address is up. It takes the wallet's variant (a sheet doesn't get it from the
    /// environment), or this one, the screen's, when there is no wallet.
    @State private var showsAddressInfo = false
    @Environment(\.themeVariant) private var themeVariant

    /// How much of the sheet's width the tile behind the QR code, and the text under it, fill.
    private let tileScale: CGFloat = 0.62
    /// How much of the sheet's height the tile can take at most, so on a short screen the tile shrinks and the rest
    /// still fits.
    private let tileHeightScale: CGFloat = 0.42
    /// How much of the tile's width the QR code fills.
    private let qrScale: CGFloat = 0.65
    /// The sheet's size, measured so the tile can take a share of it.
    @State private var sheetSize: CGSize = .zero
    /// The most groups of four a line of the address holds: six fit the column at this font size.
    private let maxGroupsPerLine = 6
    /// How many groups at the start and end of the address are semibold.
    private let boldLeadingGroups = 1
    private let boldTrailingGroups = 2
    /// How faint the warning is.
    private let secondaryOpacity = 0.5

    private var address: String { wallet?.address ?? "" }

    var body: some View {
        RevealOverlay(
            isOpen: isOpen,
            topInset: topInset,
            bottomInset: bottomInset,
            leadingInset: leadingInset,
            trailingInset: trailingInset,
            onClose: onClose
        ) { reveal in
            VStack(spacing: UISettings.spacingXS) {
                qrSheet
                    .reveal(reveal, index: 0)

                buttons
                    .reveal(reveal, index: 1)
            }
        }
        .sheet(isPresented: $showsAddressInfo) {
            PinNoticeSheet(
                variant: wallet?.variant ?? themeVariant,
                icon: .qrCode,
                title: "Your address",
                message: "Your address changes once it has been paid, so each payment you receive can go to a new one. That keeps your payments harder to link to you.\n\nEvery address you have had keeps working, forever. If someone pays an old one, the money still reaches this wallet.\n\nOnly send bitcoin to it. Anything else sent to this address is lost forever and can't be recovered.",
                buttonTitle: "Got it",
                onButton: { showsAddressInfo = false },
                canDragAway: true,
                hasTightBottom: true
            )
        }
        .closesForPrivacy($showsAddressInfo)
    }

    /// From the tile's left edge to the sheet's padding on the right.
    private var warningWidth: CGFloat {
        max((sheetSize.width + tileWidth) / 2 - UISettings.spacingLarge, tileWidth)
    }

    private var tileWidth: CGFloat { min(sheetSize.width * tileScale, sheetSize.height * tileHeightScale) }

    /// The QR code on a tile, with the wallet's name, the address and the warning beneath, on the app's usual glass:
    /// light in light mode, dark in dark mode. Only the tile stays light.
    private var qrSheet: some View {
        VStack(spacing: UISettings.sizeMedium) {
            qrTile

            VStack(alignment: .leading, spacing: UISettings.spacingXL) {
                VStack(alignment: .leading, spacing: UISettings.spacingXS) {
                    if let wallet {
                        Text(wallet.name)
                            .appFont(.small, weight: .semibold)
                            .textCase(.uppercase)
                            .lineLimit(1)
                    }

                    addressText
                }

                // Wider than the tile, up to the sheet's padding, so it stays on its two lines. It starts at the tile's edge.
                warning
                    .frame(width: warningWidth, alignment: .leading)
            }
            .frame(width: tileWidth, alignment: .leading)
        }
        // The least space above and below the content. The sheet takes all the height there is, and the content is
        // centred in it, so a taller screen gets more space and a shorter one less.
        .padding(.vertical, UISettings.spacingLarge)
        // The tile, the address in rows of `maxGroupsPerLine` groups and the warning are one screen, with no scrolling: at the largest
        // sizes the address ran off the side and the buttons off the bottom, so the text grows only as far as they hold.
        .dynamicTypeSize(...DynamicTypeSize.xLarge)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .onGeometryChange(for: CGSize.self) { $0.size } action: { sheetSize = $0 }
        .background {
            GlassBackground(shape: RoundedRectangle(cornerRadius: UISettings.cornerRadiusM))
        }
        .overlay(alignment: .top) {
            // The grabber that shows the sheet can be dragged down to close it, like the transactions card's.
            DragHandle()
                .padding(.top, UISettings.spacingSmall)
        }
    }

    /// The code on a lighter tile of its own. The tile and the code stay light and dark in both colour schemes.
    private var qrTile: some View {
        QRCodeView(text: address)
            .frame(width: tileWidth * qrScale, height: tileWidth * qrScale)
            .frame(width: tileWidth, height: tileWidth)
            .background {
                let shape = RoundedRectangle(cornerRadius: UISettings.cornerRadiusM)
                ZStack {
                    GlassBackground(shape: shape, style: .light)
                    shape.fill(.white.opacity(0.25))
                }
            }
            .environment(\.colorScheme, .light)
    }

    /// The address in groups of four, over as many lines as it needs. The first group and the last two are semibold, so
    /// the ends are easy to check.
    private var addressText: some View {
        let groups = address.chunked(by: 4).map { String($0) }
        // As few lines as fit `maxGroupsPerLine`, with the groups shared out evenly and the extra ones going to the
        // later lines: 42 characters make 5 + 6, and 62 make 5 + 5 + 6.
        let lineCount = max((groups.count + maxGroupsPerLine - 1) / maxGroupsPerLine, 1)
        let extra = groups.count % lineCount
        var start = 0
        let lines: [Range<Int>] = (0..<lineCount).map { line in
            let end = start + groups.count / lineCount + (line >= lineCount - extra ? 1 : 0)
            defer { start = end }
            return start..<end
        }
        return VStack(alignment: .leading, spacing: 0) {
            ForEach(lines.indices, id: \.self) { line in
                HStack(spacing: UISettings.spacingSmall) {
                    ForEach(lines[line], id: \.self) { index in
                        let isBold = index < boldLeadingGroups || index >= groups.count - boldTrailingGroups
                        Text(groups[index])
                            .appFont(.small, weight: isBold ? .semibold : .regular)
                    }
                }
                // Never wraps or cuts short: a line is as wide as its groups.
                .fixedSize()
            }
        }
        .lineLimit(1)
        // A tap on the address copies it, like the Copy button.
        .contentShape(.rect)
        .onTapGesture(perform: copyAddress)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Address \(address)")
        .accessibilityHint("Copies the address")
        .accessibilityAddTraits(.isButton)
    }

    private var warning: some View {
        // The text starts level with the address, and the icon hangs to the left of it, level with its first line.
        Text(warningText)
            .appFont(.tiny)
            // A link takes the tint, not the text's colour.
            .tint(.primary)
            .fixedSize(horizontal: false, vertical: true)
            .environment(\.openURL, OpenURLAction { _ in
                showsAddressInfo = true
                return .handled
            })
            .overlay(alignment: .topLeading) {
                AppIcon("warning")
                    .accessibilityHidden(true)
                    .offset(x: -(UISettings.sizeSmall + UISettings.spacingSmall))
            }
            .opacity(secondaryOpacity)
    }

    /// The warning, which goes on into what the address does, ending in an underlined "Learn more" that opens the sheet.
    private var warningText: AttributedString {
        var learnMore = AttributedString("Learn more")
        learnMore.link = URL(string: "glid://address-info")
        learnMore.underlineStyle = .single
        return AttributedString("Only send bitcoin to this address. You get a new address after each payment, and old ones keep working. ")
            + learnMore
    }

    private var buttons: some View {
        HStack(spacing: UISettings.spacingXS) {
            PillButton("Share", icon: .share, style: .black, action: shareAddress)

            PillButton(didCopy ? "Copied" : "Copy", icon: .copy, style: .automaticTint, action: copyAddress)

            CloseButton(action: onClose)
        }
        .sensoryFeedback(.success, trigger: didCopy) { _, copied in copied }
    }

    /// Copies the address and shows "Copied" on the button for a moment. Both changes of the title are animated, so
    /// it blurs back to "Copy" as it blurred to "Copied". Copying again restarts the wait.
    private func copyAddress() {
        guard !address.isEmpty else { return }
        UIPasteboard.general.string = address
        withAnimation { didCopy = true }
        copyResetTask?.cancel()
        copyResetTask = Task {
            try? await Task.sleep(for: .seconds(copiedDuration))
            guard !Task.isCancelled else { return }
            withAnimation { didCopy = false }
        }
    }

    /// Opens the iOS share sheet with the address.
    private func shareAddress() {
        guard !address.isEmpty else { return }
        UIApplication.shared.presentShareSheet(items: [address])
    }
}
