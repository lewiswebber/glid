//
//  CloudKitBackupStore.swift
//  Glid
//

import CloudKit
import Foundation

/// Keeps the iCloud backups in CloudKit's private database: only the person can read them, they count towards their iCloud storage,
/// and they go to a new phone with the Apple ID.
///
/// A backup is a record of type `Backup` in a record zone of its own (so the list is read as the zone's changes, which needs nothing set
/// up in the CloudKit Console, where a query with an order would need indexes). Its fields are `walletName` (readable, so a list can show
/// names before the password is asked), `themeID` and `variantID` (readable too: the wallet's look, which isn't secret, so it can follow the
/// wallet when it is changed without the password and a restored wallet looks as it did), `payload` (the bytes `BackupCrypto` made) and
/// `createdAt`, `network` (which Bitcoin network the wallet is on, so a list only shows the build's own; none means signet), and
/// `formatVersion` for a day the layout changes. The record's name is a random id. Nothing in it says what the wallet holds, and the readable fields are separate from `payload`: changing them (as anyone with the Apple ID could) can't change what the
/// encryption protects, and only changes how a restored wallet looks (what is read back is only ever looked up in this version's themes).
///
/// With the development environment of the container the record type is made by the first save. Before a release build uses it, the layout
/// has to be deployed to production in the CloudKit Console.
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
    private static let currentFormatVersion: Int64 = 1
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

    func save(walletName: String, payload: Data, appearance: WalletAppearance?) async throws -> ICloudBackup {
        try await run {
            try await requireAccount()
            try await makeZoneIfNeeded()
            let record = Self.makeRecord(
                id: UUID().uuidString, walletName: walletName, payload: payload, date: .now, appearance: appearance, network: network
            )
            let saved = try await database.save(record)
            guard let backup = Self.backup(from: saved) else { throw BackupStoreError.failed }
            return backup
        }
    }

    func updateDetails(id: String, walletName: String, appearance: WalletAppearance) async throws {
        try await run {
            try await requireAccount()
            do {
                let record = try await database.record(for: CKRecord.ID(recordName: id, zoneID: Self.zoneID))
                record[Field.walletName] = walletName as CKRecordValue
                Self.set(appearance, on: record)
                _ = try await database.save(record)
            } catch where BackupStoreError.isMissingRecord(error) || BackupStoreError.isMissingZone(error) {
                // The backup is gone: nothing to keep up to date.
            }
        }
    }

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

    static func makeRecord(
        id: String,
        walletName: String,
        payload: Data,
        date: Date,
        appearance: WalletAppearance? = nil,
        network: BitcoinNetwork = DevSettings.network
    ) -> CKRecord {
        let record = CKRecord(recordType: recordType, recordID: CKRecord.ID(recordName: id, zoneID: zoneID))
        record[Field.walletName] = walletName as CKRecordValue
        record[Field.network] = network.rawValue as CKRecordValue
        if let appearance { set(appearance, on: record) }
        record[Field.payload] = payload as CKRecordValue
        record[Field.createdAt] = date as CKRecordValue
        record[Field.formatVersion] = currentFormatVersion as CKRecordValue
        return record
    }

    /// The network a record is a backup for. A backup made before the field was kept was made on signet, the only network then, and so is
    /// one with a value that isn't a network of this version's.
    static func network(of record: CKRecord) -> BitcoinNetwork {
        (record[Field.network] as? String).flatMap(BitcoinNetwork.init(rawValue:)) ?? .signet
    }

    static func set(_ appearance: WalletAppearance, on record: CKRecord) {
        record[Field.themeID] = appearance.themeID as CKRecordValue
        record[Field.variantID] = appearance.variantID as CKRecordValue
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
