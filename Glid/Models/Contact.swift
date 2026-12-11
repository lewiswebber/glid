//
//  Contact.swift
//  Glid
//

import Foundation

/// A name saved against a bitcoin address, so a payment to it reads as the person, not the address. Only a label for a public
/// address: it holds no key and needs no account.
struct Contact: Codable, Identifiable, Equatable {
    let id: String
    /// As the person typed it, one field: the words are told apart by spaces (see `initials`, `matches`).
    var name: String
    var address: String
    /// When it was made or last changed (to the second), which is how the copies of two phones are merged in the iCloud backup: the later change wins.
    /// Nil for one saved before it was kept, which loses to any change.
    var updatedAt: Date?

    init(id: String = UUID().uuidString, name: String, address: String, updatedAt: Date? = nil) {
        self.id = id
        self.name = Contact.cleaned(name)
        self.address = address
        self.updatedAt = updatedAt
    }

    /// Now, to the second: what is written to a file or to iCloud comes back as the same date.
    static func stamp(_ date: Date = .now) -> Date {
        Date(timeIntervalSince1970: date.timeIntervalSince1970.rounded(.down))
    }

    /// The most characters a contact's name may have.
    static let maxNameLength = 30

    /// `name` without the spaces around it, and with the ones between its words made one.
    static func cleaned(_ name: String) -> String {
        name.split(whereSeparator: \.isWhitespace).joined(separator: " ")
    }

    var words: [String] {
        name.split(separator: " ").map(String.init)
    }

    /// Two letters for a first and last name (the first word's and the last's), one for a single word, and two characters of the
    /// address when there is no name.
    var initials: String {
        name.isEmpty ? Contact.addressMark(of: address) : Contact.initials(ofName: name)
    }

    /// The initials of a name (a wallet's too): its first and last words' first letters, one letter for a single word.
    static func initials(ofName name: String) -> String {
        let words = name.split(whereSeparator: \.isWhitespace)
        guard let first = words.first?.first else { return "" }
        guard words.count > 1, let last = words.last?.first else { return String(first).uppercased() }
        return (String(first) + String(last)).uppercased()
    }

    /// The first two letters or digits that make an address its own: after the part every address of its kind starts with (`bc1q`, `tb1p`,
    /// or the `1` or `3` of an older one).
    static func addressMark(of address: String) -> String {
        var body = Substring(address)
        if let separator = body.firstIndex(of: "1"), body.lowercased().hasPrefix("bc1") || body.lowercased().hasPrefix("tb1") {
            // The separator, and the character after it that says which kind of address it is.
            body = body[body.index(after: separator)...].dropFirst()
        } else {
            body = body.dropFirst()
        }
        return String(body.prefix(2)).uppercased()
    }

    private static let ownWalletPrefix = "wallet:"

    /// One of the person's own wallets as a recipient, so money moves between them as easily as to a contact: "My wallet: Personal", at the
    /// wallet's address. Never saved: it is made from the wallet each time, so it follows a rename and the wallet's address.
    init(ownWallet wallet: Wallet) {
        self.init(id: Contact.ownWalletPrefix + wallet.id, name: "My wallet: \(wallet.name)", address: wallet.address)
    }

    /// The id of the wallet this is, for a contact made by `init(ownWallet:)`.
    var ownWalletID: String? {
        id.hasPrefix(Contact.ownWalletPrefix) ? String(id.dropFirst(Contact.ownWalletPrefix.count)) : nil
    }

    /// Whether this is one of the person's own wallets, which can't be renamed, changed or removed here.
    var isOwnWallet: Bool { ownWalletID != nil }

    /// What the contact is called in a list: its name, or the address shortened when it has none.
    var displayName: String {
        name.isEmpty ? address.abbreviated(prefix: 4, suffix: 4) : name
    }

    /// Whether `query` finds the contact: each word of the query starts a word of the name ("web" and "le" find "Lewis Webber"; accents and
    /// capitals don't matter), or the address starts with what was typed.
    func matches(_ query: String) -> Bool {
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return true }
        if address.lowercased().hasPrefix(trimmed.lowercased()) { return true }

        let options: String.CompareOptions = [.caseInsensitive, .diacriticInsensitive]
        return trimmed.split(whereSeparator: \.isWhitespace).allSatisfy { part in
            words.contains { $0.range(of: part, options: options.union(.anchored)) != nil }
        }
    }
}

/// A contact that was deleted: kept for a while, so that another phone's copy of it isn't brought back by the merge (see `ContactsBackup`).
struct ContactRemoval: Codable, Equatable {
    let id: String
    let removedAt: Date
}
