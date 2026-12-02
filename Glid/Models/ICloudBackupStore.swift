//
//  ICloudBackupStore.swift
//  Glid
//

import Foundation

/// Where the iCloud backups are kept: saved, listed and deleted. What is kept is only what `BackupCrypto` makes, so whoever holds it
/// holds ciphertext. `ICloudBackups.store` is the one in use. Everything throws a `BackupStoreError`, whose `message` is for the person.
protocol ICloudBackupStore {
    /// Throws if the backups can't be reached at all (no iCloud account, iCloud off for Glid, a restriction), asking nothing more of it.
    func checkAvailability() async throws

    /// The backups there are, newest first. Empty when there are none yet.
    func backups() async throws -> [ICloudBackup]

    /// Keeps `payload` (a wallet's secret, encrypted by `BackupCrypto`) under the wallet's name and look (`appearance`, readable like the
    /// name), and returns the backup it made.
    @discardableResult
    func save(walletName: String, payload: Data, appearance: WalletAppearance?) async throws -> ICloudBackup

    /// Changes the name and the look kept with a backup, which the password isn't needed for as they aren't in the encrypted part. One
    /// that is gone isn't an error.
    func updateDetails(id: String, walletName: String, appearance: WalletAppearance) async throws

    /// Takes a backup away, by its `ICloudBackup.id`. One that is already gone isn't an error.
    func delete(id: String) async throws
}

/// Which store the app uses, as `WalletStore` does for the wallets: real wallets keep their backups in iCloud, the mock in memory.
enum ICloudBackups {
    static let store: ICloudBackupStore = DevSettings.dataSource == .live ? CloudKitBackupStore() : MockICloudBackupStore()

    /// Why an iCloud backup can't be made or opened right now, if it can't, so that is said where it is started and not after a password
    /// has been typed: there is no connection (looked at once, with real wallets), or iCloud can't be used (asked of iCloud, which is
    /// quick, but not waited for longer than `limit`: if it is slow to answer, the backup itself finds out). Nil when it can.
    static func problem(checkingAccount: Bool = true, limit: Duration = .seconds(1)) async -> BackupStoreError? {
        await problem(with: store, checkingAccount: checkingAccount, limit: limit)
    }

    /// The same, asking a store given (for a test, which has none that touches iCloud).
    static func problem(
        with store: ICloudBackupStore,
        checkingAccount: Bool = true,
        limit: Duration = .seconds(1)
    ) async -> BackupStoreError? {
        if DevSettings.dataSource == .live, NetworkMonitor.shared.isOffline { return .offline }
        guard checkingAccount else { return nil }
        return await withTaskGroup(of: BackupStoreError?.self) { group in
            group.addTask {
                do {
                    try await store.checkAvailability()
                    return nil
                } catch {
                    return BackupStoreError(error)
                }
            }
            group.addTask {
                try? await Task.sleep(for: limit)
                return nil
            }
            // Whichever is first: a problem found, or nothing found in time.
            let first = await group.next() ?? nil
            group.cancelAll()
            return first
        }
    }
}

/// The sample backups, and any saved since the app opened, in memory only: for designing the screens without an iCloud account.
final class MockICloudBackupStore: ICloudBackupStore {
    private var stored: [ICloudBackup]

    /// `DevSettings.iCloudHasBackups` turned off starts it with none, for the empty state.
    init(hasSamples: Bool = DevSettings.iCloudHasBackups) {
        stored = hasSamples ? ICloudBackup.samples : []
    }

    func checkAvailability() async throws {}

    func backups() async throws -> [ICloudBackup] { stored }

    func save(walletName: String, payload: Data, appearance: WalletAppearance?) async throws -> ICloudBackup {
        let backup = ICloudBackup(id: UUID().uuidString, name: walletName, date: .now, payload: payload, appearance: appearance)
        stored.insert(backup, at: 0)
        return backup
    }

    func updateDetails(id: String, walletName: String, appearance: WalletAppearance) async throws {
        guard let index = stored.firstIndex(where: { $0.id == id }) else { return }
        stored[index].name = walletName
        stored[index].appearance = appearance
    }

    func delete(id: String) async throws {
        stored.removeAll { $0.id == id }
    }
}
