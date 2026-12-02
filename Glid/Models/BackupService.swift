//
//  BackupService.swift
//  Glid
//

import Foundation

/// Makes iCloud backups and opens them: what `BackupCrypto` encrypts, and what an `ICloudBackupStore` keeps, put together. Both ways
/// take a second or two (the key is slow to make on purpose), so the encrypting is done off the main thread.
enum BackupService {
    /// What an iCloud backup holds, as it is written before it is encrypted. It carries a version, so a later change can still read it.
    private struct Contents: Codable {
        var version = 1
        let phrase: String
        let passphrase: String?
        /// How the wallet's addresses are derived. Backups made before it was kept have none (so it is optional, and the version is the same).
        let scheme: AddressScheme?
    }

    /// Encrypts the wallet's secret with `password` and keeps it under the wallet's name and look (which aren't encrypted). `replacing` is the record of the wallet's
    /// last backup, which is taken away once the new one is safe, so the list of backups has one per wallet. A failure to take that
    /// one away isn't one: the new backup is made. Throws a `BackupStoreError`.
    static func make(
        _ secret: RecoverySecret,
        walletName: String,
        appearance: WalletAppearance?,
        password: String,
        replacing previousID: String? = nil
    ) async throws -> ICloudBackup {
        try await make(
            secret, walletName: walletName, appearance: appearance, password: password, replacing: previousID, store: ICloudBackups.store
        )
    }

    /// The same with the store, and how costly the key is, given: for a test, which has no iCloud and no time to spare.
    static func make(
        _ secret: RecoverySecret,
        walletName: String,
        appearance: WalletAppearance?,
        password: String,
        replacing previousID: String? = nil,
        store: ICloudBackupStore,
        settings: BackupCrypto.KeySettings = .moderate
    ) async throws -> ICloudBackup {
        do {
            let contents = try JSONEncoder().encode(
                Contents(phrase: secret.phrase.words.joined(separator: " "), passphrase: secret.passphrase, scheme: secret.scheme)
            )
            let payload = try await Task.detached { try BackupCrypto.seal(contents, password: password, settings: settings) }.value
            let backup = try await store.save(walletName: walletName, payload: payload, appearance: appearance)
            if let previousID, previousID != backup.id { try? await store.delete(id: previousID) }
            return backup
        } catch {
            throw BackupStoreError(error)
        }
    }

    /// The secret inside `backup`, if `password` is the one it was made with. Throws a `BackupCrypto.Failure`: the password is wrong
    /// or the backup damaged (`wrongPasswordOrDamaged`, which can't be told apart), it was made by a newer version (`unsupported`), or
    /// it holds nothing to open, as a sample's doesn't (`notABackup`).
    static func open(_ backup: ICloudBackup, password: String) async throws -> RecoverySecret {
        guard let payload = backup.payload else { throw BackupCrypto.Failure.notABackup }
        let data = try await Task.detached { try BackupCrypto.open(payload, password: password) }.value
        guard let contents = try? JSONDecoder().decode(Contents.self, from: data), contents.version == 1 else {
            throw BackupCrypto.Failure.unsupported
        }
        let words = contents.phrase.split(separator: " ").map(String.init)
        // What was backed up is a wallet's phrase, which was valid then: one that isn't was never one. (The mock's design phrase isn't
        // checked, as `DevSettings.acceptsAnyRecoveryPhrase` lets the mock's wallets have any words.)
        let acceptsAnyWords = DevSettings.dataSource == .mock && DevSettings.acceptsAnyRecoveryPhrase
        guard acceptsAnyWords || RecoveryPhrase.isValid(words) else { throw BackupCrypto.Failure.notABackup }
        return RecoverySecret(phrase: RecoveryPhrase(words: words), passphrase: contents.passphrase, scheme: contents.scheme)
    }
}
