//
//  KeyStore.swift
//  Glid
//

import Foundation
import Security

/// A wallet's recovery phrase, and the passphrase added to it if there is one. These are the only copy of the keys.
nonisolated struct WalletSecret: Codable {
    let phrase: String
    let passphrase: String?
}

/// What a wallet needs to be watched, and not to be spent from: its two descriptors (receiving and change) with public keys only. They
/// show every address the wallet will ever use, so they are kept like the secret, in the Keychain and nowhere else, though they can't sign.
/// The wallet is open from these all the time; the secret is only read to sign a payment (`WalletEngine`).
nonisolated struct WalletPublicKeys: Codable {
    let receiving: String
    let change: String

    /// How its addresses are derived, read from the descriptor (a legacy address is `pkh`, wrapped segwit `sh(wpkh`, native segwit `wpkh`,
    /// taproot `tr`), for a wallet that is found with no record to say.
    var scheme: AddressScheme? {
        if receiving.hasPrefix("sh(wpkh(") { return .bip49 }
        if receiving.hasPrefix("wpkh(") { return .bip84 }
        if receiving.hasPrefix("pkh(") { return .bip44 }
        if receiving.hasPrefix("tr(") { return .bip86 }
        return nil
    }

    /// Which network it is for, read from the keys (a test network's start `tpub`, the main one's `xpub`).
    var network: BitcoinNetwork? {
        if receiving.contains("tpub") { return .signet }
        if receiving.contains("xpub") { return .bitcoin }
        return nil
    }
}

/// Keeps each wallet's secret, public keys and a copy of its record in the Keychain, never anywhere else (not `UserDefaults`, not the records file, not logs).
///
/// They are readable only while the phone is unlocked, and stay on this device: they aren't synced to iCloud or moved to a new
/// phone. The app asks for Face ID, Touch ID or the PIN itself (`AppLock.authorize`) before it reads the secret for a payment or to show
/// it; the Keychain is not asked to, which would mean a prompt at every read (see `docs/KEY-HANDLING.md`).
enum KeyStore {
    enum KeyStoreError: Error {
        case unexpectedStatus(OSStatus)
    }

    /// The Keychain service the wallets of `network` are kept under: one for each, so mainnet's keys and signet's never meet.
    static func serviceName(for network: BitcoinNetwork) -> String {
        network.storageName((Bundle.main.bundleIdentifier ?? "Glid") + ".wallet-secret", joinedBy: ".")
    }

    private static var service: String { serviceName(for: DevSettings.network) }

    // MARK: The secret

    static func save(_ secret: WalletSecret, walletID: String) throws {
        try store(JSONEncoder().encode(secret), account: walletID)
    }

    /// The wallet's secret, or nil when there is none (never saved, or removed).
    static func secret(walletID: String) throws -> WalletSecret? {
        try read(account: walletID).map { try JSONDecoder().decode(WalletSecret.self, from: $0) }
    }

    // MARK: The public keys

    static func savePublicKeys(_ keys: WalletPublicKeys, walletID: String) throws {
        try store(JSONEncoder().encode(keys), account: publicAccount(walletID))
    }

    /// The wallet's public keys, or nil when there are none (a wallet made before they were kept, or removed).
    static func publicKeys(walletID: String) throws -> WalletPublicKeys? {
        try read(account: publicAccount(walletID)).map { try JSONDecoder().decode(WalletPublicKeys.self, from: $0) }
    }

    /// Takes away everything kept for the wallet: its secret and its public keys.
    static func delete(walletID: String) throws {
        for account in [walletID, publicAccount(walletID), recordAccount(walletID)] {
            let status = SecItemDelete(baseQuery(account: account) as CFDictionary)
            guard status == errSecSuccess || status == errSecItemNotFound else { throw KeyStoreError.unexpectedStatus(status) }
        }
    }

    // MARK: The record

