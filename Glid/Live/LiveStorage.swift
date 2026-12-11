//
//  LiveStorage.swift
//  Glid
//

import Foundation

/// Where the real wallets are saved, in a folder of their own in Application Support, one for each network. The mock never reads or writes it,
/// so switching between the mock and the real wallets can't mix or delete either.
enum LiveStorage {
    /// The folder's name for `network`'s wallets: one for each, so mainnet's records and chain files and signet's never meet.
    static func directoryName(for network: BitcoinNetwork) -> String {
        network.storageName("Glid/live", joinedBy: "-")
    }

    private static var directory: URL {
        URL.applicationSupportDirectory.appending(path: directoryName(for: DevSettings.network), directoryHint: .isDirectory)
    }

    private static var recordsURL: URL {
        directory.appending(path: "wallets.json")
    }

    private static var priceHistoryURL: URL {
        directory.appending(path: "price-history.json")
    }

    /// Makes the folder if it isn't there, and keeps it as it should be: out of the phone's backups (iCloud's and a computer's), and its
    /// files protected. Called before anything is written or opened in it, and cheap enough to be called again.
    static func prepareDirectory() throws {
        try prepare(directory: directory)
    }

    /// `prepareDirectory` for a folder given (for a test). Out of backups: the keys never leave the phone, so a restored backup would
    /// hold records and chain files for wallets that have no keys on the new phone. Protected: the chain files hold the wallet's public
    /// keys and what it has done. `completeUnlessOpen` is the class for databases: a file open when the phone locks stays usable, one
    /// isn't opened while it is locked. The folder's class is given to the files made in it, and to those made before it was set.
    static func prepare(directory: URL) throws {
        let manager = FileManager.default
        try manager.createDirectory(at: directory, withIntermediateDirectories: true)
        var folder = directory
        var values = URLResourceValues()
        values.isExcludedFromBackup = true
        try folder.setResourceValues(values)

        let protection: [FileAttributeKey: Any] = [.protectionKey: FileProtectionType.completeUnlessOpen]
        try manager.setAttributes(protection, ofItemAtPath: directory.path)
        for name in (try? manager.contentsOfDirectory(atPath: directory.path)) ?? [] where name.contains(".sqlite") {
            try? manager.setAttributes(protection, ofItemAtPath: directory.appending(path: name).path)
        }
    }

    /// BDK's own file for one wallet: its addresses and what it has seen on the chain.
    static func databaseURL(walletID: String) -> URL {
        directory.appending(path: "\(walletID).sqlite")
    }

    /// Deletes BDK's file for one wallet, and the journal files SQLite keeps beside it. A file that isn't there is fine.
    static func deleteDatabase(walletID: String) {
        let database = databaseURL(walletID: walletID)
        for suffix in ["", "-wal", "-shm", "-journal"] {
            try? FileManager.default.removeItem(at: URL(fileURLWithPath: database.path + suffix))
        }
    }

    /// The saved records, or an empty file when nothing has been saved yet.
    static func readRecords() throws -> WalletRecordsFile {
        guard FileManager.default.fileExists(atPath: recordsURL.path) else { return WalletRecordsFile(wallets: []) }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return try decoder.decode(WalletRecordsFile.self, from: Data(contentsOf: recordsURL))
    }

    /// The saved prices of a bitcoin at the time of each transaction, by transaction id and then currency code. Empty when
    /// nothing has been saved yet.
    static func readPriceHistory() throws -> [String: [String: Double]] {
        guard FileManager.default.fileExists(atPath: priceHistoryURL.path) else { return [:] }
        return try JSONDecoder().decode([String: [String: Double]].self, from: Data(contentsOf: priceHistoryURL))
    }

    static func writePriceHistory(_ history: [String: [String: Double]]) throws {
        try prepareDirectory()
        // Protected like the records: transaction ids say what a wallet has done.
        try JSONEncoder().encode(history).write(to: priceHistoryURL, options: [.atomic, .completeFileProtection])
    }

    private static var contactsURL: URL {
        directory.appending(path: "contacts.json")
    }

    /// The saved contacts, or none when nothing has been saved yet.
    static func readContacts() throws -> [Contact] {
        guard FileManager.default.fileExists(atPath: contactsURL.path) else { return [] }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return try decoder.decode([Contact].self, from: Data(contentsOf: contactsURL))
    }

    private static var removedContactsURL: URL {
        directory.appending(path: "contacts-removed.json")
    }

    /// The contacts deleted lately (see `ContactsBackup`), or none when nothing has been saved yet.
    static func readRemovedContacts() throws -> [ContactRemoval] {
        guard FileManager.default.fileExists(atPath: removedContactsURL.path) else { return [] }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return try decoder.decode([ContactRemoval].self, from: Data(contentsOf: removedContactsURL))
    }

    static func writeRemovedContacts(_ removed: [ContactRemoval]) throws {
        try prepareDirectory()
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        try encoder.encode(removed).write(to: removedContactsURL, options: [.atomic, .completeFileProtection])
    }

    static func writeContacts(_ contacts: [Contact]) throws {
        try prepareDirectory()
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        // Protected like the records: the list links people to their payments.
        try encoder.encode(contacts).write(to: contactsURL, options: [.atomic, .completeFileProtection])
    }

    static func writeRecords(_ file: WalletRecordsFile) throws {
        try prepareDirectory()
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        // Complete protection: unreadable while the phone is locked. Atomic: a crash mid-write can't leave half a file.
        try encoder.encode(file).write(to: recordsURL, options: [.atomic, .completeFileProtection])
    }
}
