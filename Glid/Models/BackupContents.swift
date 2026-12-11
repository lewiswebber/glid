//
//  BackupContents.swift
//  Glid
//

import Foundation

/// What the one iCloud backup holds, written before `BackupCrypto` encrypts it: every wallet (its words, name and look) and the display
/// currency. Everything in it, the names too, is inside the encrypted part, so iCloud only ever holds ciphertext and a date. It carries a
/// version so a later change can still read an older one.
struct BackupContents: Codable, Equatable {
    static let currentVersion = 2

    var version = BackupContents.currentVersion
    /// The wallets, in the order they are shown: the ones on this phone first, then the ones only the backup knows.
    var wallets: [Entry]
    /// The display currency's code, if one was chosen.
    var currencyCode: String?

    /// One wallet in the backup.
    struct Entry: Codable, Equatable, Identifiable {
        /// The wallet's id on the phone that made it, which is how a wallet is found again when the backup is updated.
        let id: String
        var name: String
        let phrase: String
        let passphrase: String?
        /// How its addresses are derived. Nil for a wallet whose type isn't known (the restore then looks for it).
        let scheme: AddressScheme?
        var themeID: String
        var variantID: String
        /// When the wallet was taken off the phone it was on. It stays in the backup until the person deletes it from there, so removing
        /// a wallet never takes its way back with it.
        var removedAt: Date?

        var isRemoved: Bool { removedAt != nil }
        var appearance: WalletAppearance { WalletAppearance(themeID: themeID, variantID: variantID) }
        var secret: RecoverySecret {
            RecoverySecret(phrase: RecoveryPhrase(words: phrase.split(separator: " ").map(String.init)), passphrase: passphrase, scheme: scheme)
        }
    }

    // MARK: - Updating

    /// The contents after an update: what the backup held, with the wallets on this phone (`local`, in their order) put in it as they are
    /// now, and the ones in `removedIDs` marked as removed (at `now`). A wallet that is on the phone again is no longer removed. A wallet
    /// the backup holds that isn't on this phone and wasn't removed here stays as it was: it may be on another phone.
    static func updated(
        _ existing: BackupContents?,
        local: [Entry],
        removedIDs: Set<String> = [],
        currencyCode: String?,
        now: Date = .now
    ) -> BackupContents {
        let localIDs = Set(local.map(\.id))
        var others: [Entry] = []
        for entry in existing?.wallets ?? [] where !localIDs.contains(entry.id) {
            var entry = entry
            if removedIDs.contains(entry.id), entry.removedAt == nil { entry.removedAt = now }
            others.append(entry)
        }
        // The ones that are still wallets come before the ones that were removed.
        let kept = others.filter { !$0.isRemoved } + others.filter(\.isRemoved)
        return BackupContents(wallets: local + kept, currencyCode: currencyCode ?? existing?.currencyCode)
    }

    /// The same without the wallets with these ids: deleted from the backup by the person, so they can't be got back from it.
    func deleting(_ ids: Set<String>) -> BackupContents {
        var copy = self
        copy.wallets.removeAll { ids.contains($0.id) }
        return copy
    }

    // MARK: - The mock's backup

    /// The wallets of the mock's iCloud backup (the ones of `MockData/wallets 2.json`, with the look each has there), and one that was
    /// removed from the phone, to design with. Their words are the placeholder's.
    static var samples: BackupContents {
        let phrase = RecoveryPhrase.placeholder.words.joined(separator: " ")
        let removedAt = Calendar.current.date(from: DateComponents(year: 2026, month: 11, day: 20)) ?? .now
        let wallets = [
            (name: "Personal", variant: "sky"),
            (name: "Business", variant: "sunset"),
            (name: "Savings", variant: "graphite"),
            (name: "Family", variant: "sand")
        ].map {
            Entry(id: $0.name.lowercased(), name: $0.name, phrase: phrase, passphrase: nil, scheme: .bip84, themeID: "solid", variantID: $0.variant)
        }
        let removed = Entry(
            id: "holiday", name: "Holiday", phrase: phrase, passphrase: nil, scheme: .bip84, themeID: "solid", variantID: "sand",
            removedAt: removedAt
        )
        return BackupContents(wallets: wallets + [removed], currencyCode: nil)
    }
}