    /// A copy of the wallet's record (its name, theme, address type and so on), kept with its keys, so a fresh install that finds the keys
    /// again can bring the wallet back as it was, name and all. It holds nothing secret, but it is kept here as it is no use without the keys.
    static func saveRecord(_ record: WalletRecord) throws {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        try store(encoder.encode(record), account: recordAccount(record.id))
    }

    static func record(walletID: String) throws -> WalletRecord? {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return try read(account: recordAccount(walletID)).map { try decoder.decode(WalletRecord.self, from: $0) }
    }

    // MARK: The backup key

    /// The key the iCloud backup is sealed with (`BackupCrypto.Key`), kept so the backup can be updated without asking for the password again.
    /// It is what the password made, never the password: nothing can show the password, and the key opens that one backup only. It is kept
    /// like the secrets, in this Keychain service (one for each network), on this device only, readable while the phone is unlocked, and the
    /// app only uses it once the person has been approved. The account has a dot in it so it is never taken for a wallet's id.
    static func saveBackupKey(_ key: BackupCrypto.Key) throws {
        try store(JSONEncoder().encode(key), account: backupKeyAccount)
    }

    /// The backup key, or nil when there is none (no backup was made on this phone, or it was turned off).
    static func backupKey() throws -> BackupCrypto.Key? {
        try read(account: backupKeyAccount).map { try JSONDecoder().decode(BackupCrypto.Key.self, from: $0) }
    }

    static func deleteBackupKey() throws {
        let status = SecItemDelete(baseQuery(account: backupKeyAccount) as CFDictionary)
        guard status == errSecSuccess || status == errSecItemNotFound else { throw KeyStoreError.unexpectedStatus(status) }
    }

    // MARK: Finding wallets

    /// The ids of the wallets there are keys for, whether the app has a record of them or not.
    static func walletIDs() -> [String] {
        var query = baseQuery(account: nil)
        query[kSecReturnAttributes as String] = true
        query[kSecMatchLimit as String] = kSecMatchLimitAll
        var result: AnyObject?
        guard SecItemCopyMatching(query as CFDictionary, &result) == errSecSuccess, let items = result as? [[String: Any]] else { return [] }
        // The secret is kept under the wallet's id; the public keys and the record under it with an ending.
        return items.compactMap { $0[kSecAttrAccount as String] as? String }.filter { !$0.contains(".") }
    }

    // MARK: The Keychain

    private static func publicAccount(_ walletID: String) -> String { walletID + ".public" }
    private static func recordAccount(_ walletID: String) -> String { walletID + ".record" }
    private static let backupKeyAccount = "backup.key"

    private static func store(_ data: Data, account: String) throws {
        var query = baseQuery(account: account)
        let update: [String: Any] = [kSecValueData as String: data]

        let status = SecItemUpdate(query as CFDictionary, update as CFDictionary)
        if status == errSecItemNotFound {
            query[kSecValueData as String] = data
            query[kSecAttrAccessible as String] = kSecAttrAccessibleWhenUnlockedThisDeviceOnly
            let added = SecItemAdd(query as CFDictionary, nil)
            guard added == errSecSuccess else { throw KeyStoreError.unexpectedStatus(added) }
        } else if status != errSecSuccess {
            throw KeyStoreError.unexpectedStatus(status)
        }
    }

    private static func read(account: String) throws -> Data? {
        var query = baseQuery(account: account)
        query[kSecReturnData as String] = true
        query[kSecMatchLimit as String] = kSecMatchLimitOne

        var result: AnyObject?
        let status = SecItemCopyMatching(query as CFDictionary, &result)
        if status == errSecItemNotFound { return nil }
        guard status == errSecSuccess, let data = result as? Data else { throw KeyStoreError.unexpectedStatus(status) }
        return data
    }

    /// The query for one item, or for every item of the app's wallets when there is no account.
    private static func baseQuery(account: String?) -> [String: Any] {
        var query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrSynchronizable as String: false
        ]
        if let account { query[kSecAttrAccount as String] = account }
        return query
    }
}
