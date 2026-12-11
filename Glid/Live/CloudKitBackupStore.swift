//
//  CloudKitBackupStore.swift
//  Glid
//

import CloudKit
import Foundation

/// Keeps the iCloud backup in CloudKit's private database: only the person can read it, it counts towards their iCloud storage, and it goes
/// to a new phone with the Apple ID.
///
/// The backup of all the wallets is one record of type `Backup`, named for the network (`all-wallets-bitcoin`), in a record zone of its own
/// (so the older ones are read as the zone's changes, which needs nothing set up in the CloudKit Console, where a query with an order
/// would need indexes). Its fields are `payload` (the bytes `BackupCrypto` made: every wallet, its name and look too, are inside), `createdAt`,
/// `network` and `formatVersion` (2). Nothing readable in it says what the wallet holds, or even how many there are.
///
/// The contacts are one more record in the zone, `contacts-bitcoin`, with the same fields: a `payload` sealed with the same key (every contact,
/// name and address, is inside it), `createdAt`, `network` and a `formatVersion` (1) of its own. It is merged, not replaced, when two phones change it.
///
/// The older backups, one record for each wallet and no longer made, are read too: `walletName`, `themeID` and `variantID` (readable beside
/// the encrypted `payload`, with `createdAt`, `network` and a `formatVersion` of 1 or none). A record with none of a network counts as signet.
///
/// With the development environment of the container the record type is made by the first save. Before TestFlight the layout has to be
/// deployed to production in the CloudKit Console (the record layout is promoted to Production there).
final class CloudKitBackupStore: ICloudBackupStore {
    static let containerIdentifier = "iCloud.cash.glid.ios"

    private enum Field {
        static let walletName = "walletName"
        static let themeID = "themeID"
        static let variantID = "variantID"
        static let network = "network"
        static let payload = "payload"
        static let createdAt = "createdAt"
        static let formatVersion = "formatVersion"
    }

    private static let recordType = "Backup"
    /// The format of the one record that holds all the wallets (`walletsBackup`), apart from the older one record for each wallet.
    private static let walletsFormatVersion: Int64 = 2
    /// The format of the record that holds the contacts. Both are found by their names; neither is read as one of the older backups, which
    /// have a `walletName`.
    private static let contactsFormatVersion: Int64 = 1
    private static let zoneID = CKRecordZone.ID(zoneName: "Backups", ownerName: CKCurrentUserDefaultName)

    private let container: CKContainer
    private var database: CKDatabase { container.privateCloudDatabase }
    /// Whether the zone is known to be there, so it is only made once.
    private var zoneIsReady = false

    /// The network the backups are of: only these are listed, and new ones are made for it. A phrase is the same on every network, so a
    /// backup of a signet wallet restored in a mainnet build would make an empty wallet that looks restored.
    private let network: BitcoinNetwork

    init(
        container: CKContainer = CKContainer(identifier: CloudKitBackupStore.containerIdentifier),
        network: BitcoinNetwork = DevSettings.network
    ) {
        self.container = container
        self.network = network
    }

    // MARK: - The store

    func checkAvailability() async throws {
        try await run { try await requireAccount() }
    }

    func backups() async throws -> [ICloudBackup] {
        try await run {
            try await requireAccount()
            var found: [CKRecord.ID: ICloudBackup] = [:]
            var token: CKServerChangeToken?
            var moreComing = true
            do {
                while moreComing {
                    let changes = try await database.recordZoneChanges(inZoneWith: Self.zoneID, since: token)
                    for (id, result) in changes.modificationResultsByID {
                        if case .success(let modification) = result, Self.network(of: modification.record) == network,
                           let backup = Self.backup(from: modification.record) {
                            found[id] = backup
                        }
                    }
                    for deletion in changes.deletions { found[deletion.recordID] = nil }
                    token = changes.changeToken
                    moreComing = changes.moreComing
                }
            } catch where BackupStoreError.isMissingZone(error) {
                // Nothing has been backed up yet, so the zone was never made.
                return []
            }
            return found.values.sorted { $0.date > $1.date }
        }
    }

    // MARK: - The backup of all the wallets

    /// The record that holds all the wallets of a network: one, with a name of its own, so it is found by name and updated in place.
    private var walletsRecordID: CKRecord.ID {
        CKRecord.ID(recordName: "all-wallets-\(network.rawValue)", zoneID: Self.zoneID)
    }

    func walletsBackup() async throws -> WalletsBackup? {
        try await fetch(walletsRecordID, formatVersion: Self.walletsFormatVersion)
    }

    func saveWalletsBackup(payload: Data, replacing revision: String?) async throws -> WalletsBackup {
        try await save(payload, as: walletsRecordID, formatVersion: Self.walletsFormatVersion, replacing: revision)
    }

    func deleteWalletsBackup() async throws {
        try await remove(walletsRecordID)
    }

    /// The backup of all the wallets a record holds, or nil if it isn't one.
    static func walletsBackup(from record: CKRecord) -> WalletsBackup? {
        backup(from: record, formatVersion: walletsFormatVersion)
    }

    // MARK: - The contacts

    /// The record that holds the contacts of a network, named like the wallets' (`contacts-bitcoin`) and kept in the same zone.
    private var contactsRecordID: CKRecord.ID {
        CKRecord.ID(recordName: "contacts-\(network.rawValue)", zoneID: Self.zoneID)
    }

