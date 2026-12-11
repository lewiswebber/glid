//
//  ContactAvatar.swift
//  Glid
//

import SwiftUI

/// A contact's thumbnail: its initials on a flat circle (no picture for now), in the colour of the flow's text. One of the person's own wallets has the wallet's thumbnail instead.
struct ContactAvatar: View {
    let contact: Contact
    var size = WalletManagerLayout.circleSize

    /// How big the letters are, to the circle.
    private let letterScale = 0.36

    var body: some View {
        Group {
            if let wallet = ownWallet {
                // One of the person's wallets: its own thumbnail, with the initials of its name.
                WalletThumbnail(name: wallet.name, theme: wallet.theme, variant: wallet.variant)
                    .frame(width: size, height: size)
            } else {
                Text(verbatim: contact.initials)
                    .appFont(size: size * letterScale, relativeTo: .footnote)
                    .stepText()
                    .frame(width: size, height: size)
                    .background { FlatBackground(shape: Circle()) }
            }
        }
        .accessibilityHidden(true)
    }

    private var ownWallet: Wallet? {
        guard let id = contact.ownWalletID else { return nil }
        return WalletStore.shared.wallets.first { $0.id == id }
    }
}
