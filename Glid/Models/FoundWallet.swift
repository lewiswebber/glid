//
//  FoundWallet.swift
//  Glid
//

import Foundation

/// A wallet whose keys the phone still holds but that the app has no record of: what a fresh install finds, as keys in the Keychain outlive
/// the app that put them there. It is offered to be brought back, never brought back by itself.
struct FoundWallet: Identifiable, Equatable {
    /// The wallet's id, which its keys are kept under.
    let id: String
    /// The name it had, if what was kept with its keys says (those made since that was kept do), else one made from its address.
    let name: String
    /// Beneath the name: its first address, shortened, which says which wallet it is.
    let detail: String
    /// How it looked, for the circle beside it.
    let appearance: WalletAppearance
    /// Its first address in full, and when it was made, if what was kept with its keys says (a made-up record's date isn't one).
    var address: String?
    var createdAt: Date?

    /// The name a wallet found with none kept is given: "Wallet" and the end of its address. It is saved when the wallet is brought back, so
    /// it is told from a name the person chose by being this.
    static func generatedName(for address: String) -> String {
        "Wallet " + String(address.suffix(4))
    }

    /// The wallets with a wallet of the same address left out, as the same recovery phrase imported again after a reinstall leaves a second
    /// copy of its keys: of such copies the one with a name kept (`isNamed`) stays, else the first. The order is kept.
    static func unique(_ candidates: [(wallet: FoundWallet, address: String, isNamed: Bool)]) -> [FoundWallet] {
        var best: [String: (wallet: FoundWallet, isNamed: Bool)] = [:]
        for candidate in candidates {
            if let kept = best[candidate.address], kept.isNamed || !candidate.isNamed { continue }
            best[candidate.address] = (candidate.wallet, candidate.isNamed)
        }
        return candidates.map(\.wallet).filter { wallet in best.values.contains { $0.wallet == wallet } }
    }

    /// What the mock shows (`DevSettings.mockFoundWallets`), to design the screen with.
    static let samples = [
        FoundWallet(
            id: "found-personal", name: "Personal", detail: "bc1q...hzp6", appearance: .newWallet,
            address: "bc1qar0srrr7xfkvy5l643lydnw9re59gtzzwf5mdq", createdAt: Calendar.current.date(from: DateComponents(year: 2026, month: 9, day: 14))
        ),
        FoundWallet(
            id: "found-business", name: "Business", detail: "bc1q...7d2k", appearance: WalletAppearance(themeID: "glow", variantID: "ember"),
            address: "bc1qrp33g0q5c5txsp9arysrx4k6zdkfs4nce4xj0g7d2k", createdAt: Calendar.current.date(from: DateComponents(year: 2026, month: 10, day: 3))
        ),
        FoundWallet(
            id: "found-savings", name: "Savings", detail: "bc1q...x9mw", appearance: WalletAppearance(themeID: "wave", variantID: "sky"),
            address: "bc1qw508d6qejxtdg4y5r3zarvary0c5xw7kv8f3x9mw", createdAt: nil
        )
    ]
}