    func contactsBackup() async throws -> WalletsBackup? {
        try await fetch(contactsRecordID, formatVersion: Self.contactsFormatVersion)
    }

    func saveContactsBackup(payload: Data, replacing revision: String?) async throws -> WalletsBackup {
        try await save(payload, as: contactsRecordID, formatVersion: Self.contactsFormatVersion, replacing: revision)
    }

    func deleteContactsBackup() async throws {
        try await remove(contactsRecordID)
    }

    // MARK: - One record with a sealed payload, for the wallets and the contacts

    private func fetch(_ id: CKRecord.ID, formatVersion: Int64) async throws -> WalletsBackup? {
        try await run {
            try await requireAccount()
            do {
                return Self.backup(from: try await database.record(for: id), formatVersion: formatVersion)
            } catch where BackupStoreError.isMissingRecord(error) || BackupStoreError.isMissingZone(error) {
                return nil
            }
        }
    }

    private func save(_ payload: Data, as id: CKRecord.ID, formatVersion: Int64, replacing revision: String?) async throws -> WalletsBackup {
        try await run {
            try await requireAccount()
            try await makeZoneIfNeeded()
            var existing: CKRecord?
            do {
                existing = try await database.record(for: id)
            } catch where BackupStoreError.isMissingRecord(error) || BackupStoreError.isMissingZone(error) {
                existing = nil
            }
            // Changed since the update was made from it (another phone): not overwritten.
            guard existing?.recordChangeTag == revision else { throw BackupStoreError.conflict }
            let record = existing ?? CKRecord(recordType: Self.recordType, recordID: id)
            record[Field.payload] = payload as CKRecordValue
            record[Field.createdAt] = Date.now as CKRecordValue
            record[Field.network] = network.rawValue as CKRecordValue
            record[Field.formatVersion] = formatVersion as CKRecordValue
            // CloudKit refuses to save over a record that changed in the meantime too: that comes out as `conflict`.
            let saved = try await database.save(record)
            guard let backup = Self.backup(from: saved, formatVersion: formatVersion) else { throw BackupStoreError.failed }
            return backup
        }
    }

    private func remove(_ id: CKRecord.ID) async throws {
        try await run {
            try await requireAccount()
            do {
                try await database.deleteRecord(withID: id)
            } catch where BackupStoreError.isMissingRecord(error) || BackupStoreError.isMissingZone(error) {
                // Already gone: that is what was wanted.
            }
        }
    }

    /// The sealed payload a record holds, if it is a record of that format.
    private static func backup(from record: CKRecord, formatVersion: Int64) -> WalletsBackup? {
        guard record.recordType == recordType, let payload = record[Field.payload] as? Data,
              (record[Field.formatVersion] as? Int64) == formatVersion,
              let date = record[Field.createdAt] as? Date ?? record.creationDate else { return nil }
        return WalletsBackup(date: date, payload: payload, revision: record.recordChangeTag)
    }

    // MARK: - Backups of one wallet each (older, no longer made)

    func delete(id: String) async throws {
        try await run {
            try await requireAccount()
            do {
                try await database.deleteRecord(withID: CKRecord.ID(recordName: id, zoneID: Self.zoneID))
            } catch where BackupStoreError.isMissingRecord(error) || BackupStoreError.isMissingZone(error) {
                // Already gone: that is what was wanted.
            }
        }
    }

    // MARK: - The account and the zone

    /// Runs `work`, whatever goes wrong coming out as a `BackupStoreError`.
    private func run<Result>(_ work: () async throws -> Result) async throws -> Result {
        do {
            return try await work()
        } catch {
            throw BackupStoreError(error)
        }
    }

    private func requireAccount() async throws {
        if let problem = BackupStoreError(accountStatus: try await container.accountStatus()) { throw problem }
    }

    private func makeZoneIfNeeded() async throws {
        guard !zoneIsReady else { return }
        _ = try await database.modifyRecordZones(saving: [CKRecordZone(zoneID: Self.zoneID)], deleting: [])
        zoneIsReady = true
    }

    // MARK: - The records

    /// The network a record is a backup for. A backup made before the field was kept was made on signet, the only network then, and so is
    /// one with a value that isn't a network of this version's.
    static func network(of record: CKRecord) -> BitcoinNetwork {
        (record[Field.network] as? String).flatMap(BitcoinNetwork.init(rawValue:)) ?? .signet
    }

    /// The look a record keeps, if it has one. Ids are short; a longer one is not ours and is left out.
    private static func appearance(of record: CKRecord) -> WalletAppearance? {
        let longest = 64
        guard let theme = record[Field.themeID] as? String, let variant = record[Field.variantID] as? String,
              theme.count <= longest, variant.count <= longest else { return nil }
        return WalletAppearance(themeID: theme, variantID: variant)
    }

    /// The backup a record holds, or nil if it isn't one (another type, or a field missing).
    static func backup(from record: CKRecord) -> ICloudBackup? {
        guard record.recordType == recordType,
              let name = record[Field.walletName] as? String,
              let payload = record[Field.payload] as? Data,
              let date = record[Field.createdAt] as? Date ?? record.creationDate
        else { return nil }
        return ICloudBackup(
            id: record.recordID.recordName, name: name, date: date, payload: payload, appearance: appearance(of: record)
        )
    }
}
