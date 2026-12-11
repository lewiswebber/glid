//
//  BackupService.swift
//  Glid
//

import Foundation

/// Seals and opens the iCloud backup (`BackupContents`, with the key `ICloudBackupManager` keeps), and opens the older ones, one for each
/// wallet, which are no longer made. The key takes a second or two to make from a password, so the work is done off the main thread.
enum BackupService {
    /// What an older backup, one for each wallet, holds as it was written before it was encrypted. It carries a version, so it can still be read.
    struct OlderContents: Codable {
        var version = 1
        let phrase: String
        let passphrase: String?
        /// How the wallet's addresses are derived. Backups made before it was kept have none (so it is optional, and the version is the same).
        let scheme: AddressScheme?
    }

    /// The secret inside `backup`, if `password` is the one it was made with. Throws a `BackupCrypto.Failure`: the password is wrong
    /// or the backup damaged (`wrongPasswordOrDamaged`, which can't be told apart), it was made by a newer version (`unsupported`), or
    /// it holds nothing readable (`notABackup`).
    static func open(_ backup: ICloudBackup, password: String) async throws -> RecoverySecret {
        let payload = backup.payload
        let data = try await Task.detached { try BackupCrypto.open(payload, password: password) }.value
        guard let contents = try? JSONDecoder().decode(OlderContents.self, from: data), contents.version == 1 else {
            throw BackupCrypto.Failure.unsupported
        }
        let words = contents.phrase.split(separator: " ").map(String.init)
        // What was backed up is a wallet's phrase, which was valid then: one that isn't was never one. (The mock's design phrase isn't
        // checked, as `DevSettings.acceptsAnyRecoveryPhrase` lets the mock's wallets have any words.)
        let acceptsAnyWords = DevSettings.dataSource == .mock && DevSettings.acceptsAnyRecoveryPhrase
        guard acceptsAnyWords || RecoveryPhrase.isValid(words) else { throw BackupCrypto.Failure.notABackup }
        return RecoverySecret(phrase: RecoveryPhrase(words: words), passphrase: contents.passphrase, scheme: contents.scheme)
    }

    // MARK: - The backup of all the wallets

    /// `contents` sealed with `key`, off the main thread. The contents are written as JSON first.
    static func seal(_ contents: BackupContents, key: BackupCrypto.Key) async throws -> Data {
        let data = try JSONEncoder().encode(contents)
        return try await Task.detached { try BackupCrypto.seal(data, key: key) }.value
    }

    /// What `payload` holds, if `key` opens it. Throws a `BackupCrypto.Failure`: the key doesn't open it, or it was changed
    /// (`wrongPasswordOrDamaged`, which can't be told apart), it was made by a newer version (`unsupported`), or holds nothing readable
    /// (`notABackup`).
    static func open(_ payload: Data, key: BackupCrypto.Key) async throws -> BackupContents {
        let data = try await Task.detached { try BackupCrypto.open(payload, key: key) }.value
        guard let contents = try? JSONDecoder().decode(BackupContents.self, from: data) else { throw BackupCrypto.Failure.notABackup }
        guard contents.version <= BackupContents.currentVersion else { throw BackupCrypto.Failure.unsupported }
        // The words of every wallet in it were valid when they were backed up: one that isn't was never one. (The mock's wallets all have the
        // design's placeholder, which `DevSettings.acceptsAnyRecoveryPhrase` allows to be any words.)
        let acceptsAnyWords = DevSettings.dataSource == .mock && DevSettings.acceptsAnyRecoveryPhrase
        for entry in contents.wallets where !acceptsAnyWords && !RecoveryPhrase.isValid(entry.phrase.split(separator: " ").map(String.init)) {
            throw BackupCrypto.Failure.notABackup
        }
        return contents
    }
}
