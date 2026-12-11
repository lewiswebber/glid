//
//  WalletAppearance.swift
//  Glid
//

import Foundation

/// A wallet's theme and variant, by their ids: what is saved with it, and what an iCloud backup keeps beside the wallet's name so a
/// wallet that is restored looks as it did. A theme or variant is renamed freely and retired by being hidden; a theme whose id changes keeps
/// the old one in `Theme.legacyIDs`, and an id is never given to something else, so one saved long ago still means the same. Whatever ids come from outside (a backup from a newer Glid, or
/// one whose fields were changed) are only ever looked up in what this version has: an id it doesn't know gives the default look.
struct WalletAppearance: Equatable {
    let themeID: String
    let variantID: String

    init(themeID: String, variantID: String) {
        self.themeID = themeID
        self.variantID = variantID
    }

    init(of wallet: Wallet) {
        self.init(themeID: wallet.theme.id, variantID: wallet.variant.id)
    }

    /// What a new wallet looks like.
    static let newWallet = WalletAppearance(themeID: Theme.solid.id, variantID: ThemeVariant.sky.id)

    /// The theme and variant these ids name. A theme this version doesn't have gives the new wallet's look; a variant it doesn't have
    /// gives the theme's first.
    var resolved: (theme: Theme, variant: ThemeVariant) {
        guard let theme = Theme.matching(id: themeID) else { return (Theme.solid, ThemeVariant.sky) }
        return (theme, theme.variant(id: variantID))
    }
}
