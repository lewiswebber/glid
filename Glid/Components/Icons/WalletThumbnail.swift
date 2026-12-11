//
//  WalletThumbnail.swift
//  Glid
//

import SwiftUI

/// A wallet's thumbnail: its theme in its variant's colours with the initials of its name on it, as a contact's has. Wherever the thumbnail stands
/// for the wallet itself (the wallet lists, the sheets about one, the wallets of a backup). Where it stands for a theme (the theme row of a wallet's page,
/// the theme switcher) it is the plain `ThemeThumbnail`, with no initials. The caller sets the size; the letters follow it.
struct WalletThumbnail: View {
    let name: String
    let theme: Theme
    let variant: ThemeVariant

    /// How big the letters are, to the circle (as a contact's).
    private let letterScale = 0.36

    var body: some View {
        ThemeThumbnail(theme: theme, variant: variant)
            .overlay {
                GeometryReader { proxy in
                    Text(verbatim: Contact.initials(ofName: name))
                        .appFont(size: min(proxy.size.width, proxy.size.height) * letterScale, relativeTo: .footnote)
                        .foregroundStyle(.white)
                        .lineLimit(1)
                        .frame(width: proxy.size.width, height: proxy.size.height)
                }
            }
    }
}
