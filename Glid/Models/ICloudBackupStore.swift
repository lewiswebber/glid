//
//  ICloudBackupStore.swift
//  Glid
//

import Foundation

/// The one backup that holds all the person's wallets: when it was made, and the bytes `BackupCrypto` made of `BackupContents`. `revision`
/// is the store's own mark of this version of it, so an update that was made from an older one is refused (`BackupStoreError.conflict`)
/// and not allowed to overwrite another phone's. The contacts' record has the same shape (the bytes are `ContactsBackup`, sealed).
struct WalletsBackup: Equatable {
    let date: Date
    /// Nil for none: the mock's sample, whose words are given by `ICloudBackupManager` instead.
    let payload: Data?
    let revision: String?
}

/// Where the iCloud backups are kept: saved, listed and deleted. What is kept is only what `BackupCrypto` makes, so whoever holds it
/// holds ciphertext. `ICloudBackups.store` is the one in use. Everything throws a `BackupStoreError`, whose `message` is for the person.
protocol ICloudBackupStore {
    /// Throws if the backups can't be reached at all (no iCloud account, iCloud off for Glid, a restriction), asking nothing more of it.
    func checkAvailability() async throws

    /// The older backups there are, one for each wallet, newest first. Empty when there are none.
    func backups() async throws -> [ICloudBackup]

    /// The backup of all the wallets, or nil when there isn't one yet.
    func walletsBackup() async throws -> WalletsBackup?

    /// Keeps `payload` as the backup of all the wallets, replacing the last. `revision` is the one the update was made from (nil when there
    /// was none): if the backup has changed since, nothing is saved and `BackupStoreError.conflict` is thrown.
    func saveWalletsBackup(payload: Data, replacing revision: String?) async throws -> WalletsBackup

    /// Takes the backup of all the wallets away. One that is already gone isn't an error.
    func deleteWalletsBackup() async throws

    /// Takes an older backup away, by its `ICloudBackup.id`. One that is already gone isn't an error.
    func delete(id: String) async throws

    /// The record that holds the contacts (sealed with the same key as the wallets'), or nil when there isn't one yet.
    func contactsBackup() async throws -> WalletsBackup?

    /// Keeps `payload` as the contacts' record, as `saveWalletsBackup` does for the wallets'.
    func saveContactsBackup(payload: Data, replacing revision: String?) async throws -> WalletsBackup

    /// Takes the contacts' record away. One that is already gone isn't an error.
    func deleteContactsBackup() async throws
}

extension ICloudBackupStore {
    // A store that keeps no contacts (a test's stand-in) has none, and refuses to save any.
    func contactsBackup() async throws -> WalletsBackup? { nil }
    func saveContactsBackup(payload: Data, replacing revision: String?) async throws -> WalletsBackup { throw BackupStoreError.failed }
    func deleteContactsBackup() async throws {}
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

/// The sample backup, and any saved since the app opened, in memory only: for designing the screens without an iCloud account.
final class MockICloudBackupStore: ICloudBackupStore {
    private var all: WalletsBackup?
    private var contacts: WalletsBackup?
    private var revision = 0

    /// `DevSettings.iCloudHasBackups` turned off starts it with none, for the empty state. The sample holds nothing to open (its
    /// `payload` is nil): `ICloudBackupManager` gives the sample's wallets for any password, as `DevSettings.acceptsAnyBackupPassword` says.
    init(hasSamples: Bool = DevSettings.iCloudHasBackups) {
        all = hasSamples ? WalletsBackup(date: ICloudBackup.sampleDate, payload: nil, revision: "0") : nil
    }

    func checkAvailability() async throws {}

    func walletsBackup() async throws -> WalletsBackup? { all }

    func saveWalletsBackup(payload: Data, replacing revision: String?) async throws -> WalletsBackup {
        guard revision == all?.revision else { throw BackupStoreError.conflict }
        self.revision += 1
        let saved = WalletsBackup(date: .now, payload: payload, revision: String(self.revision))
        all = saved
        return saved
    }

    func deleteWalletsBackup() async throws { all = nil }

    func contactsBackup() async throws -> WalletsBackup? { contacts }

    func saveContactsBackup(payload: Data, replacing revision: String?) async throws -> WalletsBackup {
        guard revision == contacts?.revision else { throw BackupStoreError.conflict }
        self.revision += 1
        let saved = WalletsBackup(date: .now, payload: payload, revision: String(self.revision))
        contacts = saved
        return saved
    }

    func deleteContactsBackup() async throws { contacts = nil }

    /// A real iCloud may hold older backups, one for each wallet; the mock never does.
    func backups() async throws -> [ICloudBackup] { [] }

    func delete(id: String) async throws {}
}
